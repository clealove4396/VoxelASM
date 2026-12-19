; ============================================================================
;  entity.asm - M10 entities: one wandering pig
;
;  The pig is a small box-built mob: body, head and four legs drawn from
;  immediate quads (the 1.7.10 atlas has no pig skin that would fit this
;  renderer), shaded per face like the blocks. It walks on a seeded LCG so a
;  selftest run is deterministic: same frames, same path, same end position.
;
;  Units are blocks, y is up and pigY is the feet height.
; ============================================================================
default rel
bits 64

%define GL_QUADS 0x0007

%macro WINAPI 1
    sub  rsp, 32
    call qword [p_%1]
    add  rsp, 32
%endmacro

; one box corner: cx + sx*hx, cy + sy*hy, cz + sz*hz  (sx/sy/sz are +1 or -1)
%macro VERT 3
    movss xmm0, [boxHX]
%if %1 < 0
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss xmm0, xmm1
%endif
    addss xmm0, [boxCX]
    movss xmm1, [boxHY]
%if %2 < 0
    xorps xmm3, xmm3
    subss xmm3, xmm1
    movss xmm1, xmm3
%endif
    addss xmm1, [boxCY]
    movss xmm2, [boxHZ]
%if %3 < 0
    xorps xmm3, xmm3
    subss xmm3, xmm2
    movss xmm2, xmm3
%endif
    addss xmm2, [boxCZ]
    WINAPI glVertex3f
%endmacro

; face colour: XMM0 = shade factor
%macro SHADE 1
    movss xmm0, [boxR]
    mulss xmm0, [rel shade%1]
    movss xmm1, [boxG]
    mulss xmm1, [rel shade%1]
    movss xmm2, [boxB]
    mulss xmm2, [rel shade%1]
    WINAPI glColor3f
%endmacro

extern p_glPushMatrix, p_glPopMatrix, p_glTranslatef, p_glRotatef
extern p_glBegin, p_glEnd, p_glColor3f, p_glVertex3f
extern world_get_block
extern world_set_block, world_rebuild      ; M123: creeper blast clears blocks
extern saveOldKind
extern blockDef
extern sinf, cosf
extern player_hurt
extern selBlock
extern tool_punch_power
extern play_sfx
extern pYaw, pEyeY
extern wxDim, syDim, wzDim      ; M117: item_spawn bounds (world 80x64x80)

global pig_init
global pig_tick
global pig_draw
global pigX, pigY, pigZ, pigYaw
global pigMoved, pigLegPhase
global mobCount, mobX, mobY, mobZ, mobYaw, mobType
global mobHp, mobTimer, mobMoving, mobLegPhase, mobMax, mobFlee, pigFlee
global mobFuse, pigFuse, pigSpeedNow       ; M123: creeper fuse (runtime only)
global mobShootCd, pigShootCd              ; M128: skeleton shot cooldown (runtime only)
global mobSpiderCd, pigSpiderCd            ; M133: spider pounce cooldown (runtime only)
global mobSpiderLeap, pigSpiderLeap        ; M133: spider pounce boost timer
global mobSpiderBiteCd, pigSpiderBiteCd    ; M133: per-spider bite cooldown
global arrowX, arrowY, arrowZ, arrowVX, arrowVY, arrowVZ, arrowLife, arrowActive
global mob_arrow_tick, mob_arrow_draw, mob_arrow_clear
global pigLegPhase, randSeed, sheepRandSeed, savedRand  ; M123: probe snapshots
global chickenRandSeed           ; M136: chicken-only wander stream (runtime only)
global mob_hit_scan, mob_place_front, mob_count_zombies
global mob_damage, mob_drop_item, zombie_burn_tick, burnT, burnEvery
global mobStepUps, mobDetours
global mobDetour, mobDetourSide
global mobGroans
global biteCd, groanCd, herdMoved    ; M125: pig_tick probe snapshot/restore
global pigType, pigTimer, pigMoving, pigHp, curMobIdx
global pig_tick_one
global atan2_approx
global mob_load, mob_store
global mobHits, mobKilled, mobHurt, zombieTicks
global entity_save_into, entity_load_from
global itemT, itemX, itemY, itemZ, itemVY, itemRot, itemLife, itemDelay
global item_spawn, item_spawn_delay, item_tick, item_draw, itemPicked, itemSpawned
global itemReach2
global peer_draw

extern add_to_hotbar
extern pX, pY, pZ, pEyeX, pEyeZ, pVY, pOnGround, inWater, pExhaust
extern tileIndex, tileBase
extern netPeerX, netPeerY, netPeerZ, netPeerYaw, netPeerLive
extern dayFactor
extern mobFreeze
extern particles_burst_at       ; M92: mob hit/death puff
extern rainOn                   ; M227: rain extinguishes exposed zombies

%define ITEMS 16
%define B_WOOL 23                     ; M105: wool block/item id
%define MOB_CREEPER 4                 ; M123: type id for the creeper
%define MOB_SKELETON 5                ; M128: type id for the skeleton
%define MOB_SPIDER 6                  ; M133: type id for the spider
%define MOB_CHICKEN 7                 ; M136: type id for the chicken
%define ARROWS 16                     ; M128: runtime projectile slots (not saved)
;; how many pigs wander the world at once
%define MAXMOBS 16                    ; M105: 12 start + 4 night zombies
%define INIT_MOBS 12                  ; M105: 5 pigs + 3 zombies + 2 cows + 2 sheep

section .text

; ---------------------------------------------------------------------------
; pig_rand - EAX = 0..32767 from a 32-bit LCG
; ---------------------------------------------------------------------------
pig_rand:
    mov  eax, [randSeed]
    imul eax, eax, 1103515245
    add  eax, 12345
    mov  [randSeed], eax
    shr  eax, 16
    and  eax, 0x7FFF
    ret

; ---------------------------------------------------------------------------
; pig_randf - XMM0 = 0.0 .. 1.0
; ---------------------------------------------------------------------------
pig_randf:
    sub  rsp, 8                     ; rsp == 0 (mod 16) at the call below
    call pig_rand
    add  rsp, 8
    cvtsi2ss xmm0, eax
    mulss xmm0, [inv32768]
    ret

; ---------------------------------------------------------------------------
; floorf_local - XMM0 -> EAX, floor toward -inf
; ---------------------------------------------------------------------------
floorf_local:
    cvttss2si eax, xmm0
    cvtsi2ss xmm1, eax
    comiss xmm0, xmm1
    jae  .f_done
    dec  eax
.f_done:
    ret

; ---------------------------------------------------------------------------
; pig_solid_at - XMM0 = x, XMM1 = y, XMM2 = z -> EAX = 1 if that block is solid
; ---------------------------------------------------------------------------
pig_solid_at:
    sub  rsp, 24
    movss [rsp], xmm2
    cvttss2si ecx, xmm0
    cvttss2si edx, xmm1
    movss xmm0, [rsp]
    cvttss2si r8d, xmm0
    call world_get_block
    test eax, eax
    jz   .air
    cmp  eax, 15                    ; M105: real blocks 0..15 and wool 23
    jbe  .ps_id_ok
    cmp  eax, B_WOOL
    jne  .air
.ps_id_ok:
    lea  rdx, [blockDef]
    shl  eax, 2
    movzx eax, byte [rdx + rax]
    test eax, eax
    jz   .air
    mov  eax, 1
    jmp  .ret
.air:
    xor  eax, eax
.ret:
    add  rsp, 24
    ret

; ---------------------------------------------------------------------------
; mob_load / mob_store - ECX = mob index. Copies that mob into the pig scalars
;   and back. The wander code and the renderer keep working on the scalars; this
;   is how one of them became eight without touching either.
; ---------------------------------------------------------------------------
mob_load:
    lea  rax, [mobX]
    movss xmm0, [rax + rcx*4]
    movss [pigX], xmm0
    lea  rax, [mobY]
    movss xmm0, [rax + rcx*4]
    movss [pigY], xmm0
    lea  rax, [mobZ]
    movss xmm0, [rax + rcx*4]
    movss [pigZ], xmm0
    lea  rax, [mobYaw]
    movss xmm0, [rax + rcx*4]
    movss [pigYaw], xmm0
    lea  rax, [mobTimer]
    movss xmm0, [rax + rcx*4]
    movss [pigTimer], xmm0
    lea  rax, [mobMoving]
    mov  eax, [rax + rcx*4]
    mov  [pigMoving], eax
    lea  rax, [mobLegPhase]
    movss xmm0, [rax + rcx*4]
    movss [pigLegPhase], xmm0
    ; ---- M28: which species this entry is, and how many punches it has left
    lea  rax, [mobType]
    mov  eax, [rax + rcx*4]
    mov  [pigType], eax
    lea  rax, [mobHp]
    mov  eax, [rax + rcx*4]
    mov  [pigHp], eax
    lea  rax, [mobFlee]             ; M101: frightened timer travels with the mob
    movss xmm0, [rax + rcx*4]
    movss [pigFlee], xmm0
    lea  rax, [mobFuse]             ; M123: creeper fuse travels with the mob
    movss xmm0, [rax + rcx*4]
    movss [pigFuse], xmm0
    lea  rax, [mobShootCd]          ; M128: skeleton shot cooldown travels too
    movss xmm0, [rax + rcx*4]
    movss [pigShootCd], xmm0
    lea  rax, [mobSpiderCd]         ; M133: spider runtime timers travel too
    movss xmm0, [rax + rcx*4]
    movss [pigSpiderCd], xmm0
    lea  rax, [mobSpiderLeap]
    movss xmm0, [rax + rcx*4]
    movss [pigSpiderLeap], xmm0
    lea  rax, [mobSpiderBiteCd]
    movss xmm0, [rax + rcx*4]
    movss [pigSpiderBiteCd], xmm0
    ret

mob_store:
    lea  rax, [mobX]
    movss xmm0, [pigX]
    movss [rax + rcx*4], xmm0
    lea  rax, [mobY]
    movss xmm0, [pigY]
    movss [rax + rcx*4], xmm0
    lea  rax, [mobZ]
    movss xmm0, [pigZ]
    movss [rax + rcx*4], xmm0
    lea  rax, [mobYaw]
    movss xmm0, [pigYaw]
    movss [rax + rcx*4], xmm0
    lea  rax, [mobTimer]
    movss xmm0, [pigTimer]
    movss [rax + rcx*4], xmm0
    ; rdx, not rax: loading into eax would wipe the array base and write to
    ; address 4 (this was the access violation that greeted the first herd run)
    lea  rdx, [mobMoving]
    mov  eax, [pigMoving]
    mov  [rdx + rcx*4], eax
    lea  rax, [mobLegPhase]
    movss xmm0, [pigLegPhase]
    movss [rax + rcx*4], xmm0
    lea  rdx, [mobType]
    mov  eax, [pigType]
    mov  [rdx + rcx*4], eax
    lea  rdx, [mobHp]
    mov  eax, [pigHp]
    mov  [rdx + rcx*4], eax
    lea  rax, [mobFlee]
    movss xmm0, [pigFlee]
    movss [rax + rcx*4], xmm0
    lea  rax, [mobFuse]
    movss xmm0, [pigFuse]
    movss [rax + rcx*4], xmm0
    lea  rax, [mobShootCd]
    movss xmm0, [pigShootCd]
    movss [rax + rcx*4], xmm0
    lea  rax, [mobSpiderCd]
    movss xmm0, [pigSpiderCd]
    movss [rax + rcx*4], xmm0
    lea  rax, [mobSpiderLeap]
    movss xmm0, [pigSpiderLeap]
    movss [rax + rcx*4], xmm0
    lea  rax, [mobSpiderBiteCd]
    movss xmm0, [pigSpiderBiteCd]
    movss [rax + rcx*4], xmm0
    ret

; ---------------------------------------------------------------------------
; mob_copy - ECX = source index, EDX = destination index. Copies every field by
;            going through the scalars, so adding a field means touching only
;            mob_load / mob_store.
; ---------------------------------------------------------------------------
mob_copy:
    push rbx
    sub  rsp, 48                    ; M55 review: push rbx leaves RSP 0 mod 16;
    mov  [rsp+32], ecx              ; 48 bytes keeps it aligned for the calls
                                    ; (was 40 -> both calls sat at 8 mod 16;
                                    ; [rsp+32] is still above the home space)
    mov  ebx, edx
    call mob_load
    mov  ecx, ebx
    call mob_store
    ; ---- M52 review: the M32 detour state belongs to the mob, so it moves
    ;      with it when the herd is compacted after a kill. Left behind it
    ;      would steer whichever mob later reuses the slot.
    mov  ecx, [rsp+32]
    lea  rdx, [mobDetour]
    movss xmm0, [rdx + rcx*4]
    movss [rdx + rbx*4], xmm0
    lea  rdx, [mobDetourSide]
    mov  eax, [rdx + rcx*4]
    mov  [rdx + rbx*4], eax
    add  rsp, 48
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; mob_count_zombies - EAX = how many of the herd are type 1. Derived from the
;                     array instead of a counter, so a load cannot leave it
;                     disagreeing with the mobs.
; ---------------------------------------------------------------------------
mob_count_zombies:
    xor  eax, eax
    xor  edx, edx
    lea  rcx, [mobType]
.done:
    cmp  edx, [mobCount]
    jge  .out
    cmp  dword [rcx + rdx*4], 1     ; M46: cows (2) are not zombies
    jne  .next
    inc  eax
.next:
    inc  edx
    jmp  .done
.out:
    ret

; ---------------------------------------------------------------------------
; entity_save_into - RDI = destination, returns RDI just past what it wrote.
;   Mobs and dropped items go after the block runs, so the block-data layout is
;   untouched and an older save simply ends before this section.
; ---------------------------------------------------------------------------
entity_save_into:
    push rbx
    push r12
    push r13
    sub  rsp, 32
    mov  eax, [mobCount]
    mov  [rdi], eax
    add  rdi, 4
    xor  r12d, r12d
.es_mob:
    cmp  r12d, [mobCount]
    jge  .es_items
    lea  rax, [mobX]
    mov  eax, [rax + r12*4]
    mov  [rdi], eax
    lea  rax, [mobY]
    mov  eax, [rax + r12*4]
    mov  [rdi+4], eax
    lea  rax, [mobZ]
    mov  eax, [rax + r12*4]
    mov  [rdi+8], eax
    lea  rax, [mobYaw]
    mov  eax, [rax + r12*4]
    mov  [rdi+12], eax
    add  rdi, 16
    inc  r12d
    jmp  .es_mob
.es_items:
    xor  r12d, r12d
    xor  ebx, ebx
.es_count:
    cmp  r12d, ITEMS
    jge  .es_count_done
    lea  rax, [itemT]
    cmp  dword [rax + r12*4], 0
    je   .es_count_next
    inc  ebx
.es_count_next:
    inc  r12d
    jmp  .es_count
.es_count_done:
    mov  [rdi], ebx
    add  rdi, 4
    xor  r12d, r12d
.es_item:
    cmp  r12d, ITEMS
    jge  .es_done
    lea  rax, [itemT]
    mov  eax, [rax + r12*4]
    test eax, eax
    jz   .es_item_next
    mov  [rdi], r12d                ; slot
    mov  [rdi+4], eax               ; block type
    lea  rax, [itemX]
    mov  eax, [rax + r12*4]
    mov  [rdi+8], eax
    lea  rax, [itemY]
    mov  eax, [rax + r12*4]
    mov  [rdi+12], eax
    lea  rax, [itemZ]
    mov  eax, [rax + r12*4]
    mov  [rdi+16], eax
    add  rdi, 20
.es_item_next:
    inc  r12d
    jmp  .es_item
.es_done:
    ; ---- M28: a type byte per mob, after the items. An older file simply ends
    ;      before here, which is why the loader treats a missing section as
    ;      "all pigs" instead of failing.
    mov  eax, [mobCount]
    mov  [rdi], eax
    add  rdi, 4
    xor  r12d, r12d
.es_type:
    cmp  r12d, [mobCount]
    jge  .es_type_done
    lea  rax, [mobType]
    mov  eax, [rax + r12*4]
    mov  [rdi], al
    inc  rdi
    inc  r12d
    jmp  .es_type
.es_type_done:
    mov  rax, rdi
    add  rsp, 32
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; entity_load_from - RSI = source, EDX = bytes available.
;                    Returns EAX = bytes consumed, 0 when there was nothing
;                    usable. Everything read is clamped: a corrupt file must not
;                    put a mob at x = NaN or an item in slot 900.
; ---------------------------------------------------------------------------
entity_load_from:
    push rbx
    push r12
    push r13
    sub  rsp, 32
    mov  [rsp+0], rsi               ; start, for the byte count
    mov  [rsp+8], edx               ; bytes available
    cmp  edx, 8
    jb   .el_none

    mov  eax, [rsi]
    add  rsi, 4
    sub  edx, 4
    mov  ecx, MAXMOBS
    cmp  eax, ecx
    jbe  .el_mobs_ok
    mov  eax, ecx
.el_mobs_ok:
    mov  ebx, eax                   ; mob count
    mov  [mobCount], eax
    ; ---- every mob record is 16 bytes; stop if the file ends early
    mov  eax, ebx
    shl  eax, 4
    cmp  edx, eax
    jb   .el_none
    sub  edx, eax
    xor  r12d, r12d
.el_mob:
    cmp  r12d, ebx
    jge  .el_items
    lea  rax, [mobX]
    mov  ecx, [rsi]
    mov  [rax + r12*4], ecx
    lea  rax, [mobY]
    mov  ecx, [rsi+4]
    mov  [rax + r12*4], ecx
    lea  rax, [mobZ]
    mov  ecx, [rsi+8]
    mov  [rax + r12*4], ecx
    lea  rax, [mobYaw]
    mov  ecx, [rsi+12]
    mov  [rax + r12*4], ecx
    add  rsi, 16
    inc  r12d
    jmp  .el_mob

.el_items:
    cmp  edx, 4
    jb   .el_done
    mov  eax, [rsi]
    add  rsi, 4
    sub  edx, 4
    mov  ecx, ITEMS
    cmp  eax, ecx
    jbe  .el_items_ok
    mov  eax, ecx
.el_items_ok:
    mov  r13d, eax                  ; item count
    xor  r12d, r12d
.el_item:
    cmp  r12d, r13d
    jge  .el_type
    cmp  edx, 20
    jb   .el_done
    mov  ebx, [rsi]                 ; slot
    cmp  ebx, ITEMS
    jae  .el_item_next
    mov  eax, [rsi+4]               ; type
    test eax, eax
    jz   .el_item_next
    ; ---- M49: old item ids 12..15 shift to 16..19 (blocks 0..12 unchanged).
    ;      M55 review: MCASM5 already has the current ids (block 12 = stone
    ;      bricks, a valid drop!) and world_load skips the remap for kind 5 on
    ;      the bag and selection; the dropped-item reader must skip it too, or
    ;      a ground brick from an MCASM5 save turns into a stick (12 -> 16).
    cmp  dword [saveOldKind], 0
    je   .el_type_ok
    cmp  dword [saveOldKind], 5     ; M55/M56/M57: MCASM5/6/7 use the current ids
    jae  .el_type_ok
    cmp  eax, 12
    jb   .el_type_ok
    cmp  eax, 15
    ja   .el_type_ok
    add  eax, 4
