; ============================================================================
;  rain.asm - M60/M61: deterministic morning shower with splashes and lightning
;
;  A purely visual weather layer.  When dayTime is inside [rainStart, rainEnd)
;  (0.12 .. 0.20, mid-morning) the sky, sun multiplier and ambient are dimmed
;  slightly (overcast) and RAIN_DROPS thin billboard streaks fall around the
;  camera.  Drops that reach the ground become small horizontal splash squares
;  (the landing surface under each drop is found with world_surface_top, M74).
;  Twice per rain clock (rainT 1.30..1.42 and 4.80..4.92) a lightning flash lifts the
;  sky/ambient and fires one thunder (play_sfx index 7).
;
;  No gameplay effect and no save field: rain is a pure function of dayTime
;  plus a wrap-safe animation clock rainT, so selftest runs are reproducible
;  and the dry playtest baseline is untouched.
;
;  rain_draw draws in world space during the 3D pass (after the water/glass
;  list, before the HUD); it manages its own GL state (lighting/texture/cull
;  off, alpha blend on, depth writes off) and restores it.  Note the 3D pass
;  runs with GL_CULL_FACE(GL_BACK) enabled; the streak winding is the opposite
;  of what the cull face accepts, so culling must be off here (M60).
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

%define RAIN_DROPS 160

%macro WINAPI 1
    sub  rsp, 32
    call qword [p_%1]
    add  rsp, 32
%endmacro

global rainOn, rainT, rainFade, lightning, rainFreeze, rain_tick, rain_draw

extern pEyeX, pEyeY, pEyeZ
extern fwdX, fwdZ            ; camera forward x/z, refreshed by main each frame
extern dayTime
extern weatherForce          ; M126: runtime-only override (0 natural, 1 clear, 2 rain, 3 snow)
extern weatherForceT         ; M149: runtime timed override seconds (0 = no countdown)
extern world_surface_top     ; M74: shared landing surface (was world_get_block)
extern play_sfx             ; M61: thunder (index 7)

extern p_glBegin, p_glEnd, p_glVertex3f, p_glColor4f
extern p_glEnable, p_glDisable, p_glBlendFunc, p_glDepthMask

section .data
rainOn      dd 0            ; 1 while the shower window is active
rainT       dd 0.0          ; animation clock, only advances while raining
rainFade    dd 0.0          ; M77: edge fade 0..1 (ramp at both window ends)
rainFadeSpan dd 0.015       ; M77: fade-in/out lasts 0.015 day (~1.9 s at 0.008)
rainFreeze  dd 0            ; M61 photo: hold rainT (the "bolt" grab)
lightning   dd 0            ; M61: 1 while a flash window is active
rainStart   dd 0.12         ; dayTime window: mid-morning, full daylight
rainEnd     dd 0.20
rOne        dd 1.0
rainWrap    dd 8.0          ; rainT wraps at 8 s; 8 * 1.25 = 10 whole fall cycles
rFall       dd 1.25         ; fall cycles per second (frac(h3 + rainT*1.25))
rSpan       dd 8.0          ; vertical fall span in blocks
rTop        dd 5.0          ; spawn box top above the eye
rAhead      dd 3.0          ; box centre this far ahead of the camera
rSpread     dd 12.0         ; x/z spread (+/-6)
rHalf       dd 6.0
rInv65536   dd 0.0000152587890625
rHalfWidth  dd 0.022        ; billboard half width
rLen        dd 0.50         ; streak length
rWind       dd 0.10         ; bottom of the streak drifts this far in +x
rColR       dd 0.80
rColG       dd 0.86
rColB       dd 0.98
rColA       dd 0.50
lightA0     dd 1.30         ; M61 flash windows on rainT (two per 8 s clock)
lightA1     dd 1.42
lightB0     dd 4.80
lightB1     dd 4.92
rSplashBand dd 1.35         ; a drop this close above the ground becomes a splash
rSplashSize dd 0.095         ; splash square half size
rSplashLift dd 0.02         ; just above the ground surface

section .text

