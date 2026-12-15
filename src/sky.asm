; ============================================================================
;  sky.asm - M68: night sky - stars and a blocky moon; M83: daytime sun
;
;  Purely visual sky layer drawn right after the camera transform and BEFORE
;  the opaque chunks, straight over the clear colour.  night = clamp((0.35 -
;  dayFactor) / 0.20, 0, 1): at dayFactor >= 0.35 the stars and moon are gone,
;  at <= 0.15 they are at full strength.  Rain and snow windows sit at
;  dayFactor >= 0.5, so they never show the night sky.
;
;  M83 sun: visible while dayFactor > 0.50 (sunVis = clamp((dayFactor-0.50)/
;  0.08, 0, 1) fades it in just above the horizon), opposite the moon
;  (azimuth pi - 0.35, so it stays behind the camera in the spawn/weather/
;  indoor shots), elevation = 0.80 * (2*dayFactor - 1) rad.  A warm square
;  disc (half 7.0 at radius 150, colour 1.0/0.97/0.80) with a soft larger
;  glow (half 13.0 at radius 156, colour 1.0/0.90/0.62, alpha 0.18*sunVis).
;
;  M88 clouds: a high, flat cloud layer (22 horizontal quads at y 85..90 over
;  the 80x80 map, in 6 clusters) visible while dayFactor > 0.35
;  (cloudVis = clamp((dayFactor-0.35)/0.15, 0, 1)); white (0.96/0.97/1.0)
;  with alpha 0.42*cloudVis per quad, so overlapping quads read as thicker
;  cloud.  They drift with dayTime: dx = 22*sin(2*pi*dayTime),
;  dz = 10*sin(4*pi*dayTime) (periodic, smooth at the day wrap).  From the
;  ground they sit high (elevation > ~35 deg over the map), so the default
;  down-tilted views and the night sky are untouched; the sun/clouds photos
;  look up at them.  Drawn after the sun so they can veil it.
;
;  M97 weather clouds: overcast = min(rainFade + snowFade, 1) turns the layer
;  grey and thicker: colour x (1 - 0.38*overcast) (0.96 -> 0.595 at full) and
;  per-quad alpha (0.42 + 0.16*overcast)*cloudVis (0.42 -> 0.58).  Dry sky is
;  unchanged (overcast == 0), so only the up-looking rain/snow photos change.
;
;  Stars: 110 fixed "pixels" - tiny axis-aligned cubes (half size 0.32..0.87
;  world units at radius 140, i.e. roughly 3..8 px) on deterministic hashes:
;  azimuth 0..2pi, elevation 0.12..1.17 rad, brightness 0.55..1.00.  The moon
;  is a pale cube (half 5.0, radius 150) at azimuth -0.35 / elevation 0.40
;  (upper left of the sky photo view) with two darker crater cubes in front
;  of it.  Nothing is depth-tested or fogged - the world drawn afterwards covers
;  what is below the horizon.
;
;  GL contract: depth test, fog, texture and culling off, blend on; restored
;  afterwards (lighting is left as found: main enables it right after for the
;  world pass).
; ============================================================================
default rel
bits 64

%define GL_QUADS               0x0007
%define GL_TEXTURE_2D          0x0DE1
%define GL_BLEND               0x0BE2
%define GL_SRC_ALPHA           0x0302
%define GL_ONE_MINUS_SRC_ALPHA 0x0303
%define GL_CULL_FACE           0x0B44
%define GL_DEPTH_TEST          0x0B71
%define GL_FOG                 0x0B60

%define STAR_N   110

%macro WINAPI 1
    sub  rsp, 32
    call qword [p_%1]
    add  rsp, 32
%endmacro

global sky_draw

extern pEyeX, pEyeY, pEyeZ
extern dayFactor
extern dayTime                 ; M88: cloud drift
extern rainFade, snowFade      ; M97: overcast dims/thickens the cloud layer
extern sinf, cosf
extern p_glBegin, p_glEnd, p_glVertex3f, p_glColor4f
extern p_glEnable, p_glDisable, p_glBlendFunc