.el_type_ok:
    cmp  eax, 23                    ; M105: items up to 22 plus wool 23
    ja   .el_item_next
    lea  rcx, [itemT]
    mov  [rcx + rbx*4], eax
    lea  rcx, [itemX]
    mov  eax, [rsi+8]
    mov  [rcx + rbx*4], eax
    lea  rcx, [itemY]
    mov  eax, [rsi+12]
    mov  [rcx + rbx*4], eax
    lea  rcx, [itemZ]
    mov  eax, [rsi+16]
    mov  [rcx + rbx*4], eax
    ; ---- a restored item gets a fresh hop and a full lifetime
    lea  rcx, [itemVY]
    mov  dword [rcx + rbx*4], 0x40000000
    lea  rcx, [itemLife]
    mov  dword [rcx + rbx*4], 0x437A0000
    lea  rcx, [itemRot]
    mov  dword [rcx + rbx*4], 0
    lea  rcx, [itemDelay]
    mov  dword [rcx + rbx*4], 0     ; M115: loaded drops can be picked at once
.el_item_next:
    add  rsi, 20
    sub  edx, 20
    inc  r12d
    jmp  .el_item

    ; ---- M28: the type bytes trail the items. A file from before this
    ;      milestone ends here, so everything stays a pig. The item loop jumps
    ;      HERE, not to .el_done: it used to skip the whole section, so the
    ;      species of every mob was silently re-guessed by pig_init.
.el_type:
    xor  r12d, r12d
    lea  rcx, [mobType]
.el_type_clear:
    cmp  r12d, MAXMOBS
    jge  .el_type_cleared
    mov  dword [rcx + r12*4], 0
    inc  r12d
    jmp  .el_type_clear
.el_type_cleared:
    cmp  edx, 4
    jb   .el_type_hp
    mov  eax, [rsi]
    add  rsi, 4
    sub  edx, 4
    cmp  eax, MAXMOBS
    jbe  .el_tc_ok
    mov  eax, MAXMOBS
.el_tc_ok:
    mov  ebx, eax
    cmp  edx, ebx
    jb   .el_type_hp
    xor  r12d, r12d
.el_tc:
    cmp  r12d, ebx
    jge  .el_tc_done
    movzx eax, byte [rsi + r12]
    lea  rcx, [mobType]
    mov  [rcx + r12*4], eax
    inc  r12d
    jmp  .el_tc
.el_tc_done:
    add  rsi, rbx
    sub  edx, ebx
.el_type_hp:
    ; ---- hit points are not saved: a zombie comes back whole
    xor  r12d, r12d
    lea  rcx, [mobType]
    lea  r8, [mobHp]                ; r8, not rdx: edx is the remaining byte count
.el_hp:
    cmp  r12d, [mobCount]
    jge  .el_done
    mov  dword [r8 + r12*4], 3
.el_hp_next:
    inc  r12d
    jmp  .el_hp
.el_done:
    ; ---- M101: flee timers are not saved: a load starts with a calm herd
    xor  r12d, r12d
    lea  rcx, [mobFlee]
.el_flee_clr:
    mov  dword [rcx + r12*4], 0
    inc  r12d
    cmp  r12d, MAXMOBS
    jl   .el_flee_clr
    ; ---- M123: creeper fuses are runtime only: a load starts with all unlit
    xor  r12d, r12d
    lea  rcx, [mobFuse]
.el_fuse_clr:
    mov  dword [rcx + r12*4], 0
    inc  r12d
    cmp  r12d, MAXMOBS
    jl   .el_fuse_clr
    ; ---- M128: skeleton shot cooldown is runtime only (never saved)
    xor  r12d, r12d
    lea  rcx, [mobShootCd]
.el_shoot_clr:
    mov  dword [rcx + r12*4], 0
    inc  r12d
    cmp  r12d, MAXMOBS
    jl   .el_shoot_clr
    mov  dword [pigShootCd], 0
    ; ---- M133: spider runtime timers are not saved either
    xor  r12d, r12d
    lea  rcx, [mobSpiderCd]
.el_spider_clr:
    mov  dword [rcx + r12*4], 0
    inc  r12d
    cmp  r12d, MAXMOBS
    jl   .el_spider_clr
    xor  r12d, r12d
    lea  rcx, [mobSpiderLeap]
.el_sleap_clr:
    mov  dword [rcx + r12*4], 0
    inc  r12d
    cmp  r12d, MAXMOBS
    jl   .el_sleap_clr
    xor  r12d, r12d
    lea  rcx, [mobSpiderBiteCd]
.el_sbite_clr:
    mov  dword [rcx + r12*4], 0
    inc  r12d
    cmp  r12d, MAXMOBS
    jl   .el_sbite_clr
    mov  dword [pigSpiderCd], 0
    mov  dword [pigSpiderLeap], 0
    mov  dword [pigSpiderBiteCd], 0
    xorps xmm0, xmm0
    movss [pigFuse], xmm0
    ; ---- M130: arrows are runtime only too; clear all active slots so an
    ;      in-game reload cannot leave stale projectiles in flight.  Volatile
    ;      regs only (rdi/rcx/eax); RSI keeps the byte-count cursor.
    lea  rdi, [arrowActive]
    mov  ecx, ARROWS
    xor  eax, eax
    rep  stosd
    mov  rax, rsi
    sub  rax, [rsp+0]
    jmp  .el_out
.el_none:
    xor  eax, eax
.el_out:
    add  rsp, 32
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; pig_init - scatter MAXMOBS pigs around the spawn point, each dropped onto the
;             ground.
; ---------------------------------------------------------------------------
pig_init:
    push r12
    sub  rsp, 32                    ; 8 + 32 keeps rsp 16-aligned for the calls below
    mov  dword [randSeed], 0x1234ABCD
    mov  dword [chickenRandSeed], 0x6D2B79F5  ; M136: chicken-only wander stream
    mov  dword [pigMoved], 0
    mov  dword [herdMoved], 0
    mov  dword [mobCount], INIT_MOBS
    ; ---- scatter around the player, not around a hardcoded tile: the herd is
    ;      supposed to be somewhere you can actually see
    movss xmm0, [pX]
    movss [pigStartX], xmm0
    movss xmm0, [pZ]
    movss [pigStartZ], xmm0
    movss xmm0, [pY]
    addss xmm0, [fiveF]
    movss [pigStartY], xmm0
    xor  r12d, r12d
.pi_mob:
    cmp  r12d, [mobCount]
    jge  .pi_done
    ; ---- M105: sheep are appended after the original 10 mobs. Their positions
    ;      use the same deterministic ring draws, but the global randSeed is
    ;      restored after init so the original 10 keep exactly the baseline RNG
    ;      stream; sheep wander on sheepRandSeed instead (pig_tick swaps it in).
    cmp  r12d, [sheepFirst]
    jne  .pi_no_sheep_base
    mov  eax, [randSeed]
    mov  [sheepBaseRand], eax
.pi_no_sheep_base:
    ; ---- scatter on a ring 4..10 blocks out: the first version used +-5 on
    ;      each axis and one pig spawned inside the camera
    call pig_randf
    mulss xmm0, [sixF]
    addss xmm0, [fourF]
    movss [rsp+8], xmm0             ; radius
    call pig_randf
    mulss xmm0, [twoPi]
    movss [rsp+12], xmm0            ; angle
    call sinf
    mulss xmm0, [rsp+8]
    addss xmm0, [pigStartX]
    movss [pigX], xmm0
    movss xmm0, [rsp+12]
    call cosf
    mulss xmm0, [rsp+8]
    addss xmm0, [pigStartZ]
    movss [pigZ], xmm0
    ; ---- keep it inside the world
    movss xmm0, [pigX]
    comiss xmm0, [one]
    jae  .pi_xok
    movss xmm0, [one]
    movss [pigX], xmm0
.pi_xok:
    movss xmm0, [pigZ]
    comiss xmm0, [one]
    jae  .pi_zok
    movss xmm0, [one]
    movss [pigZ], xmm0
.pi_zok:
    mov  dword [pigYaw], 0
    mov  dword [pigTimer], 0x3F000000   ; 0.5f: pick a heading soon
    mov  dword [pigMoving], 1
    mov  dword [pigLegPhase], 0

    movss xmm0, [pigStartY]
    movss [pigY], xmm0
    mov  ecx, 64

.find:
    mov  [rsp+16], ecx
    movss xmm0, [pigX]
    movss xmm1, [pigY]
    movss xmm2, [pigZ]
    call pig_solid_at
    mov  ecx, [rsp+16]
    test eax, eax
    jz   .drop
    movss xmm0, [pigY]
    call floorf_local
    add  eax, 1
    cvtsi2ss xmm0, eax
    movss [pigY], xmm0
    jmp  .done
.drop:
    movss xmm0, [pigY]
    subss xmm0, [one]
    movss [pigY], xmm0
    dec  ecx
    jnz  .find
.done:
    mov  dword [pigFuse], 0         ; M123: every started mob is unlit
    mov  dword [pigShootCd], 0      ; M128: every started mob may shoot at once
    mov  dword [pigSpiderCd], 0     ; M133: spiders start with timers clear
    mov  dword [pigSpiderLeap], 0
    mov  dword [pigSpiderBiteCd], 0
    ; ---- five pigs, three zombies, two cows, two sheep (M105). Same ring, same
    ;      ground snap: the difference is only what they do (and look like).
    mov  eax, [zombieFirst]
    cmp  r12d, eax
    jl   .pi_pig
    mov  eax, [sheepFirst]
    cmp  r12d, eax
    jge  .pi_sheep
    mov  eax, [cowFirst]
    cmp  r12d, eax
    jge  .pi_cow
    mov  dword [pigType], 1
    mov  dword [pigHp], 3
    jmp  .pi_type_done
.pi_cow:
    mov  dword [pigType], 2
    mov  dword [pigHp], 3
    jmp  .pi_type_done
.pi_sheep:
    mov  dword [pigType], 3
    mov  dword [pigHp], 3
    jmp  .pi_type_done
.pi_pig:
    mov  dword [pigType], 0
    mov  dword [pigHp], 3
.pi_type_done:
    mov  ecx, r12d
    call mob_store
    inc  r12d
    jmp  .pi_mob
.pi_done:
    call mob_arrow_clear            ; M128: no stale projectiles on a new herd
    mov  eax, [randSeed]
    mov  [sheepRandSeed], eax       ; state after the two sheep position draws
    mov  eax, [sheepBaseRand]
    mov  [randSeed], eax            ; original 10 mobs keep the baseline stream
    add  rsp, 32                    ; matches the sub rsp,32 above
    pop  r12
    ret

; ---------------------------------------------------------------------------
; pig_tick - XMM0 = dt seconds. Ticks every mob in turn, then reports whether
;             any of them moved during the whole run (pigMoved is cumulative so
;             the selftest can prove the herd is not just standing there).
; ---------------------------------------------------------------------------
pig_tick:
    push rbx
    push r12
    sub  rsp, 72                    ; M127: 8+16+72 -> 0 mod 16; keep locals
                                    ; above the 32 B Win64 home/shadow area
    movss [rsp+32], xmm0            ; dt
    ; ---- M59: photo mode can freeze the herd so a placed zombie stays put
    ;      for the shot (the "burn" grab); gameplay leaves this at 0
    cmp  dword [mobFreeze], 0
    jne  .pt_done
    ; ---- one bite cooldown for every zombie. Three of them share it on purpose:
    ;      a per-mob timer would need another saved array for no visible gain.
    movss xmm1, [biteCd]
    subss xmm1, xmm0
    xorps xmm2, xmm2
    comiss xmm1, xmm2
    jae  .pt_cd_ok
    xorps xmm1, xmm1
.pt_cd_ok:
    movss [biteCd], xmm1
    ; ---- M33: a growl every few seconds while there is a zombie alive. It
    ;      fires from the herd tick, not from the renderer, so a headless
    ;      selftest counts it too.
    movss xmm1, [groanCd]
    subss xmm1, [rsp+32]
    xorps xmm2, xmm2
    comiss xmm1, xmm2
    ja   .pt_groan_store
    call mob_count_zombies
    test eax, eax
    jz   .pt_groan_store
    movss xmm1, [groanEvery]
    movss [groanCd], xmm1
    inc  dword [mobGroans]
    mov  ecx, 4
    call play_sfx
    jmp  .pt_groan_done
.pt_groan_store:
    movss [groanCd], xmm1
.pt_groan_done:
    xor  r12d, r12d
.pt_mob:
    cmp  r12d, [mobCount]
    jge  .pt_done
    mov  [curMobIdx], r12d
    mov  ecx, r12d
    call mob_load
    ; ---- M105: sheep use their own RNG stream so the original 10 mobs' wander
    ;      sequence (and their deterministic selftest/screenshot positions) is
    ;      bit-for-bit the baseline.
    ; M125: remember whether this iteration entered as a sheep. pig_tick_one
    ; may explode a creeper and compact the last mob (mob_copy) into this
    ; slot, overwriting pigType; the RNG restore below must use the entry
    ; species, never the possibly-overwritten scalars.
    xor  eax, eax
    cmp  dword [pigType], 3
    jne  .pt_not_sheep_rng
    mov  eax, [randSeed]
    mov  [savedRand], eax
    mov  eax, [sheepRandSeed]
    mov  [randSeed], eax
    mov  eax, 1
    jmp  .pt_rand_entry_saved
.pt_not_sheep_rng:
    ; ---- M136: chickens wander on their own stream too, so neither the old
    ;      herd stream nor the sheep stream moves when a chicken ticks
    cmp  dword [pigType], MOB_CHICKEN
    jne  .pt_rand_entry_saved
    mov  eax, [randSeed]
    mov  [savedRand], eax
    mov  eax, [chickenRandSeed]
    mov  [randSeed], eax
    mov  eax, 2
.pt_rand_entry_saved:
    mov  [rsp+40], eax              ; M125/M127: 0 none, 1 sheep, 2 chicken RNG
.pt_no_rand_in:
    movss xmm0, [rsp+32]
    call pig_tick_one
    mov  ebx, eax                   ; M123: 1 = creeper exploded and removed itself
    cmp  dword [rsp+40], 0          ; M125: restore by entry species, not live pigType
    je   .pt_no_rand_out
    mov  eax, [randSeed]
    cmp  dword [rsp+40], 2
    je   .pt_store_chicken_rng
    mov  [sheepRandSeed], eax
    jmp  .pt_restore_global_rand
.pt_store_chicken_rng:
    mov  [chickenRandSeed], eax
.pt_restore_global_rand:
    mov  eax, [savedRand]
    mov  [randSeed], eax
.pt_no_rand_out:
    test ebx, ebx
    jnz  .pt_removed
    mov  ecx, r12d
    call mob_store
    mov  eax, [pigMoved]
    or   [herdMoved], eax
    inc  r12d
    jmp  .pt_mob
.pt_removed:
    ; ---- M123: the creeper compacted the last mob into this slot and lowered
    ;      mobCount; do not write the exploded scalars back and re-visit this
    ;      index (the mob moved here, if any) instead of skipping it.
    jmp  .pt_mob
.pt_done:
    mov  eax, [herdMoved]
    mov  [pigMoved], eax
    add  rsp, 72
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; pig_tick_one - XMM0 = dt seconds, one mob (already swapped into the scalars)
; ---------------------------------------------------------------------------
pig_tick_one:
    push rbx
    sub  rsp, 48
    movss [rsp+16], xmm0            ; dt
    xor  ebx, ebx                   ; M123: EAX=1 only if the mob removed itself

    ; ---- two brains, one tick: pigs wander, zombies hunt. Everything after
    ;      .ai_done (ground snap, wall test, step) is shared.
    cmp  dword [pigType], MOB_CREEPER
    je   .creeper_ai
    cmp  dword [pigType], MOB_SKELETON
    je   .skeleton_ai
    cmp  dword [pigType], MOB_SPIDER
    je   .spider_ai
    cmp  dword [pigType], MOB_CHICKEN
    je   .chicken_ai
    cmp  dword [pigType], 1         ; M46: only zombies hunt; pigs and cows wander
    je   .zombie_ai
    mov  eax, [pigSpeed]
    mov  [pigSpeedNow], eax
    jmp  .pig_ai

; ---- zombie: walk straight at the player and bite when touching. It shuffles
;      with stiff legs (the drawing has no leg swing for it), so no hesitation
;      timer and no idle roll: a zombie that randomly stops hunting is not a
;      zombie.
.zombie_ai:
    inc  dword [zombieTicks]
    ; ---- M32: detour countdown (only zombies use it; pigs use pigTimer)
    mov  ecx, [curMobIdx]
    lea  rax, [mobDetour]
    movss xmm0, [rax + rcx*4]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jbe  .z_detour_dec_done
    subss xmm0, [rsp+16]
    maxss xmm0, xmm1
    movss [rax + rcx*4], xmm0
.z_detour_dec_done:
    movss xmm0, [pX]
    subss xmm0, [pigX]              ; dx
    movss xmm1, [pZ]
    subss xmm1, [pigZ]              ; dz
    movss xmm2, xmm0
    mulss xmm2, xmm2
    movss xmm3, xmm1
    mulss xmm3, xmm3
    addss xmm2, xmm3                ; distance squared
    comiss xmm2, [zombieRange2]
    ja   .z_idle
    comiss xmm2, [zombieHit2]
    jae  .z_chase
    ; ---- close enough: same level? A zombie in the hole below you cannot bite
    ;      your ankles through the dirt, and one on the hill above cannot reach
    ;      down either.
    movss xmm4, [pY]
    subss xmm4, [pigY]
    comiss xmm4, [biteUp]
    ja   .z_chase
    comiss xmm4, [biteDown]
    jb   .z_chase
    ; ---- and respect the shared cooldown
    movss xmm3, [biteCd]
    xorps xmm4, xmm4
    comiss xmm3, xmm4
    ja   .z_chase
    mov  ecx, 2
    call player_hurt
    mov  eax, [zombieHitCd]
    mov  [biteCd], eax
    inc  dword [mobHurt]
    mov  dword [pigMoving], 0
    jmp  .ai_done
.z_chase:
    call atan2_approx               ; xmm0 = yaw that faces the player
    ; ---- M32: while a detour is running, aim off the direct line so the
    ;      zombie walks around a tree instead of into it. The turn is kept in
    ;      the yaw itself; the next detour flips the side.
    mov  ecx, [curMobIdx]
    lea  rdx, [mobDetour]
    movss xmm1, [rdx + rcx*4]
    xorps xmm2, xmm2
    comiss xmm1, xmm2
    jbe  .z_straight
    lea  rdx, [mobDetourSide]
    mov  eax, [rdx + rcx*4]
    cvtsi2ss xmm2, eax
    mulss xmm2, [detourAngle]
    addss xmm0, xmm2
.z_straight:
    movss [pigYaw], xmm0
    mov  dword [pigMoving], 1
    mov  eax, [zombieSpeed]
    mov  [pigSpeedNow], eax
    jmp  .ai_done
.z_idle:
    mov  dword [pigMoving], 0
    jmp  .ai_done

