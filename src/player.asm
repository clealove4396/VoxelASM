; ============================================================================
;  player.asm - player state, movement, AABB collision, DDA raycast
;  Units are blocks. Player AABB: 0.6 x 1.8 x 0.6, pY is the feet height.
; ============================================================================
default rel
bits 64

%define B_WOOL 23                  ; M105: wool shares the id space with items

%macro WINAPI 1
    sub  rsp, 32
    call qword [p_%1]
    add  rsp, 32
%endmacro

section .text
global player_reset
global player_set_dt
global player_tick
global ray_hit
global sinf
global cosf
global floorf
global pX, pY, pZ, pVX, pVY, pVZ, pYaw, pPitch, pOnGround
global pFallStart, inWater, deltaT, gravityDt
global hitX, hitY, hitZ, rayOk
global rayScratch              ; M134: ray_hit scratch block, snapshotted by repair_probe
global pEyeX, pEyeY, pEyeZ, eyeH
global pHealth, pDeaths, player_hurt, player_hurt_env
global pSprinting
extern hurtFlash
extern eyeWet
extern pBreath, breathAcc
extern pSat, regenHealAcc, suffAcc, regenT
extern toast_show
global szBrokenMsg
extern armorHp
extern play_sfx
extern pFood
extern pExhaust
extern world_find_spawn
global player_collide_at
global player_trace_y

extern world_get_block
extern blockDef
extern p_glNewList

; ---------------------------------------------------------------------------
; sinf / cosf: XMM0 in -> XMM0 out (x87)
; ---------------------------------------------------------------------------
sinf:
    sub  rsp, 8
    movss [rsp], xmm0
    fld  dword [rsp]
    fsin
    fstp dword [rsp]
    movss xmm0, [rsp]
    add  rsp, 8
    ret

cosf:
    sub  rsp, 8
    movss [rsp], xmm0
    fld  dword [rsp]
    fcos
    fstp dword [rsp]
    movss xmm0, [rsp]
    add  rsp, 8
    ret

; ---------------------------------------------------------------------------
; floorf: XMM0 -> EAX
; ---------------------------------------------------------------------------
floorf:
    cvttss2si eax, xmm0
    cvtsi2ss xmm1, eax
    comiss xmm0, xmm1
    jae  .done
    dec  eax
.done:
    ret

; ---------------------------------------------------------------------------
player_reset:
    movss xmm0, [startX]
    movss [pX], xmm0
    movss xmm0, [startY]
    movss [pY], xmm0
    movss xmm0, [startZ]
    movss [pZ], xmm0
    xorps xmm0, xmm0
    movss [pVX], xmm0
    movss [pVY], xmm0
    movss [pVZ], xmm0
    movss [pYaw], xmm0
    movss xmm0, [startPitch]
    movss [pPitch], xmm0
    mov  dword [pOnGround], 0
    mov  dword [pHealth], 20
    ; ---- the fall tracker starts far below the world: player_reset runs before
    ;      the spawn column is known, and seeding it with startY (45) billed the
    ;      player for the drop to the ground on the very first frame
    mov  dword [pFallStart], 0xC2C80000     ; -100.0
    ret

; ---------------------------------------------------------------------------
; player_set_dt: XMM0 = frame time in seconds (already clamped by the caller)
;                Gravity is stored per 1/60 s, so scale it to the real dt.
; ---------------------------------------------------------------------------
player_set_dt:
    movss [deltaT], xmm0
    movss xmm1, [gravityPerSecPerSec]
    mulss xmm1, xmm0
    movss [gravityDt], xmm1
    ret

; ---------------------------------------------------------------------------
; collides_at - does the player AABB at (pXcur,pYcur,pZcur) touch a solid block?
;               -> EAX = 1 / 0
; ---------------------------------------------------------------------------
collides_at:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 40

    ; ---- x range
    movss xmm0, [pXcur]
    subss xmm0, [halfW]
    call floorf
    mov  r12d, eax                  ; x0
    movss xmm0, [pXcur]
    addss xmm0, [halfW]
    call floorf
    mov  r13d, eax                  ; x1

    ; ---- y range (feet .. feet+1.79)
    movss xmm0, [pYcur]
    call floorf
    mov  r14d, eax                  ; y0
    movss xmm0, [pYcur]
    addss xmm0, [heightEps]
    call floorf
    mov  r15d, eax                  ; y1

    ; ---- z range
    movss xmm0, [pZcur]
    subss xmm0, [halfW]
    call floorf
    mov  ebx, eax                   ; z0
    movss xmm0, [pZcur]
    addss xmm0, [halfW]
    call floorf
    mov  ebp, eax                   ; z1