; ---------------------------------------------------------------------------
; rain_tick - XMM0 = dt seconds.  Inside the day window the clock advances
;   (wrapping at rainWrap so the drop pattern never jumps), lightning is
;   derived from the clock (rising edge fires one thunder, index 7), outside
;   the window rainOn/lightning are cleared and the clock stops.
;   M77: rainFade ramps 0..1 over rainFadeSpan at both window edges
;   (fade = clamp(min(dayTime-start, end-dayTime)/span, 0, 1)); the overcast
;   dims and the streak/splash alpha are scaled by it, so the shower fades in
;   and out instead of popping.  Mid-window (rainTime 0.16) fade == 1 exactly.
;   rainFreeze (the "bolt" grab) holds the clock and does not replay thunder.
; ---------------------------------------------------------------------------
rain_tick:
    sub  rsp, 40
    ; ---- M149: optional timed override.  weatherForceT > 0 counts down by
    ;      the real dt in XMM0; when it reaches zero the forced state is
    ;      cleared to natural (0) before the normal branch below, so this
    ;      tick and the following snow_tick both see natural weather.  Zero
    ;      means no countdown (old permanent override / natural default).
    movss xmm1, [weatherForceT]
    xorps xmm2, xmm2
    comiss xmm1, xmm2
    jbe  .rt_timer_done
    subss xmm1, xmm0
    comiss xmm1, xmm2
    ja   .rt_timer_store
    xorps xmm1, xmm1
    movss [weatherForceT], xmm1
    mov  dword [weatherForce], 0
    jmp  .rt_timer_done
.rt_timer_store:
    movss [weatherForceT], xmm1
.rt_timer_done:
    ; ---- M126: forced-weather override.  weatherForce==0 keeps the original
    ;      dayTime-window logic below untouched.  clear(1)/snow(3) take the
    ;      original dry tail; rain(2) forces wet with fade 1 and then shares
    ;      the original clock/freeze/lightning/thunder tail.
    mov  eax, [weatherForce]
    test eax, eax
    jz   .rt_natural
    cmp  eax, 2
    jne  .rt_dry
    mov  dword [rainOn], 1
    mov  dword [rainFade], 0x3F800000
    jmp  .rt_clock
.rt_natural:
    movss xmm1, [dayTime]
    comiss xmm1, [rainStart]
    jb   .rt_dry
    comiss xmm1, [rainEnd]
    jae  .rt_dry
    mov  dword [rainOn], 1
    ; ---- M77 edge fade (xmm0 = dt is left untouched)
    movss xmm2, [dayTime]
    subss xmm2, [rainStart]
    movss xmm3, [rainEnd]
    subss xmm3, [dayTime]
    minss xmm2, xmm3
    divss xmm2, [rainFadeSpan]
    xorps xmm3, xmm3
    maxss xmm2, xmm3
    minss xmm2, [rOne]
    movss [rainFade], xmm2
.rt_clock:
    cmp  dword [rainFreeze], 0
    jne  .rt_light
    movss xmm1, [rainT]
    addss xmm1, xmm0
    comiss xmm1, [rainWrap]
    jb   .rt_store
    subss xmm1, [rainWrap]
.rt_store:
    movss [rainT], xmm1
.rt_light:
    movss xmm1, [rainT]
    xor  eax, eax
    comiss xmm1, [lightA0]
    jb   .rt_light_done
    comiss xmm1, [lightA1]
    jb   .rt_light_on
    comiss xmm1, [lightB0]
    jb   .rt_light_done
    comiss xmm1, [lightB1]
    jae  .rt_light_done
.rt_light_on:
    mov  eax, 1
.rt_light_done:
    mov  ecx, [lightning]
    mov  [lightning], eax
    test eax, eax
    jz   .rt_out
    test ecx, ecx
    jnz  .rt_out
    cmp  dword [rainFreeze], 0
    jne  .rt_out
    mov  ecx, 7                     ; thunder
    call play_sfx
    jmp  .rt_out
.rt_dry:
    mov  dword [rainOn], 0
    mov  dword [rainFade], 0
    mov  dword [lightning], 0
.rt_out:
    add  rsp, 40
    ret