; ---- creeper (M123): unlit -> approach the player at creeperSpeed within
;      chase range (same detour/step handling as zombies); within 3.0
;      horizontal and |dy|<=2.5 light the fuse and stand still; a lit fuse
;      counts down by dt and explodes once at zero.
.creeper_ai:
    movss xmm0, [pigFuse]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    ja   .cr_fuse_lit
    ; ---- horizontal distance^2 (no square root needed)
    movss xmm2, [pX]
    subss xmm2, [pigX]
    movss xmm3, [pZ]
    subss xmm3, [pigZ]
    movss xmm4, xmm2
    mulss xmm4, xmm4
    movss xmm5, xmm3
    mulss xmm5, xmm5
    addss xmm4, xmm5
    comiss xmm4, [creeperTrigger2]
    ja   .cr_chase
    ; ---- vertical difference must be within +-2.5 blocks
    movss xmm5, [pY]
    subss xmm5, [pigY]
    comiss xmm5, [creeperVertPos]
    ja   .cr_chase
    comiss xmm5, [creeperVertNeg]
    jb   .cr_chase
    ; ---- close enough: light the fuse, stand still (classic hiss pose)
    movss xmm0, [creeperFuseTime]
    movss [pigFuse], xmm0
    mov  dword [pigMoving], 0
    jmp  .ai_done
.cr_fuse_lit:
    mov  dword [pigMoving], 0
    subss xmm0, [rsp+16]
    movss [pigFuse], xmm0
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    ja   .ai_done
    ; ---- fuse reached zero: explode once, then remove this mob from the herd
    mov  dword [pigFuse], 0
    call creeper_explode
    mov  ecx, [curMobIdx]
    call mob_remove_self
    mov  ebx, 1
    jmp  .cr_return
.cr_chase:
    ; ---- detour countdown: the same per-mob state the zombie step-up/detour
    ;      path uses; flight is straight at the player when no detour runs
    mov  ecx, [curMobIdx]
    lea  rax, [mobDetour]
    movss xmm0, [rax + rcx*4]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jbe  .cr_det_done
    subss xmm0, [rsp+16]
    maxss xmm0, xmm1
    movss [rax + rcx*4], xmm0
.cr_det_done:
    movss xmm0, [pX]
    subss xmm0, [pigX]              ; dx
    movss xmm1, [pZ]
    subss xmm1, [pigZ]              ; dz
    movss xmm2, xmm0
    mulss xmm2, xmm2
    movss xmm3, xmm1
    mulss xmm3, xmm3
    addss xmm2, xmm3
    comiss xmm2, [zombieRange2]
    ja   .cr_idle
    call atan2_approx               ; xmm0 = yaw that faces the player
    mov  ecx, [curMobIdx]
    lea  rdx, [mobDetour]
    movss xmm1, [rdx + rcx*4]
    xorps xmm2, xmm2
    comiss xmm1, xmm2
    jbe  .cr_straight
    lea  rdx, [mobDetourSide]
    mov  eax, [rdx + rcx*4]
    cvtsi2ss xmm2, eax
    mulss xmm2, [detourAngle]
    addss xmm0, xmm2
.cr_straight:
    movss [pigYaw], xmm0
    mov  dword [pigMoving], 1
    mov  eax, [creeperSpeed]
    mov  [pigSpeedNow], eax
    jmp  .ai_done
.cr_idle:
    mov  dword [pigMoving], 0
    jmp  .ai_done

; ---- skeleton (M128): a ranged hunter.  Within 12 horizontal blocks and a
;      reasonable vertical band it stops, faces the player and fires one arrow
;      every 2.0 s (the per-mob cooldown ticks on real dt).  Out to 14 blocks it
;      chases at 1.3 using the shared atan2/detour/collision/step path.  It has
;      no bite branch at all.
.skeleton_ai:
    movss xmm0, [pigShootCd]
    subss xmm0, [rsp+16]
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    movss [pigShootCd], xmm0
    ; ---- horizontal distance^2
    movss xmm2, [pX]
    subss xmm2, [pigX]
    movss xmm3, [pZ]
    subss xmm3, [pigZ]
    movss xmm4, xmm2
    mulss xmm4, xmm4
    movss xmm5, xmm3
    mulss xmm5, xmm5
    addss xmm4, xmm5
    comiss xmm4, [skeletonShoot2]
    ja   .sk_chase_check
    ; ---- vertical gate: pants-level ribs cannot be hit from a cliff far above
    movss xmm5, [pY]
    subss xmm5, [pigY]
    comiss xmm5, [skeletonVertDown]
    jb   .sk_chase_check
    comiss xmm5, [skeletonVertUp]
    ja   .sk_chase_check
    ; ---- in range: stand still and face the player
    mov  dword [pigMoving], 0
    movss xmm0, xmm2
    movss xmm1, xmm3
    call atan2_approx
    movss [pigYaw], xmm0
    movss xmm0, [pigShootCd]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    ja   .sk_ai_done
    call skeleton_fire_arrow
    test eax, eax
    jz   .sk_ai_done                ; pool full: retry next tick, keep cd at 0
    movss xmm0, [skeletonShootCdTime]
    movss [pigShootCd], xmm0
    jmp  .sk_ai_done
.sk_chase_check:
    comiss xmm4, [zombieRange2]     ; 14 blocks
    ja   .sk_idle
    mov  ecx, [curMobIdx]
    lea  rax, [mobDetour]
    movss xmm0, [rax + rcx*4]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jbe  .sk_det_done
    subss xmm0, [rsp+16]
    maxss xmm0, xmm1
    movss [rax + rcx*4], xmm0
.sk_det_done:
    movss xmm0, [pX]
    subss xmm0, [pigX]
    movss xmm1, [pZ]
    subss xmm1, [pigZ]
    call atan2_approx
    mov  ecx, [curMobIdx]
    lea  rdx, [mobDetour]
    movss xmm1, [rdx + rcx*4]
    xorps xmm2, xmm2
    comiss xmm1, xmm2
    jbe  .sk_straight
    lea  rdx, [mobDetourSide]
    mov  eax, [rdx + rcx*4]
    cvtsi2ss xmm2, eax
    mulss xmm2, [detourAngle]
    addss xmm0, xmm2
.sk_straight:
    movss [pigYaw], xmm0
    mov  dword [pigMoving], 1
    mov  eax, [skeletonSpeed]
    mov  [pigSpeedNow], eax
    jmp  .ai_done
.sk_idle:
    mov  dword [pigMoving], 0
.sk_ai_done:
    jmp  .ai_done

; ---- spider (M133): fast melee hunter.  It reuses the shared atan2 / detour /
;      collision / step path (see .turn_zombie) at 2.1 blocks/s, never shoots
;      and never flees.  A short pounce pulse boosts it to 3.4 for 0.5 s when
;      its per-mob cooldown is ready and the player is 2..14 blocks away; the
;      cooldown is 2.5 s so it cannot chain leaps.  Touching (1.3 blocks, same
;      vertical band) bites for 3 through real player_hurt, with its own per-mob
;      1.0 s bite cooldown so it never drains health every frame.
.spider_ai:
    movss xmm0, [pigSpiderCd]
    subss xmm0, [rsp+16]
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    movss [pigSpiderCd], xmm0
    movss xmm0, [pigSpiderLeap]
    subss xmm0, [rsp+16]
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    movss [pigSpiderLeap], xmm0
    movss xmm0, [pigSpiderBiteCd]
    subss xmm0, [rsp+16]
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    movss [pigSpiderBiteCd], xmm0
    ; ---- horizontal distance^2 to the player
    movss xmm2, [pX]
    subss xmm2, [pigX]
    movss xmm3, [pZ]
    subss xmm3, [pigZ]
    movss xmm4, xmm2
    mulss xmm4, xmm4
    movss xmm5, xmm3
    mulss xmm5, xmm5
    addss xmm4, xmm5
    comiss xmm4, [zombieRange2]
    ja   .sp_idle
    comiss xmm4, [zombieHit2]
    jae  .sp_chase
    ; ---- close enough: same vertical band and per-mob bite cooldown
    movss xmm5, [pY]
    subss xmm5, [pigY]
    comiss xmm5, [biteUp]
    ja   .sp_chase
    comiss xmm5, [biteDown]
    jb   .sp_chase
    movss xmm5, [pigSpiderBiteCd]
    xorps xmm6, xmm6
    comiss xmm5, xmm6
    ja   .sp_chase
    mov  ecx, 3
    call player_hurt
    mov  eax, [spiderBiteCdTime]
    mov  [pigSpiderBiteCd], eax
    inc  dword [mobHurt]
    mov  dword [pigMoving], 0
    jmp  .ai_done
.sp_chase:
    ; ---- detour countdown (runtime per-mob state shared with zombie path)
    mov  ecx, [curMobIdx]
    lea  rax, [mobDetour]
    movss xmm0, [rax + rcx*4]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jbe  .sp_det_done
    subss xmm0, [rsp+16]
    maxss xmm0, xmm1
    movss [rax + rcx*4], xmm0
.sp_det_done:
    movss xmm0, [pX]
    subss xmm0, [pigX]
    movss xmm1, [pZ]
    subss xmm1, [pigZ]
    ; ---- pounce trigger: cooldown ready, not already leaping, at >= 2 blocks
    movss xmm2, xmm0
    mulss xmm2, xmm2
    movss xmm3, xmm1
    mulss xmm3, xmm3
    addss xmm2, xmm3
    comiss xmm2, [spiderLeapMin2]
    jb   .sp_no_pounce
    movss xmm4, [pigSpiderCd]
    xorps xmm5, xmm5
    comiss xmm4, xmm5
    ja   .sp_no_pounce
    movss xmm4, [pigSpiderLeap]
    comiss xmm4, xmm5
    ja   .sp_no_pounce
    movss xmm4, [spiderLeapTime]
    movss [pigSpiderLeap], xmm4
    movss xmm4, [spiderLeapCdTime]
    movss [pigSpiderCd], xmm4
.sp_no_pounce:
    call atan2_approx
    mov  ecx, [curMobIdx]
    lea  rdx, [mobDetour]
    movss xmm1, [rdx + rcx*4]
    xorps xmm2, xmm2
    comiss xmm1, xmm2
    jbe  .sp_straight
    lea  rdx, [mobDetourSide]
    mov  eax, [rdx + rcx*4]
    cvtsi2ss xmm2, eax
    mulss xmm2, [detourAngle]
    addss xmm0, xmm2
.sp_straight:
    movss [pigYaw], xmm0
    mov  dword [pigMoving], 1
    mov  eax, [spiderSpeed]
    movss xmm1, [pigSpiderLeap]
    xorps xmm2, xmm2
    comiss xmm1, xmm2
    jbe  .sp_speed_ready
    mov  eax, [spiderLeapSpeed]
.sp_speed_ready:
    mov  [pigSpeedNow], eax
    jmp  .ai_done
.sp_idle:
    mov  dword [pigMoving], 0
    jmp  .ai_done

; ---- chicken (M136): a passive wanderer.  It shares the pig/cow/sheep
;      wander, flee, collision and leg-swing path below; the only difference
;      is its 1.45 blocks/s shuffle and its own RNG stream swapped in pig_tick.
;      It never looks at the player, never shoots, lunges or burns.
.chicken_ai:
    mov  eax, [chickenSpeed]
    mov  [pigSpeedNow], eax
    jmp  .pig_ai

.pig_ai:
    ; ---- M101: a recently hit pig/cow bolts straight away from the player
    ;      (fleeTime 2 s at fleeSpeed 3.2).  Zombies never come here - they
    ;      keep hunting in .zombie_ai.
    movss xmm0, [pigFlee]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jbe  .pig_wander
    subss xmm0, [rsp+16]
    maxss xmm0, xmm1
    movss [pigFlee], xmm0
    movss xmm0, [pigX]
    subss xmm0, [pX]                ; dx pointing away from the player
    movss xmm1, [pigZ]
    subss xmm1, [pZ]                ; dz pointing away from the player
    call atan2_approx               ; yaw whose forward is that direction
    movss [pigYaw], xmm0
    mov  dword [pigMoving], 1
    mov  eax, [fleeSpeed]
    mov  [pigSpeedNow], eax
    jmp  .ai_done
.pig_wander:
    ; ---- hesitation timer: pick a heading now and then, sometimes stand still
    ;      M101: use dt from the stack, not xmm0 - the flee check above used
    ;      xmm0 for pigFlee, so a calm mob arrives here with xmm0 == 0 and its
    ;      timer would never count down again
    movss xmm1, [pigTimer]
    subss xmm1, [rsp+16]
    movss [pigTimer], xmm1
    xorps xmm2, xmm2
    comiss xmm1, xmm2
    ja   .ai_done
    call pig_randf
    mulss xmm0, [twoPi]
    movss [pigYaw], xmm0
    call pig_randf
    mulss xmm0, [pigTimerRange]
    addss xmm0, [pigTimerBase]
    movss [pigTimer], xmm0
    call pig_randf
    comiss xmm0, [pigIdleChance]
    ja   .walk
    mov  dword [pigMoving], 0
    jmp  .ai_done
.walk:
    mov  dword [pigMoving], 1
.ai_done:

    ; ---- keep the feet on the ground
    movss xmm0, [pigX]
    movss xmm1, [pigY]
    subss xmm1, [pigStepDown]
    movss xmm2, [pigZ]
    call pig_solid_at
    test eax, eax
    jz   .fall
    movss xmm0, [pigY]
    subss xmm0, [pigStepDown]
    call floorf_local
    add  eax, 1
    cvtsi2ss xmm0, eax
    movss [pigY], xmm0
    jmp  .move
.fall:
    movss xmm0, [pigFallSpeed]
    mulss xmm0, [rsp+16]            ; per second, not per frame
    movss xmm1, [pigY]
    subss xmm1, xmm0
    movss [pigY], xmm1
    xorps xmm2, xmm2
    comiss xmm1, xmm2
    jae  .move
    movss xmm0, [pigStartY]
    movss [pigY], xmm0
.move:
    cmp  dword [pigMoving], 0
    je   .legs

    ; ---- step forward along the heading
    movss xmm0, [pigYaw]
    call sinf
    movss [rsp+20], xmm0
    movss xmm0, [pigYaw]
    call cosf
    movss [rsp+24], xmm0

    movss xmm1, [rsp+20]
    mulss xmm1, [pigSpeedNow]
    mulss xmm1, [rsp+16]
    movss xmm2, [pigX]
    addss xmm2, xmm1
    movss [rsp+28], xmm2            ; nx

    movss xmm1, [rsp+24]
    mulss xmm1, [pigSpeedNow]
    mulss xmm1, [rsp+16]
    movss xmm3, [pigZ]
    addss xmm3, xmm1
    movss [rsp+32], xmm3            ; nz

    ; ---- wall ahead?
    movss xmm0, [rsp+28]
    movss xmm1, [pigY]
    addss xmm1, [pigProbeUp]
    movss xmm2, [rsp+32]
    call pig_solid_at
    test eax, eax
    jnz  .turn

    ; ---- no floor under the next step? turn, so it stays on the island
    movss xmm0, [rsp+28]
    movss xmm1, [pigY]
    subss xmm1, [pigStepDown]
    movss xmm2, [rsp+32]
    call pig_solid_at
    test eax, eax
    jz   .turn

    movss xmm0, [rsp+28]
    movss [pigX], xmm0
    movss xmm0, [rsp+32]
    movss [pigZ], xmm0
    mov  dword [pigMoved], 1
    jmp  .legs
.turn:
    ; ---- M32: a zombie that bumps a wall tries to step up one block; if the
    ;      obstacle is taller than that it walks around it for a short while.
    ;      Pigs keep the old blind 90-degree turn.
    cmp  dword [pigType], 1         ; M46: cows turn like pigs, not like zombies
    je   .turn_zombie
    cmp  dword [pigType], MOB_CREEPER
    je   .turn_zombie
    cmp  dword [pigType], MOB_SKELETON
    je   .turn_zombie
    cmp  dword [pigType], MOB_SPIDER
    je   .turn_zombie
    movss xmm0, [pigYaw]
    addss xmm0, [halfPi]
    movss [pigYaw], xmm0
    jmp  .turn_done
.turn_zombie:
    ; ---- stepping up only makes sense for a wall, not for a ledge: a missing
    ;      floor sends the mob round the edge, it must not climb thin air
    movss xmm0, [rsp+28]            ; nx
    movss xmm1, [pigY]
    addss xmm1, [pigProbeUp]
    movss xmm2, [rsp+32]            ; nz
    call pig_solid_at
    test eax, eax
    jz   .turn_detour
    ; ---- is the block at the target's feet+1 passable? (wall is only 1 high)
    movss xmm0, [rsp+28]            ; nx
    movss xmm1, [pigY]
    addss xmm1, [one]
    addss xmm1, [pigProbeUp]
    movss xmm2, [rsp+32]            ; nz
    call pig_solid_at
    test eax, eax
    jnz  .turn_detour
    ; ---- and is the cell above our own head free enough to rise into?
    movss xmm0, [pigX]
    movss xmm1, [pigY]
    addss xmm1, [one]
    addss xmm1, [pigProbeUp]
    movss xmm2, [pigZ]
    call pig_solid_at
    test eax, eax
    jnz  .turn_detour
    ; ---- step up and keep the heading
    movss xmm0, [pigY]
    addss xmm0, [one]
    movss [pigY], xmm0
    movss xmm0, [rsp+28]
    movss [pigX], xmm0
    movss xmm0, [rsp+32]
    movss [pigZ], xmm0
    inc  dword [mobStepUps]
    mov  dword [pigMoved], 1
    jmp  .turn_done
.turn_detour:
    mov  ecx, [curMobIdx]
    lea  rdx, [mobDetour]
    movss xmm0, [detourTime]
    movss [rdx + rcx*4], xmm0
    lea  rdx, [mobDetourSide]
    mov  eax, [rdx + rcx*4]
    neg  eax
    test eax, eax
    jnz  .td_have_side
    mov  eax, 1
.td_have_side:
    mov  [rdx + rcx*4], eax
    inc  dword [mobDetours]
    movss xmm0, [pigYaw]
    addss xmm0, [halfPi]
    movss [pigYaw], xmm0
    mov  dword [pigMoved], 1
.turn_done:
    mov  dword [pigMoved], 1

.legs:
    ; ---- only swing while actually walking: the pig stands still 25% of the
    ;      time and its legs used to keep marching on the spot
    cmp  dword [pigMoving], 0
    je   .leg_end
    movss xmm0, [pigLegPhase]
    movss xmm1, [rsp+16]
    mulss xmm1, [legRate]
    addss xmm0, xmm1
    movss [pigLegPhase], xmm0
.leg_end:

.cr_return:
    mov  eax, ebx
    add  rsp, 48
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; atan2_approx - XMM0 = dx, XMM1 = dz -> XMM0 = yaw, where forward is
;   (sin yaw, cos yaw) like the rest of the movement code. Polynomial atan on
;   the smaller/larger ratio (max error 0.005 rad), then the quadrant is fixed
;   up from the signs. A mob does not need more precision than that: it is
;   walking into trees either way.
; ---------------------------------------------------------------------------
atan2_approx:
    movd  eax, xmm0
    and   eax, 0x7FFFFFFF
    movd  xmm4, eax                 ; |dx|
    movd  eax, xmm1
    and   eax, 0x7FFFFFFF
    movd  xmm5, eax                 ; |dz|
    movss xmm6, xmm4
    addss xmm6, xmm5
    xorps xmm7, xmm7
    comiss xmm6, xmm7
    jbe   .a_zero
    comiss xmm4, xmm5
    ja    .a_xbig
    ; ---- |dx| <= |dz|: u = |dx| / |dz|, angle measured from the z axis
    movss xmm8, xmm4
    divss xmm8, xmm5
    xorps xmm9, xmm9
    jmp   .a_poly
