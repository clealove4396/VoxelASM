; ============================================================================
;  world.asm - 3x3 chunk world (48 x 64 x 48), face-culled meshing, textures
;  Display lists 1..9 (list id = cz*3 + cx + 1).
;  index = (y * WZ + z) * WX + x
; ============================================================================
default rel
bits 64

%define CH 16
%define NCH 5
%define WX (CH*NCH)
%define WZ (CH*NCH)
%define SY 64

%define B_AIR   0
%define B_STONE 1
%define B_DIRT  2
%define B_GRASS 3
%define B_SAND  4
%define B_LOG   5
%define B_LEAVES 6
%define B_WATER  7
%define B_GLASS  8
%define B_COBBLE 9
%define B_PLANKS 10
%define B_WOOL  23                 ; M105: real block, shares the id space with items

%define GL_COMPILE    0x1300
%define GL_QUADS      0x0007
%define GL_TEXTURE_2D 0x0DE1
%define GL_NEAREST    0x2600
%define GL_RGBA       0x1908
%define GL_UNSIGNED_BYTE 0x1401

%macro WINAPI 1
    sub  rsp, 32
    call qword [p_%1]
    add  rsp, 32
%endmacro

section .text
global world_gen
global world_compile
global world_get_block
global world_surface_top
global leaf_decay_around
global grass_update_around
global world_set_block
global world_rebuild
global worldRebuildCount
global world_chunks
global world_nch
global world_rebuild_chunk
global world_make_atlas
global world_load_textures
global world_setup_texture
global texLoaded
global quadCount
global faceCount
global world_census
global census
global saveOldKind
global litFaces
global shadowFaces
global transQuads
global curAlpha
global leafQuads
global dbgLeafTile
global world_update_sand
global world_save
global world_load
global saveSelBlock
global world_find_spawn
global tileIndex
global tileBase
global testSave
global saveMode, saveAtomic, saveBakOk, loadFromBak
global save_pick
global save_wreck
global blockDef
global wxDim, syDim, wzDim

extern p_glNewList, p_glEndList, p_glBegin, p_glEnd, p_glColor3f, p_glVertex3f, p_glColor4f
extern p_WriteFile
extern pX, pY, pZ, pYaw, pPitch
extern p_glTexImage2D, p_glTexParameteri, p_glTexCoord2f, p_glBindTexture
extern p_CreateFileA, p_ReadFile, p_CloseHandle, p_GetLastError
extern p_FlushFileBuffers, p_MoveFileExA, p_CopyFileA, p_DeleteFileA
; main.asm owns these: the save target depends on the network mode
extern netStarted, netIsServer, netWant
extern dayTime
extern armorHp
extern hotbarDur
extern hotbar, hotbarCount
extern entity_save_into, entity_load_from

; ---------------------------------------------------------------------------
world_gen:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 40

    xor  r12d, r12d
.zloop:
    xor  r13d, r13d
.xloop:
    ; ---- M50: ground = base formula + hills (geth). The beach rule (sand on
    ;      low ground) still keys off the BASE height, so a hill raised over a
    ;      beach column keeps the same top-4 sand layers -> sand census unchanged.
    mov  ecx, r13d
    mov  edx, r12d
    call base_h
    mov  [rsp+32], eax              ; base height for the beach rule
    mov  ecx, r13d
    mov  edx, r12d
    call geth
    mov  r14d, eax
.hok:

    xor  r15d, r15d
.yloop:
    cmp  r15d, r14d
    jg   .ydone
    mov  eax, r14d
    sub  eax, r15d                  ; depth below the surface
    mov  ebx, B_STONE
    cmp  eax, 3
    jg   .set
    ; shallow layers: sand on low ground, dirt/grass elsewhere (M50: base height)
    cmp  dword [rsp+32], 16
    jg   .not_beach
    mov  ebx, B_SAND
    jmp  .set
.not_beach:
    mov  ebx, B_DIRT
    cmp  eax, 0
    jne  .set
    mov  ebx, B_GRASS
.set:
    mov  eax, r15d
    imul eax, WZ
    add  eax, r12d
    imul eax, WX
    add  eax, r13d
    lea  rsi, [blocks]
    mov  [rsi + rax], bl
    inc  r15d
    jmp  .yloop
.ydone:
    inc  r13d
    cmp  r13d, WX
    jl   .xloop
    inc  r12d
    cmp  r12d, WZ
    jl   .zloop

    ; ---- trees: one trunk + a leaf blob every so often
    mov  r12d, 2                    ; z
.tz:
    mov  r13d, 2                    ; x
.tx:
    ; pseudo random: (x*7 + z*13) % 29 == 0
    mov  eax, r13d
    imul eax, 7
    mov  ebx, r12d
    imul ebx, 13
    add  eax, ebx
    xor  edx, edx
    mov  ecx, 29
    div  ecx
    test edx, edx
    jnz  .tnext

    ; ---- M50: the beach test still uses the old base height, so the set of
    ;      trees is exactly the same as before the hills; the trunk itself
    ;      stands on the hill-included ground height.
    mov  ecx, r13d
    mov  edx, r12d
    call base_h
    cmp  eax, 18
    jl   .tnext                     ; no trees on the beach
    mov  ecx, r13d
    mov  edx, r12d
    call geth
    mov  r14d, eax

    ; trunk: 4 logs above the ground
    mov  r15d, 1
.ttrunk:
    lea  eax, [r14d + r15d]
    mov  ecx, r13d
    mov  edx, eax
    mov  r8d, r12d
    mov  r9d, B_LOG
    call world_set_block
    inc  r15d
    cmp  r15d, 4
    jle  .ttrunk

    ; leaves: 3x3 slab at the top, then a plus shape above
    lea  eax, [r14d + 4]
    mov  [tLeafY], eax
    mov  dword [tDZ], -1
.tdx:
    mov  dword [tDX], -1
.tdx2:
    mov  eax, [tLeafY]
    mov  ecx, r13d
    add  ecx, [tDX]
    mov  edx, eax
    mov  r8d, r12d
    add  r8d, [tDZ]
    mov  r9d, B_LEAVES
    call world_set_block
    inc  dword [tDX]
    cmp  dword [tDX], 1
    jle  .tdx2
    inc  dword [tDZ]
    cmp  dword [tDZ], 1
    jle  .tdx

    ; cap: single leaves block above
    mov  eax, [tLeafY]
    inc  eax
    mov  ecx, r13d
    mov  edx, eax
    mov  r8d, r12d
    mov  r9d, B_LEAVES
    call world_set_block

.tnext:
    inc  r13d
    cmp  r13d, WX-2
    jl   .tx
    inc  r12d
    cmp  r12d, WZ-2
    jl   .tz

    ; ---- column heights: topmost non-air y per column, for sky-light shading
    call world_heights

    ; ---- M7 pond: a shallow water disc around (11, 11), two blocks deep.
    ;      heights[] is already filled, so the pond keeps the same column top.
    mov  r12d, 6                    ; z
.pz:
    mov  r13d, 6                    ; x
.px:
    mov  eax, r13d
    sub  eax, 11
    imul eax, eax
    mov  ebx, r12d
    sub  ebx, 11
    imul ebx, ebx
    add  eax, ebx
    cmp  eax, 12                    ; radius ~3.5 blocks
    jg   .pnext
    mov  eax, r12d
    imul eax, WX
    add  eax, r13d
    lea  rsi, [heights]
    movzx r14d, byte [rsi + rax]    ; ground top
    mov  ecx, r13d
    mov  edx, r14d
    mov  r8d, r12d
    mov  r9d, B_WATER
    call world_set_block
    mov  ecx, r13d
    lea  edx, [r14d-1]
    mov  r8d, r12d
    mov  r9d, B_WATER
    call world_set_block
.pnext:
    inc  r13d
    cmp  r13d, 16
    jl   .px
    inc  r12d
    cmp  r12d, 16
    jl   .pz

    ; ---- M7 glass tower: three glass blocks on the ground at (14, 8)
    mov  eax, 8
    imul eax, WX
    add  eax, 14
    lea  rsi, [heights]
    movzx r14d, byte [rsi + rax]
    mov  r15d, 1
.gloop:
    lea  edx, [r14d + r15d]
    mov  ecx, 14
    mov  r8d, 8
    mov  r9d, B_GLASS
    call world_set_block
    inc  r15d
    cmp  r15d, 3
    jle  .gloop

    call world_fix_water

    add  rsp, 40
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; base_h - ECX=x, EDX=z -> EAX = the original ground height formula
;   (hx from |x-40|/4 capped 6, hz from |z-40|/5 capped 4, + 14).
; ---------------------------------------------------------------------------
base_h:
    push rbx
    mov  eax, ecx
    sub  eax, WX/2
    mov  ebx, eax
    neg  ebx
    cmovs ebx, eax
    sar  ebx, 2
    cmp  ebx, 6
    jle  .bhx
    mov  ebx, 6
.bhx:
    mov  r8d, 6
    sub  r8d, ebx
    mov  eax, edx
    sub  eax, WZ/2
    mov  ebx, eax
    neg  ebx
    cmovs ebx, eax
    mov  eax, ebx
    xor  edx, edx
    mov  ecx, 5
    div  ecx
    mov  ebx, eax
    cmp  ebx, 4
    jle  .bhz
    mov  ebx, 4
.bhz:
    mov  eax, 4
    sub  eax, ebx
    add  r8d, eax
    add  r8d, 14
    mov  eax, r8d
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; hill_add - ECX=x, EDX=z -> EAX = extra height from the two M50 hills
;   hill 1: centre (66,64), radius 12, +12 blocks (far north-east corner)
;   hill 2: centre (12,30), radius  8, +8 blocks  (west edge, north of the pond)
;   extra = H * (R^2 - d^2) / R^2 (integer, 0 outside the disc). Both are clear
;   of the spawn search box (32..48), the walk path, the hit cell (38,23,33),
;   the pond (6..15), the glass tower (14,8), the path-probe platform (x0..5,
;   z2..3, y54+) and the save/sand probe cells.
; ---------------------------------------------------------------------------
hill_add:
    push rbx
    mov  r9d, ecx
    mov  r10d, edx
    xor  r8d, r8d
    ; ---- hill 1: centre (66,64), R=12 (R^2=144), H=12
    mov  eax, r9d
    sub  eax, 66
    imul eax, eax
    mov  ebx, r10d
    sub  ebx, 64
    imul ebx, ebx
    add  eax, ebx
    cmp  eax, 144
    jge  .ha_h2
    mov  ebx, 144
    sub  ebx, eax
    imul ebx, 12
    mov  eax, ebx
    xor  edx, edx
    mov  ecx, 144
    div  ecx
    add  r8d, eax
.ha_h2:
    ; ---- hill 2: centre (12,30), R=8 (R^2=64), H=8
    mov  eax, r9d
    sub  eax, 12
    imul eax, eax
    mov  ebx, r10d
    sub  ebx, 30
    imul ebx, ebx
    add  eax, ebx
    cmp  eax, 64
    jge  .ha_done
    mov  ebx, 64
    sub  ebx, eax
    imul ebx, 8
    mov  eax, ebx
    xor  edx, edx
    mov  ecx, 64
    div  ecx
    add  r8d, eax
