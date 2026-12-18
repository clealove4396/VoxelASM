; ============================================================================
;  particles.asm - M90: block-break debris
;
;  Every block broken through the real dig path bursts into 10 tiny opaque
;  cubes: block-coloured, launched up and out, pulled down by gravity, and
;  shrinking away over the last part of their life.  Purely visual (no probe
;  or log fields, like the sky layers): a fixed pool of 48 particles in one
;  flat array, fully deterministic (directions from a fixed table, speed /
;  jitter / life / size from a hash of the block coordinates and id, so the
;  same break always looks the same).
;
;  Public:
;    particles_burst    - ECX=x, EDX=y, R8D=z, R9D=block id (cell coords)
;    particles_burst_at - M92: XMM0/1/2 = x,y,z, ECX = colour id (mob puffs),
;                         same pool/burst for a mob hit at a float position
;    particles_tick  - XMM0=dt
;    particles_draw  - draw live particles (self-contained, no GL state
;                      change when nothing is alive)
;
;  Draw contract: called right after the mob/item/peer pass with GL lighting
;  and colour material still on and textures off; each cube is emitted with
;  glColor3f + glVertex3f inside one GL_QUADS batch (same shading idea as the
;  mob boxes: top 1.0, sides 0.84, bottom 0.62), so the sun/weather ambient
;  dims the debris with the world.  No GL calls at all when no particle is
;  alive, which keeps every existing screenshot byte-identical.
; ============================================================================
default rel
bits 64

%define GL_QUADS 0x0007
%define GL_CULL_FACE 0x0B44

%macro WINAPI 1
    sub  rsp, 32
    call qword [p_%1]
    add  rsp, 32
%endmacro

extern p_glBegin, p_glEnd, p_glVertex3f, p_glColor3f, p_glEnable, p_glDisable

%define MAXPART 48
%define P_X      0
%define P_Y      4
%define P_Z      8
%define P_VX    12
%define P_VY    16
%define P_VZ    20
%define P_LIFE  24
%define P_SIZE  28
%define P_R     32
%define P_G     36
%define P_B     40
%define PSTRIDE 44

; M107: wool_probe snapshots/restores the mutable pool state directly.
global pArr, partNext, pSpd

section .text

; ---------------------------------------------------------------------------
; particles_burst - ECX=x, EDX=y, R8D=z, R9D=block id (cell coords; the burst
;   starts at the block centre x+0.5, y+0.5, z+0.5 with a hash jitter of
;   +-0.21).  Spawns 10 particles into the ring pool (overwriting the oldest
;   when full).  Deterministic: the same (x,y,z,id) always gives the same 10.
; ---------------------------------------------------------------------------
global particles_burst
particles_burst:
    ; ECX=x, EDX=y, R8D=z, R9D=block id (cell coords; burst at the cell centre).
    ; M90 block-break entry point: same hash and centre as before the M92 refactor.
    imul eax, ecx, 73856093
    imul r10d, edx, 19349663
    xor  eax, r10d
    imul r10d, r8d, 83492791
    xor  eax, r10d
    imul r10d, r9d, 49979687
    xor  eax, r10d
    mov  r11d, eax                  ; hash
    cvtsi2ss xmm0, ecx
    addss xmm0, [rel pHalfF]
    cvtsi2ss xmm1, edx
    addss xmm1, [rel pHalfF]
    cvtsi2ss xmm2, r8d
    addss xmm2, [rel pHalfF]
    mov  ecx, r9d
    mov  edx, r11d
    jmp  p_spawn