.xl:
    mov  r10d, ebx
.zl:
    mov  r11d, r14d
.yl:
    mov  ecx, r12d
    mov  edx, r11d
    mov  r8d, r10d
    call world_get_block
    test eax, eax
    jz   .notsolid
    ; ---- "in the way" is a property of the block, not "is not air": water and
    ;      leaves are walk-through (blockDef column 0). Unknown ids (a corrupt
    ;      or newer save) fall back to "not solid" instead of reading past the
    ;      blockDef table (16 entries, M57).
    ; ---- M105: real blocks are 0..15 and wool 23; items 16..22 are rejected
    cmp  eax, 15
    jbe  .cs_id_ok
    cmp  eax, B_WOOL
    jne  .notsolid
.cs_id_ok:
    lea  rdx, [blockDef]
    shl  eax, 2
    movzx eax, byte [rdx + rax]
    test eax, eax
    jnz  .hit
.notsolid:
    inc  r11d
    cmp  r11d, r15d
    jle  .yl
    inc  r10d
    cmp  r10d, ebp
    jle  .zl
    inc  r12d
    cmp  r12d, r13d
    jle  .xl
    xor  eax, eax
    jmp  .ret
.hit:
    mov  eax, 1
.ret:
    add  rsp, 40
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; player_collide_at: XMM0=x XMM1=y XMM2=z -> EAX = 1 if a solid block overlaps
; ---------------------------------------------------------------------------
player_collide_at:
    movss [pXcur], xmm0
    movss [pYcur], xmm1
    movss [pZcur], xmm2
    jmp  collides_at

; ---------------------------------------------------------------------------
; player_tick: ECX = keys (1 fwd, 2 back, 4 left, 8 right, 16 jump)
; ---------------------------------------------------------------------------
player_tick:
    push rbx
    push rbp
    push r12
    sub  rsp, 48                    ; 24 + 48 = 72 -> rsp == 0 (mod 16) at calls

    movss xmm0, [pY]                ; M210 review: previous feet Y for swept water
    movss [pPrevY], xmm0
    mov  r12d, ecx

    ; ---- wish direction in yaw space
    mov  dword [wishF], 0
    mov  dword [wishR], 0
    test r12d, 1
    jz   .n1
    mov  dword [wishF], 1
.n1:
    test r12d, 2
    jz   .n2
    mov  dword [wishF], -1
.n2:
    test r12d, 8
    jz   .n3
    mov  dword [wishR], 1
.n3:
    test r12d, 4
    jz   .n4
    mov  dword [wishR], -1
.n4:

    movss xmm0, [pYaw]
    call sinf
    movss [sy], xmm0
    movss xmm0, [pYaw]
    call cosf
    movss [cy], xmm0

    ; vx = WS * (wishF * -sin + wishR * cos)
    cvtsi2ss xmm1, dword [wishF]
    movss xmm2, [sy]
    xorps xmm3, xmm3
    subss xmm3, xmm2
    mulss xmm1, xmm3
    cvtsi2ss xmm2, dword [wishR]
    mulss xmm2, [cy]
    addss xmm1, xmm2
    mulss xmm1, [walkSpeed]
    movss [pVX], xmm1

    ; vz = WS * (wishF * -cos + wishR * -sin)
    cvtsi2ss xmm1, dword [wishF]
    movss xmm2, [cy]
    xorps xmm3, xmm3
    subss xmm3, xmm2
    mulss xmm1, xmm3
    cvtsi2ss xmm2, dword [wishR]
    movss xmm3, [sy]
    xorps xmm4, xmm4
    subss xmm4, xmm3
    mulss xmm2, xmm4
    addss xmm1, xmm2
    mulss xmm1, [walkSpeed]
    movss [pVZ], xmm1

    ; ---- diagonal movement must not be faster than straight: both axes got
    ;      the full walkSpeed, so pressing W+D was 41% quicker than W
    mov  eax, [wishF]
    test eax, eax
    jz   .nodias
    mov  eax, [wishR]
    test eax, eax
    jz   .nodias
    movss xmm0, [pVX]
    mulss xmm0, [invSqrt2]
    movss [pVX], xmm0
    movss xmm0, [pVZ]
    mulss xmm0, [invSqrt2]
    movss [pVZ], xmm0