.a_xbig:
    movss xmm8, xmm5
    divss xmm8, xmm4
    movss xmm9, [halfPi]
.a_poly:
    ; ---- atan(u) ~= u*pi/4 + u*(1-u)*0.2447
    movss xmm10, [one]
    subss xmm10, xmm8
    mulss xmm10, xmm8
    mulss xmm10, [atanK]
    movss xmm11, xmm8
    mulss xmm11, [piQuarter]
    addss xmm10, xmm11
    ; ---- angle from the +z axis: |dx|>|dz| -> pi/2 - atan(u) (xmm9 = pi/2),
    ;      |dx|<=|dz| -> +atan(u) (xmm9 = 0).  M103: this branch used to do
    ;      base - atan for both and returned -atan(u) here, flipping x.
    comiss xmm9, xmm7               ; xmm7 is still 0 from the zero test above
    jne   .a_xbig_fin
    movss xmm11, xmm10              ; zbig: 0 + atan(u)
    jmp   .a_angle
.a_xbig_fin:
    movss xmm11, xmm9
    subss xmm11, xmm10              ; xbig: pi/2 - atan(u)
.a_angle:
    movss xmm10, xmm11
    ; ---- sign of dx
    movd  eax, xmm0
    test  eax, eax
    jns   .a_sign
    xorps xmm11, xmm11
    subss xmm11, xmm10
    movss xmm10, xmm11
.a_sign:
    ; ---- behind the player: mirror through pi. 5*pi/4 and -3*pi/4 are the
    ;      same direction, so the sign of a does not matter here.
    movd  eax, xmm1
    test  eax, eax
    jns   .a_out
    movss xmm11, [piF]
    subss xmm11, xmm10
    movss xmm10, xmm11
.a_out:
    movss xmm0, xmm10
    ret
.a_zero:
    xorps xmm0, xmm0
    ret

%macro ZBOX 9
    movss xmm0, [%1]
    movss [boxCX], xmm0
    movss xmm0, [%2]
    movss [boxCY], xmm0
    movss xmm0, [%3]
    movss [boxCZ], xmm0
    movss xmm0, [%4]
    movss [boxHX], xmm0
    movss xmm0, [%5]
    movss [boxHY], xmm0
    movss xmm0, [%6]
    movss [boxHZ], xmm0
    ; ---- M59: every zombie box is tinted by zTintR/G/B (1,1,1 = normal,
    ;      orange-red while burning in daylight)
    movss xmm0, [%7]
    mulss xmm0, [zTintR]
    movss [boxR], xmm0
    movss xmm0, [%8]
    mulss xmm0, [zTintG]
    movss [boxG], xmm0
    movss xmm0, [%9]
    mulss xmm0, [zTintB]
    movss [boxB], xmm0
    call draw_box
%endmacro

; RBOX: like ZBOX but with raw colours (M59 flames and smoke are not tinted)
%macro RBOX 9
    movss xmm0, [%1]
    movss [boxCX], xmm0
    movss xmm0, [%2]
    movss [boxCY], xmm0
    movss xmm0, [%3]
    movss [boxCZ], xmm0
    movss xmm0, [%4]
    movss [boxHX], xmm0
    movss xmm0, [%5]
    movss [boxHY], xmm0
    movss xmm0, [%6]
    movss [boxHZ], xmm0
    movss xmm0, [%7]
    movss [boxR], xmm0
    movss xmm0, [%8]
    movss [boxG], xmm0
    movss xmm0, [%9]
    movss [boxB], xmm0
    call draw_box
%endmacro

; ---------------------------------------------------------------------------
; draw_box - six shaded faces of the box described by boxCX/CY/CZ, boxHX/HY/HZ
;            and boxR/G/B. Textures must be off.
; ---------------------------------------------------------------------------
draw_box:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 64
    mov  ecx, GL_QUADS
    WINAPI glBegin

    SHADE top
    VERT -1, 1, -1
    VERT 1, 1, -1
    VERT 1, 1, 1
    VERT -1, 1, 1

    SHADE bottom
    VERT -1, -1, 1
    VERT 1, -1, 1
    VERT 1, -1, -1
    VERT -1, -1, -1

    SHADE front
    VERT -1, -1, 1
    VERT 1, -1, 1
    VERT 1, 1, 1
    VERT -1, 1, 1

    SHADE back
    VERT 1, -1, -1
    VERT -1, -1, -1
    VERT -1, 1, -1
    VERT 1, 1, -1

    SHADE right
    VERT 1, -1, 1
    VERT 1, -1, -1
    VERT 1, 1, -1
    VERT 1, 1, 1

    SHADE left
    VERT -1, -1, -1
    VERT -1, -1, 1
    VERT -1, 1, 1
    VERT -1, 1, -1

    WINAPI glEnd
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; zombie_burn_tick - XMM0 = dt. M54: zombies burn in daylight. While
;   dayFactor >= burnDay a shared timer runs; every burnEvery seconds each
;   zombie (type 1) loses 1 hp. One at 1 hp dies through mob_damage (kill
;   sound + counters + compaction; zombies drop nothing). At night the timer
;   resets and nobody burns.
; ---------------------------------------------------------------------------
zombie_burn_tick:
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 40
    movss xmm1, [dayFactor]
    comiss xmm1, [burnDay]
    jb   .zbt_night
    movss xmm1, [burnT]
    addss xmm1, xmm0
    movss [burnT], xmm1
    comiss xmm1, [burnEvery]
    jb   .zbt_out
    subss xmm1, [burnEvery]
    movss [burnT], xmm1
    ; ---- highest index first: a kill compacts the last mob into the hole,
    ;      and that last mob has already been visited
    mov  r12d, [mobCount]
    dec  r12d
.zbt_loop:
    test r12d, r12d
    js   .zbt_out
    lea  rdx, [mobType]
    cmp  dword [rdx + r12*4], 1
    je   .zbt_burnable
    cmp  dword [rdx + r12*4], MOB_SKELETON
    jne  .zbt_next
.zbt_burnable:
    ; M228: sky exposure - scan the column above the zombie's feet cell for
    ; any non-air, non-glass block; roofed zombies do not burn.
    lea  rdx, [mobX]
    movss xmm0, [rdx + r12*4]
    cvttss2si r13d, xmm0
    lea  rdx, [mobZ]
    movss xmm0, [rdx + r12*4]
    cvttss2si r14d, xmm0
    lea  rdx, [mobY]
    movss xmm0, [rdx + r12*4]
    cvttss2si r15d, xmm0
    inc  r15d
.zbt_sky:
    cmp  r15d, 64
    jge  .zbt_exposed
    mov  ecx, r13d
    mov  edx, r15d
    mov  r8d, r14d
    call world_get_block
    test eax, eax
    jz   .zbt_sky_next
    cmp  eax, 6                    ; leaves are treated as passable for skylight
    je   .zbt_sky_next
    cmp  eax, 8                    ; glass lets sunlight through
    je   .zbt_sky_next
    jmp  .zbt_blocked
.zbt_sky_next:
    inc  r15d
    jmp  .zbt_sky
.zbt_exposed:
    ; M227 (faithful 1.7.10): rain extinguishes burning zombies, now only
    ; when the zombie is actually exposed to the sky.
    cmp  dword [rainOn], 0
    jne  .zbt_next
    ; M226 (faithful 1.7.10): a zombie standing in water does not burn
    mov  ecx, r13d
    mov  r8d, r14d
    lea  rdx, [mobY]
    movss xmm0, [rdx + r12*4]
    cvttss2si edx, xmm0
    call world_get_block
    cmp  eax, 7
    je   .zbt_next
    lea  rdx, [mobHp]
    mov  eax, [rdx + r12*4]
    cmp  eax, 1
    jle  .zbt_kill
    dec  dword [rdx + r12*4]
    jmp  .zbt_next
.zbt_kill:
    ; ---- 1 hp left: a real kill path (see note above; zombie drop is 0).
    ;      A mob compacted into this slot came from the last index, above us,
    ;      so it was already visited: simply continue below the hole.
    mov  ecx, r12d
    call mob_damage
.zbt_next:
    dec  r12d
    jmp  .zbt_loop
.zbt_blocked:
    jmp  .zbt_next
.zbt_night:
    mov  dword [burnT], 0
.zbt_out:
    add  rsp, 40
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    ret

; ---------------------------------------------------------------------------
; creeper_explode - M123: detonate the creeper held in the pig scalars.
;   Every non-air, non-water block whose centre lies within 2.2 blocks of
;   (pigX,pigY,pigZ) becomes air, then the chunks are rebuilt once. The player
;   takes a fixed 8 points through the real player_hurt (armour still applies)
;   when within 4.0 blocks (3D feet distance). Grey debris uses the existing
;   particles_burst_at palette id 0 (grey) and the death wave is reused.
; ---------------------------------------------------------------------------
creeper_explode:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 88                    ; 48 + 88 = 136 -> rsp 0 (mod 16)
    movss xmm0, [pigX]
    movss [rsp+32], xmm0            ; centre x
    movss xmm0, [pigY]
    movss [rsp+36], xmm0            ; centre y
    movss xmm0, [pigZ]
    movss [rsp+40], xmm0            ; centre z
    ; ---- integer block ranges covering centre +-2.2 on each axis
    movss xmm0, [rsp+32]
    subss xmm0, [creeperR]
    call floorf_local
    mov  [rsp+44], eax              ; x0
    movss xmm0, [rsp+32]
    addss xmm0, [creeperR]
    call floorf_local
    mov  [rsp+48], eax              ; x1
    movss xmm0, [rsp+36]
    subss xmm0, [creeperR]
    call floorf_local
    mov  [rsp+52], eax              ; y0
    movss xmm0, [rsp+36]
    addss xmm0, [creeperR]
    call floorf_local
    mov  [rsp+56], eax              ; y1
    movss xmm0, [rsp+40]
    subss xmm0, [creeperR]
    call floorf_local
    mov  [rsp+60], eax              ; z0
    movss xmm0, [rsp+40]
    addss xmm0, [creeperR]
    call floorf_local
    mov  [rsp+64], eax              ; z1
    mov  r12d, [rsp+44]
.cx_x:
    cmp  r12d, [rsp+48]
    jg   .cx_done
    mov  r13d, [rsp+52]
.cx_y:
    cmp  r13d, [rsp+56]
    jg   .cx_next_x
    mov  r14d, [rsp+60]
.cx_z:
    cmp  r14d, [rsp+64]
    jg   .cx_next_y
    ; ---- distance^2 between the block centre and the creeper
    cvtsi2ss xmm0, r12d
    addss xmm0, [creeperHalf]
    subss xmm0, [rsp+32]
    mulss xmm0, xmm0
    cvtsi2ss xmm1, r13d
    addss xmm1, [creeperHalf]
    subss xmm1, [rsp+36]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    cvtsi2ss xmm2, r14d
    addss xmm2, [creeperHalf]
    subss xmm2, [rsp+40]
    mulss xmm2, xmm2
    addss xmm0, xmm2
    comiss xmm0, [creeperBlastR2]
    ja   .cx_next_z
    mov  ecx, r12d
    mov  edx, r13d
    mov  r8d, r14d
    call world_get_block
    test eax, eax
    jz   .cx_next_z                 ; air stays air
    cmp  eax, 7
    je   .cx_next_z                 ; water is never removed
    cmp  eax, 15
    jbe  .cx_clear
    cmp  eax, B_WOOL                ; sparse real-block set: 0..15, 23
    jne  .cx_next_z
.cx_clear:
    mov  ecx, r12d
    mov  edx, r13d
    mov  r8d, r14d
    xor  r9d, r9d
    call world_set_block
.cx_next_z:
    inc  r14d
    jmp  .cx_z
.cx_next_y:
    inc  r13d
    jmp  .cx_y
.cx_next_x:
    inc  r12d
    jmp  .cx_x
.cx_done:
    call world_rebuild
    ; ---- fixed 8 damage inside 4.0 blocks, through the real player_hurt path
    movss xmm0, [pX]
    subss xmm0, [rsp+32]
    mulss xmm0, xmm0
    movss xmm1, [pY]
    subss xmm1, [rsp+36]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    movss xmm2, [pZ]
    subss xmm2, [rsp+40]
    mulss xmm2, xmm2
    addss xmm0, xmm2
    comiss xmm0, [creeperHurtR2]
    ja   .cx_no_hurt
    mov  ecx, 8
    call player_hurt
.cx_no_hurt:
    ; ---- grey debris: three bursts, palette id 0 is grey (0..23 palette)
    movss xmm0, [rsp+32]
    movss xmm1, [rsp+36]
    addss xmm1, [creeperB1Y]
    movss xmm2, [rsp+40]
    xor  ecx, ecx
    call particles_burst_at
    movss xmm0, [rsp+32]
    addss xmm0, [creeperB2X]
    movss xmm1, [rsp+36]
    addss xmm1, [creeperB2Y]
    movss xmm2, [rsp+40]
    addss xmm2, [creeperB2Z]
    xor  ecx, ecx
    call particles_burst_at
    movss xmm0, [rsp+32]
    addss xmm0, [creeperB3X]
    movss xmm1, [rsp+36]
    addss xmm1, [creeperB3Y]
    movss xmm2, [rsp+40]
    addss xmm2, [creeperB3Z]
    xor  ecx, ecx
    call particles_burst_at
    ; ---- reuse an existing sound: id 5 = death wave (the long thump)
    mov  ecx, 5
    call play_sfx
    add  rsp, 88
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; skeleton_fire_arrow - M128: spawn one runtime arrow from the skeleton held
;   in the pig scalars.  Origin is the head, target the player's torso centre;
;   speed is 12 blocks/s, lifetime 3 s.  EAX = 1 when a free slot was filled.
;   Uses the first inactive slot; returns 0 when all 16 are in flight.
; ---------------------------------------------------------------------------
skeleton_fire_arrow:
    sub  rsp, 72                    ; entry 8 mod 16 -> 0 mod 16; home + locals
    xor  ecx, ecx
.sfa_find:
    cmp  ecx, ARROWS
    jge  .sfa_none
    lea  rdx, [arrowActive]
    cmp  dword [rdx + rcx*4], 0
    je   .sfa_free
    inc  ecx
    jmp  .sfa_find
.sfa_free:
    mov  [rsp+32], ecx              ; slot
    ; ---- origin = skeleton head
    mov  eax, [pigX]
    mov  [rsp+36], eax
    movss xmm0, [pigY]
    addss xmm0, [skelHeadAimY]
    movss [rsp+40], xmm0
    mov  eax, [pigZ]
    mov  [rsp+44], eax
    ; ---- direction to the player's torso (feet + 1.0)
    movss xmm0, [pX]
    subss xmm0, [rsp+36]
    movss xmm1, [pY]
    addss xmm1, [playerTorsoY]
    subss xmm1, [rsp+40]
    movss xmm2, [pZ]
    subss xmm2, [rsp+44]
    movss xmm3, xmm0
    mulss xmm3, xmm3
    movss xmm4, xmm1
    mulss xmm4, xmm4
    addss xmm3, xmm4
    movss xmm4, xmm2
    mulss xmm4, xmm4
    addss xmm3, xmm4
    sqrtss xmm3, xmm3
    comiss xmm3, [arrowMinLen]
    jb   .sfa_none
    movss xmm4, [arrowSpeed]
    divss xmm4, xmm3
    mulss xmm0, xmm4
    movss [rsp+48], xmm0            ; vx
    mulss xmm1, xmm4
    movss [rsp+52], xmm1            ; vy
    mulss xmm2, xmm4
    movss [rsp+56], xmm2            ; vz
    mov  ecx, [rsp+32]
    lea  rdx, [arrowX]
    movss xmm0, [rsp+36]
    movss [rdx + rcx*4], xmm0
    lea  rdx, [arrowY]
    movss xmm0, [rsp+40]
    movss [rdx + rcx*4], xmm0
    lea  rdx, [arrowZ]
    movss xmm0, [rsp+44]
    movss [rdx + rcx*4], xmm0
    lea  rdx, [arrowVX]
    movss xmm0, [rsp+48]
    movss [rdx + rcx*4], xmm0
    lea  rdx, [arrowVY]
    movss xmm0, [rsp+52]
    movss [rdx + rcx*4], xmm0
    lea  rdx, [arrowVZ]
    movss xmm0, [rsp+56]
    movss [rdx + rcx*4], xmm0
    lea  rdx, [arrowLife]
    mov  eax, [arrowLifeSpan]
    mov  [rdx + rcx*4], eax
    lea  rdx, [arrowActive]
    mov  dword [rdx + rcx*4], 1
    mov  eax, 1
    add  rsp, 72
    ret
.sfa_none:
    xor  eax, eax
    add  rsp, 72
    ret

; ---------------------------------------------------------------------------
; mob_arrow_clear - M128: zero every runtime arrow field (no saved state).
; ---------------------------------------------------------------------------
mob_arrow_clear:
    cld
    xor  eax, eax
    mov  ecx, ARROWS
    lea  rdi, [arrowX]
    rep  stosd
    mov  ecx, ARROWS
    lea  rdi, [arrowY]
    rep  stosd
    mov  ecx, ARROWS
    lea  rdi, [arrowZ]
    rep  stosd
    mov  ecx, ARROWS
    lea  rdi, [arrowVX]
    rep  stosd
    mov  ecx, ARROWS
    lea  rdi, [arrowVY]
    rep  stosd
    mov  ecx, ARROWS
    lea  rdi, [arrowVZ]
    rep  stosd
    mov  ecx, ARROWS
    lea  rdi, [arrowLife]
    rep  stosd
    mov  ecx, ARROWS
    lea  rdi, [arrowActive]
    rep  stosd
    ret

; ---------------------------------------------------------------------------
; mob_arrow_tick - M128: XMM0 = dt.  Advances active arrows in small substeps
;   (<=0.025 s so a 12 blocks/s arrow cannot tunnel through a one-block wall),
;   expires them after their lifetime, removes them on solid blocks, and calls
;   player_hurt(4) once when the tip comes within 0.65 blocks of the torso.
;   Inactive slots are skipped; no calls are made for them.
; ---------------------------------------------------------------------------
mob_arrow_tick:
    push rbx
    push r12
    push r13
    sub  rsp, 64                    ; 3 pushes leave rsp 0 mod 16; home + locals
    movss [rsp+32], xmm0            ; dt
    xor  r12d, r12d
.at_loop:
    cmp  r12d, ARROWS
    jge  .at_done
    lea  rdx, [arrowActive]
    cmp  dword [rdx + r12*4], 0
    je   .at_next
    lea  rdx, [arrowLife]
    movss xmm0, [rdx + r12*4]
    subss xmm0, [rsp+32]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    ja   .at_life_ok
    mov  dword [rdx + r12*4], 0
    lea  rdx, [arrowActive]
    mov  dword [rdx + r12*4], 0
    jmp  .at_next
.at_life_ok:
    movss [rdx + r12*4], xmm0
    movss xmm0, [rsp+32]
    movss [rsp+36], xmm0            ; remaining time
.at_sub:
    movss xmm0, [rsp+36]
    comiss xmm0, [arrowSubDt]
    jbe  .at_step_ok
    movss xmm0, [arrowSubDt]