; ---------------------------------------------------------------------------
; particles_burst_at - M92: same 10-cube burst at an arbitrary world position.
;   XMM0=x, XMM1=y, XMM2=z, ECX=colour id (0..23: blocks 0..15 + wool 23,
;   16 pig, 17 zombie, 18 cow, 19 sheep).  The hash comes from the position bits and
;   the colour, so a mob hit at the same place always looks the same.
; ---------------------------------------------------------------------------
global particles_burst_at
particles_burst_at:
    movd eax, xmm0
    imul eax, eax, 73856093
    movd r10d, xmm1
    imul r10d, r10d, 19349663
    xor  eax, r10d
    movd r10d, xmm2
    imul r10d, r10d, 83492791
    xor  eax, r10d
    imul r10d, ecx, 49979687
    xor  eax, r10d
    mov  edx, eax                   ; hash
    jmp  p_spawn

; ---------------------------------------------------------------------------
; p_spawn - shared spawner: EDX=hash, ECX=colour id, XMM0/1/2=centre.  Spawns
;   10 particles into the ring pool (overwriting the oldest when full).
; ---------------------------------------------------------------------------
p_spawn:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 40
    mov  r14d, ecx                  ; colour id
    cmp  r14d, 23                   ; blocks 0..15 + wool 23, mob puffs 16..19
    jbe  .pb_id_ok
    xor  r14d, r14d                 ; unknown id: grey
.pb_id_ok:
    mov  ebx, edx                   ; hash
    movss [rsp+0], xmm0             ; centre x
    movss [rsp+4], xmm1             ; centre y
    movss [rsp+8], xmm2             ; centre z
    xor  ebp, ebp                   ; i = 0..9
.pb_loop:
    cmp  ebp, 10
    jge  .pb_done
    ; idx = partNext; partNext = (partNext + 1) mod MAXPART
    mov  r12d, [partNext]
    lea  eax, [r12d + 1]
    cmp  eax, MAXPART
    jb   .pb_nowrap
    xor  eax, eax
.pb_nowrap:
    mov  [partNext], eax
    imul r13d, r12d, PSTRIDE
    lea  r15, [rel pArr]
    add  r15, r13                   ; r15 = &pArr[idx]
    ; direction k = (hash & 3) + i, mod 12
    mov  eax, ebx
    and  eax, 3
    add  eax, ebp
    cmp  eax, 12
    jb   .pb_k_ok
    sub  eax, 12
.pb_k_ok:
    imul eax, eax, 12
    lea  r10, [rel pDirs]
    add  r10, rax
    ; speed = 1.8 + ((hash >> (3+i)) & 7) * 0.18
    mov  edx, ebx
    mov  ecx, ebp
    add  ecx, 3
    shr  edx, cl
    and  edx, 7
    cvtsi2ss xmm0, edx
    mulss xmm0, [rel pSpeedStep]
    addss xmm0, [rel pSpeedBase]
    movss [pSpd], xmm0
    ; v = dir*speed, vy += 0.7
    movss xmm1, [r10]
    mulss xmm1, [pSpd]
    movss [r15+P_VX], xmm1
    movss xmm1, [r10+4]
    mulss xmm1, [pSpd]
    addss xmm1, [rel pPopUp]
    movss [r15+P_VY], xmm1
    movss xmm1, [r10+8]
    mulss xmm1, [pSpd]
    movss [r15+P_VZ], xmm1
    ; centre + jitter (+-0.21): ((hash >> (i+1/4/7)) & 7) * 0.06 - 0.21
    mov  edx, ebx
    mov  ecx, ebp
    inc  ecx
    shr  edx, cl
    and  edx, 7
    cvtsi2ss xmm2, edx
    mulss xmm2, [rel pJitStep]
    addss xmm2, [rel pJitMin]
    movss xmm0, [rsp+0]
    addss xmm0, xmm2
    movss [r15+P_X], xmm0
    mov  edx, ebx
    mov  ecx, ebp
    add  ecx, 4
    shr  edx, cl
    and  edx, 7
    cvtsi2ss xmm2, edx
    mulss xmm2, [rel pJitStep]
    addss xmm2, [rel pJitMin]
    movss xmm0, [rsp+4]
    addss xmm0, xmm2
    movss [r15+P_Y], xmm0
    mov  edx, ebx
    mov  ecx, ebp
    add  ecx, 7
    shr  edx, cl
    and  edx, 7
    cvtsi2ss xmm2, edx
    mulss xmm2, [rel pJitStep]
    addss xmm2, [rel pJitMin]
    movss xmm0, [rsp+8]
    addss xmm0, xmm2
    movss [r15+P_Z], xmm0
    ; life = 0.55 + ((hash >> (2i+5)) & 7) * 0.04
    mov  edx, ebx
    mov  ecx, ebp
    shl  ecx, 1
    add  ecx, 5
    shr  edx, cl
    and  edx, 7
    cvtsi2ss xmm0, edx
    mulss xmm0, [rel pLifeStep]
    addss xmm0, [rel pLifeBase]
    movss [r15+P_LIFE], xmm0
    ; size = 0.048 + ((hash >> (2i+11)) & 3) * 0.011
    mov  edx, ebx
    mov  ecx, ebp
    shl  ecx, 1
    add  ecx, 11
    shr  edx, cl
    and  edx, 3
    cvtsi2ss xmm0, edx
    mulss xmm0, [rel pSizeStep]
    addss xmm0, [rel pSizeBase]
    movss [r15+P_SIZE], xmm0
    ; colour from the table (blocks + mob puffs)
    imul eax, r14d, 12
    lea  r10, [rel partCols]
    movss xmm0, [r10+rax]
    movss [r15+P_R], xmm0
    movss xmm0, [r10+rax+4]
    movss [r15+P_G], xmm0
    movss xmm0, [r10+rax+8]
    movss [r15+P_B], xmm0
    inc  ebp
    jmp  .pb_loop