section .data
skOne      dd 1.0
skTwoPi    dd 6.2831853
skInv      dd 0.0000152587890625
skThreeFive dd 0.35
skFade     dd 0.20
skElMin    dd 0.12
skElSpan   dd 1.05
skStarMin  dd 0.32
skStarSpan dd 0.55
skBrMin    dd 0.55
skBrSpan   dd 0.45
skBlueAdd  dd 0.10
skStarR    dd 140.0
skMoonR    dd 150.0
skCraterR  dd 143.0
skMoonAz   dd -0.35
skMoonEl   dd 0.40
skMoonHalf dd 5.0
skCr1Half  dd 1.7
skCr2Half  dd 1.2
skCr1X     dd 1.8
skCr1Y     dd 1.2
skCr2X     dd -2.0
skCr2Y     dd -1.0
skMoonR0   dd 0.97
skMoonG0   dd 0.96
skMoonB0   dd 0.88
; ---- M83 sun
skTwo      dd 2.0
skHalf     dd 0.50
skSunFade  dd 0.08
skSunElMax dd 0.80
skSunSinAz dd 0.34289781        ; sin(pi - 0.35) = sin(0.35)
skSunCosAz dd -0.93937271       ; cos(pi - 0.35) = -cos(0.35)
skSunR     dd 150.0
skSunGlowR dd 156.0
skSunHalf  dd 7.0
skSunGlowHalf dd 13.0
skSunR0    dd 1.0
skSunG0    dd 0.97
skSunB0    dd 0.80
skSunGlowR0 dd 1.0
skSunGlowG0 dd 0.90
skSunGlowB0 dd 0.62
skSunGlowA  dd 0.18
; ---- M88 clouds
skCloudBase dd 0.35
skCloudFade dd 0.15
skCloudA    dd 0.42
skCloudR0   dd 0.96
skCloudG0   dd 0.97
skCloudB0   dd 1.0
skCloudDx   dd 22.0
skCloudDz   dd 10.0
skCloudDim  dd 0.38           ; M97: cloud colour x (1 - 0.38*overcast)
skCloudWet  dd 0.16           ; M97: per-quad alpha + 0.16*overcast
; 22 quads: x, z, y, halfX, halfZ (world coords; 6 clusters)
%define CLOUD_N 22
cloudQuads:
    dd  20.0, 20.0, 86.0, 10.0, 6.0
    dd  12.0, 22.0, 86.0,  7.0, 5.0
    dd  28.0, 18.0, 86.0,  7.0, 5.0
    dd  21.0, 26.0, 87.0,  6.0, 4.0
    dd  55.0, 15.0, 87.0, 11.0, 6.0
    dd  46.0, 17.0, 87.0,  7.0, 5.0
    dd  64.0, 13.0, 87.0,  7.0, 5.0
    dd  56.0, 22.0, 86.0,  6.0, 4.0
    dd  15.0, 45.0, 88.0,  9.0, 6.0
    dd   7.0, 47.0, 88.0,  6.0, 4.0
    dd  23.0, 43.0, 88.0,  6.0, 4.0
    dd  60.0, 45.0, 86.0, 12.0, 7.0
    dd  50.0, 47.0, 86.0,  7.0, 5.0
    dd  70.0, 43.0, 86.0,  7.0, 5.0
    dd  61.0, 53.0, 85.0,  6.0, 4.0
    dd  40.0, 30.0, 90.0, 10.0, 5.0
    dd  32.0, 32.0, 90.0,  6.0, 4.0
    dd  48.0, 28.0, 90.0,  6.0, 4.0
    dd  35.0, 70.0, 87.0,  9.0, 5.0
    dd  27.0, 72.0, 87.0,  6.0, 4.0
    dd  43.0, 68.0, 87.0,  6.0, 4.0
    dd  36.0, 77.0, 86.0,  5.0, 3.0
skCrR      dd 0.80
skCrG      dd 0.78
skCrB      dd 0.68