.at_step_ok:
    movss [rsp+40], xmm0
    ; ---- nx = x + vx*step
    lea  rdx, [arrowX]
    movss xmm1, [rdx + r12*4]
    lea  rcx, [arrowVX]
    movss xmm2, [rcx + r12*4]
    mulss xmm2, xmm0
    addss xmm1, xmm2
    movss [rdx + r12*4], xmm1
    movss [rsp+44], xmm1
    ; ---- ny = y + vy*step
    lea  rdx, [arrowY]
    movss xmm1, [rdx + r12*4]
    lea  rcx, [arrowVY]
    movss xmm2, [rcx + r12*4]
    mulss xmm2, xmm0
    addss xmm1, xmm2
    movss [rdx + r12*4], xmm1
    movss [rsp+48], xmm1
    ; ---- nz = z + vz*step
    lea  rdx, [arrowZ]
    movss xmm1, [rdx + r12*4]
    lea  rcx, [arrowVZ]
    movss xmm2, [rcx + r12*4]
    mulss xmm2, xmm0
    addss xmm1, xmm2
    movss [rdx + r12*4], xmm1
    movss [rsp+52], xmm1
    ; ---- torso hit test: distance^2 to (pX, pY+1.0, pZ)
    movss xmm0, [rsp+44]
    subss xmm0, [pX]
    mulss xmm0, xmm0
    movss xmm1, [rsp+48]
    movss xmm2, [pY]
    addss xmm2, [playerTorsoY]
    subss xmm1, xmm2
    mulss xmm1, xmm1
    addss xmm0, xmm1
    movss xmm1, [rsp+52]
    subss xmm1, [pZ]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    comiss xmm0, [arrowHit2]
    ja   .at_not_hit
    ; ---- hit: remove first so a later tick/step cannot hurt again
    lea  rdx, [arrowActive]
    mov  dword [rdx + r12*4], 0
    mov  ecx, 4
    call player_hurt
    jmp  .at_next
.at_not_hit:
    movss xmm0, [rsp+44]
    movss xmm1, [rsp+48]
    movss xmm2, [rsp+52]
    call pig_solid_at
    test eax, eax
    jz   .at_advance
    lea  rdx, [arrowActive]
    mov  dword [rdx + r12*4], 0
    jmp  .at_next
.at_advance:
    movss xmm0, [rsp+36]
    subss xmm0, [rsp+40]
    movss [rsp+36], xmm0
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    ja   .at_sub
.at_next:
    inc  r12d
    jmp  .at_loop
.at_done:
    add  rsp, 64
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; mob_arrow_draw - M128: draw every active arrow as a small dark shaft through
;   the existing shaded 3D box path (same mode as RBOX).  Scans first and
;   returns before touching GL when no arrow is active.
; ---------------------------------------------------------------------------
mob_arrow_draw:
    xor  eax, eax
    lea  rdx, [arrowActive]
.ad_scan:
    cmp  eax, ARROWS
    jge  .ad_none
    cmp  dword [rdx + rax*4], 0
    jne  .ad_have
    inc  eax
    jmp  .ad_scan
.ad_none:
    ret
.ad_have:
    push r12
    sub  rsp, 32
    xor  r12d, r12d
.ad_loop:
    cmp  r12d, ARROWS
    jge  .ad_done
    lea  rdx, [arrowActive]
    cmp  dword [rdx + r12*4], 0
    je   .ad_next
    lea  rdx, [arrowX]
    movss xmm0, [rdx + r12*4]
    movss [boxCX], xmm0
    lea  rdx, [arrowY]
    movss xmm0, [rdx + r12*4]
    movss [boxCY], xmm0
    lea  rdx, [arrowZ]
    movss xmm0, [rdx + r12*4]
    movss [boxCZ], xmm0
    movss xmm0, [arrowHalfX]
    movss [boxHX], xmm0
    movss xmm0, [arrowHalfY]
    movss [boxHY], xmm0
    movss xmm0, [arrowHalfZ]
    movss [boxHZ], xmm0
    movss xmm0, [arrowR]
    movss [boxR], xmm0
    movss xmm0, [arrowG]
    movss [boxG], xmm0
    movss xmm0, [arrowB]
    movss [boxB], xmm0
    call draw_box
.ad_next:
    inc  r12d
    jmp  .ad_loop
.ad_done:
    add  rsp, 32
    pop  r12
    ret

; ---------------------------------------------------------------------------
; mob_remove_self - M123: ECX = mob index. Remove a mob without a drop and
;   compact the last entry into the hole (same layout mob_damage uses), then
;   count the kill. EAX = 1. Safe while pig_tick iterates: the caller must not
;   store its stale scalars and must re-visit the same index.
; ---------------------------------------------------------------------------
mob_remove_self:
    push rbx
    sub  rsp, 32
    mov  ebx, ecx
    dec  dword [mobCount]
    mov  eax, [mobCount]
    cmp  ebx, eax
    jge  .mrs_removed
    mov  ecx, eax                   ; source = last mob
    mov  edx, ebx                   ; destination = the hole
    call mob_copy
.mrs_removed:
    inc  dword [mobKilled]
    mov  eax, 1
    add  rsp, 32
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; mob_drop_item - ECX = mob type (0 pig, 1 zombie, 2 cow, 3 sheep) -> EAX =
;   the item id it leaves behind when killed (0 = nothing): pig -> porkchop
;   21, cow -> leather 20, sheep -> wool 23 (M105), zombie -> none. (M51)
; ---------------------------------------------------------------------------
mob_drop_item:
    mov  eax, ecx
    cmp  eax, 0
    je   .mdi_pig
    cmp  eax, 2
    je   .mdi_cow
    cmp  eax, 3                     ; M105: sheep drops wool (23)
    je   .mdi_sheep
    cmp  eax, MOB_SKELETON          ; M128: skeleton drops nothing
    je   .mdi_none
    cmp  eax, MOB_SPIDER            ; M133: spider drops nothing
    je   .mdi_none
    cmp  eax, MOB_CHICKEN           ; M136: chicken drops nothing
    je   .mdi_none
    xor  eax, eax
    ret
.mdi_none:
    xor  eax, eax
    ret
.mdi_pig:
    mov  eax, 21
    ret
.mdi_cow:
    mov  eax, 20
    ret
.mdi_sheep:
    mov  eax, B_WOOL
    ret

mob_damage:
    push rbx
    push r12
    sub  rsp, 40
    mov  ebx, ecx
    ; ---- M37: how hard the held thing hits (1 by default, 2 with the pick)
    call tool_punch_power
    mov  ecx, eax
    ; M216: vanilla-style critical hit: falling attack deals 1.5x (integer:
    ; d + floor(d/2), so pick 2->3, stone pick 3->4, fist 1->1).
    cmp  dword [mobCritArmed], 0
    je   .md_no_crit
    mov  dword [mobCritArmed], 0
    mov  eax, ecx
    shr  eax, 1
    add  ecx, eax
.md_no_crit:
    lea  rax, [mobHp]               ; the call may clobber rax
    sub  dword [rax + rbx*4], ecx
    inc  dword [mobHits]
    ; ---- M92: a hit (or kill) throws a 10-cube puff at the body centre,
    ;      coloured by mob type (16 pig / 17 zombie / 18 cow); the same pool as
    ;      the block-break debris.  The call clobbers rax, so mobHp is reloaded.
    lea  rax, [mobType]
    mov  ecx, [rax + rbx*4]
    add  ecx, 16
    lea  rdx, [mobX]
    movss xmm0, [rdx + rbx*4]
    lea  rdx, [mobY]
    movss xmm1, [rdx + rbx*4]
    addss xmm1, [puffLift]
    lea  rdx, [mobZ]
    movss xmm2, [rdx + rbx*4]
    call particles_burst_at
    lea  rax, [mobHp]               ; reload: the call clobbers rax
    cmp  dword [rax + rbx*4], 0
    jle  .md_kill
    ; ---- M101: a surviving pig/cow runs away from the player for a couple of
    ;      seconds (zombies are not frightened and keep hunting)
    lea  rax, [mobType]
    cmp  dword [rax + rbx*4], 1
    je   .md_noflee
    cmp  dword [rax + rbx*4], MOB_CREEPER
    je   .md_noflee
    cmp  dword [rax + rbx*4], MOB_SKELETON
    je   .md_noflee
    cmp  dword [rax + rbx*4], MOB_SPIDER
    je   .md_noflee
    lea  rax, [mobFlee]
    movss xmm0, [fleeTime]
    movss [rax + rbx*4], xmm0
.md_noflee:
    ; ---- M33: a landed swing has a sound now
    mov  ecx, 6
    call play_sfx
    ; ---- knockback: shove it 25% further out along the gap. No square root -
    ;      the mob is at most 3.5 blocks away, so a fraction of the delta already
    ;      points the right way.
    lea  rax, [mobX]
    movss xmm0, [rax + rbx*4]
    subss xmm0, [pX]
    mulss xmm0, [knockK]
    addss xmm0, [rax + rbx*4]
    movss [rax + rbx*4], xmm0
    lea  rax, [mobZ]
    movss xmm0, [rax + rbx*4]
    subss xmm0, [pZ]
    mulss xmm0, [knockK]
    addss xmm0, [rax + rbx*4]
    movss [rax + rbx*4], xmm0
    xor  eax, eax
    jmp  .md_out
.md_kill:
    mov  ecx, 5
    call play_sfx
    ; ---- M51: pigs drop porkchop (21), cows drop leather (20); do it before
    ;      the array is compacted so position and type are still the dead mob's
    lea  rax, [mobType]
    mov  ecx, [rax + rbx*4]
    call mob_drop_item
    test eax, eax
    jz   .md_nodrop
    lea  rdx, [mobX]
    movss xmm0, [rdx + rbx*4]
    lea  rdx, [mobY]
    movss xmm1, [rdx + rbx*4]
    lea  rdx, [mobZ]
    movss xmm2, [rdx + rbx*4]
    call item_spawn
.md_nodrop:
    dec  dword [mobCount]
    mov  r12d, [mobCount]
    cmp  ebx, r12d
    jge  .md_removed
    mov  edx, ebx                   ; destination = the hole
    mov  ecx, r12d                  ; source = the last mob
    call mob_copy
.md_removed:
    inc  dword [mobKilled]
    mov  eax, 1
.md_out:
    add  rsp, 40
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; mob_hit_scan - the player swings at whatever is in front. No pitch aim: a mob
;   within punchReach, inside a ~38 degree horizontal cone and at roughly eye
;   height gets punched; the nearest one wins. EAX = 1 when something was hit.
; ---------------------------------------------------------------------------
mob_hit_scan:
    push rbx
    push r12
    sub  rsp, 40
    ; ---- horizontal forward, the same sign convention as the camera and ray_hit
    movss xmm0, [pYaw]
    call sinf
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss [rsp+0], xmm1             ; fx
    movss xmm0, [pYaw]
    call cosf
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss [rsp+4], xmm1             ; fz
    mov  dword [rsp+8], -1          ; best index
    movss xmm5, [bigF]
    xor  r12d, r12d
.mh_loop:
    cmp  r12d, [mobCount]
    jge  .mh_pick
    lea  rax, [mobX]
    movss xmm0, [rax + r12*4]
    subss xmm0, [pEyeX]             ; dx
    lea  rax, [mobZ]
    movss xmm1, [rax + r12*4]
    subss xmm1, [pEyeZ]             ; dz
    movss xmm2, xmm0
    mulss xmm2, xmm2
    movss xmm3, xmm1
    mulss xmm3, xmm3
    addss xmm2, xmm3                ; distance squared
    comiss xmm2, [punchReach2]
    ja   .mh_next
    mulss xmm0, [rsp+0]
    mulss xmm1, [rsp+4]
    addss xmm0, xmm1                ; dot(fwd, dir), unnormalised
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jbe  .mh_next                   ; behind the player
    mulss xmm0, xmm0
    movss xmm3, xmm2
    mulss xmm3, [punchCos2]
    comiss xmm0, xmm3
    jb   .mh_next                   ; outside the cone
    ; ---- vertical band: the mob's chest has to be near eye height
    lea  rax, [mobY]
    movss xmm0, [rax + r12*4]
    addss xmm0, [punchMidY]
    subss xmm0, [pEyeY]
    comiss xmm0, [punchHigh]
    ja   .mh_next
    comiss xmm0, [punchLow]
    jb   .mh_next
    comiss xmm2, xmm5
    jae  .mh_next
    movss xmm5, xmm2
    mov  [rsp+8], r12d
.mh_next:
    inc  r12d
    jmp  .mh_loop
.mh_pick:
    mov  ecx, [rsp+8]
    test ecx, ecx
    js   .mh_none
    ; M216: arm critical only for a real falling melee hit (not on ground,
    ; not in water, downward velocity pVY<0). mob_damage consumes the flag.
    mov  dword [mobCritArmed], 0
    cmp  dword [pOnGround], 0
    jne  .mh_no_crit
    cmp  dword [inWater], 0
    jne  .mh_no_crit
    xorps xmm0, xmm0
    movss xmm1, [pVY]
    comiss xmm1, xmm0
    jae  .mh_no_crit
    mov  dword [mobCritArmed], 1
.mh_no_crit:
    call mob_damage
    ; M221 (faithful 1.7.10): a landed melee attack adds 0.1 exhaustion
    movss xmm0, [pExhaust]
    addss xmm0, [attackExh]
    movss [pExhaust], xmm0
    mov  eax, 1
    jmp  .mh_out
.mh_none:
    xor  eax, eax
.mh_out:
    add  rsp, 40
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; mob_place_front - ECX = mob index. Puts that mob 1.5 blocks in front of the eye,
;                   at the player's feet. Probe support: an aim test needs a
;                   target where the camera is actually looking.
; ---------------------------------------------------------------------------
mob_place_front:
    push rbx
    sub  rsp, 32
    mov  ebx, ecx
    movss xmm0, [pYaw]
    call sinf
    xorps xmm1, xmm1
    subss xmm1, xmm0
    mulss xmm1, [placeDist]
    addss xmm1, [pX]
    lea  rax, [mobX]
    movss [rax + rbx*4], xmm1
    movss xmm0, [pYaw]
    call cosf
    xorps xmm1, xmm1
    subss xmm1, xmm0
    mulss xmm1, [placeDist]
    addss xmm1, [pZ]
    lea  rax, [mobZ]
    movss [rax + rbx*4], xmm1
    lea  rax, [mobY]
    movss xmm0, [pY]
    movss [rax + rbx*4], xmm0
    add  rsp, 32
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; zombie_draw_one - a humanoid: two stiff legs, a torso, two arms held out in
;                   front and a head. Six boxes through the same drawer as the
;                   pig; the silhouette and the colours are the whole difference.
; ---------------------------------------------------------------------------
zombie_draw_one:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 128

    WINAPI glPushMatrix
    movss xmm0, [pigX]
    movss xmm1, [pigY]
    movss xmm2, [pigZ]
    WINAPI glTranslatef
    ; ---- minus yaw, like the pig and the peer: the model is built facing +Z
    movss xmm0, [pigYaw]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss xmm0, xmm1
    mulss xmm0, [rad2deg]
    xorps xmm1, xmm1
    movss xmm2, [one]
    movss xmm3, [zero]
    WINAPI glRotatef

    ; ---- legs (no swing: a zombie shuffles)
    ZBOX zombieLegX, zombieLegY, zeroF, zombieLegS, zombieLegH, zombieLegS, zombiePantR, zombiePantG, zombiePantB
    ZBOX zombieLegNegX, zombieLegY, zeroF, zombieLegS, zombieLegH, zombieLegS, zombiePantR, zombiePantG, zombiePantB

    ; ---- torso
    ZBOX zeroF, zombieBodyY, zeroF, zombieBodyHX, zombieBodyHY, zombieBodyHZ, zombieShirtR, zombieShirtG, zombieShirtB

    ; ---- arms, straight out in front at chest height
    ZBOX zombieArmX, zombieArmY, zombieArmZ, zombieArmHX, zombieArmHY, zombieArmHZ, zombieR, zombieG, zombieB
    ZBOX zombieArmNegX, zombieArmY, zombieArmZ, zombieArmHX, zombieArmHY, zombieArmHZ, zombieR, zombieG, zombieB

    ; ---- head
    ZBOX zeroF, zombieHeadY, zeroF, zombieHeadS, zombieHeadS, zombieHeadS, zombieR, zombieG, zombieB

    ; ---- M59: a zombie burning in daylight carries three flame cubes over its
    ;      head and a dark smoke cube above them (raw colours, not tinted)
    cmp  dword [zBurning], 0
    je   .zd_no_flames
    RBOX flameX1, flameY1, flameZ1, flameHX1, flameHY1, flameHZ1, flameR1, flameG1, flameB1
    RBOX flameX2, flameY2, flameZ2, flameHX2, flameHY2, flameHZ2, flameR2, flameG2, flameB2
    RBOX flameX3, flameY3, flameZ3, flameHX3, flameHY3, flameHZ3, flameR3, flameG3, flameB3
    RBOX smokeX, smokeY, smokeZ, smokeH, smokeH, smokeH, smokeR, smokeG, smokeB