.nodias:

    ; ---- liquid: slower walk, lighter gravity, and space swims up instead of
    ;      jumping. The block in the player's own cell decides.
    movss xmm0, [pX]
    cvttss2si ecx, xmm0
    movss xmm0, [pY]
    addss xmm0, [feetEps]
    cvttss2si edx, xmm0
    movss xmm0, [pZ]
    cvttss2si r8d, xmm0
    call world_get_block
    xor  ecx, ecx
    cmp  eax, 15                    ; M105: real blocks 0..15 and wool 23
    jbe  .w_id_ok
    cmp  eax, B_WOOL
    jne  .w_done
.w_id_ok:
    lea  rdx, [blockDef]
    shl  eax, 2
    movzx ecx, byte [rdx + rax + 1]     ; "liquid" column
.w_done:
    mov  [inWater], ecx
    mov  eax, ecx
    test eax, eax
    jz   .dry
    movss xmm0, [pVX]
    mulss xmm0, [waterDrag]
    movss [pVX], xmm0
    movss xmm0, [pVZ]
    mulss xmm0, [waterDrag]
    movss [pVZ], xmm0
.dry:

    ; ---- M104: stance speed rule, in one place.  Sneak (bit5) wins over
    ;      sprint (bit6) when both are held.  Sprint only counts with forward
    ;      input (wishF > 0) and only out of liquid; sneak applies the same
    ;      0.3 factor on the already-normalised horizontal velocity.  With
    ;      neither stance the velocity is left untouched.
    mov  dword [pSprinting], 0      ; M263: only set when sprint really applies
    test r12d, 32
    jnz  .m104_sneak
    test r12d, 64
    jz   .m104_stance_done
    cmp  dword [wishF], 0
    jle  .m104_stance_done
    cmp  dword [inWater], 0
    jne  .m104_stance_done
    ; M218 (faithful 1.7.10): sprinting requires food level > 6
    cmp  dword [pFood], 6
    jle  .m104_stance_done
    mov  dword [pSprinting], 1
    movss xmm0, [sprintMul]
    jmp  .m104_stance_apply
.m104_sneak:
    movss xmm0, [sneakMul]
.m104_stance_apply:
    movss xmm1, [pVX]
    mulss xmm1, xmm0
    movss [pVX], xmm1
    movss xmm1, [pVZ]
    mulss xmm1, xmm0
    movss [pVZ], xmm1
.m104_stance_done:

    ; ---- gravity (light in liquids)
    movss xmm0, [pVY]
    movss xmm1, [gravityDt]
    cmp  dword [inWater], 0
    je   .g_norm
    mulss xmm1, [waterGravity]
.g_norm:
    addss xmm0, xmm1
    maxss xmm0, [terminal]
    movss [pVY], xmm0

    ; ---- jump / swim up
    test r12d, 16
    jz   .nojump
    cmp  dword [inWater], 0
    je   .jump_dry
    movss xmm0, [swimUp]
    movss [pVY], xmm0
    mov  dword [pOnGround], 0
    jmp  .nojump
.jump_dry:
    test r12d, 32                   ; M104: sneaking suppresses the dry jump
    jnz  .nojump
    cmp  dword [pOnGround], 0
    je   .nojump
    ; M220 (faithful 1.7.10): jumping adds exhaustion: 0.2 sprint-jump, 0.05 walk-jump
    movss xmm0, [jumpExhWalk]
    cmp  dword [pSprinting], 0      ; M264: use the same real sprint state
    je   .jump_exh_add
    movss xmm0, [jumpExhSprint]
.jump_exh_add:
    movss xmm1, [pExhaust]
    addss xmm1, xmm0
    movss [pExhaust], xmm1
    movss xmm0, [jumpSpeed]
    movss [pVY], xmm0
    mov  dword [pOnGround], 0