; ---------------------------------------------------------------------------
; rain_draw - RAIN_DROPS rain streaks in a 12x12x8 box around a point 3 blocks
;   ahead of the camera.  Each drop is a thin quad facing the camera: top edge
;   (x -/+ right*halfWidth) at y, bottom edge shifted by rWind and down rLen.
;   Width vector = camera right = (-fwdZ, 0, fwdX).
;
;   M61/M74: each drop also finds the landing surface of its column with
;   world_surface_top (the first non-air block: ground, glass or pond water);
;   if the drop is within rSplashBand of that surface it is drawn as a
;   horizontal splash square just above it instead of a streak, so the rain
;   visibly lands on the terrain.  Drops that would be below it always splash.
; ---------------------------------------------------------------------------
rain_draw:
    push r13
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 64

    cmp  dword [rainOn], 0
    je   .rd_out

    mov  ecx, GL_LIGHTING
    WINAPI glDisable
    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable
    ; ---- the 3D pass leaves back-face culling on; the streaks face the camera
    ;      but their corner order is the opposite winding, so turn culling off
    mov  ecx, GL_CULL_FACE
    WINAPI glDisable
    mov  ecx, GL_BLEND
    WINAPI glEnable
    mov  ecx, GL_SRC_ALPHA
    mov  edx, GL_ONE_MINUS_SRC_ALPHA
    WINAPI glBlendFunc
    xor  ecx, ecx
    WINAPI glDepthMask

    movss xmm0, [rColR]
    movss xmm1, [rColG]
    movss xmm2, [rColB]
    movss xmm3, [rColA]
    mulss xmm3, [rainFade]          ; M77: the whole shower (streaks+splashes) fades
    WINAPI glColor4f

    mov  ecx, GL_QUADS
    WINAPI glBegin
    xor  r13d, r13d