.zd_no_flames:

    WINAPI glPopMatrix
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; creeper_draw_one - M123: green long vertical body, four short legs and a
;   black face box. Same box drawer/rotation as pig_draw_one (model front +Z
;   follows the heading), raw colours so no zombie daylight tint applies.
; ---------------------------------------------------------------------------
creeper_draw_one:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 128
    WINAPI glPushMatrix
    movss xmm0, [pigX]
    movss xmm1, [pigY]
    movss xmm2, [pigZ]
    WINAPI glTranslatef
    movss xmm0, [pigYaw]
    mulss xmm0, [rad2deg]
    xorps xmm1, xmm1
    movss xmm2, [one]
    movss xmm3, [zero]
    WINAPI glRotatef
    ; ---- four short legs
    RBOX crLegX,  crLegY, crLegZ,  crLegHX, crLegHY, crLegHZ, crLegR, crLegG, crLegB
    RBOX crLegX,  crLegY, crLegNZ, crLegHX, crLegHY, crLegHZ, crLegR, crLegG, crLegB
    RBOX crLegNX, crLegY, crLegZ,  crLegHX, crLegHY, crLegHZ, crLegR, crLegG, crLegB
    RBOX crLegNX, crLegY, crLegNZ, crLegHX, crLegHY, crLegHZ, crLegR, crLegG, crLegB
    ; ---- long green body
    RBOX zeroF, crBodyY, zeroF, crBodyHX, crBodyHY, crBodyHZ, crBodyR, crBodyG, crBodyB
    ; ---- green head and black face box on the front (+z)
    RBOX zeroF, crHeadY, zeroF, crHeadH, crHeadH, crHeadH, crHeadR, crHeadG, crHeadB
    RBOX zeroF, crFaceY, crFaceZ, crFaceHX, crFaceHY, crFaceHZ, crFaceR, crFaceG, crFaceB
    WINAPI glPopMatrix
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; skeleton_draw_one - M128: tall, thin, grey-white skeleton: narrow legs,
;   ribby torso, long thin arms and a pale skull with two deep dark eye
;   sockets.  Raw boxes (no zombie daylight tint), same +yaw convention as the
;   pig/creeper so the photo helper's mobYaw=pYaw faces the camera.
; ---------------------------------------------------------------------------
skeleton_draw_one:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 128
    WINAPI glPushMatrix
    movss xmm0, [pigX]
    movss xmm1, [pigY]
    movss xmm2, [pigZ]
    WINAPI glTranslatef
    movss xmm0, [pigYaw]
    mulss xmm0, [rad2deg]
    xorps xmm1, xmm1
    movss xmm2, [one]
    movss xmm3, [zero]
    WINAPI glRotatef
    ; ---- two thin legs
    RBOX skLegX,  skLegY, zeroF, skLegHX, skLegHY, skLegHZ, skLegR, skLegG, skLegB
    RBOX skLegNX, skLegY, zeroF, skLegHX, skLegHY, skLegHZ, skLegR, skLegG, skLegB
    ; ---- narrow torso / spine
    RBOX zeroF, skTorsoY, zeroF, skTorsoHX, skTorsoHY, skTorsoHZ, skTorsoR, skTorsoG, skTorsoB
    ; ---- long thin arms hanging at the sides
    RBOX skArmX,  skArmY, skArmZ, skArmHX, skArmHY, skArmHZ, skArmR, skArmG, skArmB
    RBOX skArmNX, skArmY, skArmZ, skArmHX, skArmHY, skArmHZ, skArmR, skArmG, skArmB
    ; ---- pale skull
    RBOX zeroF, skHeadY, zeroF, skHeadSX, skHeadSY, skHeadSZ, skHeadR, skHeadG, skHeadB
    ; ---- deep dark eye sockets on the +z face (the camera-facing side)
    RBOX skEyeX,  skEyeY, skEyeZ, skEyeHX, skEyeHY, skEyeHZ, skEyeR, skEyeG, skEyeB
    RBOX skEyeNX, skEyeY, skEyeZ, skEyeHX, skEyeHY, skEyeHZ, skEyeR, skEyeG, skEyeB
    ; ---- dark mouth slit under the sockets
    RBOX zeroF, skMouthY, skEyeZ, skMouthHX, skMouthHY, skEyeHZ, skEyeR, skEyeG, skEyeB
    WINAPI glPopMatrix
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; spider_draw_one - M133: low, wide, charcoal-grey spider: a flat dark body,
;   eight RBOX legs (four per side) and two glowing red eyes on the +z face.
;   Raw colours, same yaw convention as the pig/creeper/skeleton models.
; ---------------------------------------------------------------------------
spider_draw_one:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 128
    WINAPI glPushMatrix
    movss xmm0, [pigX]
    movss xmm1, [pigY]
    movss xmm2, [pigZ]
    WINAPI glTranslatef
    movss xmm0, [pigYaw]
    mulss xmm0, [rad2deg]
    xorps xmm1, xmm1
    movss xmm2, [one]
    movss xmm3, [zero]
    WINAPI glRotatef
    ; ---- eight legs: four per side, each a horizontal femur plus a vertical
    ;      shin at its own tip x (fan reads clearly from the front too)
    RBOX spFemX1, spFemY1, spFemZ1, spFemHX1, spFemHY, spFemHZ, spLegR, spLegG, spLegB
    RBOX spFemX2, spFemY2, spFemZ2, spFemHX2, spFemHY, spFemHZ, spLegR, spLegG, spLegB
    RBOX spFemX3, spFemY3, spFemZ3, spFemHX3, spFemHY, spFemHZ, spLegR, spLegG, spLegB
    RBOX spFemX4, spFemY4, spFemZ4, spFemHX4, spFemHY, spFemHZ, spLegR, spLegG, spLegB
    RBOX spFemNX1, spFemY1, spFemZ1, spFemHX1, spFemHY, spFemHZ, spLegR, spLegG, spLegB
    RBOX spFemNX2, spFemY2, spFemZ2, spFemHX2, spFemHY, spFemHZ, spLegR, spLegG, spLegB
    RBOX spFemNX3, spFemY3, spFemZ3, spFemHX3, spFemHY, spFemHZ, spLegR, spLegG, spLegB
    RBOX spFemNX4, spFemY4, spFemZ4, spFemHX4, spFemHY, spFemHZ, spLegR, spLegG, spLegB
    RBOX spTibX1, spTibY1, spTibZ1, spTibHX, spTibHY1, spTibHZ, spLegR, spLegG, spLegB
    RBOX spTibX2, spTibY2, spTibZ2, spTibHX, spTibHY2, spTibHZ, spLegR, spLegG, spLegB
    RBOX spTibX3, spTibY3, spTibZ3, spTibHX, spTibHY3, spTibHZ, spLegR, spLegG, spLegB
    RBOX spTibX4, spTibY4, spTibZ4, spTibHX, spTibHY4, spTibHZ, spLegR, spLegG, spLegB
    RBOX spTibNX1, spTibY1, spTibZ1, spTibHX, spTibHY1, spTibHZ, spLegR, spLegG, spLegB
    RBOX spTibNX2, spTibY2, spTibZ2, spTibHX, spTibHY2, spTibHZ, spLegR, spLegG, spLegB
    RBOX spTibNX3, spTibY3, spTibZ3, spTibHX, spTibHY3, spTibHZ, spLegR, spLegG, spLegB
    RBOX spTibNX4, spTibY4, spTibZ4, spTibHX, spTibHY4, spTibHZ, spLegR, spLegG, spLegB
    ; ---- low wide abdomen and front body
    RBOX zeroF, spBodyY, spBodyZ, spBodyHX, spBodyHY, spBodyHZ, spBodyR, spBodyG, spBodyB
    RBOX zeroF, spHeadY, spHeadZ, spHeadHX, spHeadHY, spHeadHZ, spHeadR, spHeadG, spHeadB
    ; ---- two red eyes on the front (+z) face
    RBOX spEyeX, spEyeY, spEyeZ, spEyeHX, spEyeHY, spEyeHZ, spEyeR, spEyeG, spEyeB
    RBOX spEyeNX, spEyeY, spEyeZ, spEyeHX, spEyeHY, spEyeHZ, spEyeR, spEyeG, spEyeB
    WINAPI glPopMatrix
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; chicken_draw_one - M136: small white/cream chicken built from raw RBOX
;   boxes: round low body, two pale wings, cream head and tail, red comb and
;   wattle, yellow beak with dark eyes, and two thin yellow legs with feet.
;   Raw colours, same yaw convention as the pig/creeper/skeleton models.
; ---------------------------------------------------------------------------
chicken_draw_one:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 128
    WINAPI glPushMatrix
    movss xmm0, [pigX]
    movss xmm1, [pigY]
    movss xmm2, [pigZ]
    WINAPI glTranslatef
    movss xmm0, [pigYaw]
    mulss xmm0, [rad2deg]
    xorps xmm1, xmm1
    movss xmm2, [one]
    movss xmm3, [zero]
    WINAPI glRotatef
    ; ---- two thin yellow legs, each with a small forward foot
    RBOX ckLegX,  ckLegY, ckLegZ, ckLegHX, ckLegHY, ckLegHZ, ckLegR, ckLegG, ckLegB
    RBOX ckLegNX, ckLegY, ckLegZ, ckLegHX, ckLegHY, ckLegHZ, ckLegR, ckLegG, ckLegB
    RBOX ckLegX,  ckFootY, ckFootZ, ckFootHX, ckFootHY, ckFootHZ, ckLegR, ckLegG, ckLegB
    RBOX ckLegNX, ckFootY, ckFootZ, ckFootHX, ckFootHY, ckFootHZ, ckLegR, ckLegG, ckLegB
    ; ---- short round cream body, white wings on both flanks and a small tail
    RBOX zeroF, ckBodyY, zeroF, ckBodyHX, ckBodyHY, ckBodyHZ, ckBodyR, ckBodyG, ckBodyB
    RBOX ckWingX, ckWingY, ckWingZ, ckWingHX, ckWingHY, ckWingHZ, ckWingR, ckWingG, ckWingB
    RBOX ckWingNX, ckWingY, ckWingZ, ckWingHX, ckWingHY, ckWingHZ, ckWingR, ckWingG, ckWingB
    RBOX zeroF, ckTailY, ckTailZ, ckTailHX, ckTailHY, ckTailHZ, ckWingR, ckWingG, ckWingB
    RBOX zeroF, ckTail2Y, ckTail2Z, ckTail2HX, ckTail2HY, ckTail2HZ, ckWingR, ckWingG, ckWingB
    ; ---- cream head with a pale neck joining body and head
    RBOX zeroF, ckNeckY, ckNeckZ, ckNeckHX, ckNeckHY, ckNeckHZ, ckBodyR, ckBodyG, ckBodyB
    RBOX zeroF, ckHeadY, ckHeadZ, ckHeadH, ckHeadH, ckHeadH, ckHeadR, ckHeadG, ckHeadB
    ; ---- red comb: three bumps on top of the head, plus the red wattle
    RBOX zeroF, ckCombY, ckCombZ1, ckCombHX, ckCombHY, ckCombHZ, ckRedR, ckRedG, ckRedB
    RBOX zeroF, ckCombY, ckCombZ2, ckCombHX, ckCombHY, ckCombHZ, ckRedR, ckRedG, ckRedB
    RBOX zeroF, ckCombY, ckCombZ3, ckCombHX, ckCombHY, ckCombHZ, ckRedR, ckRedG, ckRedB
    RBOX zeroF, ckWattY, ckWattZ, ckWattHX, ckWattHY, ckWattHZ, ckRedR, ckRedG, ckRedB
    ; ---- yellow beak pointing +z and two dark eyes on the +z face
    RBOX zeroF, ckBeakY, ckBeakZ, ckBeakHX, ckBeakHY, ckBeakHZ, ckBeakR, ckBeakG, ckBeakB
    RBOX ckEyeX,  ckEyeY, ckEyeZ, ckEyeHX, ckEyeHY, ckEyeHZ, ckEyeR, ckEyeG, ckEyeB
    RBOX ckEyeNX, ckEyeY, ckEyeZ, ckEyeHX, ckEyeHY, ckEyeHZ, ckEyeR, ckEyeG, ckEyeB
    WINAPI glPopMatrix
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; pig_draw - body, head and legs at the pig's current position
; ---------------------------------------------------------------------------
pig_draw:
    push rbx
    push r12
    push r13
    sub  rsp, 32
    xor  r13d, r13d
.pd_mob:
    cmp  r13d, [mobCount]
    jge  .pd_done
    mov  ecx, r13d
    call mob_load
    cmp  dword [pigType], MOB_CREEPER
    je   .pd_creeper
    cmp  dword [pigType], MOB_SKELETON
    je   .pd_skeleton
    cmp  dword [pigType], MOB_SPIDER
    je   .pd_spider
    cmp  dword [pigType], MOB_CHICKEN
    je   .pd_chicken
    cmp  dword [pigType], 1
    je   .pd_zombie
    cmp  dword [pigType], 2
    je   .pd_cow
    cmp  dword [pigType], 3
    je   .pd_sheep
    call pig_draw_one
    jmp  .pd_stored
.pd_creeper:
    ; ---- M123: green long body, four short legs, black face box
    call creeper_draw_one
    jmp  .pd_stored
.pd_skeleton:
    ; ---- M128: tall thin grey-white skeleton with deep dark eye sockets
    call skeleton_draw_one
    jmp  .pd_stored
.pd_spider:
    ; ---- M133: low wide charcoal spider with eight legs and red eyes
    call spider_draw_one
    jmp  .pd_stored
.pd_chicken:
    ; ---- M136: small white/cream chicken with red comb and yellow beak
    call chicken_draw_one
    jmp  .pd_stored
.pd_cow:
    ; ---- M46 cow: brown body with white patches. Swap the colour triple, draw
    ;      with the shared pig renderer, restore.
    movss xmm0, [pigR]
    movss [cowSaveR], xmm0
    movss xmm0, [pigG]
    movss [cowSaveG], xmm0
    movss xmm0, [pigB]
    movss [cowSaveB], xmm0
    movss xmm0, [cowR]
    movss [pigR], xmm0
    movss xmm0, [cowG]
    movss [pigG], xmm0
    movss xmm0, [cowB]
    movss [pigB], xmm0
    call pig_draw_one
    movss xmm0, [cowSaveR]
    movss [pigR], xmm0
    movss xmm0, [cowSaveG]
    movss [pigG], xmm0
    movss xmm0, [cowSaveB]
    movss [pigB], xmm0
    jmp  .pd_stored
.pd_sheep:
    ; ---- M105 sheep: cream wool body with a darker face box, drawn through
    ;      pig_draw_one after swapping the shared body colour triple.
    movss xmm0, [pigR]
    movss [cowSaveR], xmm0
    movss xmm0, [pigG]
    movss [cowSaveG], xmm0
    movss xmm0, [pigB]
    movss [cowSaveB], xmm0
    movss xmm0, [sheepR]
    movss [pigR], xmm0
    movss xmm0, [sheepG]
    movss [pigG], xmm0
    movss xmm0, [sheepB]
    movss [pigB], xmm0
    call pig_draw_one
    movss xmm0, [cowSaveR]
    movss [pigR], xmm0
    movss xmm0, [cowSaveG]
    movss [pigG], xmm0
    movss xmm0, [cowSaveB]
    movss [pigB], xmm0
    jmp  .pd_stored
.pd_zombie:
    ; ---- M59: daylight burn look: orange-red tint plus flame cubes; at night
    ;      (or in shade) the neutral tint (1,1,1) keeps the classic green look
    mov  dword [zBurning], 0
    movss xmm0, [dayFactor]
    comiss xmm0, [burnDay]
    jb   .pd_z_plain
    mov  dword [zBurning], 1
    movss xmm0, [zTintHotR]
    movss [zTintR], xmm0
    movss xmm0, [zTintHotG]
    movss [zTintG], xmm0
    movss xmm0, [zTintHotB]
    movss [zTintB], xmm0
    jmp  .pd_z_draw
.pd_z_plain:
    movss xmm0, [one]
    movss [zTintR], xmm0
    movss [zTintG], xmm0
    movss [zTintB], xmm0
.pd_z_draw:
    call zombie_draw_one
    mov  dword [zBurning], 0
    movss xmm0, [one]
    movss [zTintR], xmm0
    movss [zTintG], xmm0
    movss [zTintB], xmm0
.pd_stored:
    mov  ecx, r13d
    call mob_store
    inc  r13d
    jmp  .pd_mob
.pd_done:
    add  rsp, 32
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; pig_draw_one - one mob's boxes (already swapped into the scalars)
; ---------------------------------------------------------------------------
pig_draw_one:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 96

    WINAPI glPushMatrix
    movss xmm0, [pigX]
    movss xmm1, [pigY]
    movss xmm2, [pigZ]
    WINAPI glTranslatef
    movss xmm0, [pigYaw]
    mulss xmm0, [rad2deg]
    xorps xmm1, xmm1
    movss xmm2, [one]
    movss xmm3, [zero]
    WINAPI glRotatef

    ; ---- body
    movss xmm0, [pigW]
    movss [boxHX], xmm0
    movss xmm0, [pigH]
    movss [boxHY], xmm0
    movss xmm0, [pigL]
    movss [boxHZ], xmm0
    xorps xmm0, xmm0
    movss [boxCX], xmm0
    movss [boxCZ], xmm0
    movss xmm0, [pigBodyY]
    movss [boxCY], xmm0
    movss xmm0, [pigR]
    movss [boxR], xmm0
    movss xmm0, [pigG]
    movss [boxG], xmm0
    movss xmm0, [pigB]
    movss [boxB], xmm0
    call draw_box

    ; ---- M105 sheep: lighter fluffy coat box around the body
    cmp  dword [pigType], 3
    jne  .no_sheep_coat
    movss xmm0, [sheepCoatHX]
    movss [boxHX], xmm0
    movss xmm0, [sheepCoatHY]
    movss [boxHY], xmm0
    movss xmm0, [sheepCoatHZ]
    movss [boxHZ], xmm0
    xorps xmm0, xmm0
    movss [boxCX], xmm0
    movss [boxCZ], xmm0
    movss xmm0, [pigBodyY]
    movss [boxCY], xmm0
    movss xmm0, [sheepWoolR]
    movss [boxR], xmm0
    movss xmm0, [sheepWoolG]
    movss [boxG], xmm0
    movss xmm0, [sheepWoolB]
    movss [boxB], xmm0
    call draw_box
    movss xmm0, [pigR]
    movss [boxR], xmm0
    movss xmm0, [pigG]
    movss [boxG], xmm0
    movss xmm0, [pigB]
    movss [boxB], xmm0
.no_sheep_coat:

    ; ---- M46: cows get a white flank slab and a white top patch
    cmp  dword [pigType], 2
    jne  .no_cow_patch
    movss xmm0, [cowFlankX]
    movss [boxHX], xmm0
    movss xmm0, [cowFlankY]
    movss [boxHY], xmm0
    movss xmm0, [cowFlankZ]
    movss [boxHZ], xmm0
    movss xmm0, [cowFlankCX]
    movss [boxCX], xmm0
    xorps xmm0, xmm0
    movss [boxCZ], xmm0
    movss xmm0, [pigBodyY]
    movss [boxCY], xmm0
    movss xmm0, [cowWR]
    movss [boxR], xmm0
    movss xmm0, [cowWG]
    movss [boxG], xmm0
    movss xmm0, [cowWB]
    movss [boxB], xmm0
    call draw_box
    movss xmm0, [cowTopX]
    movss [boxHX], xmm0
    movss xmm0, [cowTopY]
    movss [boxHY], xmm0
    movss xmm0, [cowTopZ]
    movss [boxHZ], xmm0
    movss xmm0, [cowTopCX]
    movss [boxCX], xmm0
    movss xmm0, [cowTopCZ]
    movss [boxCZ], xmm0
    movss xmm0, [pigBodyY]
    addss xmm0, [cowTopY]
    addss xmm0, [pigH]
    movss [boxCY], xmm0
    call draw_box
    ; restore the body colour for the head/legs/snout below
    movss xmm0, [pigR]
    movss [boxR], xmm0
    movss xmm0, [pigG]
    movss [boxG], xmm0
    movss xmm0, [pigB]
    movss [boxB], xmm0
.no_cow_patch:

    ; ---- head, pushed towards +z (the pig faces its heading)
    movss xmm0, [pigHeadS]
    movss [boxHX], xmm0
    movss [boxHY], xmm0
    movss [boxHZ], xmm0
    xorps xmm0, xmm0
    movss [boxCX], xmm0
    movss xmm0, [pigSnoutZ]
    movss [boxCZ], xmm0
    movss xmm0, [pigBodyY]
    addss xmm0, [pigHeadY]
    movss [boxCY], xmm0
    call draw_box

    ; ---- four legs
    ; leg swing: pigLegPhase was accumulated in pig_tick and then never used,
    ; so the legs stayed nailed in place. Front pair forward, back pair back.
    movss xmm0, [pigLegPhase]
    call sinf
    mulss xmm0, [legSwing]
    movss [legOff], xmm0
    mov  dword [legI], 0
.leg_loop:
    mov  eax, [legI]
    and  eax, 1
    jz   .lx_neg
    movss xmm0, [pigLegX]
    jmp  .lx_done
.lx_neg:
    movss xmm0, [pigLegX]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss xmm0, xmm1
.lx_done:
    movss [boxCX], xmm0
    mov  eax, [legI]
    shr  eax, 1
    and  eax, 1
    jz   .lz_neg
    movss xmm0, [pigLegZ]
    jmp  .lz_done
