; ============================================================================
;  snow.asm - M63: deterministic evening snow flurry
;
;  A second, lighter weather layer next to rain.asm.  When dayTime is inside
;  [snowStart, snowEnd) (0.44 .. 0.50, dusk) SNOW_FLAKES white flakes drift
;  slowly around the camera with a sideways sway; main dims the sky and the
;  sun a little (pale overcast).  No lightning, no thunder, no gameplay
;  effect, no save field: pure function of dayTime plus a wrap-safe clock
;  snowT, so selftest runs are reproducible and the dry playtest baseline
;  (dayTime 0.28 -> 0.296) is untouched.
;
;  M72: flakes land.  Each flake scans its column for the FIRST non-air block
;  (solid ground, glass, or the pond's top water cell - the same rule rain
;  uses since M66) and, within sSettleBand of that surface, is drawn as a
;  small horizontal white speck lying on it (groundTop + sLift) instead of a
;  falling flake.  No new state or probe fields.
;
;  The flake box is the same 12x12x8 box as the rain drops (centre 3 blocks
;  ahead of the camera); each flake is a small camera-facing square (half size
;  0.04) and falls at 2 blocks/s with a 2 s sway cycle.  snowT wraps at 8.0:
;  8 * 0.25 = 2 whole fall cycles and 8 * 0.50 = 4 whole sway cycles, so the
;  pattern never jumps at the wrap.
; ============================================================================
default rel
bits 64

%define GL_QUADS               0x0007
%define GL_TEXTURE_2D          0x0DE1
%define GL_BLEND               0x0BE2
%define GL_SRC_ALPHA           0x0302
%define GL_ONE_MINUS_SRC_ALPHA 0x0303
%define GL_LIGHTING            0x0B50
%define GL_CULL_FACE           0x0B44

%define SNOW_FLAKES 170

%macro WINAPI 1
    sub  rsp, 32
    call qword [p_%1]
    add  rsp, 32
%endmacro

global snowOn, snowT, snowFade, snow_tick, snow_draw

extern pEyeX, pEyeY, pEyeZ
extern fwdX, fwdZ            ; camera forward x/z, refreshed by main each frame
extern dayTime
extern weatherForce           ; M126: runtime-only override (0 natural, 1 clear, 2 rain, 3 snow)
extern world_surface_top      ; M72/M74: shared landing surface under a flake

extern p_glBegin, p_glEnd, p_glVertex3f, p_glColor4f
extern p_glEnable, p_glDisable, p_glBlendFunc, p_glDepthMask

section .data
snowOn      dd 0            ; 1 while the snow window is active
snowT       dd 0.0          ; animation clock, only advances while snowing
snowFade    dd 0.0          ; M77: edge fade 0..1 (ramp at both window ends)
snowFadeSpan dd 0.015       ; M77: fade-in/out lasts 0.015 day (~1.9 s at 0.008)
snowStart   dd 0.44         ; dayTime window: dusk, sun still up
snowEnd     dd 0.50
snowWrap    dd 8.0          ; snowT wraps at 8 s (whole fall + sway cycles)
sFall       dd 0.25         ; fall cycles per second (8 blocks / 8 s = 2 b/s)
sSpan       dd 8.0          ; vertical fall span in blocks
sTop        dd 5.0          ; spawn box top above the eye
sAhead      dd 3.0          ; box centre this far ahead of the camera
sSpread     dd 12.0         ; x/z spread (+/-6)
sHalf       dd 6.0
sInv65536   dd 0.0000152587890625
sOne        dd 1.0
sSway       dd 0.50         ; sway cycles per second (2 s period)
sSwayAmp    dd 0.70         ; sideways drift in blocks
sSize       dd 0.04         ; flake half size
sColR       dd 0.93
sColG       dd 0.95
sColB       dd 1.00
sColA       dd 0.85
sSettleBand dd 0.55         ; M72: within this many blocks of the surface -> speck
sLift       dd 0.02         ; speck height above the surface
sSpecHalf   dd 0.035        ; speck half size (smaller than the flake, ~10 px)

section .text

; ---------------------------------------------------------------------------
; snow_tick - XMM0 = dt seconds.  Inside the dusk window the clock advances
;   (wrapping at snowWrap); outside it snowOn is cleared and the clock stops.
;   M77: snowFade ramps 0..1 over snowFadeSpan at both window edges (same
;   formula as rainFade); the overcast dims and the flake/speck alpha are
;   scaled by it.  Mid-window (snowTime 0.47) fade == 1 exactly.
; ---------------------------------------------------------------------------
snow_tick:
    ; ---- M126: forced-weather override.  weatherForce==0 keeps the original
    ;      dayTime-window logic untouched.  clear(1)/rain(2) take the original
    ;      dry tail; snow(3) forces snowOn/snowFade=1 and shares the original
    ;      snowT advance/wrap tail.
    mov  eax, [weatherForce]
    test eax, eax
    jz   .st_natural
    cmp  eax, 3
    jne  .st_dry
    mov  dword [snowOn], 1
    mov  dword [snowFade], 0x3F800000
    jmp  .st_clock