; 24 cube corners: 6 quads (front, back, right, left, top, bottom), xyz floats
cubeVerts:
    dd -1.0, -1.0,  1.0,   1.0, -1.0,  1.0,   1.0,  1.0,  1.0,  -1.0,  1.0,  1.0
    dd  1.0, -1.0, -1.0,  -1.0, -1.0, -1.0,  -1.0,  1.0, -1.0,   1.0,  1.0, -1.0
    dd  1.0, -1.0,  1.0,   1.0, -1.0, -1.0,   1.0,  1.0, -1.0,   1.0,  1.0,  1.0
    dd -1.0, -1.0, -1.0,  -1.0, -1.0,  1.0,  -1.0,  1.0,  1.0,  -1.0,  1.0, -1.0
    dd -1.0,  1.0,  1.0,   1.0,  1.0,  1.0,   1.0,  1.0, -1.0,  -1.0,  1.0, -1.0
    dd -1.0, -1.0, -1.0,   1.0, -1.0, -1.0,   1.0, -1.0,  1.0,  -1.0, -1.0,  1.0

section .text

; ---- sky_cube: draw an axis-aligned cube.
;      rdi -> 8 floats in ASCENDING memory: [a, b, g, r, half, pz, py, px]
;      (the caller passes rbp-36, so px sits at rbp-8 .. a at rbp-36);
;      preserves r13/r14/rbx.
sky_cube:
    push r13
    push r14
    push rbx
    mov  r14, rdi
    movss xmm0, [r14+12]           ; r
    movss xmm1, [r14+8]            ; g
    movss xmm2, [r14+4]            ; b
    movss xmm3, [r14+0]            ; a
    WINAPI glColor4f
    lea  rbx, [cubeVerts]
    xor  r13d, r13d
.sc_loop:
    cmp  r13d, 24
    jge  .sc_done
    mov  eax, r13d
    imul eax, eax, 12
    movss xmm0, [rbx+rax]
    mulss xmm0, [r14+16]           ; half
    addss xmm0, [r14+28]           ; px
    movss xmm1, [rbx+rax+4]
    mulss xmm1, [r14+16]
    addss xmm1, [r14+24]           ; py
    movss xmm2, [rbx+rax+8]
    mulss xmm2, [r14+16]
    addss xmm2, [r14+20]           ; pz
    WINAPI glVertex3f
    inc  r13d
    jmp  .sc_loop
.sc_done:
    pop  rbx
    pop  r14
    pop  r13
    ret

; ---- sky_draw: no arguments; uses pEye*, dayFactor and the GL pointers.
;      Locals (rbp-8..rbp-72):
;        -8 px  -12 py  -16 pz  -20 half  -24 r  -28 g  -32 b  -36 a
;       -40 sinAz  -44 cosAz  -48 sinEl  -52 cosEl
;       -56 sunVis (M83)  -60 sun dy (M83)
;       -76 cloudVis (M88)  -80 cloud dx  -84 cloud dz  (M88)
;       -64 mdx  -68 mdy  -72 mdz
;      Frame: rsp = rbp-128 (rsp is 0 mod 16).  The Win64 home space of the
;      direct calls (call sinf/cosf/sky_cube) is [rsp..rsp+31] = [rbp-128 ..
;      rbp-97], which stays clear of every local above it (M71 review: mdy/mdz
;      used to sit at rbp-68/-72 while rsp was rbp-96, inside that home space).
sky_draw:
    push r13
    push r14
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 128

    ; ---- night = clamp((0.35 - dayFactor) / 0.20, 0, 1)
    movss xmm0, [skThreeFive]
    subss xmm0, [dayFactor]
    divss xmm0, [skFade]
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    minss xmm0, [skOne]
    movss [rbp-36], xmm0            ; night alpha
    ; ---- M83: sunVis = clamp((dayFactor - 0.50) / 0.08, 0, 1) (zero at night)
    movss xmm0, [dayFactor]
    subss xmm0, [skHalf]
    divss xmm0, [skSunFade]
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    minss xmm0, [skOne]
    movss [rbp-56], xmm0            ; sunVis
    ; ---- M88: cloudVis = clamp((dayFactor - 0.35) / 0.15, 0, 1)
    movss xmm0, [dayFactor]
    subss xmm0, [skCloudBase]
    divss xmm0, [skCloudFade]
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    minss xmm0, [skOne]
    movss [rbp-76], xmm0            ; cloudVis
    ; ---- M89: nothing to draw at all.  Clouds fill what used to be the
    ;      twilight gap: night covers dayFactor < 0.35, clouds cover > 0.35,
    ;      the sun joins at > 0.50, so all three are zero only exactly at
    ;      dayFactor == 0.35 (kept as a safety guard).
    movss xmm0, [rbp-36]
    comiss xmm0, xmm1
    ja   .sk_begin
    movss xmm0, [rbp-56]
    comiss xmm0, xmm1
    ja   .sk_begin
    movss xmm0, [rbp-76]
    comiss xmm0, xmm1
    jbe  .sk_out