.lz_neg:
    movss xmm0, [pigLegZ]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss xmm0, xmm1
.lz_done:
    ; ---- swing the leg along z
    mov  edx, [legI]
    shr  edx, 1
    and  edx, 1
    test edx, edx
    jz   .lz_sw_back
    addss xmm0, [legOff]
    jmp  .lz_swung
.lz_sw_back:
    subss xmm0, [legOff]
.lz_swung:
    movss [boxCZ], xmm0
    movss xmm0, [pigLegS]
    movss [boxHX], xmm0
    movss [boxHZ], xmm0
    movss xmm0, [pigLegH]
    movss [boxHY], xmm0
    movss xmm0, [pigLegH]
    movss [boxCY], xmm0
    ; darker than the body
    movss xmm0, [pigR]
    mulss xmm0, [legShade]
    movss [boxR], xmm0
    movss xmm0, [pigG]
    mulss xmm0, [legShade]
    movss [boxG], xmm0
    movss xmm0, [pigB]
    mulss xmm0, [legShade]
    movss [boxB], xmm0
    call draw_box
    ; restore body colours
    movss xmm0, [pigR]
    movss [boxR], xmm0
    movss xmm0, [pigG]
    movss [boxG], xmm0
    movss xmm0, [pigB]
    movss [boxB], xmm0
    inc  dword [legI]
    cmp  dword [legI], 4
    jl   .leg_loop

    ; ---- snout: a small darker box on the front of the head
    movss xmm0, [pigSnoutS]
    movss [boxHX], xmm0
    movss [boxHY], xmm0
    movss xmm0, [pigSnoutS]
    mulss xmm0, [snoutDepth]
    movss [boxHZ], xmm0
    xorps xmm0, xmm0
    movss [boxCX], xmm0
    movss xmm0, [pigSnoutZ]
    addss xmm0, [pigHeadS]
    movss [boxCZ], xmm0
    movss xmm0, [pigBodyY]
    addss xmm0, [pigHeadY]
    subss xmm0, [pigSnoutDrop]
    movss [boxCY], xmm0
    movss xmm0, [pigR]
    mulss xmm0, [snoutShade]
    movss [boxR], xmm0
    movss xmm0, [pigG]
    mulss xmm0, [snoutShade]
    movss [boxG], xmm0
    movss xmm0, [pigB]
    mulss xmm0, [snoutShade]
    movss [boxB], xmm0
    call draw_box
    movss xmm0, [pigR]
    movss [boxR], xmm0
    movss xmm0, [pigG]
    movss [boxG], xmm0
    movss xmm0, [pigB]
    movss [boxB], xmm0

    ; ---- M105 sheep: dark face box on the front of the head
    cmp  dword [pigType], 3
    jne  .no_sheep_face
    movss xmm0, [sheepFaceHX]
    movss [boxHX], xmm0
    movss xmm0, [sheepFaceHY]
    movss [boxHY], xmm0
    movss xmm0, [sheepFaceHZ]
    movss [boxHZ], xmm0
    xorps xmm0, xmm0
    movss [boxCX], xmm0
    movss xmm0, [sheepFaceCZ]
    movss [boxCZ], xmm0
    movss xmm0, [pigBodyY]
    addss xmm0, [pigHeadY]
    movss [boxCY], xmm0
    movss xmm0, [sheepFaceR]
    movss [boxR], xmm0
    movss xmm0, [sheepFaceG]
    movss [boxG], xmm0
    movss xmm0, [sheepFaceB]
    movss [boxB], xmm0
    call draw_box
    movss xmm0, [pigR]
    movss [boxR], xmm0
    movss xmm0, [pigG]
    movss [boxG], xmm0
    movss xmm0, [pigB]
    movss [boxB], xmm0
.no_sheep_face:

    WINAPI glPopMatrix
    mov  rsp, rbp
    pop  rbp
    ret


; ---------------------------------------------------------------------------
; Dropped items: a broken block pops out as a small spinning cube that falls,
; lands, and is collected when the player walks within reach. Six parallel
; arrays of ITEMS entries; itemT == 0 means the slot is free.
; ---------------------------------------------------------------------------

; ---------------------------------------------------------------------------
; item_spawn - EAX = block type, XMM0/1/2 = x/y/z. Default pickup delay 0.
; item_spawn_delay - M115: same, EDX = pickup delay in ticks (0 = immediate).
;   M117: returns EAX=1 after a slot was allocated, EAX=0 on failure (id
;   outside 1..23, non-finite/out-of-world x/y/z, or all ITEMS slots busy).
;   A failed call writes nothing: no slot, no itemSpawned increment.
; ---------------------------------------------------------------------------
item_spawn:
    xor  edx, edx
item_spawn_delay:
    push rbx
    push r12
    push r13
    sub  rsp, 48
    ; ---- M117: reject a bad id or a position outside the world geometry
    ;      (80 x 64 x 80, world.asm CH*NCH / SY) before touching the pool.
    cmp  eax, 1
    jb   .is_fail
    cmp  eax, 23
    ja   .is_fail
    mov  r12d, eax
    mov  [rsp+28], edx
    movss [rsp+16], xmm0
    movss [rsp+20], xmm1
    movss [rsp+24], xmm2
    xorps xmm3, xmm3
    ucomiss xmm0, xmm3
    jb   .is_fail                   ; x < 0 (unordered/NaN sets CF too)
    ucomiss xmm1, xmm3
    jb   .is_fail
    ucomiss xmm2, xmm3
    jb   .is_fail
    mov  ecx, [wxDim]
    cvtsi2ss xmm3, ecx
    ucomiss xmm0, xmm3
    jae  .is_fail                   ; x >= WX
    mov  ecx, [syDim]
    cvtsi2ss xmm3, ecx
    ucomiss xmm1, xmm3
    jae  .is_fail                   ; y >= SY
    mov  ecx, [wzDim]
    cvtsi2ss xmm3, ecx
    ucomiss xmm2, xmm3
    jae  .is_fail                   ; z >= WZ

    xor  r13d, r13d
.is_find:
    cmp  r13d, ITEMS
    jge  .is_fail
    lea  rbx, [itemT]
    cmp  dword [rbx + r13*4], 0
    je   .is_put
    inc  r13d
    jmp  .is_find
.is_put:
    mov  [rbx + r13*4], r12d
    inc  dword [itemSpawned]
    lea  rbx, [itemX]
    movss xmm0, [rsp+16]
    movss [rbx + r13*4], xmm0
    lea  rbx, [itemY]
    movss xmm0, [rsp+20]
    movss [rbx + r13*4], xmm0
    lea  rbx, [itemZ]
    movss xmm0, [rsp+24]
    movss [rbx + r13*4], xmm0
    lea  rbx, [itemVY]
    mov  dword [rbx + r13*4], 0x40000000
    lea  rbx, [itemRot]
    mov  dword [rbx + r13*4], 0
    lea  rbx, [itemLife]
    mov  dword [rbx + r13*4], 0x437A0000     ; 250.0f seconds
    lea  rbx, [itemDelay]
    mov  eax, [rsp+28]
    mov  [rbx + r13*4], eax                  ; M115: runtime-only pickup delay
    mov  eax, 1                              ; M117: one item really spawned
    jmp  .is_out
.is_fail:
    xor  eax, eax                            ; M117: invalid id/bounds or full pool
.is_out:
    add  rsp, 48
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; item_tick - XMM0 = dt: gravity, landing, spin, pickup, lifetime
; ---------------------------------------------------------------------------
item_tick:
    push rbx
    push r12
    push r13
    sub  rsp, 48
    movss [rsp+16], xmm0

    xor  r13d, r13d
.it_loop:
    cmp  r13d, ITEMS
    jge  .it_done
    lea  rbx, [itemT]
    mov  eax, [rbx + r13*4]
    test eax, eax
    jz   .it_next

    lea  rbx, [itemLife]
    movss xmm0, [rbx + r13*4]
    subss xmm0, [rsp+16]
    movss [rbx + r13*4], xmm0
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    ja   .it_alive
    lea  rbx, [itemT]
    mov  dword [rbx + r13*4], 0
    lea  rbx, [itemDelay]
    mov  dword [rbx + r13*4], 0
    jmp  .it_next
.it_alive:

    ; ---- gravity: VY += g*dt (clamped), then Y += VY*dt. The old form was
    ;      VY = (VY + g) * dt, which ate the spawn hop on the first frame and
    ;      turned the fall into a constant 22 blocks/s with no acceleration.
    lea  rbx, [itemVY]
    movss xmm0, [rbx + r13*4]
    movss xmm1, [itemGravity]
    mulss xmm1, [rsp+16]
    addss xmm0, xmm1
    maxss xmm0, [itemTerminal]
    movss [rbx + r13*4], xmm0
    mulss xmm0, [rsp+16]
    lea  rbx, [itemY]
    movss xmm1, [rbx + r13*4]
    addss xmm1, xmm0
    movss [rbx + r13*4], xmm1

    ; ---- landed? probe the cell just below
    lea  rbx, [itemX]
    movss xmm0, [rbx + r13*4]
    cvttss2si ecx, xmm0
    lea  rbx, [itemY]
    movss xmm0, [rbx + r13*4]
    subss xmm0, [itemEps]
    cvttss2si edx, xmm0
    lea  rbx, [itemZ]
    movss xmm0, [rbx + r13*4]
    cvttss2si r8d, xmm0
    call world_get_block
    test eax, eax
    jz   .it_spin
    lea  rbx, [itemY]
    movss xmm0, [rbx + r13*4]
    subss xmm0, [itemEps]
    cvttss2si eax, xmm0
    inc  eax
    cvtsi2ss xmm0, eax
    addss xmm0, [itemRest]          ; +0.5: sit in the middle of the cell. On the
    movss [rbx + r13*4], xmm0       ; floor it was one block below the player's
                                    ; feet, which ate the whole pickup radius
    lea  rbx, [itemVY]
    mov  dword [rbx + r13*4], 0
.it_spin:

    lea  rbx, [itemRot]
    movss xmm0, [rbx + r13*4]
    movss xmm1, [rsp+16]
    mulss xmm1, [itemSpin]
    addss xmm0, xmm1
    movss [rbx + r13*4], xmm0

    ; ---- M115: a freshly dropped item waits out a short pickup delay
    ;      (counted in ticks, not seconds). It still falls and spins; only the
    ;      pickup test is skipped while the counter is positive.
    lea  rbx, [itemDelay]
    mov  eax, [rbx + r13*4]
    test eax, eax
    jle  .it_try_pickup
    dec  eax
    mov  [rbx + r13*4], eax
    jmp  .it_next
.it_try_pickup:

    ; ---- pickup when the player is close enough
    lea  rbx, [itemX]
    movss xmm0, [rbx + r13*4]
    subss xmm0, [pX]
    lea  rbx, [itemZ]
    movss xmm1, [rbx + r13*4]
    subss xmm1, [pZ]
    lea  rbx, [itemY]
    movss xmm2, [rbx + r13*4]
    subss xmm2, [pY]
    mulss xmm0, xmm0
    mulss xmm1, xmm1
    mulss xmm2, xmm2
    addss xmm0, xmm1
    addss xmm0, xmm2
    comiss xmm0, [itemReach2]
    jae  .it_next
    lea  rbx, [itemT]
    mov  ecx, [rbx + r13*4]
    call add_to_hotbar
    test eax, eax
    jz   .it_next                   ; bag full: leave the drop on the ground
    lea  rbx, [itemT]
    mov  dword [rbx + r13*4], 0
    lea  rbx, [itemDelay]
    mov  dword [rbx + r13*4], 0
    inc  dword [itemPicked]
.it_next:
    inc  r13d
    jmp  .it_loop
.it_done:
    add  rsp, 48
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; item_draw - small spinning cubes (textures off)
; ---------------------------------------------------------------------------
item_draw:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 128
    mov  [rsp+64], r12
    mov  [rsp+72], r13
    mov  [rsp+80], rbx
    mov  [rsp+88], rsi
    mov  [rsp+96], rdi

    xor  r13d, r13d
.idd_loop:
    cmp  r13d, ITEMS
    jge  .idd_done
    lea  rbx, [itemT]
    mov  eax, [rbx + r13*4]
    test eax, eax
    jz   .idd_next
    mov  [rsp+104], eax

    WINAPI glPushMatrix
    lea  rbx, [itemX]
    movss xmm0, [rbx + r13*4]
    lea  rbx, [itemY]
    movss xmm1, [rbx + r13*4]
    addss xmm1, [itemLift]
    lea  rbx, [itemZ]
    movss xmm2, [rbx + r13*4]
    WINAPI glTranslatef
    lea  rbx, [itemRot]
    movss xmm0, [rbx + r13*4]
    mulss xmm0, [rad2deg]
    xorps xmm1, xmm1
    movss xmm2, [one]
    movss xmm3, [zero]
    WINAPI glRotatef

    ; ---- colours from the block's top-face tile
    mov  eax, [rsp+104]
    shl  eax, 4
    lea  rdx, [tileIndex]
    movzx eax, byte [rdx + rax]
    imul eax, 4
    lea  rdx, [tileBase]
    movzx ecx, byte [rdx + rax]
    movzx esi, byte [rdx + rax + 1]
    movzx edi, byte [rdx + rax + 2]
    cvtsi2ss xmm0, ecx
    mulss xmm0, [inv255]
    movss [boxR], xmm0
    cvtsi2ss xmm0, esi
    mulss xmm0, [inv255]
    movss [boxG], xmm0
    cvtsi2ss xmm0, edi
    mulss xmm0, [inv255]
    movss [boxB], xmm0

    movss xmm0, [itemSize]
    movss [boxHX], xmm0
    movss [boxHY], xmm0
    movss [boxHZ], xmm0
    xorps xmm0, xmm0
    movss [boxCX], xmm0
    movss [boxCY], xmm0
    movss [boxCZ], xmm0
    call draw_box
    WINAPI glPopMatrix

.idd_next:
    inc  r13d
    jmp  .idd_loop
.idd_done:
    mov  rdi, [rsp+96]
    mov  rsi, [rsp+88]
    mov  rbx, [rsp+80]
    mov  r13, [rsp+72]
    mov  r12, [rsp+64]
    mov  rsp, rbp
    pop  rbp
    ret


; ---------------------------------------------------------------------------
; peer_draw - the other player as a two-box figure. Nothing fancy: there is no
;             skin for it, and being able to see somebody is the whole point of
;             the network layer.
; ---------------------------------------------------------------------------
peer_draw:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 128

    cmp  dword [netPeerLive], 0
    je   .pd_done

    ; ---- do not draw a peer that is on top of the camera. Two instances that
    ;      start from the same save spawn at the same point, and from inside the
    ;      box you see nothing but its inner ceiling - which looked exactly like
    ;      a huge orange band across the screen.
    movss xmm0, [netPeerX]
    subss xmm0, [pEyeX]
    mulss xmm0, xmm0
    movss xmm1, [netPeerZ]
    subss xmm1, [pEyeZ]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    comiss xmm0, [peerMinDist2]
    jb   .pd_done

    WINAPI glPushMatrix
    movss xmm0, [netPeerX]
    movss xmm1, [netPeerY]
    movss xmm2, [netPeerZ]
    WINAPI glTranslatef
    ; ---- minus: the camera uses glRotatef(-yaw) and its forward is
    ;      (-sin yaw, cos yaw); a model built facing +Z needs the same sign, or
    ;      the peer stands backwards
    movss xmm0, [netPeerYaw]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss xmm0, xmm1
    mulss xmm0, [rad2deg]
    xorps xmm1, xmm1
    movss xmm2, [one]
    movss xmm3, [zero]
    WINAPI glRotatef

    ; ---- body
    movss xmm0, [peerHalf]
    movss [boxHX], xmm0
    movss [boxHZ], xmm0
    movss xmm0, [peerBodyH]
    movss [boxHY], xmm0
    xorps xmm0, xmm0
    movss [boxCX], xmm0
    movss [boxCZ], xmm0
    movss xmm0, [peerBodyH]
    movss [boxCY], xmm0
    movss xmm0, [peerR]
    movss [boxR], xmm0
    movss xmm0, [peerG]
    movss [boxG], xmm0
    movss xmm0, [peerB]
    movss [boxB], xmm0
    call draw_box

    ; ---- head
    movss xmm0, [peerHeadS]
    movss [boxHX], xmm0
    movss [boxHY], xmm0
    movss [boxHZ], xmm0
    movss xmm0, [peerHeadY]
    movss [boxCY], xmm0
    xorps xmm0, xmm0                  ; do not inherit the body's centre
    movss [boxCX], xmm0
    movss [boxCZ], xmm0
    movss xmm0, [peerHeadR]
    movss [boxR], xmm0
    movss xmm0, [peerHeadG]
    movss [boxG], xmm0
    movss xmm0, [peerHeadB]
    movss [boxB], xmm0
    call draw_box

    WINAPI glPopMatrix
.pd_done:
    mov  rsp, rbp
    pop  rbp
    ret

section .data
; ---- the herd. mob_load/mob_store move one entry into the pig scalars.
mobCount    dd 0
align 16
mobX        times MAXMOBS dd 0.0
mobY        times MAXMOBS dd 0.0
mobZ        times MAXMOBS dd 0.0
mobYaw      times MAXMOBS dd 0.0
mobTimer    times MAXMOBS dd 0.0
mobFlee     times MAXMOBS dd 0.0  ; M101: seconds left running away from the player
mobFuse     times MAXMOBS dd 0.0  ; M123: creeper fuse seconds left (runtime only)
mobShootCd  times MAXMOBS dd 0.0  ; M128: skeleton shot cooldown (runtime only)
mobSpiderCd times MAXMOBS dd 0.0  ; M133: spider pounce cooldown (runtime only)
mobSpiderLeap times MAXMOBS dd 0.0 ; M133: spider pounce boost time left
mobSpiderBiteCd times MAXMOBS dd 0.0 ; M133: per-spider bite cooldown
mobMoving   times MAXMOBS dd 0
mobLegPhase times MAXMOBS dd 0.0
mobType     times MAXMOBS dd 0      ; 0 pig, 1 zombie, 2 cow (M46), 3 sheep (M105)
mobHp       times MAXMOBS dd 0      ; punches left; pigs have none
mobCritArmed dd 0                   ; M216: next mob_damage from falling swing
attackExh   dd 0.1                  ; M221: exhaustion per landed melee hit
mobMax      dd MAXMOBS              ; hard cap (M47: night spawner stops here)
herdMoved   dd 0
pigType     dd 0
pigHp       dd 0
pigFlee     dd 0.0              ; M101: seconds left fleeing (per-mob via mobFlee)
pigFuse     dd 0.0              ; M123: creeper fuse scalar (per-mob via mobFuse)
pigShootCd  dd 0.0              ; M128: skeleton shot cooldown scalar
pigSpiderCd dd 0.0              ; M133: spider pounce cooldown scalar
pigSpiderLeap dd 0.0            ; M133: spider pounce boost scalar
pigSpiderBiteCd dd 0.0          ; M133: spider bite cooldown scalar
pigSpeedNow dd 1.25
biteCd      dd 0.0
zombieFirst dd 5
cowFirst    dd 8
sheepFirst  dd 10                  ; M105: mobs 10..11 are sheep
mobHits     dd 0
mobKilled   dd 0
; ---- M59: burning-zombie look (daylight burn)
zBurning    dd 0
zTintR      dd 1.0
zTintG      dd 1.0
zTintB      dd 1.0
zTintHotR   dd 1.6                ; multiplied into the zombie's colours
zTintHotG   dd 0.62
zTintHotB   dd 0.35
flameX1     dd 0.08
flameY1     dd 2.16
flameZ1     dd 0.02
flameHX1    dd 0.06
flameHY1    dd 0.08
flameHZ1    dd 0.06
flameR1     dd 1.0
flameG1     dd 0.86
flameB1     dd 0.24
flameX2     dd -0.09
flameY2     dd 2.28
flameZ2     dd -0.02
flameHX2    dd 0.05
flameHY2    dd 0.09
flameHZ2    dd 0.05
flameR2     dd 1.0
flameG2     dd 0.55
flameB2     dd 0.14
flameX3     dd 0.02
flameY3     dd 2.40
flameZ3     dd 0.03
flameHX3    dd 0.04
flameHY3    dd 0.07
flameHZ3    dd 0.04
flameR3     dd 0.95
flameG3     dd 0.34
flameB3     dd 0.10
smokeX      dd 0.0
smokeY      dd 2.62
smokeZ      dd 0.0
smokeH      dd 0.075
smokeR      dd 0.26
smokeG      dd 0.25
smokeB      dd 0.23
mobHurt     dd 0
zombieTicks dd 0
burnT       dd 0.0               ; M54: daylight burn timer (seconds)
burnDay     dd 0.6               ; dayFactor at or above this = sunlight
burnEvery   dd 1.5               ; seconds between burn ticks
tenF        dd 10.0
sixF        dd 6.0
fourF       dd 4.0
fiveF       dd 5.0