.rd_drop:
    ; ---- x = eyeX + fwdX*3 + h1*12 - 6
    mov  eax, r13d
    imul eax, eax, 1103515245
    add  eax, 12345
    shr  eax, 8
    and  eax, 0xFFFF
    cvtsi2ss xmm0, eax
    mulss xmm0, [rInv65536]
    mulss xmm0, [rSpread]
    subss xmm0, [rHalf]
    movss xmm1, [fwdX]
    mulss xmm1, [rAhead]
    addss xmm0, xmm1
    addss xmm0, [pEyeX]
    movss [rbp-8], xmm0             ; x
    ; ---- z = eyeZ + fwdZ*3 + h2*12 - 6
    mov  eax, r13d
    imul eax, eax, 22695477
    add  eax, 1
    shr  eax, 8
    and  eax, 0xFFFF
    cvtsi2ss xmm0, eax
    mulss xmm0, [rInv65536]
    mulss xmm0, [rSpread]
    subss xmm0, [rHalf]
    movss xmm1, [fwdZ]
    mulss xmm1, [rAhead]
    addss xmm0, xmm1
    addss xmm0, [pEyeZ]
    movss [rbp-12], xmm0            ; z
    ; ---- y = eyeY + 5 - frac(h3 + rainT*1.25)*8
    mov  eax, r13d
    imul eax, eax, 69069
    add  eax, 7
    shr  eax, 8
    and  eax, 0xFFFF
    cvtsi2ss xmm0, eax
    mulss xmm0, [rInv65536]
    movss xmm1, [rainT]
    mulss xmm1, [rFall]
    addss xmm0, xmm1
    cvttss2si eax, xmm0
    cvtsi2ss xmm1, eax
    subss xmm0, xmm1                ; frac
    mulss xmm0, [rSpan]
    movss xmm1, [pEyeY]
    addss xmm1, [rTop]
    subss xmm1, xmm0
    movss [rbp-16], xmm1            ; y
    ; ---- M61/M64/M66/M74: landing surface under the drop = the top face of
    ;      the first non-air block in the column (solid ground, glass 8, the
    ;      pond's top water cell 7), found by world_surface_top: the shared
    ;      helper owns the floor conversion and the all-air fallback.
    movss xmm0, [pEyeY]
    addss xmm0, [rTop]
    cvttss2si ecx, xmm0
    add  ecx, 2                     ; highest block y to test
    movss xmm0, [rbp-8]             ; x
    movss xmm1, [rbp-12]            ; z
    call world_surface_top
    cvtsi2ss xmm0, eax
    movss [rbp-28], xmm0            ; groundTop
    ; ---- splash when the drop is within rSplashBand of the ground
    addss xmm0, [rSplashBand]
    movss xmm1, [rbp-16]
    comiss xmm1, xmm0
    jb   .rd_splash
    ; ---- screen-right vector * halfWidth: rx = -fwdZ*w, rz = fwdX*w
    movss xmm0, [fwdZ]
    mulss xmm0, [rHalfWidth]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss [rbp-20], xmm1            ; rx
    movss xmm0, [fwdX]
    mulss xmm0, [rHalfWidth]
    movss [rbp-24], xmm0            ; rz
    ; ---- top-left (x-rx, y, z-rz)
    movss xmm0, [rbp-8]
    subss xmm0, [rbp-20]
    movss xmm1, [rbp-16]
    movss xmm2, [rbp-12]
    subss xmm2, [rbp-24]
    WINAPI glVertex3f
    ; ---- top-right (x+rx, y, z+rz)
    movss xmm0, [rbp-8]
    addss xmm0, [rbp-20]
    movss xmm1, [rbp-16]
    movss xmm2, [rbp-12]
    addss xmm2, [rbp-24]
    WINAPI glVertex3f
    ; ---- bottom-right (x+rx+wind, y-len, z+rz)
    movss xmm0, [rbp-8]
    addss xmm0, [rbp-20]
    addss xmm0, [rWind]
    movss xmm1, [rbp-16]
    subss xmm1, [rLen]
    movss xmm2, [rbp-12]
    addss xmm2, [rbp-24]
    WINAPI glVertex3f
    ; ---- bottom-left (x-rx+wind, y-len, z-rz)
    movss xmm0, [rbp-8]
    subss xmm0, [rbp-20]
    addss xmm0, [rWind]
    movss xmm1, [rbp-16]
    subss xmm1, [rLen]
    movss xmm2, [rbp-12]
    subss xmm2, [rbp-24]
    WINAPI glVertex3f
    jmp  .rd_next

.rd_splash:
    ; ---- M61: horizontal splash square at groundTop + rSplashLift:
    ;      (x-s, gy, z-s) (x+s, gy, z-s) (x+s, gy, z+s) (x-s, gy, z+s)
    movss xmm0, [rbp-28]
    addss xmm0, [rSplashLift]
    movss [rbp-36], xmm0            ; gy
    movss xmm0, [rSplashSize]
    movss [rbp-40], xmm0            ; s
    movss xmm0, [rbp-8]
    subss xmm0, [rbp-40]
    movss xmm1, [rbp-36]
    movss xmm2, [rbp-12]
    subss xmm2, [rbp-40]
    WINAPI glVertex3f
    movss xmm0, [rbp-8]
    addss xmm0, [rbp-40]
    movss xmm1, [rbp-36]
    movss xmm2, [rbp-12]
    subss xmm2, [rbp-40]
    WINAPI glVertex3f
    movss xmm0, [rbp-8]
    addss xmm0, [rbp-40]
    movss xmm1, [rbp-36]
    movss xmm2, [rbp-12]
    addss xmm2, [rbp-40]
    WINAPI glVertex3f
    movss xmm0, [rbp-8]
    subss xmm0, [rbp-40]
    movss xmm1, [rbp-36]
    movss xmm2, [rbp-12]
    addss xmm2, [rbp-40]
    WINAPI glVertex3f
.rd_next:
    inc  r13d
    cmp  r13d, RAIN_DROPS
    jl   .rd_drop
    WINAPI glEnd

    ; ---- restore the 3D pass state: depth writes on, blend off, texture on,
    ;      culling on, lighting on (main turns lighting off for the HUD after)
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
.rd_out:
    mov  rsp, rbp
    pop  rbp
    pop  r13
    ret