.ha_done:
    mov  eax, r8d
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; geth - ECX=x, EDX=z -> EAX = min(SY-2, base_h + hill_add)
; ---------------------------------------------------------------------------
geth:
    sub  rsp, 40
    mov  r9d, ecx
    mov  r10d, edx
    call base_h
    mov  r11d, eax
    mov  ecx, r9d
    mov  edx, r10d
    call hill_add
    add  eax, r11d
    cmp  eax, SY-2
    jle  .gh_ok
    mov  eax, SY-2
.gh_ok:
    add  rsp, 40
    ret

; ---------------------------------------------------------------------------
; world_heights - heights[z*WX+x] = topmost non-air y of that column
;                 (drives the sky-light approximation; recomputed on rebuild)
; ---------------------------------------------------------------------------
world_heights:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 40

    ; ---- bounds are in chunk coordinates; a full pass covers every chunk, a
    ;      single-chunk rebuild just narrows them
    mov  eax, [cmpZ0]
    shl  eax, 4
    mov  r12d, eax                  ; first z
    mov  eax, [cmpZ1]
    shl  eax, 4
    add  eax, 15
    mov  [rsp+16], eax              ; last z
.hz:
    mov  eax, [cmpX0]
    shl  eax, 4
    mov  r13d, eax                  ; first x
    mov  eax, [cmpX1]
    shl  eax, 4
    add  eax, 15
    mov  [rsp+20], eax              ; last x
.hx:
    mov  r15d, SY-1
.hscan:
    mov  ecx, r13d
    mov  edx, r15d
    mov  r8d, r12d
    call world_get_block
    test eax, eax
    jnz  .hfound
    dec  r15d
    jns  .hscan
    xor  r15d, r15d
.hfound:
    mov  eax, r12d
    imul eax, WX
    add  eax, r13d
    lea  rsi, [heights]
    mov  [rsi + rax], r15b
    inc  r13d
    cmp  r13d, [rsp+20]
    jle  .hx
    inc  r12d
    cmp  r12d, [rsp+16]
    jle  .hz

    add  rsp, 40
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; world_census - count blocks per id into census[0..23] (M105: wool is 23, so
;   the table is indexed by the full shared id space; ids 16..22 are items and
;   never occur in blocks[]). M62 review: the declaration must match the clear
;   and count loops; tools/check_tables.py cross-checks them.
; ---------------------------------------------------------------------------
world_census:
    push rbx
    push rcx
    push rdx
    push rsi
    lea  rdx, [census]
    mov  ecx, 24                    ; M105: shared ids 0..23 (blocks 0..15 and wool 23)
    xor  eax, eax
.clr:
    mov  [rdx], eax
    add  rdx, 4
    dec  ecx
    jnz  .clr

    lea  rsi, [blocks]
    mov  ecx, WX*SY*WZ
.loop:
    movzx eax, byte [rsi]
    cmp  eax, 23                    ; M105: 0..23 (wool 23 counts in census[23])
    ja   .skip
    lea  rdx, [census]
    inc  dword [rdx + rax*4]
.skip:
    inc  rsi
    dec  ecx
    jnz  .loop
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ---------------------------------------------------------------------------
world_get_block:
    cmp  ecx, 0
    jl   .air
    cmp  ecx, WX
    jge  .air
    cmp  edx, 0
    jl   .air
    cmp  edx, SY
    jge  .air
    cmp  r8d, 0
    jl   .air
    cmp  r8d, WZ
    jge  .air
    mov  eax, edx
    imul eax, WZ
    add  eax, r8d
    imul eax, WX
    add  eax, ecx
    lea  r9, [blocks]
    movzx eax, byte [r9 + rax]
    ret
.air:
    xor  eax, eax
    ret