.sk_begin:
    ; ---- GL state: unfogged, unlit, untextured, blended, no depth/cull
    mov  ecx, GL_DEPTH_TEST
    WINAPI glDisable
    mov  ecx, GL_FOG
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

    mov  ecx, GL_QUADS
    WINAPI glBegin

    ; ---- M83: stars/moon only when night > 0; otherwise jump to the sun
    movss xmm0, [rbp-36]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jbe  .sk_sun_part

    ; ---- 110 stars
    xor  r13d, r13d
.sk_star:
    ; h1 -> azimuth
    mov  eax, r13d
    imul eax, eax, 1103515245
    add  eax, 12345
    shr  eax, 8
    and  eax, 0xFFFF
    cvtsi2ss xmm0, eax
    mulss xmm0, [skInv]
    mulss xmm0, [skTwoPi]
    call sinf
    movss [rbp-40], xmm0            ; sinAz
    mov  eax, r13d
    imul eax, eax, 1103515245
    add  eax, 12345
    shr  eax, 8
    and  eax, 0xFFFF
    cvtsi2ss xmm0, eax
    mulss xmm0, [skInv]
    mulss xmm0, [skTwoPi]
    call cosf
    movss [rbp-44], xmm0            ; cosAz
    ; h2 -> elevation
    mov  eax, r13d
    imul eax, eax, 22695477
    add  eax, 1
    shr  eax, 8
    and  eax, 0xFFFF
    cvtsi2ss xmm0, eax
    mulss xmm0, [skInv]
    mulss xmm0, [skElSpan]
    addss xmm0, [skElMin]
    call sinf
    movss [rbp-48], xmm0            ; sinEl
    mov  eax, r13d
    imul eax, eax, 22695477
    add  eax, 1
    shr  eax, 8
    and  eax, 0xFFFF
    cvtsi2ss xmm0, eax
    mulss xmm0, [skInv]
    mulss xmm0, [skElSpan]
    addss xmm0, [skElMin]
    call cosf
    movss [rbp-52], xmm0            ; cosEl
    ; pos = eye + dir * 140, dir = (sinAz*cosEl, sinEl, -cosAz*cosEl)
    movss xmm0, [rbp-40]
    mulss xmm0, [rbp-52]
    mulss xmm0, [skStarR]
    addss xmm0, [pEyeX]
    movss [rbp-8], xmm0
    movss xmm0, [rbp-48]
    mulss xmm0, [skStarR]
    addss xmm0, [pEyeY]
    movss [rbp-12], xmm0
    movss xmm0, [rbp-44]
    mulss xmm0, [rbp-52]
    mulss xmm0, [skStarR]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    addss xmm1, [pEyeZ]
    movss [rbp-16], xmm1
    ; h3 -> half size 0.32..0.87
    mov  eax, r13d
    imul eax, eax, 69069
    add  eax, 7
    shr  eax, 8
    and  eax, 0xFFFF
    cvtsi2ss xmm0, eax
    mulss xmm0, [skInv]
    mulss xmm0, [skStarSpan]
    addss xmm0, [skStarMin]
    movss [rbp-20], xmm0
    ; h4 -> brightness 0.55..1.00; colour (b, b, min(1, b+0.10), night)
    mov  eax, r13d
    imul eax, eax, 214013
    add  eax, 2531011
    shr  eax, 8
    and  eax, 0xFFFF
    cvtsi2ss xmm0, eax
    mulss xmm0, [skInv]
    mulss xmm0, [skBrSpan]
    addss xmm0, [skBrMin]
    movss [rbp-24], xmm0
    movss [rbp-28], xmm0
    addss xmm0, [skBlueAdd]
    minss xmm0, [skOne]
    movss [rbp-32], xmm0
    lea  rdi, [rbp-36]
    call sky_cube
    inc  r13d
    cmp  r13d, STAR_N
    jl   .sk_star

    ; ---- moon: dir from azimuth -0.35 / elevation 0.40 (sin/cos via libm)
    movss xmm0, [skMoonAz]
    call sinf
    movss [rbp-40], xmm0
    movss xmm0, [skMoonAz]
    call cosf
    movss [rbp-44], xmm0
    movss xmm0, [skMoonEl]
    call sinf
    movss [rbp-48], xmm0
    movss xmm0, [skMoonEl]
    call cosf
    movss [rbp-52], xmm0
    movss xmm0, [rbp-40]
    mulss xmm0, [rbp-52]
    movss [rbp-64], xmm0            ; mdx
    movss xmm0, [rbp-44]
    mulss xmm0, [rbp-52]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss [rbp-72], xmm1            ; mdz
    movss xmm0, [rbp-48]
    movss [rbp-68], xmm0            ; mdy
    ; moon cube
    movss xmm0, [rbp-64]
    mulss xmm0, [skMoonR]
    addss xmm0, [pEyeX]
    movss [rbp-8], xmm0
    movss xmm0, [rbp-68]
    mulss xmm0, [skMoonR]
    addss xmm0, [pEyeY]
    movss [rbp-12], xmm0
    movss xmm0, [rbp-72]
    mulss xmm0, [skMoonR]
    addss xmm0, [pEyeZ]
    movss [rbp-16], xmm0
    movss xmm0, [skMoonHalf]
    movss [rbp-20], xmm0
    movss xmm0, [skMoonR0]
    movss [rbp-24], xmm0
    movss xmm0, [skMoonG0]
    movss [rbp-28], xmm0
    movss xmm0, [skMoonB0]
    movss [rbp-32], xmm0
    lea  rdi, [rbp-36]
    call sky_cube
    ; crater 1 (upper right) and crater 2 (lower left), closer to the eye
    movss xmm0, [rbp-64]
    mulss xmm0, [skCraterR]
    addss xmm0, [pEyeX]
    addss xmm0, [skCr1X]
    movss [rbp-8], xmm0
    movss xmm0, [rbp-68]
    mulss xmm0, [skCraterR]
    addss xmm0, [pEyeY]
    addss xmm0, [skCr1Y]
    movss [rbp-12], xmm0
    movss xmm0, [rbp-72]
    mulss xmm0, [skCraterR]
    addss xmm0, [pEyeZ]
    movss [rbp-16], xmm0
    movss xmm0, [skCr1Half]
    movss [rbp-20], xmm0
    movss xmm0, [skCrR]
    movss [rbp-24], xmm0
    movss xmm0, [skCrG]
    movss [rbp-28], xmm0
    movss xmm0, [skCrB]
    movss [rbp-32], xmm0
    lea  rdi, [rbp-36]
    call sky_cube
    movss xmm0, [rbp-64]
    mulss xmm0, [skCraterR]
    addss xmm0, [pEyeX]
    addss xmm0, [skCr2X]
    movss [rbp-8], xmm0
    movss xmm0, [rbp-68]
    mulss xmm0, [skCraterR]
    addss xmm0, [pEyeY]
    addss xmm0, [skCr2Y]
    movss [rbp-12], xmm0
    movss xmm0, [rbp-72]
    mulss xmm0, [skCraterR]
    addss xmm0, [pEyeZ]
    movss [rbp-16], xmm0
    movss xmm0, [skCr2Half]
    movss [rbp-20], xmm0
    ; ---- M71 review: set the colour again for crater 2 instead of inheriting
    ;      whatever crater 1 left in -24/-28/-32
    movss xmm0, [skCrR]
    movss [rbp-24], xmm0
    movss xmm0, [skCrG]
    movss [rbp-28], xmm0
    movss xmm0, [skCrB]
    movss [rbp-32], xmm0
    lea  rdi, [rbp-36]
    call sky_cube

    ; ---- M83: daytime sun (disc + glow), opposite the moon.  Drawn only when
    ;      sunVis > 0; the glow is the wider, lower-alpha cube drawn first so
    ;      the opaque disc sits on top of it.