.nojump:

    ; ---- X axis
    movss xmm0, [pVX]
    mulss xmm0, [deltaT]
    addss xmm0, [pX]
    movss [pXcur], xmm0
    movss xmm0, [pY]
    movss [pYcur], xmm0
    movss xmm0, [pZ]
    movss [pZcur], xmm0
    call collides_at
    test eax, eax
    jz   .x_probe_support
    movss xmm0, [pX]
    movss [pXcur], xmm0
    jmp  .xok
.x_probe_support:
    ; ---- M108: while sneaking on the ground (bit5 + pOnGround), a horizontal
    ;      move that would leave the player AABB with no solid block beneath it
    ;      is refused.  Probe with the same AABB and the ground-probe y (pY-eps)
    ;      so half-overhanging an edge is still supported, exactly as the
    ;      normal ground check sees it.  r12d still holds the input mask here
    ;      and collides_at preserves it (callee-saved).
    test r12d, 32
    jz   .xok
    cmp  dword [pOnGround], 0
    je   .xok
    movss xmm0, [pY]
    subss xmm0, [eps]
    movss [pYcur], xmm0
    movss xmm0, [pZ]
    movss [pZcur], xmm0
    call collides_at
    test eax, eax
    jnz  .xok
    movss xmm0, [pX]
    movss [pXcur], xmm0
.xok:
    movss xmm0, [pXcur]
    movss [pX], xmm0

    ; ---- Z axis
    movss xmm0, [pVZ]
    mulss xmm0, [deltaT]
    addss xmm0, [pZ]
    movss [pZcur], xmm0
    movss xmm0, [pX]
    movss [pXcur], xmm0
    movss xmm0, [pY]
    movss [pYcur], xmm0
    call collides_at
    test eax, eax
    jz   .z_probe_support
    movss xmm0, [pZ]
    movss [pZcur], xmm0
    jmp  .zok
.z_probe_support:
    ; ---- M108: same support guard on Z, using the already-accepted pX
    ;      (pXcur already holds it) and the candidate pZcur.
    test r12d, 32
    jz   .zok
    cmp  dword [pOnGround], 0
    je   .zok
    movss xmm0, [pY]
    subss xmm0, [eps]
    movss [pYcur], xmm0
    call collides_at
    test eax, eax
    jnz  .zok
    movss xmm0, [pZ]
    movss [pZcur], xmm0
.zok:
    movss xmm0, [pZcur]
    movss [pZ], xmm0

    ; ---- Y axis
    movss xmm0, [pVY]
    mulss xmm0, [deltaT]
    addss xmm0, [pY]
    movss [pYcur], xmm0
    movss xmm0, [pX]
    movss [pXcur], xmm0
    movss xmm0, [pZ]
    movss [pZcur], xmm0
    call collides_at
    test eax, eax
    jz   .yfree
    ; blocked while moving: if falling, land on the top of the block we entered
    movss xmm0, [pVY]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    ja   .yrev
    movss xmm0, [pYcur]
    call floorf
    inc  eax
    cvtsi2ss xmm0, eax
    movss [pYcur], xmm0
    jmp  .yland
.yrev:
    movss xmm0, [pY]
    movss [pYcur], xmm0
    jmp  .ystop
.yland:
    mov  dword [pOnGround], 1
.ystop:
    xorps xmm0, xmm0
    movss [pVY], xmm0
    jmp  .ydone
.yfree:
    mov  dword [pOnGround], 0
.ydone:
    movss xmm0, [pYcur]
    movss [pY], xmm0

    ; ---- ground probe just below the feet
    movss xmm0, [pY]
    subss xmm0, [eps]
    movss [pYcur], xmm0
    movss xmm0, [pX]
    movss [pXcur], xmm0
    movss xmm0, [pZ]
    movss [pZcur], xmm0
    call collides_at
    test eax, eax
    jz   .noground
    mov  dword [pOnGround], 1
.noground:

    ; ---- fall damage: track the highest point while airborne, bill the drop on
    ;      landing. Three blocks are free, every block beyond that costs one.
    ; M210 review: water check AFTER movement. Sweep the column at current x/z
    ; from previous feet Y to current feet Y (inclusive) so a single-frame
    ; crossing into/through water resets fall distance and prevents damage.
    push r13
    push r14
    sub  rsp, 16
    movss xmm0, [pX]
    cvttss2si eax, xmm0
    mov  [rsp+0], eax
    movss xmm0, [pZ]
    cvttss2si eax, xmm0
    mov  [rsp+4], eax
    movss xmm0, [pY]
    addss xmm0, [feetEps]
    cvttss2si eax, xmm0             ; cur feet cell y
    movss xmm0, [pPrevY]
    addss xmm0, [feetEps]
    cvttss2si edx, xmm0             ; prev feet cell y
    cmp  eax, edx
    jl   .fd_lo_cur
    mov  [rsp+8], edx
    mov  [rsp+12], eax
    jmp  .fd_sweep_clamp