.pb_done:
    add  rsp, 40
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; particles_tick - XMM0 = dt.  Gravity 9.8; a particle dies when its life
;   runs out (no ground collision: they live < 1 s and start at a block top).
; ---------------------------------------------------------------------------
global particles_tick
particles_tick:
    movss [pDt], xmm0
    xor  eax, eax
.pt_loop:
    cmp  eax, MAXPART
    jge  .pt_out
    imul ecx, eax, PSTRIDE
    lea  rdx, [rel pArr]
    movss xmm0, [rdx+rcx+P_LIFE]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jbe  .pt_next
    movss xmm2, [pDt]
    subss xmm0, xmm2
    comiss xmm0, xmm1
    ja   .pt_alive
    movss [rdx+rcx+P_LIFE], xmm1
    jmp  .pt_next
.pt_alive:
    movss [rdx+rcx+P_LIFE], xmm0
    movss xmm0, [rdx+rcx+P_VX]
    mulss xmm0, xmm2
    movss xmm1, [rdx+rcx+P_X]
    addss xmm1, xmm0
    movss [rdx+rcx+P_X], xmm1
    movss xmm0, [rdx+rcx+P_VY]
    mulss xmm0, xmm2
    movss xmm1, [rdx+rcx+P_Y]
    addss xmm1, xmm0
    movss [rdx+rcx+P_Y], xmm1
    movss xmm0, [rdx+rcx+P_VZ]
    mulss xmm0, xmm2
    movss xmm1, [rdx+rcx+P_Z]
    addss xmm1, xmm0
    movss [rdx+rcx+P_Z], xmm1
    movss xmm0, [rdx+rcx+P_VY]
    movss xmm3, [rel pGravity]
    mulss xmm3, xmm2
    subss xmm0, xmm3
    movss [rdx+rcx+P_VY], xmm0
.pt_next:
    inc  eax
    jmp  .pt_loop
.pt_out:
    ret

; ---------------------------------------------------------------------------
; particles_draw - emit every live particle as a small opaque cube.  Nothing
;   alive -> no GL calls at all (so non-dig scenes are untouched).
; ---------------------------------------------------------------------------
global particles_draw
particles_draw:
    push rbx
    push r12
    push r13
    sub  rsp, 32                    ; M91: caller home for call emit_pcube
    xor  ebx, ebx                   ; started flag
    xor  r12d, r12d