.sk_sun_part:
    movss xmm0, [rbp-56]            ; sunVis
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jbe  .sk_cloud_part
    ; el = 0.80 * (2*dayFactor - 1) rad, sin/cos via libm
    movss xmm0, [dayFactor]
    mulss xmm0, [skTwo]
    subss xmm0, [skOne]
    mulss xmm0, [skSunElMax]
    call sinf
    movss [rbp-48], xmm0            ; sinEl
    movss xmm0, [dayFactor]
    mulss xmm0, [skTwo]
    subss xmm0, [skOne]
    mulss xmm0, [skSunElMax]
    call cosf
    movss [rbp-52], xmm0            ; cosEl
    ; direction = (sinAz*cosEl, sinEl, -cosAz*cosEl)
    movss xmm0, [rbp-52]
    mulss xmm0, [skSunSinAz]
    movss [rbp-40], xmm0            ; dx
    movss xmm0, [rbp-52]
    mulss xmm0, [skSunCosAz]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss [rbp-44], xmm1            ; dz
    movss xmm0, [rbp-48]
    movss [rbp-60], xmm0            ; dy
    ; ---- glow (radius 156, half 13, alpha 0.18*sunVis)
    movss xmm0, [rbp-40]
    mulss xmm0, [skSunGlowR]
    addss xmm0, [pEyeX]
    movss [rbp-8], xmm0
    movss xmm0, [rbp-60]
    mulss xmm0, [skSunGlowR]
    addss xmm0, [pEyeY]
    movss [rbp-12], xmm0
    movss xmm0, [rbp-44]
    mulss xmm0, [skSunGlowR]
    addss xmm0, [pEyeZ]
    movss [rbp-16], xmm0
    movss xmm0, [skSunGlowHalf]
    movss [rbp-20], xmm0
    movss xmm0, [skSunGlowR0]
    movss [rbp-24], xmm0
    movss xmm0, [skSunGlowG0]
    movss [rbp-28], xmm0
    movss xmm0, [skSunGlowB0]
    movss [rbp-32], xmm0
    movss xmm0, [skSunGlowA]
    mulss xmm0, [rbp-56]
    movss [rbp-36], xmm0            ; alpha = glowA * sunVis
    lea  rdi, [rbp-36]
    call sky_cube
    ; ---- disc (radius 150, half 7, alpha = sunVis)
    movss xmm0, [rbp-40]
    mulss xmm0, [skSunR]
    addss xmm0, [pEyeX]
    movss [rbp-8], xmm0
    movss xmm0, [rbp-60]
    mulss xmm0, [skSunR]
    addss xmm0, [pEyeY]
    movss [rbp-12], xmm0
    movss xmm0, [rbp-44]
    mulss xmm0, [skSunR]
    addss xmm0, [pEyeZ]
    movss [rbp-16], xmm0
    movss xmm0, [skSunHalf]
    movss [rbp-20], xmm0
    movss xmm0, [skSunR0]
    movss [rbp-24], xmm0
    movss xmm0, [skSunG0]
    movss [rbp-28], xmm0
    movss xmm0, [skSunB0]
    movss [rbp-32], xmm0
    movss xmm0, [rbp-56]
    movss [rbp-36], xmm0            ; alpha = sunVis
    lea  rdi, [rbp-36]
    call sky_cube

    ; ---- M88: high flat cloud layer (horizontal quads, world-anchored)