.fd_lo_cur:
    mov  [rsp+8], eax
    mov  [rsp+12], edx
.fd_sweep_clamp:
    cmp  dword [rsp+8], 0
    jge  .fd_sweep_lo_ok
    mov  dword [rsp+8], 0
.fd_sweep_lo_ok:
    cmp  dword [rsp+12], 63
    jle  .fd_sweep_hi_ok
    mov  dword [rsp+12], 63
.fd_sweep_hi_ok:
    mov  r13d, [rsp+8]
.fd_sweep_loop:
    cmp  r13d, [rsp+12]
    jg   .fd_sweep_none
    mov  ecx, [rsp+0]
    mov  edx, r13d
    mov  r8d, [rsp+4]
    call world_get_block
    cmp  eax, 7
    je   .fd_sweep_water
    inc  r13d
    jmp  .fd_sweep_loop
.fd_sweep_water:
    add  rsp, 16
    pop  r14
    pop  r13
    jmp  .fd_water
.fd_sweep_none:
    add  rsp, 16
    pop  r14
    pop  r13
    jmp  .fd_dry
.fd_water:
    movss xmm0, [pY]
    movss [pFallStart], xmm0
    jmp  .fd_done
.fd_dry:
    cmp  dword [pOnGround], 0
    je   .fd_air
    movss xmm0, [pFallStart]
    subss xmm0, [pY]
    subss xmm0, [safeFall]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jbe  .fd_reset
    cvttss2si eax, xmm0
    ; M282 faithful 1.7.10: damage = ceil(fallDistance - 3.0), not floor.
    cvtsi2ss xmm1, eax
    comiss xmm0, xmm1
    jbe  .fd_floor_exact
    inc  eax                        ; any positive fraction rounds up
.fd_floor_exact:
    mov  ecx, eax
    call player_hurt_env             ; M224: fall damage bypasses armor (1.7.10)
.fd_reset:
    movss xmm0, [pY]
    movss [pFallStart], xmm0
    jmp  .fd_done
.fd_air:
    movss xmm0, [pY]
    comiss xmm0, [pFallStart]
    jbe  .fd_done
    movss [pFallStart], xmm0
.fd_done:

    ; ---- fell out of the world (walked off the 48x48 island)? Put the player
    ;      back in the middle and drop them in; there is no death screen yet.
    movss xmm0, [pY]
    comiss xmm0, [killY]
    jae  .alive
    mov  dword [pX], 0x41C40000     ; 24.5
    mov  dword [pZ], 0x41C40000     ; 24.5
    mov  dword [pY], 0x41F00000     ; 30.0, fall back onto the ground
    xorps xmm0, xmm0
    movss [pVX], xmm0
    movss [pVY], xmm0
    movss [pVZ], xmm0
    movss xmm0, [pY]                 ; M275: repositioned at y=30 starts a fresh fall
    movss [pFallStart], xmm0
    mov  dword [eyeWet], 0           ; M313: left void/water; clear stale HUD eye-wet
    mov  dword [pSprinting], 0       ; M317: teleport stops sprint (zero velocity)