pigStartX      dd 28.5
pigStartY      dd 30.0
pigStartZ      dd 28.5
pigSpeed       dd 1.25
fleeSpeed      dd 3.2              ; M101: hit pigs/cows bolt faster than they wander
fleeTime       dd 2.0              ; M101: how long they stay frightened
zombieSpeed    dd 1.55
zombieRange2   dd 196.0            ; 14 blocks: how far a zombie notices you
zombieHit2     dd 1.69             ; 1.3 blocks: touching
zombieHitCd    dd 1.2              ; seconds between bites
biteUp         dd 1.2              ; a bite needs feet within +-1.2 blocks
biteDown       dd -1.2
knockK         dd 0.25             ; punch knockback as a fraction of the gap
puffLift       dd 0.80             ; M92: mob puff spawns at the chest, not the feet
punchReach2    dd 4.84             ; 2.2 blocks: a swing is short on purpose
punchCos2      dd 0.62             ; cos(38 deg)^2: the swing cone
punchMidY      dd 0.80             ; where a mob's chest sits above its feet
punchHigh      dd 1.20
punchLow       dd -1.60
bigF           dd 1000000000.0
zeroF          dd 0.0
placeDist      dd 1.5
zombieLegX     dd 0.16
zombieLegNegX  dd -0.16
zombieLegY     dd 0.35
zombieLegS     dd 0.11
zombieLegH     dd 0.35
zombieBodyY    dd 1.15
zombieBodyHX   dd 0.30
zombieBodyHY   dd 0.45
zombieBodyHZ   dd 0.18
zombieHeadY    dd 1.80
zombieHeadS    dd 0.24
zombieArmX     dd 0.40
zombieArmNegX  dd -0.40
zombieArmY     dd 1.30
zombieArmZ     dd 0.32
zombieArmHX    dd 0.09
zombieArmHY    dd 0.10
zombieArmHZ    dd 0.34
zombieR        dd 0.34
zombieG        dd 0.52
zombieB        dd 0.30
zombieShirtR   dd 0.20
zombieShirtG   dd 0.30
zombieShirtB   dd 0.42
zombiePantR    dd 0.16
zombiePantG    dd 0.18
zombiePantB    dd 0.38
atanK          dd 0.2447
piQuarter      dd 0.7853982
piF            dd 3.14159265
pigTimerBase   dd 1.2
pigTimerRange  dd 1.6
pigIdleChance  dd 0.25
pigStepDown    dd 0.55
pigFallSpeed   dd 18.0
pigProbeUp     dd 0.45
pigW           dd 0.45
pigH           dd 0.35
pigL           dd 0.60
pigBodyY       dd 0.62
pigHeadS       dd 0.22
pigHeadY       dd 0.14
pigSnoutZ      dd 0.62
pigSnoutS      dd 0.10
pigSnoutDrop   dd 0.04
snoutDepth     dd 0.6
snoutShade     dd 0.72
legShade       dd 0.86
pigLegS        dd 0.09
pigLegH        dd 0.16
pigLegX        dd 0.26
pigLegZ        dd 0.38
pigR           dd 0.94
pigG           dd 0.62
pigB           dd 0.64
; ---- M46 cow colours + white patches (absolute half extents in world units)
cowR           dd 0.55
cowG           dd 0.36
cowB           dd 0.22
cowWR          dd 0.93
cowWG          dd 0.92
cowWB          dd 0.86
cowFlankX      dd 0.06
cowFlankY      dd 0.18
cowFlankZ      dd 0.20
cowFlankCX     dd 0.46
cowTopX        dd 0.14
cowTopY        dd 0.05
cowTopZ        dd 0.18
cowTopCX       dd 0.12
cowTopCZ       dd -0.12
cowSaveR       dd 0.0
cowSaveG       dd 0.0
cowSaveB       dd 0.0
; ---- M105 sheep colours + coat/face box constants (absolute half extents)
sheepR         dd 0.93
sheepG         dd 0.90
sheepB         dd 0.82
sheepWoolR     dd 0.97
sheepWoolG     dd 0.95
sheepWoolB     dd 0.89
sheepFaceR     dd 0.24
sheepFaceG     dd 0.21
sheepFaceB     dd 0.19
sheepCoatHX    dd 0.50
sheepCoatHY    dd 0.39
sheepCoatHZ    dd 0.64
sheepFaceHX    dd 0.15
sheepFaceHY    dd 0.14
sheepFaceHZ    dd 0.07
sheepFaceCZ    dd 0.86
; ---- M123 creeper: AI/fuse/explosion constants and its green box model
creeperSpeed    dd 1.35
creeperTrigger2 dd 9.0           ; (3.0 blocks)^2 horizontal ignition range
creeperVertPos  dd 2.5
creeperVertNeg  dd -2.5
creeperFuseTime dd 1.5
creeperR        dd 2.2
creeperBlastR2  dd 4.84          ; (2.2 blocks)^2 block removal radius
creeperHurtR2   dd 16.0          ; (4.0 blocks)^2 player damage radius
creeperHalf     dd 0.5
creeperB1Y      dd 0.5
creeperB2X      dd 0.35
creeperB2Y      dd 1.0
creeperB2Z      dd -0.25
creeperB3X      dd -0.30
creeperB3Y      dd 1.25
creeperB3Z      dd 0.30
crLegX          dd 0.19
crLegNX         dd -0.19
crLegZ          dd 0.20
crLegNZ         dd -0.20
crLegY          dd 0.20
crLegHX         dd 0.11
crLegHY         dd 0.20
crLegHZ         dd 0.11
crBodyY         dd 0.90
crBodyHX        dd 0.32
crBodyHY        dd 0.50
crBodyHZ        dd 0.30
crHeadY         dd 1.65
crHeadH         dd 0.30
crFaceY         dd 1.67
crFaceZ         dd 0.315
crFaceHX        dd 0.21
crFaceHY        dd 0.17
crFaceHZ        dd 0.04
crBodyR         dd 0.22
crBodyG         dd 0.66
crBodyB         dd 0.24
crHeadR         dd 0.27
crHeadG         dd 0.74
crHeadB         dd 0.29
crLegR          dd 0.13
crLegG          dd 0.42
crLegB          dd 0.15
crFaceR         dd 0.035
crFaceG         dd 0.045
crFaceB         dd 0.035
; ---- M128 skeleton: AI/projectile constants and pale bone box model
skeletonSpeed   dd 1.3
skeletonShoot2  dd 144.0         ; 12 blocks horizontal firing range squared
skeletonVertUp  dd 6.0
skeletonVertDown dd -4.0
skeletonShootCdTime dd 2.0
skelHeadAimY    dd 1.72
skLegX          dd 0.13
skLegNX         dd -0.13
skLegY          dd 0.35
skLegHX         dd 0.075
skLegHY         dd 0.35
skLegHZ         dd 0.085
skTorsoY        dd 1.12
skTorsoHX       dd 0.20
skTorsoHY       dd 0.42
skTorsoHZ       dd 0.11
skArmX          dd 0.27
skArmNX         dd -0.27
skArmY          dd 1.15
skArmZ          dd 0.05
skArmHX         dd 0.05
skArmHY         dd 0.39
skArmHZ         dd 0.06
skHeadY         dd 1.78
skHeadSX        dd 0.20
skHeadSY        dd 0.23
skHeadSZ        dd 0.20
skEyeX          dd 0.08
skEyeNX         dd -0.08
skEyeY          dd 1.83
skEyeZ          dd 0.205
skEyeHX         dd 0.04
skEyeHY         dd 0.048
skEyeHZ         dd 0.022
skMouthY        dd 1.68
skMouthHX       dd 0.075
skMouthHY       dd 0.014
skLegR          dd 0.78
skLegG          dd 0.80
skLegB          dd 0.76
skTorsoR        dd 0.68
skTorsoG        dd 0.71
skTorsoB        dd 0.68
skArmR          dd 0.81
skArmG          dd 0.83
skArmB          dd 0.79
skHeadR         dd 0.88
skHeadG         dd 0.89
skHeadB         dd 0.85
skEyeR          dd 0.035
skEyeG          dd 0.045
skEyeB          dd 0.055
; ---- M133 spider: AI timings and charcoal eight-legged model
spiderSpeed      dd 2.1
spiderLeapSpeed  dd 3.4
spiderLeapTime   dd 0.5
spiderLeapCdTime dd 2.5
spiderLeapMin2   dd 4.0
spiderBiteCdTime dd 1.0
spFemX1          dd 0.57
spFemNX1         dd -0.57
spFemX2          dd 0.67
spFemNX2         dd -0.67
spFemX3          dd 0.77
spFemNX3         dd -0.77
spFemX4          dd 0.86
spFemNX4         dd -0.86
spFemY1          dd 0.52
spFemY2          dd 0.45
spFemY3          dd 0.37
spFemY4          dd 0.29
spFemZ1          dd -0.38
spFemZ2          dd -0.13
spFemZ3          dd 0.13
spFemZ4          dd 0.38
spFemHX1         dd 0.21
spFemHX2         dd 0.31
spFemHX3         dd 0.41
spFemHX4         dd 0.50
spFemHY          dd 0.035
spFemHZ          dd 0.05
spTibX1          dd 0.78
spTibNX1         dd -0.78
spTibX2          dd 0.98
spTibNX2         dd -0.98
spTibX3          dd 1.18
spTibNX3         dd -1.18
spTibX4          dd 1.36
spTibNX4         dd -1.36
spTibY1          dd 0.28
spTibHY1         dd 0.24
spTibY2          dd 0.245
spTibHY2         dd 0.205
spTibY3          dd 0.205
spTibHY3         dd 0.165
spTibY4          dd 0.165
spTibHY4         dd 0.125
spTibZ1          dd -0.38
spTibZ2          dd -0.13
spTibZ3          dd 0.13
spTibZ4          dd 0.38
spTibHX          dd 0.045
spTibHZ          dd 0.055
spBodyY          dd 0.40
spBodyZ          dd -0.12
spBodyHX         dd 0.40
spBodyHY         dd 0.28
spBodyHZ         dd 0.48
spHeadY          dd 0.38
spHeadZ          dd 0.42
spHeadHX         dd 0.30
spHeadHY         dd 0.24
spHeadHZ         dd 0.26
spEyeX           dd 0.13
spEyeNX          dd -0.13
spEyeY           dd 0.44
spEyeZ           dd 0.685
spEyeHX          dd 0.065
spEyeHY          dd 0.045
spEyeHZ          dd 0.035
spLegR           dd 0.15
spLegG           dd 0.15
spLegB           dd 0.17
spBodyR          dd 0.16
spBodyG          dd 0.16
spBodyB          dd 0.18
spHeadR          dd 0.24
spHeadG          dd 0.24
spHeadB          dd 0.27
spEyeR           dd 0.98
spEyeG           dd 0.04
spEyeB           dd 0.04
; ---- M136 chicken: passive 1.45 blocks/s wanderer and white/cream box model
chickenSpeed    dd 1.45
ckBodyY         dd 0.52
ckBodyHX        dd 0.34
ckBodyHY        dd 0.26
ckBodyHZ        dd 0.40
ckBodyR         dd 0.96
ckBodyG         dd 0.94
ckBodyB         dd 0.86
ckWingX         dd 0.36
ckWingNX        dd -0.36
ckWingY         dd 0.54
ckWingZ         dd -0.02
ckWingHX        dd 0.07
ckWingHY        dd 0.17
ckWingHZ        dd 0.28
ckWingR         dd 1.00
ckWingG         dd 1.00
ckWingB         dd 0.97
ckTailY         dd 0.66
ckTailZ         dd -0.43
ckTailHX        dd 0.18
ckTailHY        dd 0.15
ckTailHZ        dd 0.10
ckTail2Y        dd 0.86
ckTail2Z        dd -0.46
ckTail2HX       dd 0.12
ckTail2HY       dd 0.12
ckTail2HZ       dd 0.08
ckNeckY         dd 0.76
ckNeckZ         dd 0.20
ckNeckHX        dd 0.16
ckNeckHY        dd 0.12
ckNeckHZ        dd 0.16
ckHeadY         dd 0.90
ckHeadZ         dd 0.30
ckHeadH         dd 0.20
ckHeadR         dd 0.98
ckHeadG         dd 0.97
ckHeadB         dd 0.91
ckCombY         dd 1.145
ckCombZ1        dd 0.20
ckCombZ2        dd 0.30
ckCombZ3        dd 0.40
ckCombHX        dd 0.065
ckCombHY        dd 0.085
ckCombHZ        dd 0.065
ckWattY         dd 0.79
ckWattZ         dd 0.50
ckWattHX        dd 0.05
ckWattHY        dd 0.08
ckWattHZ        dd 0.04
ckRedR          dd 0.90
ckRedG          dd 0.10
ckRedB          dd 0.08
ckBeakY         dd 0.88
ckBeakZ         dd 0.55
ckBeakHX        dd 0.09
ckBeakHY        dd 0.055
ckBeakHZ        dd 0.09
ckBeakR         dd 0.98
ckBeakG         dd 0.80
ckBeakB         dd 0.10
ckLegX          dd 0.13
ckLegNX         dd -0.13
ckLegY          dd 0.14
ckLegZ          dd 0.02
ckLegHX         dd 0.035
ckLegHY         dd 0.14
ckLegHZ         dd 0.035
ckLegR          dd 0.95
ckLegG          dd 0.78
ckLegB          dd 0.12
ckFootY         dd 0.025
ckFootZ         dd 0.10
ckFootHX        dd 0.055
ckFootHY        dd 0.025
ckFootHZ        dd 0.10
ckEyeX          dd 0.12
ckEyeNX         dd -0.12
ckEyeY          dd 0.94
ckEyeZ          dd 0.495
ckEyeHX         dd 0.035
ckEyeHY         dd 0.035
ckEyeHZ         dd 0.025
ckEyeR          dd 0.05
ckEyeG          dd 0.05
ckEyeB          dd 0.05
; ---- M128 arrow runtime: speed 12, life 3 s, torso-hit radius 0.65
arrowSpeed      dd 12.0
arrowLifeSpan   dd 3.0
arrowMinLen     dd 0.0001
arrowHit2       dd 0.4225
arrowSubDt      dd 0.025
playerTorsoY    dd 1.0
arrowHalfX      dd 0.035
arrowHalfY      dd 0.035
arrowHalfZ      dd 0.17
arrowR          dd 0.13
arrowG          dd 0.095
arrowB          dd 0.065
legRate        dd 8.0
itemGravity    dd -22.0
itemEps        dd 0.02
itemSpin       dd 2.0
itemReach2     dd 2.25
itemLift       dd 0.25
itemRest       dd 0.5
itemTerminal   dd -30.0
peerHalf       dd 0.30
peerBodyH      dd 0.70
peerHeadS      dd 0.20
peerHeadY      dd 1.55
peerR          dd 0.92
peerG          dd 0.55
peerB          dd 0.20
peerHeadR      dd 0.95
peerHeadG      dd 0.80
peerHeadB      dd 0.62
peerMinDist2   dd 1.0
itemSize       dd 0.12
inv255         dd 0.003921569
legSwing       dd 0.12
legOff         dd 0.0
randSeed       dd 0x1234ABCD
sheepBaseRand  dd 0x1234ABCD       ; M105: randSeed snapshot before sheep init
sheepRandSeed  dd 0x1234ABCD       ; M105: sheep-only wander stream
savedRand      dd 0x1234ABCD       ; M105: scratch around a sheep tick
chickenRandSeed dd 0x6D2B79F5      ; M136: chicken-only wander stream (runtime)
legI           dd 0
one            dd 1.0
zero           dd 0.0
twoPi          dd 6.2831853
halfPi         dd 1.5707963
; ---- M32 pathfinding: per-mob detour state (runtime only, not saved) and the
;      two probes selftest prints
mobDetour      times MAXMOBS dd 0.0
mobDetourSide  times MAXMOBS dd 0
curMobIdx      dd 0
detourAngle    dd 0.9
detourTime     dd 0.8
mobStepUps     dd 0
mobDetours     dd 0
mobGroans      dd 0
groanCd        dd 2.0
groanEvery     dd 2.5
rad2deg        dd 57.29578
inv32768       dd 0.000030517578
shadetop       dd 1.00
shadebottom    dd 0.45
shadefront     dd 0.84
shadeback      dd 0.68
shaderight     dd 0.62
shadeleft      dd 0.74
pigTimer       dd 0.5
pigMoving      dd 1

; box being drawn right now (filled in by pig_draw, consumed by draw_box)
boxCX          dd 0.0
boxCY          dd 0.0
boxCZ          dd 0.0
boxHX          dd 0.0
boxHY          dd 0.0
boxHZ          dd 0.0
boxR           dd 0.0
boxG           dd 0.0
boxB           dd 0.0

section .bss
align 4
itemPicked resd 1
itemSpawned resd 1
pigX       resd 1
pigY       resd 1
pigZ       resd 1
pigYaw     resd 1
pigMoved   resd 1
pigLegPhase resd 1
itemT     times ITEMS resd 1
itemX     times ITEMS resd 1
itemY     times ITEMS resd 1
itemZ     times ITEMS resd 1
itemVY    times ITEMS resd 1
itemRot   times ITEMS resd 1
itemLife  times ITEMS resd 1
itemDelay times ITEMS resd 1      ; M115: pickup-delay ticks left (runtime only, not saved)
; ---- M128 runtime projectiles (in-memory only, never written to a save)
arrowX      times ARROWS resd 1
arrowY      times ARROWS resd 1
arrowZ      times ARROWS resd 1
arrowVX     times ARROWS resd 1
arrowVY     times ARROWS resd 1
arrowVZ     times ARROWS resd 1
arrowLife   times ARROWS resd 1
arrowActive times ARROWS resd 1