.st_natural:
    movss xmm1, [dayTime]
    comiss xmm1, [snowStart]
    jb   .st_dry
    comiss xmm1, [snowEnd]
    jae  .st_dry
    mov  dword [snowOn], 1
    ; ---- M77 edge fade (xmm0 = dt is left untouched)
    movss xmm2, [dayTime]
    subss xmm2, [snowStart]
    movss xmm3, [snowEnd]
    subss xmm3, [dayTime]
    minss xmm2, xmm3
    divss xmm2, [snowFadeSpan]
    xorps xmm3, xmm3
    maxss xmm2, xmm3
    minss xmm2, [sOne]
    movss [snowFade], xmm2
.st_clock:
    movss xmm1, [snowT]
    addss xmm1, xmm0
    comiss xmm1, [snowWrap]
    jb   .st_store
    subss xmm1, [snowWrap]
.st_store:
    movss [snowT], xmm1
    ret
.st_dry:
    mov  dword [snowOn], 0
    mov  dword [snowFade], 0
    ret

; ---------------------------------------------------------------------------
; snow_draw - SNOW_FLAKES small camera-facing white squares in a 12x12x8 box
;   around a point 3 blocks ahead of the camera.  Own GL state: lighting and
;   texture off, cull face off (3D pass leaves GL_BACK culling on), alpha blend
;   on, depth writes off; everything restored on exit.
; ---------------------------------------------------------------------------
snow_draw:
    push r13
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 96                    ; M72: 96 keeps the home space ([rbp-104..-73])
                                    ; clear of the new locals down to rbp-44

    cmp  dword [snowOn], 0
    je   .sd_out

    mov  ecx, GL_LIGHTING
    WINAPI glDisable
    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable
    mov  ecx, GL_CULL_FACE
    WINAPI glDisable
    mov  ecx, GL_BLEND
    WINAPI glEnable
    mov  ecx, GL_SRC_ALPHA
    mov  edx, GL_ONE_MINUS_SRC_ALPHA
    WINAPI glBlendFunc
    xor  ecx, ecx
    WINAPI glDepthMask

    movss xmm0, [sColR]
    movss xmm1, [sColG]
    movss xmm2, [sColB]
    movss xmm3, [sColA]
    mulss xmm3, [snowFade]          ; M77: flakes and landing specks fade together
    WINAPI glColor4f

    mov  ecx, GL_QUADS
    WINAPI glBegin
    xor  r13d, r13d