.alive:
    ; eye position for the camera / raycast
    movss xmm0, [pX]
    movss [pEyeX], xmm0
    movss xmm0, [pY]
    addss xmm0, [eyeH]
    movss [pEyeY], xmm0
    movss xmm0, [pZ]
    movss [pEyeZ], xmm0

    add  rsp, 48
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; ray_hit: cast from the eye, 5 blocks, 0.05 steps
;          EAX = 1 on hit; hitX/hitY/hitZ = block; rayOk = 1
; ---------------------------------------------------------------------------
ray_hit:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 40

    mov  dword [rayOk], 0

    movss xmm0, [pYaw]
    call sinf
    movss [sy], xmm0
    movss xmm0, [pYaw]
    call cosf
    movss [cy], xmm0
    movss xmm0, [pPitch]
    call cosf
    movss [cp], xmm0
    movss xmm0, [pPitch]
    call sinf
    movss [spitch], xmm0

    movss xmm1, [sy]
    xorps xmm2, xmm2
    subss xmm2, xmm1
    mulss xmm2, [cp]
    movss [dirX], xmm2
    movss xmm3, [cy]
    xorps xmm4, xmm4
    subss xmm4, xmm3
    mulss xmm4, [cp]
    movss [dirZ], xmm4
    movss xmm5, [spitch]
    movss [dirY], xmm5

    movss xmm0, [pEyeX]
    movss [rx], xmm0
    movss xmm0, [pEyeY]
    movss [ry], xmm0
    movss xmm0, [pEyeZ]
    movss [rz], xmm0

    mov  r12d, 100                   ; 100 steps x 0.05 = 5 blocks reach
.step:
    movss xmm0, [rx]
    call floorf
    mov  r13d, eax
    movss xmm0, [ry]
    call floorf
    mov  r14d, eax
    movss xmm0, [rz]
    call floorf
    mov  r15d, eax

    mov  ecx, r13d
    mov  edx, r14d
    mov  r8d, r15d
    call world_get_block
    test eax, eax
    jz   .no_block
    ; ---- the ray stops on solid blocks only, so you can dig through water and
    ;      leaves instead of hitting the first water cell in front of you
    cmp  eax, 15                    ; M105: real blocks 0..15 and wool 23
    jbe  .ray_id_ok
    cmp  eax, B_WOOL
    jne  .no_block
.ray_id_ok:
    lea  rdx, [blockDef]
    shl  eax, 2
    movzx eax, byte [rdx + rax]
    test eax, eax
    jnz  .hit
.no_block:

    movss xmm0, [dirX]
    mulss xmm0, [stepSize]
    addss xmm0, [rx]
    movss [rx], xmm0
    movss xmm0, [dirY]
    mulss xmm0, [stepSize]
    addss xmm0, [ry]
    movss [ry], xmm0
    movss xmm0, [dirZ]
    mulss xmm0, [stepSize]
    addss xmm0, [rz]
    movss [rz], xmm0

    dec  r12d
    jnz  .step
    xor  eax, eax
    jmp  .ret
.hit:
    mov  [hitX], r13d
    mov  [hitY], r14d
    mov  [hitZ], r15d
    mov  dword [rayOk], 1
    mov  eax, 1
.ret:
    add  rsp, 40
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; player_hurt - ECX = damage. Books it, and when it is enough to kill, puts the
;   player back at spawn with full health. The fall-damage code used to carry
;   this death path inline; the zombie needs the same thing, and two copies of
;   "respawn" would drift apart.
; ---------------------------------------------------------------------------
player_hurt:
    push rbx
    sub  rsp, 32
    mov  r8d, [hurtNoArmor]
    mov  dword [hurtNoArmor], 0
    test ecx, ecx
    jle  .ph_out
    test r8d, r8d
    jnz  .ph_noarmor
    ; ---- M56: a worn leather tunic soaks half the incoming damage (rounded
    ;      up) and loses 1 point per hit; at 0 it is gone. One point still
    ;      gets through, so armor never makes the player invulnerable.
    cmp  dword [armorHp], 0
    jle  .ph_noarmor
    dec  dword [armorHp]
    ; ---- M65/M67: the last point of armour just broke: show TUNIC BROKEN.
    ;      RCX is the toast argument (it IS the damage register ECX!), so park
    ;      the damage in RBX - callee-saved, so it survives even if toast_show
    ;      ever stops being a leaf (R8D relied on that). RBX is saved at entry.
    mov  ebx, ecx
    cmp  dword [armorHp], 0
    jne  .ph_armor_ok
    lea  rcx, [szBrokenMsg]
    call toast_show
.ph_armor_ok:
    mov  ecx, ebx
    inc  ecx
    shr  ecx, 1
    test ecx, ecx
    jnz  .ph_noarmor
    mov  ecx, 1