.pd_loop:
    cmp  r12d, MAXPART
    jge  .pd_end
    imul eax, r12d, PSTRIDE
    lea  r13, [rel pArr]
    movss xmm0, [r13+rax+P_LIFE]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jbe  .pd_next
    ; half = size * (0.35 + 0.65 * min(life / 0.22, 1))
    divss xmm0, [rel pFadeLife]
    minss xmm0, [rel pOne]
    mulss xmm0, [rel pShrinkRange]
    addss xmm0, [rel pShrinkMin]
    mulss xmm0, [r13+rax+P_SIZE]
    movss [pcH], xmm0
    movss xmm0, [r13+rax+P_X]
    movss [pcX], xmm0
    movss xmm0, [r13+rax+P_Y]
    movss [pcY], xmm0
    movss xmm0, [r13+rax+P_Z]
    movss [pcZ], xmm0
    movss xmm0, [r13+rax+P_R]
    movss [pcR], xmm0
    movss xmm0, [r13+rax+P_G]
    movss [pcG], xmm0
    movss xmm0, [r13+rax+P_B]
    movss [pcB], xmm0
    test ebx, ebx
    jnz  .pd_cube
    ; ---- cull off so all six faces show (with cull on, the top/bottom
    ;      windings of a cube seen from above are culled and the debris reads
    ;      as flat squares); restored after glEnd
    mov  ecx, GL_CULL_FACE
    WINAPI glDisable
    mov  ecx, GL_QUADS
    WINAPI glBegin
    mov  ebx, 1
.pd_cube:
    call emit_pcube
.pd_next:
    inc  r12d
    jmp  .pd_loop
.pd_end:
    test ebx, ebx
    jz   .pd_out
    WINAPI glEnd
    mov  ecx, GL_CULL_FACE
    WINAPI glEnable
.pd_out:
    add  rsp, 32
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; emit_pcube - six shaded faces of the cube at pcX/Y/Z with half size pcH and
;   colour pcR/G/B (same face windings as the mob draw_box; culling is turned
;   OFF by particles_draw around the whole batch, and back on after glEnd, so
;   the top/bottom faces show from above too - see the M90 pitfall in
;   NOTES-M90).  Called from particles_draw with a proper 32-byte home area.
; ---------------------------------------------------------------------------
%macro CVERT 3
    movss xmm0, [pcX]
%if %1 = 1
    addss xmm0, [pcH]
%else
    subss xmm0, [pcH]
%endif
    movss xmm1, [pcY]
%if %2 = 1
    addss xmm1, [pcH]
%else
    subss xmm1, [pcH]
%endif
    movss xmm2, [pcZ]
%if %3 = 1
    addss xmm2, [pcH]
%else
    subss xmm2, [pcH]
%endif
    WINAPI glVertex3f
%endmacro

%macro CSHADE 1
    movss xmm0, [pcR]
    mulss xmm0, [rel pShade%1]
    movss xmm1, [pcG]
    mulss xmm1, [rel pShade%1]
    movss xmm2, [pcB]
    mulss xmm2, [rel pShade%1]
    WINAPI glColor3f
%endmacro

emit_pcube:
    sub  rsp, 40
    CSHADE Top
    CVERT -1, 1, -1
    CVERT  1, 1, -1
    CVERT  1, 1,  1
    CVERT -1, 1,  1
    CSHADE Bot
    CVERT -1, -1,  1
    CVERT  1, -1,  1
    CVERT  1, -1, -1
    CVERT -1, -1, -1
    CSHADE Side
    CVERT -1, -1,  1
    CVERT  1, -1,  1
    CVERT  1,  1,  1
    CVERT -1,  1,  1
    CVERT  1, -1, -1
    CVERT -1, -1, -1
    CVERT -1,  1, -1
    CVERT  1,  1, -1
    CVERT  1, -1,  1
    CVERT  1, -1, -1
    CVERT  1,  1, -1
    CVERT  1,  1,  1
    CVERT -1, -1, -1
    CVERT -1, -1,  1
    CVERT -1,  1,  1
    CVERT -1,  1, -1
    add  rsp, 40
    ret