.sd_flake:
    ; ---- x base = eyeX + fwdX*3 + h1*12 - 6
    mov  eax, r13d
    imul eax, eax, 1103515245
    add  eax, 12345
    shr  eax, 8
    and  eax, 0xFFFF
    cvtsi2ss xmm0, eax
    mulss xmm0, [sInv65536]
    mulss xmm0, [sSpread]
    subss xmm0, [sHalf]
    movss xmm1, [fwdX]
    mulss xmm1, [sAhead]
    addss xmm0, xmm1
    addss xmm0, [pEyeX]
    movss [rbp-8], xmm0             ; x base
    ; ---- sway = (frac(h4 + snowT*0.5)*2 - 1) * 0.70, added to x
    mov  eax, r13d
    imul eax, eax, 214013
    add  eax, 2531011
    shr  eax, 8
    and  eax, 0xFFFF
    cvtsi2ss xmm0, eax
    mulss xmm0, [sInv65536]
    movss xmm1, [snowT]
    mulss xmm1, [sSway]
    addss xmm0, xmm1
    cvttss2si eax, xmm0
    cvtsi2ss xmm1, eax
    subss xmm0, xmm1                ; frac
    addss xmm0, xmm0
    subss xmm0, [sOne]
    mulss xmm0, [sSwayAmp]
    addss xmm0, [rbp-8]
    movss [rbp-8], xmm0             ; x with sway
    ; ---- z = eyeZ + fwdZ*3 + h2*12 - 6
    mov  eax, r13d
    imul eax, eax, 22695477
    add  eax, 1
    shr  eax, 8
    and  eax, 0xFFFF
    cvtsi2ss xmm0, eax
    mulss xmm0, [sInv65536]
    mulss xmm0, [sSpread]
    subss xmm0, [sHalf]
    movss xmm1, [fwdZ]
    mulss xmm1, [sAhead]
    addss xmm0, xmm1
    addss xmm0, [pEyeZ]
    movss [rbp-12], xmm0            ; z
    ; ---- y = eyeY + 5 - frac(h3 + snowT*0.25)*8
    mov  eax, r13d
    imul eax, eax, 69069
    add  eax, 7
    shr  eax, 8
    and  eax, 0xFFFF
    cvtsi2ss xmm0, eax
    mulss xmm0, [sInv65536]
    movss xmm1, [snowT]
    mulss xmm1, [sFall]
    addss xmm0, xmm1
    cvttss2si eax, xmm0
    cvtsi2ss xmm1, eax
    subss xmm0, xmm1                ; frac
    mulss xmm0, [sSpan]
    movss xmm1, [pEyeY]
    addss xmm1, [sTop]
    subss xmm1, xmm0
    movss [rbp-16], xmm1            ; y
    ; ---- M72/M74: landing surface under the flake = world_surface_top(x, z,
    ;      ytop): the first non-air block in the column (ground, glass 8, pond
    ;      water surface 7), same helper as rain - floor conversion and all-air
    ;      fallback are shared.
    movss xmm0, [pEyeY]
    addss xmm0, [sTop]
    cvttss2si ecx, xmm0
    add  ecx, 2                     ; highest block y to test
    movss xmm0, [rbp-8]             ; x
    movss xmm1, [rbp-12]            ; z
    call world_surface_top
    cvtsi2ss xmm0, eax
    movss [rbp-36], xmm0            ; groundTop
    addss xmm0, [sSettleBand]
    movss xmm1, [rbp-16]
    comiss xmm1, xmm0
    jb   .sd_speck
    ; ---- camera right vector * sSize: rx = -fwdZ*w, rz = fwdX*w
    movss xmm0, [fwdZ]
    mulss xmm0, [sSize]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss [rbp-20], xmm1            ; rx
    movss xmm0, [fwdX]
    mulss xmm0, [sSize]
    movss [rbp-24], xmm0            ; rz
    movss xmm0, [sSize]
    movss [rbp-28], xmm0            ; w (vertical half size)
    ; ---- top-left (x-rx, y+w, z-rz)
    movss xmm0, [rbp-8]
    subss xmm0, [rbp-20]
    movss xmm1, [rbp-16]
    addss xmm1, [rbp-28]
    movss xmm2, [rbp-12]
    subss xmm2, [rbp-24]
    WINAPI glVertex3f
    ; ---- top-right (x+rx, y+w, z+rz)
    movss xmm0, [rbp-8]
    addss xmm0, [rbp-20]
    movss xmm1, [rbp-16]
    addss xmm1, [rbp-28]
    movss xmm2, [rbp-12]
    addss xmm2, [rbp-24]
    WINAPI glVertex3f
    ; ---- bottom-right (x+rx, y-w, z+rz)
    movss xmm0, [rbp-8]
    addss xmm0, [rbp-20]
    movss xmm1, [rbp-16]
    subss xmm1, [rbp-28]
    movss xmm2, [rbp-12]
    addss xmm2, [rbp-24]
    WINAPI glVertex3f
    ; ---- bottom-left (x-rx, y-w, z-rz)
    movss xmm0, [rbp-8]
    subss xmm0, [rbp-20]
    movss xmm1, [rbp-16]
    subss xmm1, [rbp-28]
    movss xmm2, [rbp-12]
    subss xmm2, [rbp-24]
    WINAPI glVertex3f
    jmp  .sd_next

.sd_speck:
    ; ---- M72: horizontal white speck lying on the landing surface:
    ;      gy = groundTop + sLift; corners (x-s, gy, z-s) .. (x+s, gy, z+s)
    movss xmm0, [rbp-36]
    addss xmm0, [sLift]
    movss [rbp-40], xmm0            ; gy
    movss xmm0, [sSpecHalf]
    movss [rbp-44], xmm0            ; s
    movss xmm0, [rbp-8]
    subss xmm0, [rbp-44]
    movss xmm1, [rbp-40]
    movss xmm2, [rbp-12]
    subss xmm2, [rbp-44]
    WINAPI glVertex3f
    movss xmm0, [rbp-8]
    addss xmm0, [rbp-44]
    movss xmm1, [rbp-40]
    movss xmm2, [rbp-12]
    subss xmm2, [rbp-44]
    WINAPI glVertex3f
    movss xmm0, [rbp-8]
    addss xmm0, [rbp-44]
    movss xmm1, [rbp-40]
    movss xmm2, [rbp-12]
    addss xmm2, [rbp-44]
    WINAPI glVertex3f
    movss xmm0, [rbp-8]
    subss xmm0, [rbp-44]
    movss xmm1, [rbp-40]
    movss xmm2, [rbp-12]
    addss xmm2, [rbp-44]
    WINAPI glVertex3f
.sd_next:
    inc  r13d
    cmp  r13d, SNOW_FLAKES
    jl   .sd_flake
    WINAPI glEnd

    ; ---- restore the 3D pass state (same contract as rain_draw): depth writes
    ;      on, blend off, texture on, culling on, lighting on
    mov  ecx, 1
    WINAPI glDepthMask
    mov  ecx, GL_BLEND
    WINAPI glDisable
    mov  ecx, GL_TEXTURE_2D
    WINAPI glEnable
    mov  ecx, GL_CULL_FACE
    WINAPI glEnable
    mov  ecx, GL_LIGHTING
    WINAPI glEnable
.sd_out:
    mov  rsp, rbp
    pop  rbp
    pop  r13
    ret