.sk_cloud_part:
    movss xmm0, [rbp-76]            ; cloudVis
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jbe  .sk_geom_done
    ; drift: dx = 22*sin(2*pi*dayTime), dz = 10*sin(4*pi*dayTime)
    movss xmm0, [dayTime]
    mulss xmm0, [skTwoPi]
    call sinf
    mulss xmm0, [skCloudDx]
    movss [rbp-80], xmm0            ; dx
    movss xmm0, [dayTime]
    mulss xmm0, [skTwoPi]
    mulss xmm0, [skTwo]
    call sinf
    mulss xmm0, [skCloudDz]
    movss [rbp-84], xmm0            ; dz
    ; ---- M97: overcast = min(rainFade + snowFade, 1); grey & thicker when wet
    ;      colour = base * (1 - 0.38*overcast), alpha = (0.42 + 0.16*overcast) * cloudVis
    movss xmm5, [rainFade]
    addss xmm5, [snowFade]
    minss xmm5, [skOne]             ; overcast
    movss xmm3, xmm5
    mulss xmm3, [skCloudWet]
    addss xmm3, [skCloudA]
    mulss xmm3, [rbp-76]            ; alpha
    mulss xmm5, [skCloudDim]
    movss xmm4, [skOne]
    subss xmm4, xmm5                ; colour factor (1 - 0.38*overcast)
    movss xmm0, [skCloudR0]
    mulss xmm0, xmm4
    movss xmm1, [skCloudG0]
    mulss xmm1, xmm4
    movss xmm2, [skCloudB0]
    mulss xmm2, xmm4
    WINAPI glColor4f
    xor  r13d, r13d