; ---- data -----------------------------------------------------------------
section .data
pOne        dd 1.0
pHalfF      dd 0.5
pGravity    dd 9.8
pPopUp      dd 0.7
pSpeedBase  dd 1.8
pSpeedStep  dd 0.18
pJitStep    dd 0.06
pJitMin     dd -0.21
pLifeBase   dd 0.55
pLifeStep   dd 0.04
pSizeBase   dd 0.048
pSizeStep   dd 0.011
pFadeLife   dd 0.22
pShrinkMin  dd 0.35
pShrinkRange dd 0.65
pShadeTop   dd 1.0
pShadeSide  dd 0.84
pShadeBot   dd 0.62
pDt         dd 0.0
pSpd        dd 0.0
pcX         dd 0.0
pcY         dd 0.0
pcZ         dd 0.0
pcH         dd 0.0
pcR         dd 0.0
pcG         dd 0.0
pcB         dd 0.0
partNext    dd 0
; 12 launch directions (x, y, z): up and out, none straight up or flat
pDirs:
    dd  0.95, 0.90, 0.25
    dd -0.85, 1.10, 0.45
    dd  0.35, 0.75, 0.95
    dd -0.30, 1.00,-0.85
    dd  0.75, 1.20,-0.45
    dd -0.95, 0.65,-0.40
    dd  0.20, 1.35, 0.20
    dd -0.55, 0.85, 0.75
    dd  0.85, 0.60, 0.65
    dd -0.75, 1.15, 0.10
    dd  0.50, 0.95,-0.75
    dd -0.20, 1.25, 0.55
; approximate main colour of blocks 0..15 (0 air / items: grey)
partCols:
    dd 0.55, 0.55, 0.57             ; 0
    dd 0.55, 0.55, 0.57             ; 1 stone
    dd 0.48, 0.34, 0.22             ; 2 dirt
    dd 0.36, 0.56, 0.25             ; 3 grass
    dd 0.84, 0.80, 0.60             ; 4 sand
    dd 0.42, 0.30, 0.18             ; 5 log
    dd 0.30, 0.52, 0.26             ; 6 leaves
    dd 0.25, 0.45, 0.80             ; 7 water
    dd 0.78, 0.90, 0.95             ; 8 glass
    dd 0.48, 0.48, 0.48             ; 9 cobblestone
    dd 0.66, 0.52, 0.30             ; 10 planks
    dd 0.58, 0.42, 0.26             ; 11 workbench
    dd 0.55, 0.55, 0.55             ; 12 stone bricks
    dd 0.82, 0.76, 0.56             ; 13 sandstone
    dd 0.42, 0.52, 0.38             ; 14 mossy cobblestone
    dd 0.78, 0.72, 0.52             ; 15 chiseled sandstone
    dd 0.93, 0.60, 0.58             ; 16 pig (M92 mob hit/death puff)
    dd 0.35, 0.58, 0.42             ; 17 zombie
    dd 0.45, 0.32, 0.22             ; 18 cow
    dd 0.91, 0.88, 0.79             ; 19 sheep (M105)
    dd 0.55, 0.55, 0.55             ; 20 item placeholder
    dd 0.55, 0.55, 0.55             ; 21 item placeholder
    dd 0.55, 0.55, 0.55             ; 22 item placeholder
    dd 0.88, 0.86, 0.78             ; 23 wool block debris (M105)
; pool: x, y, z, vx, vy, vz, life, size, r, g, b
pArr:
    times MAXPART*PSTRIDE db 0