; ---------------------------------------------------------------------------
; world_surface_top - M74: the landing surface of a column, shared by the rain
;   splashes (M61/M66) and the snow specks (M72).
;     XMM0 = world x, XMM1 = world z, ECX = highest block y to test (inclusive)
;     returns EAX = groundTop, the y of the TOP FACE of the first non-air block
;     found scanning down from ytop (so yi + 1; solid ground, glass and the
;     pond's top water cell all count), or 1 when the whole column is air.
;   The floor-not-truncate conversion for negative x/z (M64) and the all-air
;   fallback live here once, so the two weather layers cannot drift apart.
;   M75 review: the frame reserves the 32-byte Win64 home space for its own
;   call to world_get_block (pushes put the saved registers/return address at
;   [entry-24..entry], which the home space would otherwise cover).
; ---------------------------------------------------------------------------
world_surface_top:
    push rbx
    push r12
    push r13
    sub  rsp, 32                    ; home space for the internal call
    cvttss2si ebx, xmm0             ; xi = trunc(x)
    cvtsi2ss xmm2, ebx
    comiss xmm2, xmm0
    jbe  .wst_xi_ok
    dec  ebx                        ; negative non-integer -> floor
.wst_xi_ok:
    cvttss2si r12d, xmm1            ; zi = trunc(z)
    cvtsi2ss xmm2, r12d
    comiss xmm2, xmm1
    jbe  .wst_zi_ok
    dec  r12d
.wst_zi_ok:
    mov  r13d, ecx                  ; yi
.wst_loop:
    cmp  r13d, 0
    jl   .wst_none
    mov  ecx, ebx
    mov  edx, r13d
    mov  r8d, r12d
    call world_get_block
    test eax, eax
    jnz  .wst_found
    dec  r13d
    jmp  .wst_loop
.wst_none:
    xor  r13d, r13d                 ; all air: same fallback as the old scans
.wst_found:
    mov  eax, r13d
    inc  eax                        ; top face of the block
    add  rsp, 32
    pop  r13
    pop  r12
    pop  rbx
    ret

world_set_block:
    ; ---- M36 review: a block id from a save file or from a peer is data, not
    ;      a promise. Values above the block table used to be stored and then
    ;      indexed into tileIndex/blockDef out of bounds by the renderer.
    ; ---- M105: real world blocks are ids 0..15 and wool 23; item ids 16..22
    ;      and 24+ stay rejected (sparse predicate in one place).
    cmp  r9d, 15
    jbe  .sb_id_ok
    cmp  r9d, B_WOOL
    jne  .out
.sb_id_ok:
    cmp  ecx, 0
    jl   .out
    cmp  ecx, WX
    jge  .out
    cmp  edx, 0
    jl   .out
    cmp  edx, SY
    jge  .out
    cmp  r8d, 0
    jl   .out
    cmp  r8d, WZ
    jge  .out
    mov  eax, edx
    imul eax, WZ
    add  eax, r8d
    imul eax, WX
    add  eax, ecx
    lea  r10, [blocks]
    mov  [r10 + rax], r9b
.out:
    ret

; ---------------------------------------------------------------------------
; world_make_atlas - procedural fallback: 128x128 RGBA, 8x8 tiles of 16x16
; ---------------------------------------------------------------------------
world_make_atlas:
    push rbx
    push rbp
    push r12
    lea  r12, [atlas]
    xor  ebx, ebx
.yl:
    xor  ebp, ebp
.xl:
    ; tile = (y/16)*8 + (x/16) for the 8x8 atlas (M44)
    mov  eax, ebx
    shr  eax, 4
    shl  eax, 3
    mov  edx, ebp
    shr  edx, 4
    add  eax, edx
    shl  eax, 2
    ; ---- tileBase has 25 entries (tiles 0..24: blocks/items plus tile 24
    ;      wool, M105); anything past the table falls back to entry 0 rather
    ;      than reading on.
    cmp  eax, 100
    jl   .tb_ok
    xor  eax, eax
.tb_ok:
    lea  r8, [tileBase]
    movzx r9d, byte [r8 + rax]
    movzx r10d, byte [r8 + rax + 1]
    movzx r11d, byte [r8 + rax + 2]

    cmp  eax, 8                     ; tile 2 = grass side
    jne  .no_side
    mov  edx, ebx
    and  edx, 15
    cmp  edx, 3
    jge  .no_side
    mov  r9d, 78
    mov  r10d, 152
    mov  r11d, 58
.no_side:
    mov  eax, ebp
    imul eax, 17
    mov  edx, ebx
    imul edx, 31
    add  eax, edx
    and  eax, 15
    sub  eax, 8
    add  r9d, eax
    add  r10d, eax
    add  r11d, eax
    and  r9d, 0xFF
    and  r10d, 0xFF
    and  r11d, 0xFF

    mov  eax, ebx
    shl  eax, 7                     ; y*128
    add  eax, ebp
    shl  eax, 2
    mov  [r12 + rax], r9b
    mov  [r12 + rax + 1], r10b
    mov  [r12 + rax + 2], r11b
    mov  byte [r12 + rax + 3], 255

    inc  ebp
    cmp  ebp, 128
    jl   .xl
    inc  ebx
    cmp  ebx, 128
    jl   .yl

    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; world_load_textures - read assets\atlas.bin (baked from the 1.7.10 PNGs by
;                       tools\make_atlas.ps1). EAX = 1 on success.
; ---------------------------------------------------------------------------
world_load_textures:
    push rbx
    sub  rsp, 64

    lea  rcx, [pathAtlas]
    mov  edx, 0x80000000            ; GENERIC_READ
    xor  r8d, r8d
    xor  r9d, r9d
    mov  qword [rsp+32], 3          ; OPEN_EXISTING
    mov  qword [rsp+40], 0x80       ; FILE_ATTRIBUTE_NORMAL
    mov  qword [rsp+48], 0
    call qword [p_CreateFileA]
    cmp  rax, -1
    jne  .opened
    mov  dword [texLoaded], 2
    jmp  .fail2
.opened:
    mov  rbx, rax

    mov  rcx, rbx
    lea  rdx, [atlas]
    mov  r8d, 128*128*4
    lea  r9,  [bytesRead]
    mov  qword [rsp+32], 0
    call qword [p_ReadFile]
    mov  [readOk], eax
    test eax, eax
    jnz  .nofailerr
    call qword [p_GetLastError]
    mov  [texLoaded], eax
    add  dword [texLoaded], 100

.nofailerr:
    mov  rcx, rbx
    call qword [p_CloseHandle]

    mov  r10d, [readOk]
    test r10d, r10d
    jnz  .readok
    mov  dword [texLoaded], 3
    jmp  .fail2
.readok:
    cmp  dword [bytesRead], 128*128*4
    je   .sizeok
    mov  dword [texLoaded], 4
    jmp  .fail2
.sizeok:
    mov  dword [texLoaded], 1
    mov  eax, 1
    jmp  .ret
.fail:
    mov  dword [texLoaded], 0
.fail2:
    xor  eax, eax
.ret:
    add  rsp, 64
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; world_setup_texture
; ---------------------------------------------------------------------------
world_setup_texture:
    sub  rsp, 40
    call world_load_textures
    test eax, eax
    jnz  .have_atlas
    call world_make_atlas
.have_atlas:
    mov  ecx, GL_TEXTURE_2D
    mov  edx, 1
    WINAPI glBindTexture

    ; ---- nearest sampling keeps the pixel art crisp; the mip chain stops the
    ;      distant ground and canopy from shimmering (they are 1264 px wide and
    ;      each block is a few pixels out there)
    mov  ecx, GL_TEXTURE_2D
    mov  edx, 0x2801                ; MIN_FILTER
    mov  r8d, 0x2702                ; GL_NEAREST_MIPMAP_LINEAR
    WINAPI glTexParameteri

    mov  ecx, GL_TEXTURE_2D
    mov  edx, 0x2800                ; MAG_FILTER
    mov  r8d, GL_NEAREST
    WINAPI glTexParameteri

    mov  ecx, GL_TEXTURE_2D
    mov  edx, 0x2802                ; WRAP_S
    mov  r8d, 0x812F                ; GL_CLAMP_TO_EDGE
    WINAPI glTexParameteri
    mov  ecx, GL_TEXTURE_2D
    mov  edx, 0x2803                ; WRAP_T
    mov  r8d, 0x812F
    WINAPI glTexParameteri

    ; ---- ask for the mip chain at upload time. glGenerateMipmap is not exported
    ;      by opengl32.dll (it is GL 3.0+), so resolving it at startup fails and
    ;      the whole process bails with exit 3; GL_GENERATE_MIPMAP is a GL 1.4
    ;      texture parameter and works with the fixed pipeline.
    mov  ecx, GL_TEXTURE_2D
    mov  edx, 0x8191                ; GL_GENERATE_MIPMAP
    mov  r8d, 1                     ; GL_TRUE
    WINAPI glTexParameteri

    sub  rsp, 80
    mov  qword [rsp+32], 128        ; height (M44: 8x8 tiles)
    mov  qword [rsp+40], 0          ; border
    mov  qword [rsp+48], GL_RGBA    ; format
    mov  qword [rsp+56], GL_UNSIGNED_BYTE
    lea  rax, [atlas]
    mov  qword [rsp+64], rax
    mov  ecx, GL_TEXTURE_2D
    xor  edx, edx
    mov  r8d, GL_RGBA
    mov  r9d, 128
    call qword [p_glTexImage2D]
    add  rsp, 80

    add  rsp, 40
    ret

; ---------------------------------------------------------------------------
; emit_quad: EDI=x ESI=y EDX=z ECX=face R8D=type
; ---------------------------------------------------------------------------
emit_quad:
    inc  dword [quadCount]
    lea  rax, [faceCount]
    inc  dword [rax + rcx*4]

    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 40

    mov  r12d, edi
    mov  r13d, esi
    mov  r14d, edx
    mov  r15d, ecx

    imul eax, r15d, 48
    lea  rbx, [quadTbl]
    add  rbx, rax

    lea  rax, [faceShade]
    movss xmm9, [rax + r15*4]
    mulss xmm9, [curLight]          ; sky-light falloff for this block

    cvtsi2ss xmm6, r12d
    cvtsi2ss xmm7, r13d
    cvtsi2ss xmm8, r14d

    movss xmm0, xmm9
    movss xmm1, xmm9
    movss xmm2, xmm9
    movss xmm3, [curAlpha]
    mov  [rsp+32], r8d              ; type survives the glColor4f call
    WINAPI glColor4f

    mov  eax, [rsp+32]
    ; ---- M105: real blocks 0..15 and wool 23 index tileIndex; item ids
    ;      16..22 and anything above 23 fall back to tile 0.
    cmp  eax, 15
    jbe  .eq_tile_ok
    cmp  eax, B_WOOL
    je   .eq_tile_ok
    xor  eax, eax
.eq_tile_ok:
    shl  eax, 4
    add  eax, r15d
    lea  rbp, [tileIndex]
    movzx eax, byte [rbp + rax]
    cmp  byte [rsp+32], 6
    jne  .notleaf
    inc  dword [leafQuads]
    mov  [dbgLeafTile], al
.notleaf:
    mov  ebp, eax
    and  ebp, 7                     ; tx = tile & 7 (M44: 8x8 atlas)
    shr  eax, 3                     ; ty = tile >> 3 (from the full tile value)
    and  eax, 7
    cvtsi2ss xmm4, ebp
    mulss xmm4, [quarterUV]
    cvtsi2ss xmm5, eax
    mulss xmm5, [quarterUV]
    movss [uvU0], xmm4
    movss [uvV0], xmm5
    addss xmm4, [quarterUV]
    addss xmm5, [quarterUV]
    movss [uvU1], xmm4
    movss [uvV1], xmm5

    ; ---- r15d becomes the vertex counter below, so keep the face for the UV
    ;      table lookup
    mov  [rsp+36], r15d

    xor  r15d, r15d
.vloop:
    ; ---- UV from the per-face table. Deriving u/v from the vertex parity gave
    ;      the four corners a mapping that is not even affine (u(A)+u(C) !=
    ;      u(B)+u(D)), so GL split the quad into two triangles that each got a
    ;      different mapping and the texture folded along the diagonal: tree
    ;      bark came out as 45 degree diagonal stripes instead of vertical ones.
    mov  eax, [rsp+36]
    shl  eax, 3                     ; face * 4 verts * 2 bytes
    mov  ecx, r15d
    add  ecx, ecx
    add  eax, ecx
    lea  rdx, [quadUV]
    movzx ecx, byte [rdx + rax]     ; u index
    movzx ebp, byte [rdx + rax + 1] ; v index
    test ecx, ecx
    jz   .u0
    movss xmm0, [uvU1]
    jmp  .uvy
.u0:
    movss xmm0, [uvU0]
.uvy:
    test ebp, ebp
    jz   .v0
    movss xmm1, [uvV1]
    jmp  .uvd
.v0:
    movss xmm1, [uvV0]
.uvd:
    WINAPI glTexCoord2f

    movss xmm0, xmm6
    addss xmm0, [rbx]
    movss xmm1, xmm7
    addss xmm1, [rbx+4]
    movss xmm2, xmm8
    addss xmm2, [rbx+8]
    WINAPI glVertex3f

    add  rbx, 12
    inc  r15d
    cmp  r15d, 4
    jl   .vloop

    add  rsp, 40
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; world_compile - one display list per chunk
; ---------------------------------------------------------------------------
world_compile:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 72

    mov  dword [litFaces], 0
    mov  dword [shadowFaces], 0
    mov  dword [quadCount], 0
    ; these four used to accumulate across every rebuild, so the selftest
    ; numbers were "compile count x per-compile count" rather than a property
    ; of the current world (a playtest rebuilds four times)
    mov  dword [transQuads], 0
    mov  dword [leafQuads], 0
    mov  dword [faceCount+0], 0
    mov  dword [faceCount+4], 0
    mov  dword [faceCount+8], 0
    mov  dword [faceCount+12], 0
    mov  dword [faceCount+16], 0
    mov  dword [faceCount+20], 0
    mov  eax, [cmpZ0]
    mov  [rsp+0], rax               ; cz
.cz:    mov  eax, [cmpX0]
    mov  [rsp+8], rax               ; cx
.cx:
    mov  eax, [rsp+0]
    imul eax, NCH
    add  eax, [rsp+8]
    inc  eax
    mov  [rsp+16], rax

    mov  ecx, eax
    mov  edx, GL_COMPILE
    WINAPI glNewList

    mov  eax, [rsp+0]
    shl  eax, 4
    add  eax, CH
    mov  [rsp+24], eax
    mov  eax, [rsp+8]
    shl  eax, 4
    add  eax, CH
    mov  [rsp+32], eax

    xor  r12d, r12d
.yloop:
    cmp  r12d, SY
    jge  .ydone

    mov  eax, [rsp+0]
    shl  eax, 4
    mov  r13d, eax
.zloop:
    mov  eax, [rsp+8]
    shl  eax, 4
    mov  r14d, eax
.xloop:
    mov  ecx, r14d
    mov  edx, r12d
    mov  r8d, r13d
    call world_get_block
    test eax, eax
    jz   .next
    mov  r15d, eax
    ; ---- water and glass belong to the transparent list only. Emitting them
    ;      here as well (alpha 1.0, depth written) meant the transparent pass
    ;      redrew the identical faces and every one failed the GL_LESS test, so
    ;      water was never actually see-through and its list was 50 wasted
    ;      quads per frame.
    ; ---- M31: the old test was ">= water", which also threw away cobblestone
    ;      (9) and planks (10). They are in neither pass, so a block you
    ;      crafted and placed was invisible until the world was reloaded.
    ;      Only the two transparent ids (7,8) may be skipped here.
    cmp  r15d, B_WATER
    jb   .opaque_ok
    cmp  r15d, B_GLASS
    jbe  .next
.opaque_ok:

    xor  ebx, ebx
.floop:
    mov  ecx, r14d
    mov  edx, r12d
    mov  r8d, r13d
    cmp  ebx, 0
    jne  .nf1
    inc  edx
    jmp  .ncall
.nf1:
    cmp  ebx, 1
    jne  .nf2
    dec  edx
    jmp  .ncall
.nf2:
    cmp  ebx, 2
    jne  .nf3
    inc  ecx
    jmp  .ncall
.nf3:
    cmp  ebx, 3
    jne  .nf4
    dec  ecx
    jmp  .ncall
.nf4:
    cmp  ebx, 4
    jne  .nf5
    inc  r8d
    jmp  .ncall
.nf5:
    dec  r8d
.ncall:
    call world_get_block
    test eax, eax
    jz   .facevis                   ; neighbour is air -> face is visible
    ; ---- neighbour is not air: opaque blocks hide the face, and so does the
    ;      same fluid. A transparent block still shows against a different
    ;      transparent neighbour or against nothing, but not against an opaque.
    cmp  r15d, B_WATER
    jl   .fnext                     ; this block is opaque -> hidden
    cmp  eax, r15d
    je   .fnext                     ; water|water or glass|glass -> hidden
    cmp  eax, B_WATER
    jl   .fnext                     ; neighbour opaque -> hidden
.facevis:

    ; ---- sky light: sample the AIR cell in front of this face. If that cell can
    ;      see the sky (its own column top is at or below it) the face is fully
    ;      lit; otherwise it is shadowed by however deep it sits. Cells outside
    ;      the world count as open sky, so the border walls stay lit.
    cmp  ecx, 0
    jl   .lit
    cmp  ecx, WX
    jge  .lit
    cmp  edx, 0
    jl   .lit
    cmp  edx, SY
    jge  .lit
    cmp  r8d, 0
    jl   .lit
    cmp  r8d, WZ
    jge  .lit
    mov  eax, r8d                   ; z of the air cell
    imul eax, WX
    add  eax, ecx                   ; + x
    lea  rsi, [heights]
    movzx ebp, byte [rsi + rax]     ; column top there
    sub  ebp, edx                   ; depth of the air cell below the sky
    cmp  ebp, 0
    jle  .lit
    cvtsi2ss xmm0, ebp
    mulss xmm0, [lightFall]
    movss xmm1, [oneF]
    subss xmm1, xmm0
    maxss xmm1, [lightMin]
    movss [curLight], xmm1
    inc  dword [shadowFaces]
    jmp  .litDone
.lit:
    movss xmm0, [oneF]
    movss [curLight], xmm0
    inc  dword [litFaces]
.litDone:

    mov  ecx, GL_QUADS
    WINAPI glBegin
    mov  edi, r14d
    mov  esi, r12d
    mov  edx, r13d
    mov  ecx, ebx
    mov  r8d, r15d
    call emit_quad
    WINAPI glEnd
.fnext:
    inc  ebx
    cmp  ebx, 6
    jl   .floop

.next:
    inc  r14d
    cmp  r14d, [rsp+32]
    jl   .xloop
    inc  r13d
    cmp  r13d, [rsp+24]
    jl   .zloop
    inc  r12d
    jmp  .yloop

.ydone:
    WINAPI glEndList

    inc  qword [rsp+8]
    mov  eax, [cmpX1]
    cmp  [rsp+8], rax
    jle  .cx
    inc  qword [rsp+0]
    mov  eax, [cmpZ1]
    cmp  [rsp+0], rax
    jle  .cz

    ; ======================================================================
    ; transparent pass: one display list (id 10) holding every water/glass
    ; face. main.asm draws it last with blending on and depth writes off.
    ; ======================================================================
    mov  ecx, 10
    mov  edx, GL_COMPILE
    WINAPI glNewList

    mov  qword [rsp+40], 0          ; y
.tfy:
    cmp  qword [rsp+40], SY
    jge  .tfydone
    mov  qword [rsp+48], 0          ; z
.tfz:
    cmp  qword [rsp+48], WZ
    jge  .tfzdone
    mov  qword [rsp+56], 0          ; x
.tfx:
    cmp  qword [rsp+56], WX
    jge  .tfxdone
    mov  ecx, [rsp+56]
    mov  edx, [rsp+40]
    mov  r8d, [rsp+48]
    call world_get_block
    cmp  eax, B_WATER
    je   .tfhit
    cmp  eax, B_GLASS
    jne  .tfnext
.tfhit:
    mov  r15d, eax
    ; ---- per-block alpha comes out of blockDef (byte 3), which is what the
    ;      table is for. Water used to be special-cased to [waterAlpha] and glass
    ;      forced to 1.0, so the 140 and 160 sitting in the table did nothing:
    ;      a glass pane was drawn as if it were opaque stone, and "alpha" was
    ;      three bytes of decoration.
    lea  rsi, [blockDef]
    shl  eax, 2
    movzx ebp, byte [rsi + rax + 3]
    cvtsi2ss xmm0, ebp
    mulss xmm0, [inv255]
    movss [curAlpha], xmm0
    ; ---- transparent faces take the same sky falloff as everything else.
    ;      They used to be forced to full brightness, so a pond under a
    ;      hillside glowed while the dirt next to it sat in shadow.
    mov  eax, [rsp+48]              ; z of this face's cell
    imul eax, WX
    add  eax, [rsp+56]              ; + x
    lea  rsi, [heights]
    movzx ebp, byte [rsi + rax]
    sub  ebp, [rsp+40]              ; depth below the column top
    cmp  ebp, 0
    jle  .tflit
    cvtsi2ss xmm1, ebp
    mulss xmm1, [lightFall]
    movss xmm2, [oneF]
    subss xmm2, xmm1
    maxss xmm2, [lightMin]
    movss [curLight], xmm2
    jmp  .tfdone
.tflit:
    movss xmm2, [oneF]
    movss [curLight], xmm2
.tfdone:
    xor  ebx, ebx
.tfface:
    mov  ecx, [rsp+56]
    mov  edx, [rsp+40]
    mov  r8d, [rsp+48]
    cmp  ebx, 0
    jne  .tfn1
    inc  edx
    jmp  .tfncall
.tfn1:
    cmp  ebx, 1
    jne  .tfn2
    dec  edx
    jmp  .tfncall
.tfn2:
    cmp  ebx, 2
    jne  .tfn3
    inc  ecx
    jmp  .tfncall
.tfn3:
    cmp  ebx, 3
    jne  .tfn4
    dec  ecx
    jmp  .tfncall
.tfn4:
    cmp  ebx, 4
    jne  .tfn5
    inc  r8d
    jmp  .tfncall
.tfn5:
    dec  r8d
.tfncall:
    call world_get_block
    test eax, eax
    jz   .tfemit
    cmp  eax, r15d
    je   .tffnext                   ; same fluid -> internal face
    cmp  eax, B_WATER
    jl   .tffnext                   ; opaque neighbour -> hidden
.tfemit:
    mov  ecx, GL_QUADS
    WINAPI glBegin
    inc  dword [transQuads]
    mov  edi, [rsp+56]
    mov  esi, [rsp+40]
    mov  edx, [rsp+48]
    mov  ecx, ebx
    mov  r8d, r15d
    call emit_quad
    WINAPI glEnd
.tffnext:
    inc  ebx
    cmp  ebx, 6
    jl   .tfface
.tfnext:
    inc  qword [rsp+56]
    jmp  .tfx
.tfxdone:
    inc  qword [rsp+48]
    jmp  .tfz
.tfzdone:
    inc  qword [rsp+40]
    jmp  .tfy
.tfydone:
    movss xmm0, [oneF]
    movss [curAlpha], xmm0
    WINAPI glEndList

    add  rsp, 72
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; world_save / world_load - own save format:
;   "MCASM1\0\0" | u32 WX | u32 SY | u32 WZ | u32 runCount | (u8 count, u8 block)* 
; ---------------------------------------------------------------------------
; ---------------------------------------------------------------------------
; world_find_spawn - EAX = y to stand on at (24,24), skipping tree canopy and
;                    water so the player starts on real ground, not on leaves
; ---------------------------------------------------------------------------
world_find_spawn:
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; ---- pick the highest dry column in a small square around the centre.
    ;      Probing one column was not enough: on the 5x5 world the centre is a
    ;      valley, and the player spawned at the bottom of a pit with dirt walls
    ;      in their face.
    mov  dword [spawnBestY], -1
    mov  r12d, -8
.fs_ox:
    mov  r13d, -8
.fs_oz:
    mov  ecx, WX/2
    add  ecx, r12d
    mov  r8d, WZ/2
    add  r8d, r13d
    mov  r14d, SY-1
.fs_down:
    mov  edx, r14d
    call world_get_block
    test eax, eax
    jz   .fs_blank
    cmp  eax, B_LEAVES
    je   .fs_done_col
    cmp  eax, B_WATER
    je   .fs_done_col
    cmp  r14d, [spawnBestY]
    jle  .fs_done_col
    mov  [spawnBestY], r14d
    mov  [spawnBestX], r12d
    mov  [spawnBestZ], r13d
    jmp  .fs_done_col
.fs_blank:
    dec  r14d
    jns  .fs_down
.fs_done_col:
    add  r13d, 2
    cmp  r13d, 8
    jle  .fs_oz
    add  r12d, 2
    cmp  r12d, 8
    jle  .fs_ox

    mov  eax, [spawnBestY]
    cmp  eax, 0
    jl   .fs_fallback
    inc  eax
    mov  ecx, WX/2
    add  ecx, [spawnBestX]
    cvtsi2ss xmm0, ecx
    addss xmm0, [halfF]
    movss [pX], xmm0
    mov  ecx, WZ/2
    add  ecx, [spawnBestZ]
    cvtsi2ss xmm0, ecx
    addss xmm0, [halfF]
    movss [pZ], xmm0
    jmp  .fs_exit
.fs_fallback:
    mov  eax, SY-2                  ; no dry land at all: start high and fall
.fs_exit:
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; world_fix_water - delete water with air directly below it.
;
; The pond generator fills by column height, and neighbouring columns differ by
; up to 5 blocks, so it leaves stacked water hanging in mid-air. That was
; invisible while water was solid; now that it is walk-through it is a trap you
; fall into and cannot climb out of. Scan bottom-up so a whole hanging column
; disappears instead of just its lowest cell.
; ---------------------------------------------------------------------------
world_fix_water:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov  r12d, 1                    ; y
.fw_y:
    cmp  r12d, SY
    jge  .fw_done
    xor  r13d, r13d                 ; z
.fw_z:
    xor  r14d, r14d                 ; x
.fw_x:
    mov  eax, r12d
    imul eax, WZ
    add  eax, r13d
    imul eax, WX
    add  eax, r14d
    lea  rbx, [blocks]
    cmp  byte [rbx + rax], B_WATER
    jne  .fw_next
    mov  edx, eax
    sub  edx, WX*WZ                 ; the cell below
    cmp  byte [rbx + rdx], B_AIR
    jne  .fw_next
    mov  byte [rbx + rax], B_AIR
.fw_next:
    inc  r14d
    cmp  r14d, WX
    jl   .fw_x
    inc  r13d
    cmp  r13d, WZ
    jl   .fw_z
    inc  r12d
    jmp  .fw_y
.fw_done:
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; save_pick - EAX = save target index: 0 single player, 1 selftest probe,
;             2 server, 3 client (never writes). Probes win over the network
;             mode so a playtest can run next to a live server.
;
;             netWant, not netStarted: "the user asked to connect" decides the
;             target. A client whose connect() failed is still a client, and it
;             must not fall back to writing the single-player world - that is
;             exactly how one test run ate world.mcsav.
; ---------------------------------------------------------------------------
save_pick:
    cmp  dword [testSave], 0
    je   .sp_net
    mov  eax, 1
    ret
.sp_net:
    cmp  dword [netWant], 2
    je   .sp_client
    cmp  dword [netWant], 1
    je   .sp_server
    xor  eax, eax                   ; single player
    ret
.sp_server:
    mov  eax, 2
    ret
.sp_client:
    mov  eax, 3
    ret

; ---------------------------------------------------------------------------
; save_open_read - RCX = path, returns RAX = handle or -1.
;                 72 bytes of frame: 8 to realign + 32 shadow + 3 stack args.
; ---------------------------------------------------------------------------
save_open_read:
    sub  rsp, 72
    mov  edx, 0x80000000            ; GENERIC_READ
    mov  r8d, 1                     ; FILE_SHARE_READ
    xor  r9d, r9d
    mov  qword [rsp+32], 3          ; OPEN_EXISTING
    mov  qword [rsp+40], 0x80       ; FILE_ATTRIBUTE_NORMAL
    mov  qword [rsp+48], 0
    call qword [p_CreateFileA]
    add  rsp, 72
    ret

; ---------------------------------------------------------------------------
; save_wreck - overwrite the current save target with 96 bytes of junk, which
;              is what a save interrupted halfway through looks like. The
;              selftest uses it to prove world_load recovers from the .bak.
; ---------------------------------------------------------------------------
save_wreck:
    push rbx
    sub  rsp, 64
    call save_pick
    cmp  eax, 3
    je   .sw_out
    lea  rdx, [saveReal]
    mov  rcx, [rdx + rax*8]
    mov  edx, 0x40000000            ; GENERIC_WRITE
    xor  r8d, r8d
    xor  r9d, r9d
    mov  qword [rsp+32], 2          ; CREATE_ALWAYS (truncates)
    mov  qword [rsp+40], 0x80       ; FILE_ATTRIBUTE_NORMAL
    mov  qword [rsp+48], 0
    call qword [p_CreateFileA]
    cmp  rax, -1
    je   .sw_out
    mov  rbx, rax

    lea  rdi, [wreckbuf]
    mov  ecx, 96
    xor  eax, eax
.sw_fill:
    mov  byte [rdi], al
    inc  rdi
    dec  ecx
    jnz  .sw_fill

    mov  rcx, rbx
    lea  rdx, [wreckbuf]
    mov  r8d, 96
    lea  r9, [written]
    mov  qword [rsp+32], 0
    call qword [p_WriteFile]

    mov  rcx, rbx
    call qword [p_CloseHandle]
.sw_out:
    add  rsp, 64
    pop  rbx
    ret

world_save:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 104                   ; 48 + 104 = 152 -> rsp == 0 (mod 16)

    lea  rdi, [savebuf]
    lea  rsi, [saveMagic]
    mov  ecx, 8
    rep  movsb
    mov  eax, WX
    mov  [rdi], eax
    mov  eax, SY
    mov  [rdi+4], eax
    mov  eax, WZ
    mov  [rdi+8], eax
    mov  r14, rdi                   ; header base (savebuf+8)
    mov  eax, [pX]
    mov  [r14+16], eax
    mov  eax, [pY]
    mov  [r14+20], eax
    mov  eax, [pZ]
    mov  [r14+24], eax
    mov  eax, [pYaw]
    mov  [r14+28], eax
    mov  eax, [pPitch]
    mov  [r14+32], eax
    mov  eax, [saveSelBlock]
    mov  [r14+36], eax
    ; ---- the bag rides in the header: six block ids then six counts. Without
    ;      this a survival inventory emptied itself on every restart.
    lea  rsi, [hotbar]
    lea  rdi, [r14+40]
    mov  ecx, 6
.sv_bag_ids:
    mov  eax, [rsi]
    mov  [rdi], eax
    add  rsi, 4
    add  rdi, 4
    dec  ecx
    jnz  .sv_bag_ids
    lea  rsi, [hotbarCount]
    mov  ecx, 6
.sv_bag_counts:
    mov  eax, [rsi]
    mov  [rdi], eax
    add  rsi, 4
    add  rdi, 4
    dec  ecx
    jnz  .sv_bag_counts
    ; ---- M42: the time of day rides right after the bag, so a reload resumes
    ;      at the same hour instead of jumping back to morning
    mov  eax, [dayTime]
    mov  [r14+88], eax
    mov  eax, [armorHp]             ; M56: worn tunic points (0 = none)
    mov  [r14+92], eax
    lea  rdi, [r14+96]              ; M56: runs start at savebuf+104

    lea  rsi, [blocks]
    mov  ecx, WX*SY*WZ
    xor  r13d, r13d                 ; run count
    xor  ebx, ebx                   ; current value
    xor  edx, edx                   ; current run length
.rle:
    movzx eax, byte [rsi]
    test edx, edx
    jz   .open
    cmp  eax, ebx
    jne  .flush
    cmp  edx, 255
    jge  .flush
    inc  edx
    jmp  .next
.flush:
    mov  [rdi], dl
    mov  [rdi+1], bl
    add  rdi, 2
    inc  r13d
.open:
    mov  ebx, eax
    mov  edx, 1
.next:
    inc  rsi
    dec  ecx
    jnz  .rle
    mov  [rdi], dl
    mov  [rdi+1], bl
    add  rdi, 2
    inc  r13d
    mov  [r14+12], r13d

    ; ---- mobs and dropped items trail the block runs
    call entity_save_into

    lea  rax, [savebuf]
    sub  rdi, rax
    mov  [rsp+8], rdi               ; bytes to write

    ; ---- where does this run write? single player, selftest probe, or the
    ;      server. A client does not own the world and must not touch a save.
    call save_pick
    mov  [saveMode], eax
    cmp  eax, 3
    je   .fail
    lea  rdx, [saveReal]
    mov  rcx, [rdx + rax*8]
    mov  [rsp+24], rcx              ; final path
    lea  rdx, [saveTmp]
    mov  rcx, [rdx + rax*8]
    mov  [rsp+32], rcx              ; scratch path
    lea  rdx, [saveBak]
    mov  rcx, [rdx + rax*8]
    mov  [rsp+40], rcx              ; previous save

    ; ---- write the scratch file first and only then rename it into place.
    ;      The old code opened the real save with CREATE_ALWAYS and wrote into
    ;      it, so a crash (or a second instance) halfway through the write left
    ;      a truncated RLE stream where the world used to be.
    mov  rcx, [rsp+32]
    mov  edx, 0x40000000            ; GENERIC_WRITE
    xor  r8d, r8d
    xor  r9d, r9d
    sub  rsp, 64
    mov  qword [rsp+32], 2          ; CREATE_ALWAYS
    mov  qword [rsp+40], 0x80       ; FILE_ATTRIBUTE_NORMAL
    mov  qword [rsp+48], 0
    call qword [p_CreateFileA]
    add  rsp, 64
    cmp  rax, -1
    je   .fail
    mov  [rsp+16], rax              ; handle

    mov  rcx, rax
    lea  rdx, [savebuf]
    mov  r8, [rsp+8]
    lea  r9, [written]
    sub  rsp, 64
    mov  qword [rsp+32], 0
    call qword [p_WriteFile]
    add  rsp, 64
    mov  ebp, eax

    ; ---- push the bytes at the disk before renaming: a rename orders the
    ;      directory entry, it does not flush the file's contents
    test ebp, ebp
    jz   .sv_close
    mov  rcx, [rsp+16]
    sub  rsp, 32
    call qword [p_FlushFileBuffers]
    add  rsp, 32
.sv_close:
    mov  rcx, [rsp+16]
    sub  rsp, 32
    call qword [p_CloseHandle]
    add  rsp, 32
    test ebp, ebp
    jz   .sv_kill_tmp

    ; ---- keep the previous save as .bak. Copy rather than rename: the real
    ;      file has to stay in place until the atomic rename below replaces it.
    mov  rcx, [rsp+24]
    mov  rdx, [rsp+40]
    xor  r8d, r8d                   ; bFailIfExists = FALSE
    sub  rsp, 32
    call qword [p_CopyFileA]
    add  rsp, 32
    mov  [saveBakOk], eax

    mov  rcx, [rsp+32]
    mov  rdx, [rsp+24]
    mov  r8d, 1                     ; MOVEFILE_REPLACE_EXISTING
    sub  rsp, 32
    call qword [p_MoveFileExA]
    add  rsp, 32
    mov  [saveAtomic], eax
    test eax, eax
    jz   .sv_kill_tmp
    mov  eax, [rsp+8]
    jmp  .done

.sv_kill_tmp:
    mov  rcx, [rsp+32]
    sub  rsp, 32
    call qword [p_DeleteFileA]
    add  rsp, 32
.fail:
    xor  eax, eax
.done:
    add  rsp, 104
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

world_load:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 104                   ; 48 + 104 = 152 -> rsp == 0 (mod 16)

    ; ---- same target list as world_save; a client loads nothing, because its
    ;      world is the server's
    call save_pick
    mov  [saveMode], eax
    cmp  eax, 3
    je   .fail
    lea  rdx, [saveReal]
    mov  rcx, [rdx + rax*8]
    mov  [rsp+24], rcx
    lea  rdx, [saveBak]
    mov  rcx, [rdx + rax*8]
    mov  [rsp+40], rcx

    ; ---- try the real save first; on *any* failure - missing, short, bad
    ;      magic, run count past the buffer - retry once from the .bak. The
    ;      first version of this only retried when the open failed, so the
    ;      truncated file the old in-place writer could leave behind still
    ;      counted as "no world at all".
    mov  dword [loadTriedBak], 0
    mov  [rsp+48], eax              ; mode, for the retry
.ld_try:
    mov  rcx, [rsp+24]
    call save_open_read
    cmp  rax, -1
    je   .ld_retry
    mov  [rsp+16], rax

    mov  rcx, rax
    lea  rdx, [savebuf]
    mov  r8d, 96 + WX*SY*WZ*2 + 1024   ; the whole savebuf (M42)
    lea  r9, [readOk]
    sub  rsp, 64
    mov  qword [rsp+32], 0
    call qword [p_ReadFile]
    add  rsp, 64
    mov  ebp, eax
    mov  rcx, [rsp+16]
    call qword [p_CloseHandle]
    test ebp, ebp
    jz   .ld_retry

    mov  dword [saveOldKind], 0
    lea  rsi, [savebuf]
    lea  rdi, [saveMagic]
    mov  ecx, 8
    repe cmpsb
    je   .ld_magic_ok
    ; ---- M57: MCASM7 is the M56 format: current ids, 104-byte header with
    ;      armorHp; no remap (only the magic moved on to MCASM8).
    lea  rsi, [savebuf]
    lea  rdi, [saveMagic7]
    mov  ecx, 8
    repe cmpsb
    jne  .ld_try6
    mov  dword [saveOldKind], 7
    jmp  .ld_magic_ok
.ld_try6:
    ; ---- M56: MCASM6 is the M53-M55 format: current ids and the 100-byte
    ;      header without the armor field; no remap, armorHp stays 0.
    lea  rsi, [savebuf]
    lea  rdi, [saveMagic6]
    mov  ecx, 8
    repe cmpsb
    jne  .ld_try5
    mov  dword [saveOldKind], 6
    jmp  .ld_magic_ok
.ld_try5:
    ; ---- M53: MCASM5 is the M49-M52 format: current ids and 100-byte header,
    ;      so it needs no remap; only the magic moved on to MCASM6.
    lea  rsi, [savebuf]
    lea  rdi, [saveMagic5]
    mov  ecx, 8
    repe cmpsb
    jne  .ld_try4
    mov  dword [saveOldKind], 5
    jmp  .ld_magic_ok
.ld_try4:
    ; ---- M49: MCASM4 has the current header layout but the old item ids
    ;      12 stick / 13 wood pick / 14 stone pick / 15 apple; remap +4.
    lea  rsi, [savebuf]
    lea  rdi, [saveMagic4]
    mov  ecx, 8
    repe cmpsb
    jne  .ld_try3
    mov  dword [saveOldKind], 4
    jmp  .ld_magic_ok
.ld_try3:
    ; ---- MCASM3: M39-M41 ids (11 workbench, 12 stick, 13 wood pick,
    ;      14 stone pick) and the old 96-byte header without dayTime; also +4.
    lea  rsi, [savebuf]
    lea  rdi, [saveMagicOld]
    mov  ecx, 8
    repe cmpsb
    jne  .ld_retry
    mov  dword [saveOldKind], 3
.ld_magic_ok:
    mov  eax, [rsi]
    cmp  eax, WX
    jne  .ld_retry
    mov  eax, [rsi+4]
    cmp  eax, SY
    jne  .ld_retry
    mov  eax, [rsi+8]
    cmp  eax, WZ
    jne  .ld_retry
    mov  r13d, [rsi+12]
    ; ---- the run count came straight out of the file and was never checked, so
    ;      a corrupt header (0xFFFFFFFF runs) made the loop walk far past the
    ;      320000-byte savebuf. Bound it by what was actually read.
    mov  eax, [readOk]
    mov  ecx, 100                   ; M42 header: 48 + 48 bag + 4 dayTime
    cmp  dword [saveOldKind], 0
    je   .ld_hdr_new
    cmp  dword [saveOldKind], 7
    jne  .ld_hdr_old
.ld_hdr_new:
    mov  ecx, 104                   ; M56/M57: + 4 armorHp
    jmp  .ld_hdr_sz
.ld_hdr_old:
    cmp  dword [saveOldKind], 3
    jne  .ld_hdr_sz
    mov  ecx, 96                    ; MCASM3 has no dayTime
.ld_hdr_sz:
    sub  eax, ecx
    jle  .ld_retry
    shr  eax, 1                     ; at most this many (len,value) pairs
    cmp  r13d, eax
    ja   .ld_retry

    ; ---- the stored player position has to be inside the world. Walking past
    ;      the edge used to be saved as-is, and every later session then started
    ;      outside the map: the camera sat in the void and nothing ever blocked
    ;      it, which reads exactly like a broken collision system (NOTES-M9).
    ;      A bad position is simply ignored, so the spawn the caller already
    ;      computed stays in place.
    movss xmm0, [rsi+16]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jb   .badpos
    mov  eax, WX
    cvtsi2ss xmm1, eax
    comiss xmm0, xmm1
    jae  .badpos
    movss xmm0, [rsi+20]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jb   .badpos
    mov  eax, SY
    cvtsi2ss xmm1, eax
    comiss xmm0, xmm1
    jae  .badpos
    movss xmm0, [rsi+24]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jb   .badpos
    mov  eax, WZ
    cvtsi2ss xmm1, eax
    comiss xmm0, xmm1
    jae  .badpos
    mov  eax, [rsi+16]
    mov  [pX], eax
    mov  eax, [rsi+20]
    mov  [pY], eax
    mov  eax, [rsi+24]
    mov  [pZ], eax
.badpos:
    mov  eax, [rsi+28]
    mov  [pYaw], eax
    mov  eax, [rsi+32]
    mov  [pPitch], eax
    mov  eax, [rsi+36]
    ; ---- M49: remap an old selected item id too (otherwise a saved apple or
    ;      pick would select a block or nothing after the renumber)
    cmp  dword [saveOldKind], 0
    je   .ld_sel_ok
    cmp  dword [saveOldKind], 5     ; MCASM5/6/7 already have the new item ids
    jae  .ld_sel_ok
    cmp  eax, 12
    jb   .ld_sel_ok
    cmp  eax, 15
    jg   .ld_sel_ok
    add  eax, 4
.ld_sel_ok:
    ; ---- M105: the selected id shares the 0..23 id space; reject garbage
    cmp  eax, B_WOOL
    jbe  .ld_sel_store
    xor  eax, eax
.ld_sel_store:
    mov  [saveSelBlock], eax

    ; ---- the bag: clamp what came out of the file. A corrupt block id would
    ;      index blockDef out of bounds the first time it is placed.
    lea  rdi, [hotbar]
    mov  ecx, 6
.ld_bag_ids:
    mov  eax, [rsi+40]
    ; ---- M49: old item ids 12..15 shift to 16..19; blocks 0..12 unchanged
    cmp  dword [saveOldKind], 0
    je   .ld_bag_new
    cmp  dword [saveOldKind], 5     ; MCASM5/6/7 already have the new item ids
    jae  .ld_bag_new
    cmp  eax, 12
    jb   .ld_bag_new
    cmp  eax, 15
    ja   .ld_bag_new
    add  eax, 4
.ld_bag_new:
    cmp  eax, 23                    ; M105: blocks 0..15, items 16..22, wool 23
    jbe  .ld_bag_id_ok
    xor  eax, eax
.ld_bag_id_ok:
    mov  [rdi], eax
    add  rsi, 4
    add  rdi, 4
    dec  ecx
    jnz  .ld_bag_ids
    lea  rdi, [hotbarCount]
    mov  ecx, 6
.ld_bag_counts:
    mov  eax, [rsi+40]
    cmp  eax, 64
    jbe  .ld_bag_cnt_ok
    mov  eax, 64
.ld_bag_cnt_ok:
    mov  [rdi], eax
    add  rsi, 4
    add  rdi, 4
    dec  ecx
    jnz  .ld_bag_counts
    ; ---- an empty slot carries no stock
    xor  ecx, ecx
    lea  rdx, [hotbar]
    lea  r10, [hotbarCount]
.ld_bag_tidy:
    cmp  ecx, 6
    jge  .ld_bag_done
    cmp  dword [rdx + rcx*4], 0
    jne  .ld_bag_next
    mov  dword [r10 + rcx*4], 0
.ld_bag_next:
    inc  ecx
    jmp  .ld_bag_tidy
.ld_bag_done:
    ; ---- M42 review: picks from disk start with full durability and a count
    ;      of 1 (they never stack). Other slots carry 0 durability.
    xor  ecx, ecx
    lea  rdx, [hotbar]
    lea  r10, [hotbarCount]
    lea  r11, [hotbarDur]
.pick_init:
    cmp  ecx, 6
    jge  .pick_init_done
    mov  eax, [rdx + rcx*4]
    mov  dword [r11 + rcx*4], 0
    cmp  eax, 17                    ; M49: wood pick
    je   .pick_init_wood
    cmp  eax, 18                    ; M49: stone pick
    jne  .pick_init_next
    mov  dword [r11 + rcx*4], 64
    jmp  .pick_init_cap
.pick_init_wood:
    mov  dword [r11 + rcx*4], 32
.pick_init_cap:
    cmp  dword [r10 + rcx*4], 1
    jle  .pick_init_next
    mov  dword [r10 + rcx*4], 1
.pick_init_next:
    inc  ecx
    jmp  .pick_init
.pick_init_done:
    ; ---- M42: dayTime at header+88, validated to 0..1; a bad value falls back
    ;      to morning instead of poisoning the sky.
    cmp  dword [saveOldKind], 3
    je   .ld_day_old
    movss xmm0, [rsi+40]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jb   .ld_day_bad
    comiss xmm0, [oneDay]
    jae  .ld_day_bad
    movss [dayTime], xmm0
    jmp  .ld_day_ok
.ld_day_bad:
    movss xmm0, [dayDefault]
    movss [dayTime], xmm0
.ld_day_ok:
    ; rsi walked 48 bytes through the bag; dayTime is at +40 (header+88).
    ; M56: a current save (kind 0) also carries armorHp at +44 and its runs
    ; start at header+96; older 100-byte headers go straight to the runs.
    cmp  dword [saveOldKind], 0
    je   .ld_day_new
    cmp  dword [saveOldKind], 7
    jne  .ld_day_nohdr
.ld_day_new:
    mov  eax, [rsi+44]
    test eax, eax
    jns  .ld_armor_pos
    xor  eax, eax
.ld_armor_pos:
    cmp  eax, 12
    jle  .ld_armor_ok
    mov  eax, 12
.ld_armor_ok:
    mov  [armorHp], eax
    add  rsi, 48                    ; runs at header+96 (savebuf+104)
    jmp  .ld_day_done
.ld_day_nohdr:
    mov  dword [armorHp], 0
    add  rsi, 44
    jmp  .ld_day_done
.ld_day_old:
    movss xmm0, [dayDefault]
    movss [dayTime], xmm0
    mov  dword [armorHp], 0
    add  rsi, 40                    ; MCASM3: runs right after the bag
.ld_day_done:

    lea  rdi, [blocks]
    mov  r12d, WX*SY*WZ
.dl:
    test r13d, r13d
    jz   .dl_done
    dec  r13d
    movzx eax, byte [rsi]
    movzx ebx, byte [rsi+1]
    add  rsi, 2
    ; ---- M36 review: clamp the RLE value to the real block set (a corrupt or
    ;      hostile save could carry 11..255 and the mesh pass would index
    ;      tileIndex with it). M105: real blocks are 0..15 and 23 (wool);
    ;      item ids 16..22 are not blocks and are rejected here.
    cmp  ebx, 15
    jbe  .dl_val_ok
    cmp  ebx, B_WOOL
    je   .dl_val_ok
    xor  ebx, ebx
.dl_val_ok:
    cmp  eax, r12d
    jle  .dn
    mov  eax, r12d
.dn:
    sub  r12d, eax
    mov  edx, eax
.rp:
    test edx, edx
    jz   .dl
    mov  [rdi], bl
    inc  rdi
    dec  edx
    jmp  .rp
.dl_done:
    ; ---- entities trail the runs; an older file simply ends before them
    mov  eax, [readOk]
    lea  rcx, [savebuf]
    add  rcx, rax
    sub  rcx, rsi
    jle  .ld_no_ent
    mov  edx, ecx
    call entity_load_from
.ld_no_ent:
    mov  eax, 1
    jmp  .done
.ld_retry:
    ; every path here already closed its handle, so retrying is just a another
    ; open - once, and only from the backup
    cmp  dword [loadTriedBak], 0
    jne  .fail
    mov  dword [loadTriedBak], 1
    mov  dword [loadFromBak], 1
    mov  eax, [rsp+48]
    lea  rdx, [saveBak]
    mov  rcx, [rdx + rax*8]
    mov  [rsp+24], rcx
    jmp  .ld_try
.fail:
    xor  eax, eax
.done:
    add  rsp, 104
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret
world_update_sand:
    ; sand above air falls one block per pass; returns the number of moves
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    xor  r15d, r15d
    mov  r12d, 20
.sdpass:
    xor  r13d, r13d
.sdz:
    xor  r14d, r14d
.sdx:
    mov  ebp, 1
.sdy:
    cmp  ebp, SY
    jge  .sdyd
    mov  eax, ebp
    imul eax, WX*WZ
    mov  ecx, r13d
    imul ecx, WX
    add  eax, ecx
    add  eax, r14d
    lea  rbx, [blocks]
    cmp  byte [rbx + rax], B_SAND
    jne  .sdynext
    cmp  byte [rbx + rax - WX*WZ], B_AIR
    jne  .sdynext
    mov  byte [rbx + rax - WX*WZ], B_SAND
    mov  byte [rbx + rax], B_AIR
    inc  r15d
.sdynext:
    inc  ebp
    jmp  .sdy
.sdyd:
    inc  r14d
    cmp  r14d, WX
    jl   .sdx
    inc  r13d
    cmp  r13d, WZ
    jl   .sdz
    dec  r12d
    jnz  .sdpass
    mov  eax, r15d
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; world_rebuild_chunk - ECX = cx, EDX = cz: recompute that chunk's column
;                       heights and recompile only its display list (plus the
;                       transparent one). Digging used to recompile all 25
;                       chunks, which is ~25 ms of work for one block.
; ---------------------------------------------------------------------------
world_rebuild_chunk:
    push rbx
    sub  rsp, 48
    mov  [rsp+16], ecx
    mov  [rsp+20], edx
    cmp  ecx, 0
    jl   .wrc_full
    cmp  ecx, NCH
    jge  .wrc_full
    cmp  edx, 0
    jl   .wrc_full
    cmp  edx, NCH
    jge  .wrc_full
    ; ---- M36 review: a block edited on a chunk edge changes the face culling
    ;      of the chunk next door. Rebuilding only the edited chunk left a
    ;      missing (or stale) face until the next full rebuild, so the compile
    ;      box is the 3x3 neighbourhood, clamped at the world edges.
    mov  eax, ecx
    dec  eax
    jns  .wrc_x0
    xor  eax, eax
.wrc_x0:
    mov  [cmpX0], eax
    mov  eax, ecx
    inc  eax
    cmp  eax, NCH
    jl   .wrc_x1
    mov  eax, NCH-1
.wrc_x1:
    mov  [cmpX1], eax
    mov  eax, edx
    dec  eax
    jns  .wrc_z0
    xor  eax, eax
.wrc_z0:
    mov  [cmpZ0], eax
    mov  eax, edx
    inc  eax
    cmp  eax, NCH
    jl   .wrc_z1
    mov  eax, NCH-1
.wrc_z1:
    mov  [cmpZ1], eax
    call world_heights
    call world_compile
    mov  dword [cmpX0], 0
    mov  dword [cmpZ0], 0
    mov  dword [cmpX1], NCH-1
    mov  dword [cmpZ1], NCH-1
    jmp  .wrc_out
.wrc_full:
    ; out of range: fall back to the whole world rather than silently skip
    call world_rebuild
.wrc_out:
    add  rsp, 48
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; grass_update_around - M207 (faithful 1.7.10 grass rules): ECX=x, EDX=y,
;   R8D=z. Scans the 3x3x3 box around a changed cell:
;   * grass(3) with a non-transparent solid block directly above (anything
;     other than air0/leaves6/water7/glass8) turns to dirt(2);
;   * dirt(2) with air directly above and a grass(3) neighbour horizontally
;     or directly below turns to grass(3).
;   Returns EAX=number of changed blocks; rebuilds meshes only if >0.
; ---------------------------------------------------------------------------
grass_update_around:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 56
    xor  r15d, r15d
    mov  [rsp+0], ecx               ; centre x
    mov  [rsp+4], edx               ; centre y
    mov  [rsp+8], r8d               ; centre z
    ; ranges clamped
    sub  ecx, 1
    jge  .gu_xlo
    xor  ecx, ecx
.gu_xlo:
    mov  [rsp+12], ecx              ; start x
    mov  eax, [rsp+0]
    add  eax, 1
    cmp  eax, WX-1
    jle  .gu_xhi
    mov  eax, WX-1
.gu_xhi:
    mov  [rsp+16], eax              ; end x
    mov  edx, [rsp+4]
    sub  edx, 1
    jge  .gu_ylo
    xor  edx, edx
.gu_ylo:
    mov  [rsp+20], edx              ; start y
    mov  eax, [rsp+4]
    add  eax, 1
    cmp  eax, SY-1
    jle  .gu_yhi
    mov  eax, SY-1
.gu_yhi:
    mov  [rsp+24], eax              ; end y
    mov  r8d, [rsp+8]
    sub  r8d, 1
    jge  .gu_zlo
    xor  r8d, r8d
.gu_zlo:
    mov  [rsp+28], r8d              ; start z
    mov  eax, [rsp+8]
    add  eax, 1
    cmp  eax, WZ-1
    jle  .gu_zhi
    mov  eax, WZ-1
.gu_zhi:
    mov  [rsp+32], eax              ; end z
    mov  r12d, [rsp+12]
.gu_x:
    cmp  r12d, [rsp+16]
    jg   .gu_done
    mov  r13d, [rsp+20]
.gu_y:
    cmp  r13d, [rsp+24]
    jg   .gu_next_x
    mov  r14d, [rsp+28]
.gu_z:
    cmp  r14d, [rsp+32]
    jg   .gu_next_y
    ; get block at (r12,r13,r14)
    mov  eax, r13d
    imul eax, WZ
    add  eax, r14d
    imul eax, WX
    add  eax, r12d
    lea  rsi, [blocks]
    movzx ebx, byte [rsi + rax]
    cmp  ebx, B_GRASS
    je   .gu_grass
    cmp  ebx, B_DIRT
    je   .gu_dirt
    jmp  .gu_next_z
.gu_grass:
    ; above block: out of world counts as air/transparent
    xor  ebp, ebp
    mov  edx, r13d
    inc  edx
    cmp  edx, SY
    jge  .gu_next_z                ; top of world: transparent above
    mov  ecx, edx
    imul ecx, WZ
    add  ecx, r14d
    imul ecx, WX
    add  ecx, r12d
    movzx ebp, byte [rsi + rcx]
    test ebp, ebp
    jz   .gu_next_z                ; air
    cmp  ebp, B_LEAVES
    je   .gu_next_z
    cmp  ebp, B_WATER
    je   .gu_next_z
    cmp  ebp, 8                    ; glass
    je   .gu_next_z
    mov  byte [rsi + rax], B_DIRT
    inc  r15d
    jmp  .gu_next_z
.gu_dirt:
    ; spread only if above is air
    mov  edx, r13d
    inc  edx
    cmp  edx, SY
    jge  .gu_next_z
    mov  ecx, edx
    imul ecx, WZ
    add  ecx, r14d
    imul ecx, WX
    add  ecx, r12d
    cmp  byte [rsi + rcx], B_AIR
    jne  .gu_next_z
    ; neighbour grass: x-1, x+1, z-1, z+1, y-1
    mov  [rsp+36], eax             ; save dirt index
    mov  edx, r12d
    dec  edx
    cmp  edx, 0
    jl   .gu_nx1
    mov  ecx, r13d
    imul ecx, WZ
    add  ecx, r14d
    imul ecx, WX
    add  ecx, edx
    cmp  byte [rsi + rcx], B_GRASS
    je   .gu_spread
.gu_nx1:
    mov  edx, r12d
    inc  edx
    cmp  edx, WX
    jge  .gu_nx2
    mov  ecx, r13d
    imul ecx, WZ
    add  ecx, r14d
    imul ecx, WX
    add  ecx, edx
    cmp  byte [rsi + rcx], B_GRASS
    je   .gu_spread
.gu_nx2:
    mov  edx, r14d
    inc  edx
    cmp  edx, WZ
    jge  .gu_nz1
    mov  ecx, r13d
    imul ecx, WZ
    add  ecx, edx
    imul ecx, WX
    add  ecx, r12d
    cmp  byte [rsi + rcx], B_GRASS
    je   .gu_spread
.gu_nz1:
    mov  edx, r14d
    dec  edx
    cmp  edx, 0
    jl   .gu_ny1
    mov  ecx, r13d
    imul ecx, WZ
    add  ecx, edx
    imul ecx, WX
    add  ecx, r12d
    cmp  byte [rsi + rcx], B_GRASS
    je   .gu_spread
.gu_ny1:
    mov  edx, r13d
    dec  edx
    cmp  edx, 0
    jl   .gu_no_neighbour
    mov  ecx, edx
    imul ecx, WZ
    add  ecx, r14d
    imul ecx, WX
    add  ecx, r12d
    cmp  byte [rsi + rcx], B_GRASS
    je   .gu_spread
.gu_no_neighbour:
    jmp  .gu_next_z
.gu_spread:
    mov  eax, [rsp+36]
    mov  byte [rsi + rax], B_GRASS
    inc  r15d
.gu_next_z:
    inc  r14d
    jmp  .gu_z
.gu_next_y:
    inc  r13d
    jmp  .gu_y
.gu_next_x:
    inc  r12d
    jmp  .gu_x
.gu_done:
    test r15d, r15d
    jz   .gu_out
    call world_rebuild
.gu_out:
    mov  eax, r15d
    add  rsp, 56
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; leaf_decay_around - M206 (faithful 1.7.10 leaf decay): ECX=x, EDX=y, R8D=z.
;   Scans the 9x9x9 box around the changed cell for leaf blocks (B_LEAVES=6).
;   A leaf survives only if some log (B_LOG=5) lies within Manhattan distance
;   4 (|dx|+|dy|+|dz| <= 4); otherwise it is cleared to air. Natural trees have
;   all canopy leaves within distance 2 of their trunk, so they stay intact.
;   Returns EAX = number of leaves removed; rebuilds the meshes only if >0.
; ---------------------------------------------------------------------------
leaf_decay_around:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 88
    mov  r12d, ecx                  ; changed x
    mov  r13d, edx                  ; changed y
    mov  r14d, r8d                  ; changed z
    xor  r15d, r15d                 ; removed count
    ; ---- outer box: x/y/z changed-4 .. changed+4 clamped to world
    mov  eax, r12d
    sub  eax, 4
    jge  .ld_xlo_ok
    xor  eax, eax
.ld_xlo_ok:
    mov  [rsp+0], eax               ; ox
    mov  eax, r12d
    add  eax, 4
    cmp  eax, WX-1
    jle  .ld_xhi_ok
    mov  eax, WX-1
.ld_xhi_ok:
    mov  [rsp+12], eax              ; endX
    mov  eax, r13d
    sub  eax, 4
    jge  .ld_ylo_ok
    xor  eax, eax
.ld_ylo_ok:
    mov  [rsp+16], eax              ; startY (kept for every x)
    mov  eax, r13d
    add  eax, 4
    cmp  eax, SY-1
    jle  .ld_yhi_ok
    mov  eax, SY-1
.ld_yhi_ok:
    mov  [rsp+20], eax              ; endY
    mov  eax, r14d
    sub  eax, 4
    jge  .ld_zlo_ok
    xor  eax, eax
.ld_zlo_ok:
    mov  [rsp+24], eax              ; startZ
    mov  eax, r14d
    add  eax, 4
    cmp  eax, WZ-1
    jle  .ld_zhi_ok
    mov  eax, WZ-1
.ld_zhi_ok:
    mov  [rsp+28], eax              ; endZ
.ld_ox:
    mov  eax, [rsp+0]
    cmp  eax, [rsp+12]
    jg   .ld_done
    mov  eax, [rsp+16]
    mov  [rsp+4], eax               ; oy
.ld_oy:
    mov  eax, [rsp+4]
    cmp  eax, [rsp+20]
    jg   .ld_next_x
    mov  eax, [rsp+24]
    mov  [rsp+8], eax               ; oz
.ld_oz:
    mov  eax, [rsp+8]
    cmp  eax, [rsp+28]
    jg   .ld_next_y
    ; check block at (ox,oy,oz) == leaves
    mov  eax, [rsp+4]
    imul eax, WZ
    add  eax, [rsp+8]
    imul eax, WX
    add  eax, [rsp+0]
    lea  rsi, [blocks]
    cmp  byte [rsi + rax], B_LEAVES
    jne  .ld_next_z
    ; ---- search logs within Manhattan distance 4 of this leaf
    mov  dword [rsp+36], -4         ; dy
.ld_dy:
    cmp  dword [rsp+36], 4
    jg   .ld_remove
    mov  eax, [rsp+36]
    cdq
    xor  eax, edx
    sub  eax, edx
    mov  [rsp+60], eax              ; |dy|
    mov  dword [rsp+40], -4         ; dz
.ld_dz:
    cmp  dword [rsp+40], 4
    jg   .ld_next_dy
    mov  eax, [rsp+40]
    cdq
    xor  eax, edx
    sub  eax, edx                   ; |dz|
    mov  [rsp+64], eax
    add  eax, [rsp+60]
    cmp  eax, 4
    jg   .ld_next_dz
    mov  dword [rsp+44], -4         ; dx
.ld_dx:
    cmp  dword [rsp+44], 4
    jg   .ld_next_dz
    mov  eax, [rsp+44]
    cdq
    xor  eax, edx
    sub  eax, edx                   ; |dx|
    add  eax, [rsp+64]
    add  eax, [rsp+60]
    cmp  eax, 4
    jg   .ld_next_dx
    ; candidate log coordinates with bounds check
    mov  eax, [rsp+0]
    add  eax, [rsp+44]
    cmp  eax, 0
    jl   .ld_next_dx
    cmp  eax, WX-1
    jg   .ld_next_dx
    mov  ecx, [rsp+4]
    add  ecx, [rsp+36]
    cmp  ecx, 0
    jl   .ld_next_dx
    cmp  ecx, SY-1
    jg   .ld_next_dx
    mov  edx, [rsp+8]
    add  edx, [rsp+40]
    cmp  edx, 0
    jl   .ld_next_dx
    cmp  edx, WZ-1
    jg   .ld_next_dx
    imul ecx, WZ
    add  ecx, edx
    imul ecx, WX
    add  ecx, eax
    lea  rsi, [blocks]
    cmp  byte [rsi + rcx], B_LOG
    je   .ld_keep
.ld_next_dx:
    inc  dword [rsp+44]
    jmp  .ld_dx
.ld_next_dz:
    inc  dword [rsp+40]
    jmp  .ld_dz
.ld_next_dy:
    inc  dword [rsp+36]
    jmp  .ld_dy
.ld_remove:
    mov  eax, [rsp+4]
    imul eax, WZ
    add  eax, [rsp+8]
    imul eax, WX
    add  eax, [rsp+0]
    lea  rsi, [blocks]
    mov  byte [rsi + rax], B_AIR
    inc  r15d
.ld_keep:
.ld_next_z:
    inc  dword [rsp+8]
    jmp  .ld_oz
.ld_next_y:
    inc  dword [rsp+4]
    jmp  .ld_oy
.ld_next_x:
    inc  dword [rsp+0]
    jmp  .ld_ox
.ld_done:
    test r15d, r15d
    jz   .ld_out
    call world_rebuild
.ld_out:
    mov  eax, r15d
    add  rsp, 88
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

world_rebuild:
    inc  dword [worldRebuildCount]     ; M131: runtime-only call counter for /fill probe
    sub  rsp, 40
    call world_heights
    call world_compile
    add  rsp, 40
    ret

; ============================================================================
section .data
align 16
quadTbl:
    dd 0.0, 1.0, 0.0
    dd 0.0, 1.0, 1.0
    dd 1.0, 1.0, 1.0
    dd 1.0, 1.0, 0.0
    dd 0.0, 0.0, 0.0
    dd 1.0, 0.0, 0.0
    dd 1.0, 0.0, 1.0
    dd 0.0, 0.0, 1.0
    dd 1.0, 0.0, 0.0
    dd 1.0, 1.0, 0.0
    dd 1.0, 1.0, 1.0
    dd 1.0, 0.0, 1.0
    dd 0.0, 0.0, 1.0
    dd 0.0, 1.0, 1.0
    dd 0.0, 1.0, 0.0
    dd 0.0, 0.0, 0.0
    dd 1.0, 0.0, 1.0
    dd 1.0, 1.0, 1.0
    dd 0.0, 1.0, 1.0
    dd 0.0, 0.0, 1.0
    dd 0.0, 0.0, 0.0
    dd 0.0, 1.0, 0.0
    dd 1.0, 1.0, 0.0
    dd 1.0, 0.0, 0.0

; per-face UV corner order, matching quadTbl's winding: 4 verts x (uIdx, vIdx).
; Faces in faceShade order: +y, -y, +x, -x, +z, -z.
; v is flipped here: texture row 0 is the TOP of the image (make_atlas writes
; PNG row 0 into atlas row 0, and glTexImage2D's first row is t=0), while the
; world's y=0 is the BOTTOM of a block. Using v=y directly put the grass fringe
; of grass_side at the bottom of the block.
quadUV:
    db 0,1, 0,0, 1,0, 1,1
    db 0,1, 1,1, 1,0, 0,0
    db 0,1, 0,0, 1,0, 1,1
    db 1,1, 1,0, 0,0, 0,1
    db 1,1, 1,0, 0,0, 0,1
    db 0,1, 0,0, 1,0, 1,1

faceShade:
    dd 1.00
    dd 0.45
    dd 0.82
    dd 0.72
    dd 0.66
    dd 0.58

tileBase:
    db 88, 168, 68, 0               ; 0 grass top
    db 134, 96, 64, 0               ; 1 dirt
    db 134, 96, 64, 0               ; 2 grass side
    db 128, 128, 128, 0             ; 3 stone
    db 199, 190, 141, 0             ; 4 sand
    db 70, 57, 38, 0                ; 5 log side
    db 130, 110, 80, 0              ; 6 log top
    db 90, 150, 80, 0               ; 7 leaves
    db 46, 96, 186, 0               ; 8 water
    db 200, 226, 236, 0             ; 9 glass
    db 122, 122, 122, 0             ; 10 cobblestone
    db 162, 130, 78, 0              ; 11 planks
    db 140, 100, 50, 0              ; 12 stick
    db 150, 115, 70, 0              ; 13 wood pick
    db 128, 128, 128, 0             ; 14 stone pick
    db 162, 130, 78, 0              ; 15 workbench
    db 198, 40, 36, 0               ; 16 apple (item, never placed)
    db 132, 132, 132, 0             ; 17 stone bricks
    db 150, 100, 55, 0              ; 18 leather
    db 232, 140, 140, 0             ; 19 porkchop
    db 214, 196, 150, 0             ; 20 sandstone (M53)
    db 150, 100, 55, 0              ; 21 leather tunic (M56)
    db 110, 122, 100, 0             ; 22 mossy cobblestone (M57)
    db 210, 190, 140, 0             ; 23 chiseled sandstone (M57)
    db 226, 220, 205, 0             ; 24 wool (M105 block 23, tile 24)

tileIndex:
    times 16 db 3                   ; air (unused)
    times 16 db 3                   ; stone
    times 16 db 1                   ; dirt
    db 0, 1, 2, 2, 2, 2, 3, 3, 3, 3 ; grass: top / bottom / sides
    times 6 db 3
    times 16 db 4                   ; sand
    db 6, 6, 5, 5, 5, 5, 0, 0, 0, 0 ; log: top / bottom / sides
    times 6 db 5
    times 16 db 7                   ; leaves
    times 16 db 8                   ; water
    times 16 db 9                   ; glass
    times 16 db 10                  ; cobblestone
    times 16 db 11                  ; planks
    times 16 db 15                  ; workbench (block 11, tile 15)
    times 16 db 17                  ; M49 stone bricks (block 12, tile 17)
    times 16 db 20                  ; M53 sandstone (block 13, tile 20)
    times 16 db 22                  ; M57 mossy cobblestone (block 14, tile 22)
    times 16 db 23                  ; M57 chiseled sandstone (block 15, tile 23)
    times 16 db 12                  ; M49 stick (item 16, tile 12)
    times 16 db 13                  ; M49 wood pick (item 17, tile 13)
    times 16 db 14                  ; M49 stone pick (item 18, tile 14)
    times 16 db 16                  ; M49 apple (item 19, tile 16)
    times 16 db 18                  ; M51 leather (item 20, tile 18)
    times 16 db 19                  ; M51 porkchop (item 21, tile 19)
    times 16 db 21                  ; M56 leather tunic (item 22, tile 21)
    times 16 db 24                  ; M105 wool (block 23, tile 24)

; block properties, one 4-byte row per block type:
;   solid       - blocks movement (collision + entity + raycast stop)
;   liquid      - swimmable: slower walk, light gravity, space swims up
;   replaceable - placing into this cell overwrites it (air, water)
;   alpha       - 255 opaque, 0 fully see-through
; Everything that asks "is this block in the way" goes through this table now
; instead of the old "type != air" tests scattered over six call sites.
blockDef:
    db 0, 0, 1,   0     ; 0 air
    db 1, 0, 0, 255     ; 1 stone
    db 1, 0, 0, 255     ; 2 dirt
    db 1, 0, 0, 255     ; 3 grass
    db 1, 0, 0, 255     ; 4 sand
    db 1, 0, 0, 255     ; 5 log
    db 0, 0, 0, 255     ; 6 leaves - walk through them, like the real game
    db 0, 1, 1, 140     ; 7 water - swimmable, replaceable
    db 1, 0, 0, 160     ; 8 glass
    db 1, 0, 0, 255     ; 9 cobblestone
    db 1, 0, 0, 255     ; 10 planks
    db 1, 0, 0, 255     ; 11 workbench (solid, placeable)
    db 1, 0, 0, 255     ; 12 stone bricks (M49, solid, placeable)
    db 1, 0, 0, 255     ; 13 sandstone (M53, solid, placeable)
    db 1, 0, 0, 255     ; 14 mossy cobblestone (M57, solid, placeable)
    db 1, 0, 0, 255     ; 15 chiseled sandstone (M57, solid, placeable)
    db 0, 0, 0, 0       ; 16 stick (item)
    db 0, 0, 0, 0       ; 17 wood pick (item)
    db 0, 0, 0, 0       ; 18 stone pick (item)
    db 0, 0, 0, 0       ; 19 apple (item)
    db 0, 0, 0, 0       ; 20 leather (item, M51)
    db 0, 0, 0, 0       ; 21 porkchop (item, M51)
    db 0, 0, 0, 0       ; 22 leather tunic (item, M56)
    db 1, 0, 0, 255     ; 23 wool (M105, solid, opaque, not replaceable)

quarterUV dd 0.125              ; 1/8: 8x8 tiles (M44)
oneF      dd 1.0
halfF     dd 0.5
spawnBestX dd 0
spawnBestY dd -1
spawnBestZ dd 0
curLight  dd 1.0
lightFall dd 0.18
lightMin  dd 0.10
inv255    dd 0.003921569           ; blockDef alpha byte -> 0..1
uvU0 dd 0.0
uvV0 dd 0.0
uvU1 dd 0.5
uvV1 dd 0.5

world_chunks dd NCH*NCH
world_nch    dd NCH
worldRebuildCount dd 0                  ; M131: runtime-only world_rebuild call counter
; ---- M35: the world size, exported so the chat `/tp` clamp does not have to
;      repeat the literals (they drifted apart once already when the map grew)
wxDim        dd WX
syDim        dd SY
wzDim        dd WZ
cmpX0        dd 0
cmpX1        dd NCH-1
cmpZ0        dd 0
cmpZ1        dd NCH-1
quadCount dd 0
litFaces dd 0
shadowFaces dd 0
transQuads dd 0
leafQuads dd 0
dbgLeafTile db 0
curAlpha  dd 1.0
align 4
faceCount times 6 dd 0
texLoaded dd 0
bytesRead dd 0
census times 24 dd 0             ; ids 0..23; MUST match CENSUS_N in check_tables (M105)
written   dd 0
saveSelBlock dd 1
saveMagic db 'MCASM8', 0, 0
saveMagic7 db 'MCASM7', 0, 0
saveMagic6 db 'MCASM6', 0, 0
saveMagic5 db 'MCASM5', 0, 0
saveMagic4 db 'MCASM4', 0, 0
saveMagicOld db 'MCASM3', 0, 0
saveOldKind dd 0
oneDay     dd 1.0
dayDefault dd 0.28
szSavePath db 'logs\world.mcsav', 0
; the selftest probes edit the world and save it; they use their own file so a
; verification run never overwrites what the player is actually playing
szTestPath db 'logs\world.playtest.mcsav', 0
; M22: each mode owns a file. The server keeps its world here so a client can
; never overwrite it, and a probe run stays out of the player's save.
szServerPath db 'logs\world-server.mcsav', 0
szSaveTmp   db 'logs\world.mcsav.tmp', 0
szTestTmp   db 'logs\world.playtest.mcsav.tmp', 0
szServerTmp db 'logs\world-server.mcsav.tmp', 0
szSaveBak   db 'logs\world.mcsav.bak', 0
szTestBak   db 'logs\world.playtest.mcsav.bak', 0
szServerBak db 'logs\world-server.mcsav.bak', 0
align 8
saveReal: dq szSavePath, szTestPath, szServerPath
saveTmp:  dq szSaveTmp, szTestTmp, szServerTmp
saveBak:  dq szSaveBak, szTestBak, szServerBak
saveMode    dd 0
saveAtomic  dd 0
saveBakOk   dd 0
loadFromBak dd 0
loadTriedBak dd 0
testSave   dd 0
tLeafY dd 0
tDX dd 0
tDZ dd 0
readOk dd 0
pathAtlas db "assets\atlas.bin", 0

section .bss
align 16
; worst case RLE is one (len,value) pair per block, the header is 96 bytes and
; the entity section can add a few hundred more. The old size (+64) was 32
; bytes short of header+runs alone, so a high-entropy save overwrote wreckbuf
; and then the live blocks array (M36 review).
savebuf resb 96 + WX*SY*WZ*2 + 1024
align 8
wreckbuf resb 96
align 16
blocks resb WX*SY*WZ
align 16
heights resb WX*WZ
align 16
atlas resb 128*128*4