.sk_cloud:
    cmp  r13d, CLOUD_N
    jge  .sk_geom_done
    lea  r14, [cloudQuads]          ; r14 is saved by sky_draw; rbx is not
    ; vertex 1: (x+dx-hx, y, z+dz-hz)
    mov  eax, r13d
    imul eax, eax, 20
    movss xmm0, [r14+rax]
    addss xmm0, [rbp-80]
    subss xmm0, [r14+rax+12]
    movss xmm1, [r14+rax+8]
    movss xmm2, [r14+rax+4]
    addss xmm2, [rbp-84]
    subss xmm2, [r14+rax+16]
    WINAPI glVertex3f
    ; vertex 2: (x+dx+hx, y, z+dz-hz)
    mov  eax, r13d
    imul eax, eax, 20
    movss xmm0, [r14+rax]
    addss xmm0, [rbp-80]
    addss xmm0, [r14+rax+12]
    movss xmm1, [r14+rax+8]
    movss xmm2, [r14+rax+4]
    addss xmm2, [rbp-84]
    subss xmm2, [r14+rax+16]
    WINAPI glVertex3f
    ; vertex 3: (x+dx+hx, y, z+dz+hz)
    mov  eax, r13d
    imul eax, eax, 20
    movss xmm0, [r14+rax]
    addss xmm0, [rbp-80]
    addss xmm0, [r14+rax+12]
    movss xmm1, [r14+rax+8]
    movss xmm2, [r14+rax+4]
    addss xmm2, [rbp-84]
    addss xmm2, [r14+rax+16]
    WINAPI glVertex3f
    ; vertex 4: (x+dx-hx, y, z+dz+hz)
    mov  eax, r13d
    imul eax, eax, 20
    movss xmm0, [r14+rax]
    addss xmm0, [rbp-80]
    subss xmm0, [r14+rax+12]
    movss xmm1, [r14+rax+8]
    movss xmm2, [r14+rax+4]
    addss xmm2, [rbp-84]
    addss xmm2, [r14+rax+16]
    WINAPI glVertex3f
    inc  r13d
    jmp  .sk_cloud
.sk_geom_done:
    WINAPI glEnd

    ; ---- restore the state the world pass expects
    mov  ecx, GL_BLEND
    WINAPI glDisable
    mov  ecx, GL_TEXTURE_2D
    WINAPI glEnable
    mov  ecx, GL_CULL_FACE
    WINAPI glEnable
    mov  ecx, GL_FOG
    WINAPI glEnable
    mov  ecx, GL_DEPTH_TEST
    WINAPI glEnable

.sk_out:
    mov  rsp, rbp
    pop  rbp
    pop  r14
    pop  r13
    ret