.ph_noarmor:
    sub  [pHealth], ecx
    ; M221 (faithful 1.7.10): taking damage adds 0.1 exhaustion
    movss xmm0, [pExhaust]
    addss xmm0, [hurtExh]
    movss [pExhaust], xmm0
    ; M259 faithful 1.7.10: taking damage does NOT reset FoodStats.foodTimer.
    ; The shared regenT timer keeps its progress across hits.
    ; ---- every hit flashes the frame red, lethal or not
    mov  dword [hurtFlash], 0x3F800000      ; 1.0f
    ; ---- M33: a grunt on every hit; death gets the longer thump below
    mov  ecx, 3
    call play_sfx
    cmp  dword [pHealth], 0
    jg   .ph_out
    mov  ecx, 5
    call play_sfx
    ; ---- dead: back to spawn at full health
    call world_find_spawn
    cvtsi2ss xmm0, eax
    movss [pY], xmm0
    xorps xmm0, xmm0
    movss [pVX], xmm0
    movss [pVY], xmm0
    movss [pVZ], xmm0
    mov  dword [pHealth], 20
    movss xmm0, [pY]                 ; M274: respawn clears any old fall baseline
    movss [pFallStart], xmm0
    mov  dword [hurtFlash], 0        ; M276: fresh player has no red hurt overlay
    mov  dword [pSprinting], 0       ; M277: fresh respawn stops sprinting
    mov  dword [eyeWet], 0           ; M290: fresh respawn is dry/solid ground
    mov  dword [inWater], 0
    mov  dword [pOnGround], 1
    movss xmm0, [pX]                 ; M292: move eye/camera to the respawn head
    movss [pEyeX], xmm0
    movss xmm0, [pY]
    addss xmm0, [eyeH]
    movss [pEyeY], xmm0
    movss xmm0, [pZ]
    movss [pEyeZ], xmm0
    mov  dword [pBreath], 300        ; M297: fresh respawn has full air at once
    mov  dword [breathAcc], 0
    mov  dword [pFood], 20           ; M299: fresh food/saturation/timers at once
    mov  dword [pSat], 0x40A00000    ; 5.0
    mov  dword [pExhaust], 0
    mov  dword [regenT], 0
    mov  dword [regenHealAcc], 0
    mov  dword [suffAcc], 0
    inc  dword [pDeaths]
.ph_out:
    add  rsp, 32
    pop  rbx
    ret

; M213: environmental damage (drowning/suffocation) bypasses armor, as in 1.7.10
player_hurt_env:
    mov  dword [hurtNoArmor], 1
    jmp  player_hurt

section .data
szBrokenMsg db "TUNIC BROKEN", 0
hurtNoArmor dd 0
hurtExh    dd 0.1
pSprinting dd 0
startX      dd 24.5
startY      dd 45.0
startZ      dd 24.5
startPitch  dd -0.25
walkSpeed   dd 4.3
sneakMul    dd 0.3
sprintMul   dd 1.3
jumpExhWalk dd 0.05
jumpExhSprint dd 0.2
jumpSpeed   dd 8.2
gravityDt   dd -0.4666667
gravityPerSecPerSec dd -28.0
terminal    dd -55.0
killY       dd -4.0
safeFall    dd 3.0
half        dd 0.5
feetEps     dd 0.05
waterDrag   dd 0.45
waterGravity dd 0.25
swimUp      dd 2.4
invSqrt2    dd 0.70710678
halfW       dd 0.3
heightEps   dd 1.79
eps         dd 0.02
eyeH        dd 1.62
deltaT      dd 0.0166667
stepSize    dd 0.05
rayScratch:
sy          dd 0.0
cy          dd 0.0
spitch      dd 0.0
cp          dd 0.0
dirX        dd 0.0
dirY        dd 0.0
dirZ        dd 0.0
rx          dd 0.0
ry          dd 0.0
rz          dd 0.0
pXcur       dd 0.0
pYcur       dd 0.0
pZcur       dd 0.0
wishF       dd 0
wishR       dd 0

section .bss
align 4
pX      resd 1
pY      resd 1
pZ      resd 1
pVX     resd 1
pVY     resd 1
pVZ     resd 1
pYaw    resd 1
pPitch  resd 1
pPrevY  resd 1                 ; M210 review: feet Y at start of tick
pEyeX   resd 1
pEyeY   resd 1
pEyeZ   resd 1
pOnGround resd 1
hitX    resd 1
hitY    resd 1
hitZ    resd 1
rayOk   resd 1
inWater resd 1
pDeaths resd 1
pHealth resd 1
pFallStart resd 1
