; ============================================================================
;  VOXELASM - Minecraft 1.7.10-style voxel sandbox in x86-64 assembly
;  M1: voxel chunk (16x64x16) + face-culled meshing + display list
;
;  No CRT. NASM x64 / Win64 ABI / Win32 + opengl32.
;  All Win32/GL entry points are resolved at startup (imports_init) and called
;  through pointer slots, because ld's import thunks are unreliable here.
; ============================================================================
default rel
bits 64

%define WM_DESTROY            0x0002
%define WM_MOVE               0x0003
%define WM_SIZE               0x0005
%define WM_CLOSE              0x0010
%define WM_KEYDOWN            0x0100
%define WM_MOUSEWHEEL         0x020A
%define VK_ESCAPE             0x1B
%define CS_OWNDC              0x0020
%define WS_OVERLAPPEDWINDOW   0x00CF0000
%define CW_USEDEFAULT         0x80000000
%define WM_CHAR               0x0102
%define LOGBUF                8192    ; the selftest log; probes keep growing it
%define CHATMAX               4       ; lines on screen
%define CHATLEN               72      ; bytes per line
%define CHATHIST_N            8       ; M142: chat input history ring slots
%define SW_SHOW               5
%define PM_REMOVE             1
%define GENERIC_WRITE         0x40000000
%define CREATE_ALWAYS         2
%define FILE_ATTRIBUTE_NORMAL 0x80

%define GL_COLOR_BUFFER_BIT   0x00004000
%define GL_DEPTH_BUFFER_BIT   0x00000100
%define GL_PROJECTION         0x1701
%define GL_MODELVIEW          0x1700
%define GL_DEPTH_TEST         0x0B71
%define GL_VERSION            0x1F02
%define GL_RGBA               0x1908
%define GL_UNSIGNED_BYTE      0x1401
%define GL_BLEND              0x0BE2
%define GL_ALPHA_TEST         0x0BC0
%define GL_GREATER            0x0204
%define GL_SRC_ALPHA          0x0302
%define GL_ONE_MINUS_SRC_ALPHA 0x0303
%define GL_QUADS              0x0007
%define GL_CULL_FACE          0x0B44
%define GL_BACK               0x0405
; inventory panel dimensions: one place for the counts, so the hit test, the
; cell drawing and the recipe row cannot drift apart
%define INVCELLS             16    ; M105: blocks 1..15 + wool 23 fill the 4x4 grid
%define INVGRID              16    ; 4x4 cells drawn (16 placeable blocks)
%define NRECIPE              12
%define BTNCOLS              3
%define GIVEMAX              384    ; 6 stacks: /give is a debug door, not a cheat
%define GL_PROJECTION_MATRIX  0x0BA7
%define GL_MODELVIEW_MATRIX   0x0BA6
%define GL_TEXTURE_2D         0x0DE1
%define GL_LIGHTING           0x0B50
%define GL_LIGHT_MODEL_AMBIENT 0x0B53
%define GL_COLOR_MATERIAL     0x0B57
%define GL_FRONT_AND_BACK     0x0408
%define GL_AMBIENT_AND_DIFFUSE 0x1602
%define GL_LINES              0x0001
%define B_WOOL                23       ; M105: shared block/item id (sparse real block)

%define WNDCLASSEXA_SIZE 80
%define PFD_SIZE         40
%define FRAMES_SELFTEST  120
%define READ_W           640
%define READ_H           360

%macro WINAPI 1
    sub  rsp, 32
    call qword [p_%1]
    add  rsp, 32
%endmacro

%macro WINAPI1 2
    sub  rsp, 48
    mov  qword [rsp+32], %2
    call qword [p_%1]
    add  rsp, 48
%endmacro

; ============================================================================
section .text
global _start
global toast_show
global WndProc
global weatherForce

extern imports_init
extern p_GetModuleHandleA, p_GetCommandLineA, p_ExitProcess, p_Sleep
extern p_RegisterClassExA, p_CreateWindowExA, p_DefWindowProcA, p_DestroyWindow
extern p_ShowWindow, p_GetDC, p_ReleaseDC, p_DescribePixelFormat
extern p_PeekMessageA, p_TranslateMessage, p_DispatchMessageA, p_PostQuitMessage
extern p_ChoosePixelFormat, p_SetPixelFormat, p_SwapBuffers
extern p_wglCreateContext, p_wglMakeCurrent, p_wglDeleteContext
extern p_CreateFileA, p_WriteFile, p_CloseHandle, p_GetTickCount64, p_SetFilePointer
extern p_QueryPerformanceCounter, p_QueryPerformanceFrequency, p_GetSystemMetrics
extern p_glClearColor, p_glClear, p_glViewport, p_glEnable
extern p_glMatrixMode, p_glLoadIdentity, p_glLoadMatrixf
extern p_glTranslatef, p_glRotatef, p_glGetString, p_glGetError
extern p_glTexImage2D
extern p_glReadPixels, p_glCallList, p_GetAsyncKeyState
extern p_glBlendFunc, p_glDepthMask, p_glDisable, p_glAlphaFunc
extern p_glColor4f, p_glBegin, p_glEnd, p_glTexCoord2f, p_glVertex3f, p_glGetFloatv
extern p_glCullFace, p_glFogf, p_glFogfv, p_glFogi, p_glColorMaterial, p_glLightModelfv
extern p_glLineWidth
extern p_PlaySoundA
extern net_init, net_shutdown, net_poll
extern net_send_block, net_send_player
extern netRxMessages, netTxMessages, netConnected, netMode, netPeerLive
extern netBlocksApplied, netLastBlock
extern netPeerX, netPeerY, netPeerZ
extern p_GetLastError
extern p_GetCursorPos, p_SetCursorPos, p_ClientToScreen, p_GetClientRect, p_GetForegroundWindow
extern p_LoadLibraryA, p_GetProcAddress
extern world_gen, world_compile, world_get_block, world_set_block, world_rebuild, worldRebuildCount
extern rain_tick, rain_draw, rainOn, rainT, rainFade, lightning, rainFreeze
extern szBrokenMsg
extern snow_tick, snow_draw, snowOn, snowT, snowFade
extern sky_draw
extern world_surface_top
extern world_chunks, world_nch, world_rebuild_chunk
extern wxDim, syDim, wzDim
extern world_setup_texture, quadCount, faceCount, texLoaded, world_census, census
extern world_update_sand, world_save, world_load, saveSelBlock, world_find_spawn, tileIndex, testSave, blockDef
extern saveMode, saveAtomic, saveBakOk, loadFromBak, save_pick, save_wreck
extern itemReach2
extern litFaces, shadowFaces, transQuads, curAlpha, leafQuads, dbgLeafTile
extern player_reset, player_tick, ray_hit, player_set_dt, sinf, cosf, floorf
extern player_hurt
extern pig_init, pig_tick, pig_draw, pigX, pigY, pigZ, pigMoved
extern mobCount, mobX, mobY, mobZ, mobYaw, mobType, itemT, item_spawn
extern itemX, itemY, itemZ, itemVY, itemRot, itemLife, itemDelay, item_spawn_delay
extern mobHp, mobTimer, mobMoving, mobLegPhase, mobMax
extern mobDetour, mobDetourSide
extern mobFlee, pigFlee
extern mobFuse, pigFuse, pigSpeedNow     ; M123: creeper fuse + speed scalars
extern mobShootCd, pigShootCd            ; M128: skeleton shot cooldown
extern mobSpiderCd, pigSpiderCd          ; M133: spider pounce cooldown
extern mobSpiderLeap, pigSpiderLeap      ; M133: spider pounce boost timer
extern mobSpiderBiteCd, pigSpiderBiteCd  ; M133: spider bite cooldown
extern arrowX, arrowY, arrowZ, arrowVX, arrowVY, arrowVZ, arrowLife, arrowActive
extern mob_arrow_tick, mob_arrow_draw, mob_arrow_clear
extern pigLegPhase, randSeed, sheepRandSeed, savedRand  ; M123: probe snapshots
extern chickenRandSeed           ; M136: chicken-only wander stream
extern mobHits, mobKilled, mobHurt, mob_count_zombies, zombieTicks
extern mob_damage, mob_drop_item
extern zombie_burn_tick, burnT
extern mob_hit_scan, mob_place_front
extern pigType, pigTimer, pigMoving, pigHp, pigYaw, mob_load, mob_store, curMobIdx
extern pig_tick_one
extern atan2_approx
extern mobStepUps, mobDetours
extern mobGroans
extern biteCd, groanCd, herdMoved
extern netReconnects
extern net_send_chat, netChatBuf, netChatPending
extern item_spawn, item_tick, item_draw, itemPicked, itemSpawned
extern particles_burst, particles_tick, particles_draw  ; M90 block-break debris
extern pArr, partNext, pSpd     ; M107: wool_probe snapshots/restores particle state
extern peer_draw
extern pX, pY, pZ, pVX, pVY, pVZ, pYaw, pPitch, pEyeX, pEyeY, pEyeZ, pOnGround
extern pFallStart, inWater, deltaT, gravityDt
extern pHealth, pDeaths
extern world_chunks
extern player_collide_at
extern hitX, hitY, hitZ, rayOk
extern rayScratch               ; M134: 40 B ray_hit scratch snapshot for repair_probe

; ---------------------------------------------------------------------------
_start:
    and  rsp, -16
    sub  rsp, 0x900
    ; ---- M87: [rsp..rsp+31] is the Win64 home space for the direct internal
    ;      calls made from this frame (cmd_has, world_gen, ...).  Keep live
    ;      locals out of it: hwnd lives at [rsp+0x60], the named flags start at
    ;      +0x28 (playtest), +0x30 (selftest), +0x50 (shot); +0x00..+0x1f are
    ;      scratch/home only.  (hwnd used to sit at +0x08, inside the home
    ;      area: safe only as long as no callee ever spills to its home.)

    call imports_init
    test eax, eax
    jnz  .noimports
    ; ---- M111/M114: high-resolution frame clock for interactive real dt.
    ;      Only trust QueryPerformanceFrequency when it returns nonzero AND
    ;      stored a positive frequency. On failure qpcOk stays 0 and qpcFreq
    ;      becomes 1000: the frame loop then accumulates GetTickCount64
    ;      milliseconds in place of ticks, so dt=ms/1000 and the log's
    ;      ticks*1000/qpcFreq conversion remain well defined (no divide by 0).
    mov  dword [qpcOk], 0
    mov  qword [qpcFreq], 1000
    lea  rcx, [qpcFreq]
    WINAPI QueryPerformanceFrequency
    test eax, eax
    jz   .qpf_bad
    cmp  qword [qpcFreq], 0
    jle  .qpf_bad
    mov  dword [qpcOk], 1
    jmp  .qpf_done
.qpf_bad:
    mov  qword [qpcFreq], 1000
    mov  dword [qpcOk], 0
.qpf_done:

    xor  ecx, ecx
    WINAPI GetModuleHandleA
    mov  r13, rax

    ; ---- WNDCLASSEXA @ rsp+0x100
    lea  rdi, [rsp+0x100]
    xor  eax, eax
    mov  ecx, WNDCLASSEXA_SIZE/8
    rep  stosq
    mov  dword [rsp+0x100], WNDCLASSEXA_SIZE
    mov  dword [rsp+0x104], CS_OWNDC
    lea  rax, [WndProc]
    mov  [rsp+0x108], rax
    mov  [rsp+0x118], r13
    lea  rax, [szClass]
    mov  [rsp+0x140], rax
    lea  rcx, [rsp+0x100]
    WINAPI RegisterClassExA

    ; ---- CreateWindowExA
    sub  rsp, 96
    mov  eax, CW_USEDEFAULT
    mov  [rsp+32], rax
    mov  [rsp+40], rax
    mov  qword [rsp+48], 1280
    mov  qword [rsp+56], 720
    mov  qword [rsp+64], 0
    mov  qword [rsp+72], 0
    mov  [rsp+80], r13
    mov  qword [rsp+88], 0
    xor  ecx, ecx
    lea  rdx, [szClass]
    lea  r8,  [szTitle]
    mov  r9d, WS_OVERLAPPEDWINDOW
    call qword [p_CreateWindowExA]
    add  rsp, 96
    mov  [rsp+0x60], rax
    mov  [hwndMain], rax
    test rax, rax
    jz   .fail
    ; real client size drives the viewport and the screenshot readback
    lea  rdx, [rect]
    mov  rcx, rax
    WINAPI GetClientRect
    mov  eax, [rect+8]
    test eax, eax
    jz   .no_client
    mov  [vpW], eax
    mov  eax, [rect+12]
    mov  [vpH], eax
.no_client:
    mov  rcx, [rsp+0x60]
    WINAPI GetDC
    mov  r14, rax

    ; ---- pixel format
    lea  rdi, [rsp+0x200]
    xor  eax, eax
    mov  ecx, PFD_SIZE/8
    rep  stosq
    mov  word [rsp+0x200], PFD_SIZE
    mov  word [rsp+0x202], 1
    mov  dword [rsp+0x204], 0x25
    mov  byte [rsp+0x209], 32
    mov  byte [rsp+0x217], 24
    mov  rcx, r14
    lea  rdx, [rsp+0x200]
    WINAPI ChoosePixelFormat
    mov  ebx, eax
    mov  rcx, r14
    mov  edx, ebx
    lea  r8,  [rsp+0x200]
    WINAPI SetPixelFormat
    mov  rcx, r14
    mov  edx, ebx
    mov  r8d, PFD_SIZE
    lea  r9,  [rsp+0x250]
    WINAPI DescribePixelFormat
    movzx eax, byte [rsp+0x259]
    mov  [pfColor], rax
    movzx eax, byte [rsp+0x267]
    mov  [pfDepth], rax
    mov  [pfIndex], rbx

    mov  rcx, r14
    WINAPI wglCreateContext
    mov  r15, rax
    test rax, rax
    jz   .fail
    mov  rcx, r14
    mov  rdx, r15
    WINAPI wglMakeCurrent

    ; ---- cursor lock centre (client centre in screen coords)
    mov  rcx, [rsp+0x60]
    lea  rdx, [rsp+0x260]
    WINAPI GetClientRect
    mov  eax, [rsp+0x268]
    shr  eax, 1
    mov  [rsp+0x270], eax
    mov  eax, [rsp+0x26C]
    shr  eax, 1
    mov  [rsp+0x274], eax
    mov  rcx, [rsp+0x60]
    lea  rdx, [rsp+0x270]
    WINAPI ClientToScreen
    mov  eax, [rsp+0x270]
    mov  [centerX], eax
    mov  eax, [rsp+0x274]
    mov  [centerY], eax
    ; park the cursor in the middle once, so the first frame does not read a
    ; huge delta and snap the view somewhere random. Scripted runs (selftest,
    ; playtest, grab, shot) leave the desktop cursor alone.
    cmp  qword [rsp+0x30], 0
    jne  .no_park
    cmp  qword [rsp+0x28], 0
    jne  .no_park
    mov  ecx, eax
    mov  edx, [centerY]
    mov  ecx, [centerX]
    WINAPI SetCursorPos
.no_park:

    ; ---- selftest?
    xor  ebx, ebx                   ; ebx = 0/1 result (M86)
    lea  rcx, [szSelftest]
    call cmd_has                    ; M86: whole-word match (was a substring scan)
    test eax, eax
    jz   .scan_end
    mov  ebx, 1
.scan_end:
    mov  [rsp+0x30], rbx
    ; ---- playtest?
    xor  ebx, ebx                   ; ebx = 0/1 result (M86)
    lea  rcx, [szPlaytest]
    call cmd_has                    ; M86: whole-word match (was a substring scan)
    test eax, eax
    jz   .pscan_end
    mov  ebx, 1
.pscan_end:
    mov  [rsp+0x28], rbx
    mov  [isInteractive], ebx       ; 1 when selftest mode, 0 in the real game
    ; ---- playtest probes edit the world and save it: keep them away from the
    ;      player's own save file
    mov  [testSave], ebx
    ; ---- shot?  fixed camera, one frame, dump logs/shot.rgba
    xor  ebx, ebx                   ; ebx = 0/1 result (M86)
    lea  rcx, [szShot]
    call cmd_has                    ; M86: whole-word match (was a substring scan)
    test eax, eax
    jz   .sscan_end
    mov  ebx, 1
.sscan_end:
    mov  [rsp+0x50], rbx

    ; ---- GL state
    mov  ecx, GL_DEPTH_TEST
    WINAPI glEnable

    ; ---- back-face culling: every face in quadTbl is wound counter-clockwise
    ;      when seen from outside, so half the fragment work was being thrown
    ;      away by the depth test anyway
    mov  ecx, GL_CULL_FACE
    WINAPI glEnable
    mov  ecx, GL_BACK
    WINAPI glCullFace

    ; ---- alpha test: cut out the transparent holes of leaves / glass
    mov  ecx, GL_ALPHA_TEST
    WINAPI glEnable
    mov  ecx, GL_GREATER
    movss xmm1, [alphaCutoff]       ; glAlphaFunc is (GLenum, GLclampf): the
    WINAPI glAlphaFunc              ; threshold is a float, so it goes in xmm1,
                                    ; not in rdx (which held a stale value)
                                    ; 0.05, not 0.5: the cutoff must only kill the
                                    ; fully transparent pixels of leaves/glass.
                                    ; At 0.5 a water fragment (alpha = 140/255 from
                                    ; blockDef) vanishes entirely the moment that
                                    ; value is tuned below 0.5 - measured by
                                    ; setting it to 0.25 and watching the whole
                                    ; surface go away.
    ; ---- fog: linear, tinted to the current sky colour. Without it the far
    ;      edge of the 80x80 map just stops at a hard line against the sky.
    mov  ecx, 0x0B60                ; GL_FOG
    WINAPI glEnable
    ; ---- exponential fog with a small density. Setting GL_FOG_MODE to LINEAR
    ;      did not take effect here (the mode stayed GL_EXP, whose default
    ;      density of 1.0 swallows everything past one block), so the density is
    ;      what is tuned instead: exp(-0.015*d) is 0.86 at 10 blocks and 0.47 at
    ;      50, which is a gentle fade rather than a wall.
    mov  ecx, 0x0B62                ; GL_FOG_DENSITY
    lea  rdx, [fogDensity]          ; pointer form: the float form (glFogf) did
    WINAPI glFogfv                  ; not reach the driver, the colour one did

    movss xmm0, [skyR]
    movss xmm1, [skyG]
    movss xmm2, [skyB]
    movss xmm3, [one]
    WINAPI glClearColor

    ; ---- M27: lighting is used as a *scale*, not as lighting. The vertex
    ;      colours baked into the chunk display lists hold relative light (sky
    ;      visibility times the face shade); with colour material, glColor sets
    ;      the material ambient, and the light model ambient - one float, set
    ;      once per frame - multiplies it. No light source is ever enabled, so
    ;      the diffuse term is zero and the result is exactly vertexColour * sun.
    ;      That is what lets dusk reach the blocks without recompiling 25
    ;      display lists every time the sun moves.
    mov  ecx, GL_COLOR_MATERIAL
    WINAPI glEnable
    mov  ecx, GL_FRONT_AND_BACK
    mov  edx, GL_AMBIENT_AND_DIFFUSE
    WINAPI glColorMaterial

    mov  ecx, GL_PROJECTION
    WINAPI glMatrixMode
    lea  rcx, [matProj]
    WINAPI glLoadMatrixf
    mov  ecx, GL_MODELVIEW
    WINAPI glMatrixMode

    ; ---- texture atlas
    mov  ecx, 0x0DE1                ; GL_TEXTURE_2D
    WINAPI glEnable
    call world_setup_texture
    WINAPI glGetError
    mov  [texErr], rax

    call world_gen
    call world_census
    call world_compile
    call player_reset

    ; spawn on real ground: the default column is under a tree, so the player
    ; used to start on top of the canopy and looked like they were floating
    call world_find_spawn
    cvtsi2ss xmm0, eax
    movss [pY], xmm0

    ; ---- interactive mode: pick up the save file if there is one. This runs
    ;      after player_reset so the stored player position survives the load.
    ; ---- the herd exists before the save is read, so a save that carries mob
    ;      positions wins over the generated ring
    call pig_init
    ; ---- M137: daytime natural chicken spawn state is runtime-only and fresh
    mov  dword [chickenSpawnT], 0
    mov  dword [chickenSpawnSeed], 0x5A17C0DE

    ; ---- interactive mode only: pick up the save file. selftest / playtest runs
    ;      must not read the player's world (isInteractive holds the playtest
    ;      flag - the name is backwards, see NOTES-M9), so gate on both flags
    cmp  qword [rsp+0x30], 0        ; selftest
    jne  .no_autoload
    cmp  dword [isInteractive], 0   ; playtest
    jne  .no_autoload
    call world_load
    test eax, eax
    jz   .no_autoload
    mov  ecx, [saveSelBlock]
    call set_sel_block
    call world_rebuild

.no_autoload:


    ; ---- dump mode: write the live GL matrices once, for comparing the
    ;      interactive camera path against the shot camera path
    lea  rcx, [szDump]
    call cmd_has                    ; M86: whole-word match (was a substring scan)
    test eax, eax
    jz   .dscan_end
    mov  dword [dumpMode], 1
.dscan_end:

    ; ---- grab mode: run the interactive path for two seconds, then dump the
    ;      real player view and leave (used to check what the player sees)
    lea  rcx, [szGrab]
    call cmd_has                    ; M86: whole-word match (was a substring scan)
    test eax, eax
    jz   .gscan_end
    mov  dword [grabMode], 1
.gscan_end:

    ; ---- M125: "migrate": hidden/scripted save round-trip for the drop
    ;      migration check. Normal save autoload still runs (selftest/playtest
    ;      flags stay clear); .loop_done saves once before exiting.
    lea  rcx, [szMigrateArg]
    call cmd_has
    test eax, eax
    jz   .mscan_end
    mov  dword [migrateMode], 1
.mscan_end:

    ; ---- M114: scripted/non-interactive run modes keep the fixed 1/60 step and
    ;      never use the real-time clock or the interactive nap.  Only the four
    ;      run modes below plus M125 migrate are scripted: selftest, playtest,
    ;      shot, grab and migrate.
    ;      server/connect stay interactive (they need real-time ticking); inv,
    ;      pause, debug, text, stock, chat, night, dump, longrun ... are
    ;      modifiers on a run (scripted only when combined with one of the four
    ;      run modes, otherwise they are interactive).  scriptMode is cleared
    ;      here before any WndProc message can be dispatched (PeekMessage only
    ;      runs inside the frame loop) and is read by WndProc's .wheel gate.
    mov  dword [scriptMode], 0
    cmp  qword [rsp+0x30], 0        ; selftest
    jne  .script_set
    cmp  qword [rsp+0x28], 0        ; playtest
    jne  .script_set
    cmp  qword [rsp+0x50], 0        ; shot
    jne  .script_set
    cmp  dword [grabMode], 0        ; grab
    jne  .script_set
    cmp  dword [migrateMode], 0     ; M125: migrate
    je   .script_done
.script_set:
    mov  dword [scriptMode], 1
.script_done:
    ; ---- M125: keep scripted runs (selftest/playtest/shot/grab) hidden from
    ;      the start and only show the window for interactive/server/connect.
    ;      GetDC/WGL/glReadPixels work on the hidden window created above.
    cmp  dword [scriptMode], 0
    jne  .no_show
    mov  rcx, [rsp+0x60]
    mov  edx, SW_SHOW
    WINAPI ShowWindow
.no_show:

    ; ---- "inv" argument: start with the block panel open (for screenshots)
    lea  rcx, [szInv]
    call cmd_has                    ; M86: whole-word match (was a substring scan)
    test eax, eax
    jz   .is_scan_end
    mov  dword [invOpen], 1

.is_scan_end:

    ; ---- "pause" argument: start with the menu open (for screenshots)
    lea  rcx, [szPause]
    call cmd_has                    ; M86: whole-word match (was a substring scan)
    test eax, eax
    jz   .pz_end
    mov  dword [paused], 1

.pz_end:

    ; ---- "debug" argument: start with the F3 overlay on (for screenshots)
    lea  rcx, [szDebug]
    call cmd_has                    ; M86: whole-word match (was a substring scan)
    test eax, eax
    jz   .pd_end
    mov  dword [debugOn], 1

.pd_end:

    ; ---- "text" argument: draw the font specimen (see tools/verify_text.py)
    lea  rcx, [szTextArg]
    call cmd_has                    ; M86: whole-word match (was a substring scan)
    test eax, eax
    jz   .pt_end
    mov  dword [textProbe], 1

.pt_end:

    ; ---- "stock" argument: preload a demo bag so the hotbar counts and the
    ;      inventory panel can be photographed (see tools/shots.ps1 notes)
    lea  rcx, [szStockArg]
    call cmd_has                    ; M86: whole-word match (was a substring scan)
    test eax, eax
    jz   .pst_end
    mov  dword [stockDemo], 1

.pst_end:

    ; ---- "chat" argument: fill the scrollback and the input line, so `grab
    ;      chat` can photograph the feature without a keyboard. The real input
    ;      path is WM_CHAR (see WndProc); this only fills the buffers.
    lea  rcx, [szChatArg]
    call cmd_has                    ; M86: whole-word match (was a substring scan)
    test eax, eax
    jz   .pc_end
    mov  dword [chatDemo], 1

.pc_end:
    cmp  dword [chatDemo], 0
    je   .no_chat_demo
    lea  rcx, [szDemoLine1]
    call chat_add_line
    lea  rcx, [szDemoLine2]
    call chat_add_line
    lea  rcx, [szDemoLine3]
    call chat_add_line
    lea  rcx, [szDemoLine4]
    call chat_add_line
    lea  rcx, [szDemoInput]
    call chat_set_input
    mov  dword [chatOpen], 1

.no_chat_demo:

    ; ---- "night": put the sun down for a screenshot and freeze the cycle, so
    ;      `grab night` is reproducible instead of a lucky frame of the dusk
    lea  rcx, [szNightArg]
    call cmd_has
    test eax, eax
    jz   .no_night_arg
    mov  eax, [nightTime]
    mov  [dayTime], eax
    mov  dword [dayRate], 0
.no_night_arg:

    ; ---- M68 "sky": night-sky photo: sun down, clock frozen, camera level and
    ;      looking 17 degrees up so the stars and the blocky moon fill the sky
    lea  rcx, [szSkyArg]
    call cmd_has
    test eax, eax
    jz   .no_sky_arg
    mov  eax, [nightTime]
    mov  [dayTime], eax
    mov  dword [dayRate], 0
    mov  dword [camSteady], 1
    xorps xmm0, xmm0
    movss [pYaw], xmm0
    movss xmm0, [skyPitch]
    movss [pPitch], xmm0
.no_sky_arg:

    ; ---- M83 "sun": daytime sun photo: clock frozen at noon (dayFactor 1, sun
    ;      elevation 0.80 rad), camera steady, looking up at azimuth pi - 0.35
    lea  rcx, [szSunArg]
    call cmd_has
    test eax, eax
    jz   .no_sun_arg
    mov  eax, [sunTime]
    mov  [dayTime], eax
    mov  dword [dayRate], 0
    mov  dword [camSteady], 1
    movss xmm0, [sunX]
    movss [pX], xmm0
    movss xmm0, [sunY]
    movss [pY], xmm0
    movss xmm0, [sunZ]
    movss [pZ], xmm0
    movss xmm0, [sunYaw]
    movss [pYaw], xmm0
    movss xmm0, [sunPitch]
    movss [pPitch], xmm0
.no_sun_arg:

    ; ---- M88 "clouds": daytime cloud-layer photo: clock frozen at noon
    ;      (cloud drift fixed), camera at the map centre looking up at the
    ;      high cloud clusters
    lea  rcx, [szCloudsArg]
    call cmd_has
    test eax, eax
    jz   .no_clouds_arg
    mov  eax, [sunTime]
    mov  [dayTime], eax
    mov  dword [dayRate], 0
    mov  dword [camSteady], 1
    movss xmm0, [cloudX]
    movss [pX], xmm0
    movss xmm0, [cloudY]
    movss [pY], xmm0
    movss xmm0, [cloudZ]
    movss [pZ], xmm0
    movss xmm0, [cloudYaw]
    movss [pYaw], xmm0
    movss xmm0, [cloudPitch]
    movss [pPitch], xmm0
.no_clouds_arg:

    ; ---- M90 "break": stand on the map-centre grass, look down-forward, and
    ;      break the block under the crosshair at frame 100 through the real
    ;      dig path (dig_selected): the debris is mid-air on the final frame.
    lea  rcx, [szBreakArg]
    call cmd_has
    test eax, eax
    jz   .no_break_arg
    mov  dword [photoBreak], 1
    movss xmm0, [breakX]
    movss [pX], xmm0
    movss xmm0, [breakY]
    movss [pY], xmm0
    movss xmm0, [breakZ]
    movss [pZ], xmm0
    mov  dword [pYaw], 0
    movss xmm0, [breakPitch]
    movss [pPitch], xmm0
.no_break_arg:

    ; ---- M60 "rain": hold the day clock in the mid-morning shower window for
    ;      a screenshot (dayRate = 0 keeps dayTime at rainTime, so rain stays on)
    lea  rcx, [szRainArg]
    call cmd_has
    test eax, eax
    jz   .no_rain_arg
    mov  eax, [rainTime]
    mov  [dayTime], eax
    mov  dword [dayRate], 0
.no_rain_arg:

    ; ---- M61 "bolt": hold the rain clock inside a lightning window so the
    ;      flash frame (bright sky + ambient, streaks and splashes) can be
    ;      photographed. rainFreeze also stops the thunder trigger repeating.
    lea  rcx, [szBoltArg]
    call cmd_has
    test eax, eax
    jz   .no_bolt_arg
    mov  eax, [rainTime]
    mov  [dayTime], eax
    mov  dword [dayRate], 0
    mov  dword [rainFreeze], 1
    mov  dword [rainT], 0x3FACCCCD  ; 1.35f: inside the 1.30..1.42 flash window
.no_bolt_arg:

    ; ---- M63 "snow": hold the day clock in the dusk snow window for a photo
    lea  rcx, [szSnowArg]
    call cmd_has
    test eax, eax
    jz   .no_snow_arg
    mov  eax, [snowTime]
    mov  [dayTime], eax
    mov  dword [dayRate], 0
.no_snow_arg:

    ; ---- M77 "rainedge"/"snowedge": hold the clock just inside the fade-in
    ;      edge of the weather window (fade ~0.467), so the fade-in can be
    ;      photographed next to the mid-window (m61_rain/m72_snow) and dry frames
    lea  rcx, [szRainEdgeArg]
    call cmd_has
    test eax, eax
    jz   .no_rainedge_arg
    mov  eax, [rainEdgeDay]
    mov  [dayTime], eax
    mov  dword [dayRate], 0
.no_rainedge_arg:
    lea  rcx, [szSnowEdgeArg]
    call cmd_has
    test eax, eax
    jz   .no_snowedge_arg
    mov  eax, [snowEdgeDay]
    mov  [dayTime], eax
    mov  dword [dayRate], 0
.no_snowedge_arg:

    ; ---- "look": tilt the camera down for a screenshot, so the block outline
    ;      has something under it instead of the sky at whatever phase the
    ;      spinning selftest camera happens to be in
    lea  rcx, [szLookArg]
    call cmd_has
    test eax, eax
    jz   .no_look_arg
    mov  eax, [lookPitch]
    mov  [pPitch], eax
.no_look_arg:
    lea  rcx, [szSteadyArg]
    call cmd_has
    test eax, eax
    jz   .no_steady_arg
    mov  dword [camSteady], 1
.no_steady_arg:
    ; ---- "build": put a crafted cobblestone and a planks block where the
    ;      crosshair points, so one screenshot proves the opaque pass emits
    ;      them (M31). Photo mode never saves, so the real world is untouched.
    lea  rcx, [szBuildArg]
    call cmd_has
    test eax, eax
    jz   .no_build_arg
    ; ---- the eye is usually refreshed by player_tick on the first frame;
    ;      the demo runs before it, so derive it here
    movss xmm0, [pX]
    movss [pEyeX], xmm0
    movss xmm0, [pY]
    addss xmm0, [one62]
    movss [pEyeY], xmm0
    movss xmm0, [pZ]
    movss [pEyeZ], xmm0
    call ray_hit
    test eax, eax
    jz   .no_build_arg
    mov  ecx, [hitX]
    mov  edx, [hitY]
    inc  edx
    mov  r8d, [hitZ]
    mov  r9d, 9                     ; cobblestone
    call world_set_block
    mov  ecx, [hitX]
    mov  edx, [hitY]
    add  edx, 2
    mov  r8d, [hitZ]
    mov  r9d, 14                    ; mossy cobblestone (M57)
    call world_set_block
    mov  ecx, [hitX]
    mov  edx, [hitY]
    add  edx, 3
    mov  r8d, [hitZ]
    mov  r9d, 15                    ; chiseled sandstone (M57)
    call world_set_block
    mov  ecx, [hitX]
    mov  edx, [hitY]
    add  edx, 4
    mov  r8d, [hitZ]
    mov  r9d, 12                    ; stone bricks (M49)
    call world_set_block
    mov  ecx, [hitX]
    mov  edx, [hitY]
    add  edx, 5
    mov  r8d, [hitZ]
    mov  r9d, 11                    ; workbench
    call world_set_block
    mov  ecx, [hitX]
    mov  edx, [hitY]
    add  edx, 6
    mov  r8d, [hitZ]
    mov  r9d, 10                    ; planks on top
    call world_set_block
    call world_rebuild
.no_build_arg:
    ; ---- "hold": show the mining progress bar mid-way (photo/screenshot aid)
    lea  rcx, [szHoldArg]
    call cmd_has
    test eax, eax
    jz   .no_hold_arg
    mov  dword [mineTX], 1
    movss xmm0, [pointSix]
    movss [mineProg], xmm0
.no_hold_arg:
    ; ---- "cows": stand the first cow on the ground two blocks in front of the
    ;      aimed block, facing away from the camera, so a photo shows one (M46)
    lea  rcx, [szCowsArg]
    call cmd_has
    test eax, eax
    jz   .no_cows_arg
    ; ---- the eye is normally refreshed by player_tick; derive it like "build"
    movss xmm0, [pX]
    movss [pEyeX], xmm0
    movss xmm0, [pY]
    addss xmm0, [one62]
    movss [pEyeY], xmm0
    movss xmm0, [pZ]
    movss [pEyeZ], xmm0
    call ray_hit
    test eax, eax
    jz   .no_cows_arg
    ; ---- M48 review: do not assume mob index 8 is a cow. An autoloaded save
    ;      may have fewer mobs or no cow at all; find a type-2 entry, or append
    ;      one if the herd has room (photo mode never saves, so this is free).
    ; ---- M122: lookup + append live in photo_cow_acquire, shared with "hit"
    ;      and "flee". Unlike those two, the "cows" photo must always show a
    ;      cow, so a full herd of non-cows falls back to turning slot 0 into a
    ;      cow (demoCowIdx=0, mobType[0]=2) instead of leaving demoCowIdx=-1.
    call photo_cow_acquire
    mov  [demoCowIdx], eax
    test eax, eax
    jns  .cow_ready
    mov  dword [demoCowIdx], 0
    lea  rdx, [mobType]
    mov  dword [rdx], 2
.cow_ready:
    ; ---- anchor at the hit block's centre, then step one block back along
    ;      the camera forward vector (the shared placement helper takes a
    ;      signed distance: -one = behind the anchor).
    mov  eax, [hitX]
    cvtsi2ss xmm0, eax
    addss xmm0, [half]
    mov  eax, [hitY]
    cvtsi2ss xmm1, eax
    addss xmm1, [one]
    mov  eax, [hitZ]
    cvtsi2ss xmm2, eax
    addss xmm2, [half]
    xorps xmm3, xmm3
    subss xmm3, [one]
    mov  ecx, [demoCowIdx]
    call photo_place_cow
.no_cows_arg:
    ; ---- M92 "hit": punch a cow at frame 100 through the real dig path.  No
    ;      ray_hit / block-aiming needed here: the frame hook puts the cow 1.7
    ;      blocks ahead of the camera at frame 100 and calls dig_selected, so
    ;      mob_hit_scan -> mob_damage throws the puff and knocks it back.
    ; ---- M101 "flee": same setup as "hit" (cow 1.7 ahead, real dig path)
    ;      but WITHOUT mobFreeze, so the cow bolts away for the last 0.4 s and
    ;      the shot catches it running off (frame 96 swing, frame 120 shutter).
    lea  rcx, [szFleeArg]
    call cmd_has
    test eax, eax
    jz   .hit_arg_check
    mov  dword [photoFlee], 1
    jmp  .hit_setup
.hit_arg_check:
    lea  rcx, [szHitArg]
    call cmd_has
    test eax, eax
    jz   .no_hit_arg
    mov  dword [mobFreeze], 1       ; hold the cow in frame after the knockback
.hit_setup:
    mov  dword [camSteady], 1
    mov  dword [photoHit], 1
    ; ---- M122: same shared lookup/append as "cows". No full-herd fallback
    ;      here: with no cow and no free slot photo_cow_acquire returns -1,
    ;      demoCowIdx becomes -1 and the frame hook skips the punch/shot (the
    ;      photo flags stay set, exactly as before).
    call photo_cow_acquire
    mov  [demoCowIdx], eax
.no_hit_arg:
    ; ---- M123 "creeper": stand a type-4 creeper in front of the camera
    ;      (M122 photo_place_cow anchor at the player feet), frozen for the
    ;      120-frame stock photo.
    lea  rcx, [szCreeperArg]
    call cmd_has
    test eax, eax
    jz   .no_creeper_arg
    mov  dword [camSteady], 1
    mov  dword [mobFreeze], 1
    call photo_creeper_acquire
    mov  [demoCreeperIdx], eax
    test eax, eax
    js   .no_creeper_arg
    mov  ecx, eax
    movss xmm0, [pX]
    movss xmm1, [pY]
    movss xmm2, [pZ]
    movss xmm3, [cpPhotoDist]
    call photo_place_cow
    mov  eax, [demoCreeperIdx]
    lea  rdx, [mobHp]
    mov  dword [rdx + rax*4], 3
    lea  rdx, [mobFuse]
    mov  dword [rdx + rax*4], 0
    lea  rdx, [mobShootCd]
    mov  dword [rdx + rax*4], 0
.no_creeper_arg:
    ; ---- M128 "skeleton": same photo-place helper + mobFreeze as the creeper
    ;      shot, with a tall thin grey-white skeleton at the stock distance.
    lea  rcx, [szSkeletonArg]
    call cmd_has
    test eax, eax
    jz   .no_skeleton_arg
    mov  dword [camSteady], 1
    mov  dword [mobFreeze], 1
    call photo_skeleton_acquire
    mov  [demoSkeletonIdx], eax
    test eax, eax
    js   .no_skeleton_arg
    mov  ecx, eax
    movss xmm0, [pX]
    movss xmm1, [pY]
    movss xmm2, [pZ]
    movss xmm3, [cpPhotoDist]
    call photo_place_cow
    mov  eax, [demoSkeletonIdx]
    lea  rdx, [mobHp]
    mov  dword [rdx + rax*4], 3
    lea  rdx, [mobFuse]
    mov  dword [rdx + rax*4], 0
    lea  rdx, [mobShootCd]
    mov  dword [rdx + rax*4], 0
.no_skeleton_arg:
    ; ---- M133 "spider": same photo-place helper + mobFreeze, low wide dark
    ;      eight-legged spider with red eyes at the stock distance.
    lea  rcx, [szSpiderArg]
    call cmd_has
    test eax, eax
    jz   .no_spider_arg
    mov  dword [camSteady], 1
    mov  dword [mobFreeze], 1
    call photo_spider_acquire
    mov  [demoSpiderIdx], eax
    test eax, eax
    js   .no_spider_arg
    mov  ecx, eax
    movss xmm0, [pX]
    movss xmm1, [pY]
    movss xmm2, [pZ]
    movss xmm3, [spiderPhotoDist]
    call photo_place_cow
    mov  eax, [demoSpiderIdx]
    ; shift a little to camera-left so the dark legs read against the grass
    movss xmm0, [demoFZ]
    mulss xmm0, [spiderPhotoShift]
    lea  rdx, [mobX]
    movss xmm1, [rdx + rax*4]
    addss xmm0, xmm1
    movss [rdx + rax*4], xmm0
    movss xmm0, [demoFX]
    mulss xmm0, [spiderPhotoShift]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    lea  rdx, [mobZ]
    movss xmm0, [rdx + rax*4]
    addss xmm0, xmm1
    movss [rdx + rax*4], xmm0
    lea  rdx, [mobHp]
    mov  dword [rdx + rax*4], 3
    lea  rdx, [mobFuse]
    mov  dword [rdx + rax*4], 0
    lea  rdx, [mobShootCd]
    mov  dword [rdx + rax*4], 0
    lea  rdx, [mobSpiderCd]
    mov  dword [rdx + rax*4], 0
    lea  rdx, [mobSpiderLeap]
    mov  dword [rdx + rax*4], 0
    lea  rdx, [mobSpiderBiteCd]
    mov  dword [rdx + rax*4], 0
.no_spider_arg:
    ; ---- M136 "chicken": same photo-place helper + mobFreeze, small white
    ;      chicken with red comb and yellow beak at the stock distance.
    lea  rcx, [szChickenArg]
    call cmd_has
    test eax, eax
    jz   .no_chicken_arg
    mov  dword [camSteady], 1
    mov  dword [mobFreeze], 1
    call photo_chicken_acquire
    mov  [demoChickenIdx], eax
    test eax, eax
    js   .no_chicken_arg
    mov  ecx, eax
    movss xmm0, [pX]
    movss xmm1, [pY]
    movss xmm2, [pZ]
    movss xmm3, [chickenPhotoDist]
    call photo_place_cow
    mov  eax, [demoChickenIdx]
    ; shift a little to camera-left so the crosshair misses the red comb
    movss xmm0, [demoFZ]
    mulss xmm0, [chickenPhotoShift]
    lea  rdx, [mobX]
    movss xmm1, [rdx + rax*4]
    addss xmm0, xmm1
    movss [rdx + rax*4], xmm0
    movss xmm0, [demoFX]
    mulss xmm0, [chickenPhotoShift]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    lea  rdx, [mobZ]
    movss xmm0, [rdx + rax*4]
    addss xmm0, xmm1
    movss [rdx + rax*4], xmm0
    lea  rdx, [mobHp]
    mov  dword [rdx + rax*4], 3
    lea  rdx, [mobFuse]
    mov  dword [rdx + rax*4], 0
    lea  rdx, [mobShootCd]
    mov  dword [rdx + rax*4], 0
    lea  rdx, [mobSpiderCd]
    mov  dword [rdx + rax*4], 0
    lea  rdx, [mobSpiderLeap]
    mov  dword [rdx + rax*4], 0
    lea  rdx, [mobSpiderBiteCd]
    mov  dword [rdx + rax*4], 0
    lea  rdx, [mobFlee]
    mov  dword [rdx + rax*4], 0
.no_chicken_arg:
    ; ---- "burn": stand the first zombie right in front of the aimed block,
    ;      facing the camera, so the daylight burn look (orange tint + flame
    ;      cubes) is in the shot (M59 photo). Same placement math as "cows".
    lea  rcx, [szBurnArg]
    call cmd_has
    test eax, eax
    jz   .no_burn_arg
    movss xmm0, [pX]
    movss [pEyeX], xmm0
    movss xmm0, [pY]
    addss xmm0, [one62]
    movss [pEyeY], xmm0
    movss xmm0, [pZ]
    movss [pEyeZ], xmm0
    call ray_hit
    test eax, eax
    jz   .no_burn_arg
    mov  dword [demoZombieIdx], -1
    xor  ecx, ecx
.bz_find:
    cmp  ecx, [mobCount]
    jge  .bz_found
    lea  rdx, [mobType]
    cmp  dword [rdx + rcx*4], 1
    jne  .bz_next
    mov  [demoZombieIdx], ecx
    jmp  .bz_found
.bz_next:
    inc  ecx
    jmp  .bz_find
.bz_found:
    cmp  dword [demoZombieIdx], 0
    jl   .no_burn_arg
    mov  dword [camSteady], 1
    mov  dword [mobFreeze], 1       ; M59: keep it in frame for the 120 grab frames
    movss xmm0, [burnPitch]         ; tilt up a little: the flame cubes reach eye level
    movss [pPitch], xmm0
    movss xmm0, [pYaw]
    call sinf
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss [demoFX], xmm1
    movss xmm0, [pYaw]
    call cosf
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss [demoFZ], xmm1
    ; ---- M59: one block PAST the aimed cell (about 4.5 blocks from the eye)
    ;      and turned to face the camera; at the cow distance the 2-block-tall
    ;      zombie filled the whole frame
    mov  eax, [hitX]
    cvtsi2ss xmm0, eax
    addss xmm0, [half]
    movss xmm1, [demoFX]
    addss xmm0, xmm1
    mov  eax, [demoZombieIdx]
    lea  rdx, [mobX]
    movss [rdx + rax*4], xmm0
    mov  eax, [hitY]
    cvtsi2ss xmm0, eax
    addss xmm0, [one]
    mov  eax, [demoZombieIdx]
    lea  rdx, [mobY]
    movss [rdx + rax*4], xmm0
    mov  eax, [hitZ]
    cvtsi2ss xmm0, eax
    addss xmm0, [half]
    movss xmm1, [demoFZ]
    addss xmm0, xmm1
    mov  eax, [demoZombieIdx]
    lea  rdx, [mobZ]
    movss [rdx + rax*4], xmm0
    ; ---- M62 review: the zombie model's front is +Z and zombie_draw_one
    ;      rotates by -mobYaw, so facing the camera (forward is (-sin yaw,
    ;      -cos yaw)) means mobYaw = -pYaw, not pYaw + pi.
    movss xmm0, [pYaw]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    mov  eax, [demoZombieIdx]
    lea  rdx, [mobYaw]
    movss [rdx + rax*4], xmm1
    ; ---- and 3 hp: mobFreeze stops pig_tick but zombie_burn_tick still runs, so
    ;      a loaded 1-hp zombie would die at the 1.5 s burn tick and be compacted
    ;      out of the frozen shot (photo mode never saves)
    mov  eax, [demoZombieIdx]
    lea  rdx, [mobHp]
    mov  dword [rdx + rax*4], 3
.no_burn_arg:
    ; ---- "hills": point the steady camera at the north-east hill (M50 photo)
    lea  rcx, [szHillsArg]
    call cmd_has
    test eax, eax
    jz   .no_hills_arg
    mov  dword [camSteady], 1
    ; ---- stand on the open, tree-free grass south-west of the hill and look at its top
    movss xmm0, [hillX]
    movss [pX], xmm0
    movss xmm0, [hillY]
    movss [pY], xmm0
    movss xmm0, [hillZ]
    movss [pZ], xmm0
    movss xmm0, [hillYaw]
    movss [pYaw], xmm0
    movss xmm0, [hillPitch]
    movss [pPitch], xmm0
.no_hills_arg:
    ; ---- M66 "pond": stand on the dry sand south of the pond looking across
    ;      the water at the glass tower (14,8), so the rain landing rule can be
    ;      photographed: the FIRST non-air block in the column catches the drop
    ;      - solid ground, glass (8) and the pond's top water cell (7, surface
    ;      15) all splash at groundTop+0.02.
    lea  rcx, [szPondArg]
    call cmd_has
    test eax, eax
    jz   .no_pond_arg
    mov  dword [camSteady], 1
    movss xmm0, [pondX]
    movss [pX], xmm0
    movss xmm0, [pondY]
    movss [pY], xmm0
    movss xmm0, [pondZ]
    movss [pZ], xmm0
    movss xmm0, [pondYaw]
    movss [pYaw], xmm0
    movss xmm0, [pondPitch]
    movss [pPitch], xmm0
.no_pond_arg:
    ; ---- the demo bag is filled here, not at .no_autoload: the argument scans
    ;      run after the world is built, so stockDemo is only known by now
    ; ---- photo booth: five stacks, so the drawing code has something to show.
    ;      Everything goes through add_to_hotbar, the same path a pickup uses.
    cmp  dword [stockDemo], 0
    je   .no_demo_bag
    mov  ecx, 20                    ; leather (M51 item 20)
    mov  edx, 2
    call add_n
    mov  ecx, 21                    ; porkchop (M51 item 21)
    mov  edx, 2
    call add_n
    mov  ecx, 14                    ; mossy cobblestone (M57)
    mov  edx, 64
    call add_n
    mov  ecx, 15                    ; chiseled sandstone (M57)
    mov  edx, 32
    call add_n
    mov  ecx, 10                    ; planks
    mov  edx, 2
    call add_n
    mov  ecx, 19                    ; apples (M49: item 19, tile 16)
    mov  edx, 3
    call add_n
    ; ---- "armor": swap the apple slot for a leather tunic, wear it and show
    ;      the steel-blue armor bar under the health bar (M56 photo)
    lea  rcx, [szArmorArg]
    call cmd_has
    test eax, eax
    jz   .no_armor_arg
    lea  rax, [hotbar]
    mov  dword [rax+20], 0          ; clear slot 5 (apple)
    lea  rax, [hotbarCount]
    mov  dword [rax+20], 0
    mov  ecx, 22
    mov  edx, 1
    call add_n
    mov  ecx, 22
    call set_sel_block
    call equip_armor                ; consumes it: armorHp = 12, slot 5 empties
    lea  rcx, [szToastEquip]
    call toast_show                 ; M65: "TUNIC EQUIPPED" visible in the grab
    mov  ecx, 20
    call set_sel_block
.no_armor_arg:
    mov  ecx, 20                    ; M52: select the first carried item (was stone 1,
    call set_sel_block              ; which the M51 stock no longer carries -> "AIR")
    ; ---- M70 "eat": select the stock apples, drop health to 10 and eat one, so
    ;      the ATE APPLE toast + the reduced apple count can be photographed
    lea  rcx, [szEatArg]
    call cmd_has
    test eax, eax
    jz   .no_eat_arg
    ; ---- M73 review: only drop health / eat when an apple is really in the
    ;      bag.  `grab stock armor eat` replaced the apple slot with the tunic,
    ;      so the old code lowered health to 10 without eating or a toast.
    mov  ecx, 19
    call hotbar_count_of
    test eax, eax
    jz   .no_eat_arg
    mov  dword [pHealth], 10
    mov  ecx, 19
    call set_sel_block
    call eat_selected
.no_eat_arg:
    ; ---- M76 "craft": top the stock leather up to 4 and craft the leather
    ;      tunic (recipe 9: 4 leather -> tunic), so the CRAFTED <NAME> toast
    ;      (long name through toastBuf) and the hotbar update can be shot
    lea  rcx, [szCraftArg]
    call cmd_has
    test eax, eax
    jz   .no_craft_arg
    mov  ecx, 20
    mov  edx, 2
    call add_n
    mov  ecx, 9
    call recipe_take
.no_craft_arg:
    ; ---- M79 "cmd": run "/craft 9" (4 leather -> tunic) through chat_exec on
    ;      the stock bag (leather topped up 2 -> 4), so the chat scrollback
    ;      reply, the toast and the hotbar update of a typed command can be shot
    lea  rcx, [szCmdArg]
    call cmd_has
    test eax, eax
    jz   .no_cmd_arg
    mov  ecx, 20
    mov  edx, 2
    call add_n
    lea  rcx, [szProbeCraftFail]    ; "/craft 9"
    call chat_exec
.no_cmd_arg:
    ; ---- M81 "list": run "/craft" (no argument) through chat_exec so the
    ;      three-line recipe list in the scrollback can be photographed
    lea  rcx, [szListArg]
    call cmd_has
    test eax, eax
    jz   .no_list_arg
    lea  rcx, [szProbeCraftList]    ; "/craft"
    call chat_exec
.no_list_arg:
.no_demo_bag:



    ; ---- "longrun": keep going for 900 frames instead of 120. A server needs
    ;      to outlive the client that connects to it and digs.
    lea  rcx, [szLongrun]
    call cmd_has                    ; M86: whole-word match (was a substring scan)
    test eax, eax
    jz   .pl_end
    mov  dword [frameLimit], 6000   ; ~25 s at the speed this loop runs: two 120-frame
                                    ; clients plus the gaps between them fit
.pl_end:

    ; ---- "server": listen for one peer; "connect": join localhost. The world
    ;      is generated deterministically on both ends, so only edits and player
    ;      positions travel.
    lea  rcx, [szServer]
    call cmd_has                    ; M86: whole-word match (was a substring scan)
    test eax, eax
    jz   .ns_end
    mov  dword [netWant], 1
    mov  ecx, 1
    mov  edx, 27777
    xor  rsi, rsi
    call net_init
    mov  [netStarted], eax
    mov  dword [netIsServer], 1
    jmp  .ns_done
.ns_end:
    lea  rcx, [szConnect]
    call cmd_has                    ; M86: whole-word match (was a substring scan)
    test eax, eax
    jz   .ns_done
    mov  dword [netWant], 2
    ; ---- "connect 192.168.1.20": whatever follows the word, when it looks like
    ;      an address, is handed to inet_addr. Otherwise loopback.
    mov  rcx, r8
.nc_skip_space:
    cmp  byte [rcx], ' '
    jne  .nc_ip_check
    inc  rcx
    jmp  .nc_skip_space
.nc_ip_check:
    mov  rdi, rcx
    xor  eax, eax
.nc_ip_walk:
    mov  dl, [rdi]
    cmp  dl, '0'
    jb   .nc_ip_end
    cmp  dl, '9'
    jbe  .nc_ip_step
    cmp  dl, '.'
    jne  .nc_ip_end
.nc_ip_step:
    inc  rdi
    inc  eax
    cmp  eax, 15
    jb   .nc_ip_walk
.nc_ip_end:
    cmp  eax, 7
    jae  .nc_ip_ok
    lea  rcx, [szLoopback]
    jmp  .nc_ip_go
.nc_ip_ok:
    mov  rcx, rcx                   ; keep the parsed pointer
.nc_ip_go:
    mov  rsi, rcx
    mov  ecx, 2
    mov  edx, 27777
    call net_init
    mov  [netStarted], eax
.ns_done:
    ; ---- where would this run save? 0 single, 1 probe, 2 server, 3 client.
    ;      Recorded now so the log states the target instead of implying it.
    call save_pick
    mov  [saveMode], eax

    ; ---- shot mode: place the camera on a fixed pose
    cmp  qword [rsp+0x50], 0
    je   .pose_done
    movss xmm0, [shotX]
    movss [pX], xmm0
    movss [pEyeX], xmm0
    movss xmm0, [shotY]
    movss [pY], xmm0
    addss xmm0, [one62]
    movss [pEyeY], xmm0
    movss xmm0, [shotZ]
    movss [pZ], xmm0
    movss [pEyeZ], xmm0
    movss xmm0, [shotYaw]
    movss [pYaw], xmm0
    movss xmm0, [shotPitch]
    movss [pPitch], xmm0
.pose_done:
    ; ---- frame loop
    xor  r12d, r12d
    WINAPI GetTickCount64
    mov  [rsp+0x38], rax            ; wall-clock start (elapsed_ms)
    mov  [rsp+0x40], rax            ; M114: last clock sample (QPC tick or fallback ms)
    mov  qword [rsp+0x48], 0        ; M114: accumulated real-dt ticks (ms when !qpcOk)
    cmp  dword [qpcOk], 0
    je   .clk_init_done
    lea  rcx, [qpcTmp]
    WINAPI QueryPerformanceCounter
    test eax, eax
    jz   .clk_init_fail
    mov  rax, [qpcTmp]
    mov  [rsp+0x40], rax
    jmp  .clk_init_done
.clk_init_fail:
    ; the first QPC sample failed: use GetTickCount64 ms mode from the start
    mov  dword [qpcOk], 0
    mov  qword [qpcFreq], 1000
.clk_init_done:
    mov  dword [drawnChunks], 0
.frame:
    ; ---- M114 real dt: ONLY genuinely interactive runs take this path.
    ;      selftest/playtest/shot/grab/migrate (scriptMode != 0) keep the fixed
    ;      1/60 step and frame_ms_total=0.  server/connect are interactive and
    ;      still use real time here.
    cmp  dword [scriptMode], 0
    jne  .dtdone
    cmp  dword [qpcOk], 0
    je   .dt_ms
    ; defensive: a zero/negative frequency must never reach divss or the log div
    cmp  qword [qpcFreq], 0
    jle  .dt_to_ms
    ; ---- M111: QueryPerformanceCounter real dt (no 1 ms floor). Accumulate
    ;      the raw QPC delta ticks in [rsp+0x48]; the log converts them to ms
    ;      so frame_ms_total is real wall time. dt is clamped only at 50 ms.
    lea  rcx, [qpcTmp]
    WINAPI QueryPerformanceCounter
    test eax, eax
    jz   .dt_qpc_fail
    mov  rax, [qpcTmp]
    mov  rbx, rax
    sub  rbx, [rsp+0x40]
    mov  [rsp+0x40], rax
    test rbx, rbx
    jns  .dt_pos
    xor  ebx, ebx                   ; never run the clock backwards
.dt_pos:
    add  [rsp+0x48], rbx
    cvtsi2ss xmm0, rbx
    cvtsi2ss xmm1, qword [qpcFreq]
    divss xmm0, xmm1
    comiss xmm0, [dtMax]
    jbe  .dt_hi
    movss xmm0, [dtMax]             ; clamp hitches so physics never explodes
.dt_hi:
    movss [entDt], xmm0
    call player_set_dt
    jmp  .dtdone
.dt_qpc_fail:
    ; QPC returned failure mid-run: convert already accumulated ticks to ms
    ; (only when the frequency is usable), then stay on GetTickCount64 for the
    ; rest of the run. This frame contributes dt=0; nothing divides by zero.
    mov  rax, [rsp+0x48]
    mov  rcx, [qpcFreq]
    test rcx, rcx
    jle  .dt_switch_zero
    mov  r8, 1000
    mul  r8
    div  rcx
    mov  [rsp+0x48], rax
    jmp  .dt_switch
.dt_switch_zero:
    mov  qword [rsp+0x48], 0
.dt_switch:
    mov  dword [qpcOk], 0
    mov  qword [qpcFreq], 1000
    WINAPI GetTickCount64
    mov  [rsp+0x40], rax
    xorps xmm0, xmm0
    movss [entDt], xmm0
    call player_set_dt
    jmp  .dtdone
.dt_to_ms:
    ; qpcOk was set but qpcFreq is unusable: accumulated ticks cannot be
    ; converted, so drop them and restart the accumulator in milliseconds.
    mov  qword [rsp+0x48], 0
    jmp  .dt_switch
.dt_ms:
    ; ---- fallback clock: GetTickCount64 milliseconds. delta may be 0 (no
    ;      1 ms floor), capped at 50 ms per frame, accumulated in [rsp+0x48] as
    ;      ms; dt = ms/1000 seconds. qpcOk=0 makes the log print the
    ;      accumulator directly as ms without any divide.
    WINAPI GetTickCount64
    mov  rbx, rax
    sub  rbx, [rsp+0x40]
    mov  [rsp+0x40], rax
    test rbx, rbx
    jns  .dt_ms_pos
    xor  ebx, ebx
.dt_ms_pos:
    cmp  rbx, 50
    jle  .dt_ms_cap
    mov  ebx, 50
.dt_ms_cap:
    add  [rsp+0x48], rbx
    cvtsi2ss xmm0, rbx
    mulss xmm0, [ms2sec]
    movss [entDt], xmm0
    call player_set_dt
.dtdone:
    ; ---- the chat line owns the keyboard while it is open: no pause, no mute,
    ;      no F3, no inventory, no mouselook. Typing "hello" must not open the
    ;      inventory on the 'e' or mute the game on the 'm'.
    cmp  dword [chatOpen], 0
    jne  .nomouse
    ; ---- and none of the global hotkeys run while another window has focus:
    ;      typing a 't' in the browser used to open the chat line of a game
    ;      nobody was looking at.
    WINAPI GetForegroundWindow
    cmp  rax, [hwndMain]
    jne  .nomouse
    ; ---- ESC toggles the pause menu, M toggles sound. Edge detected so a held
    ;      key does not flap the state every frame.
    xor  ebx, ebx
    mov  ecx, 0x1B                  ; VK_ESCAPE
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .esc_off
    mov  ebx, 1
.esc_off:
    cmp  ebx, [pausePrev]
    je   .esc_done
    mov  [pausePrev], ebx
    test ebx, ebx
    jz   .esc_done
    mov  eax, [paused]
    xor  eax, 1
    mov  [paused], eax
.esc_done:
    xor  ebx, ebx
    mov  ecx, 0x4D                  ; 'M'
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .mute_off
    mov  ebx, 1
.mute_off:
    cmp  ebx, [mutePrev]
    je   .mute_done
    mov  [mutePrev], ebx
    test ebx, ebx
    jz   .mute_done
    mov  eax, [muted]
    xor  eax, 1
    mov  [muted], eax
.mute_done:

    ; ---- F3 toggles the debug overlay
    xor  ebx, ebx
    mov  ecx, 0x72                  ; VK_F3
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .f3_off
    mov  ebx, 1
.f3_off:
    cmp  ebx, [f3Prev]
    je   .f3_done
    mov  [f3Prev], ebx
    test ebx, ebx
    jz   .f3_done
    mov  eax, [debugOn]
    xor  eax, 1
    mov  [debugOn], eax
.f3_done:

    ; ---- while paused the cursor is free (the menu needs it)
    cmp  dword [paused], 0
    je   .not_paused_click
    call handle_pause_click
    jmp  .nomouse
.not_paused_click:
    ; ---- the inventory panel owns the cursor while it is open
    cmp  dword [invOpen], 0
    jne  .nomouse
    ; ---- mouse look (interactive only). Gate it on focus: otherwise every
    ;      frame drags the desktop cursor back to the middle and the view spins.
    cmp  qword [rsp+0x30], 0
    jne  .nomouse
    cmp  qword [rsp+0x50], 0
    jne  .nomouse
    cmp  dword [grabMode], 0
    jne  .nomouse
    WINAPI GetForegroundWindow
    cmp  rax, [rsp+0x60]
    jne  .nomouse
    lea  rcx, [pt]
    WINAPI GetCursorPos
    ; ---- M109: accumulated relative deltas. Diff the cursor against the
    ;      previous sample instead of against the centre every frame: the old
    ;      per-frame centre diff needed a +-1 deadzone and a +-60 junk cutoff,
    ;      which ate slow motion (worse once the loop runs at ~300 fps) and
    ;      threw away fast flicks. mouseTrack==0 means we just entered the
    ;      active look path (focus regained, chat/inventory/pause closed,
    ;      resize): only sync prev, no look jump this frame.
    mov  eax, [pt]
    mov  edx, [pt+4]
    cmp  dword [mouseTrack], 0
    jne  .ml_tracked
    mov  [mousePrevX], eax
    mov  [mousePrevY], edx
    mov  dword [mouseTrack], 1
    xor  ecx, ecx
    xor  edx, edx
    jmp  .ml_have_delta
.ml_tracked:
    mov  ecx, eax
    sub  ecx, [mousePrevX]
    mov  r8d, edx
    sub  r8d, [mousePrevY]
    mov  [mousePrevX], eax
    mov  [mousePrevY], edx
    mov  edx, r8d
.ml_have_delta:
    ; only guard against absurd jumps (mode switch/resolution change); a
    ; normal 1 px nudge or a 200 px flick both pass through untouched
    cmp  ecx, 10000
    jle  .ml_dx_hi
    mov  ecx, 10000
.ml_dx_hi:
    cmp  ecx, -10000
    jge  .ml_dx_lo
    mov  ecx, -10000
.ml_dx_lo:
    cmp  edx, 10000
    jle  .ml_dy_hi
    mov  edx, 10000
.ml_dy_hi:
    cmp  edx, -10000
    jge  .ml_dy_lo
    mov  edx, -10000
.ml_dy_lo:
    call mouse_look_apply
    ; ---- M111: re-centre as soon as the cursor enters the screen-edge
    ;      margin band, not only once it is >mouseWarp from the client
    ;      centre: with the window near a screen edge the cursor hit the
    ;      edge before that threshold and stopped turning. mouse_warp_pos
    ;      clamps the warp target into the reachable screen area. A failed
    ;      SetCursorPos leaves prev/tracking untouched; after a successful
    ;      warp prev is set from GetCursorPos's actual readback so the warp
    ;      cannot inject a delta, jump, or oscillate.
    call mouse_warp_pos
    test eax, eax
    jz   .mouse_done
    WINAPI SetCursorPos
    test eax, eax
    jz   .mouse_done
    lea  rcx, [pt]
    WINAPI GetCursorPos
    test eax, eax
    jz   .ml_warp_readfail
    mov  eax, [pt]
    mov  [mousePrevX], eax
    mov  eax, [pt+4]
    mov  [mousePrevY], eax
    jmp  .mouse_done
.ml_warp_readfail:
    ; SetCursorPos succeeded but the readback failed: drop tracking so the
    ; next active frame re-syncs from a real sample instead of a guess.
    mov  dword [mouseTrack], 0
    jmp  .mouse_done
.nomouse:
    ; ---- every inactive exit (chat/pause/inventory/background/grab/scripted)
    ;      forgets the tracked cursor; the next active frame re-syncs prev.
    mov  dword [mouseTrack], 0
.mouse_done:    ; ---- input bits: 1 fwd, 2 back, 4 left, 8 right, 16 jump,
             ;      M104: 32 sneak (Shift), 64 sprint (Ctrl)
    xor  ebx, ebx
    cmp  qword [rsp+0x28], 0
    je   .realkeys
    cmp  r12d, 60
    jae  .nokeys
    or   ebx, 1
    jmp  .keysdone
.nokeys:
    jmp  .keysdone
.realkeys:
    cmp  qword [rsp+0x50], 0
    jne  .keysdone
    cmp  qword [rsp+0x30], 0        ; M117: selftest is scripted too - never sample real keys
    jne  .keysdone
    cmp  dword [grabMode], 0
    jne  .keysdone
    ; ---- same focus gate as the mouse look: otherwise typing in another
    ;      window walks the player around
    WINAPI GetForegroundWindow
    cmp  rax, [rsp+0x60]
    jne  .keysdone
    mov  ecx, 0x57
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .k1
    or   ebx, 1
.k1:
    mov  ecx, 0x53
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .k2
    or   ebx, 2
.k2:
    mov  ecx, 0x41
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .k3
    or   ebx, 4
.k3:
    mov  ecx, 0x44
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .k4
    or   ebx, 8
.k4:
    mov  ecx, 0x20
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .no_jump
    or   ebx, 16
.no_jump:
    mov  ecx, 0x10                  ; M104: Shift (VK_SHIFT) -> sneak bit5
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .no_sneak
    or   ebx, 32
.no_sneak:
    mov  ecx, 0x11                  ; M104: Ctrl (VK_CONTROL) -> sprint bit6
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .no_sprint
    or   ebx, 64
.no_sprint:
    ; ---- inventory panel (E). While it is open the player is frozen and the
    ;      dig / place path is off, so movement bits are swallowed here.
    ;      The chat line is checked first: E is a letter while you are typing.
    cmp  dword [chatOpen], 0
    jne  .typing_keys
    call handle_inventory
    cmp  dword [invOpen], 0
    je   .inv_shut
    xor  ebx, ebx
    jmp  .keysdone
.inv_shut:
    cmp  dword [paused], 0
    jne  .no_dig
    call handle_hotbar
.no_dig:
    jmp  .keysdone
.typing_keys:
    ; ---- an open input line swallows the keyboard the way the inventory panel
    ;      does: typing "wasd" must not walk, and a click must not dig
    xor  ebx, ebx
.keysdone:
    cmp  dword [paused], 0
    je   .ticks_run
    xor  ecx, ecx                   ; frozen: no input, nothing moves
    call player_tick
    jmp  .ticks_done
.ticks_run:
    mov  ecx, ebx
    call player_tick

    ; ---- M10: entities tick after the player, with the same dt
    movss xmm0, [entDt]
    call pig_tick
    ; ---- M128: skeleton arrows fly after the herd has had its say
    movss xmm0, [entDt]
    call mob_arrow_tick
    ; ---- M54: daylight burns zombies (shared 1.5 s timer, see entity.asm)
    movss xmm0, [entDt]
    call zombie_burn_tick
    ; ---- M60: weather clock (rain window in rain.asm; dry outside it)
    movss xmm0, [entDt]
    call rain_tick
    ; ---- M63: evening snow clock (window in snow.asm; dry outside it)
    movss xmm0, [entDt]
    call snow_tick
    movss xmm0, [entDt]
    call item_tick
    ; ---- M90: block-break debris physics
    movss xmm0, [entDt]
    call particles_tick
    ; ---- M41/M42 review: healing only while the world is actually running
    movss xmm0, [entDt]
    call regen_step
    ; ---- M47: after dark, zombies rise at a distance from the player
    movss xmm0, [entDt]
    call night_spawn_tick
    ; ---- M137: in daylight, up to four extra chickens appear every 12 s
    movss xmm0, [entDt]
    call natural_spawn_tick
.ticks_done:
    ; ---- chat: T toggles the input line, the scrollback ages out
    call chat_tick
    cmp  dword [netChatPending], 0
    je   .no_net_chat
    lea  rcx, [netChatBuf]
    call chat_add_line
    inc  dword [chatRx]
    mov  dword [netChatPending], 0
.no_net_chat:

    ; ---- netWant, not netStarted: a client whose first connect failed has
    ;      netStarted=0 but still has to be polled, or it never retries
    cmp  dword [netWant], 0
    je   .no_net
    call net_poll
.no_net:

    ; ---- share our position a few times a second
    cmp  dword [netStarted], 0
    je   .no_pos_send
    mov  eax, r12d
    and  eax, 7
    jnz  .no_pos_send
    movss xmm0, [pX]
    movss xmm1, [pY]
    movss xmm2, [pZ]
    movss xmm3, [pYaw]
    movss xmm4, [pPitch]
    call net_send_player
.no_pos_send:

    ; ---- footsteps: a tick every stepInterval while walking on the ground
    cmp  dword [pOnGround], 0
    je   .no_step
    test ebx, 0x0F
    jz   .no_step
    movss xmm0, [stepTimer]
    addss xmm0, [entDt]
    movss [stepTimer], xmm0
    comiss xmm0, [stepInterval]
    jb   .no_step
    xorps xmm0, xmm0
    movss [stepTimer], xmm0
    mov  ecx, 2
    call play_sfx
.no_step:

    ; ---- collision unit probes (playtest only, frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_probe
    cmp  r12d, 20
    jne  .no_probe
    movss xmm0, [solidX]
    movss xmm1, [solidY]
    movss xmm2, [solidZ]
    call player_collide_at
    mov  [collideInside], eax
    movss xmm0, [solidX]
    movss xmm1, [airY]
    movss xmm2, [solidZ]
    call player_collide_at
    mov  [collideAir], eax
.no_probe:

    ; ---- M32: zombie obstacle handling, a synthetic course (playtest, frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_path_probe
    cmp  r12d, 20
    jne  .no_path_probe
    call mob_path_probe
.no_path_probe:

    ; ---- M104: sprint / sneak synthetic input probe (playtest, frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_move_probe
    cmp  r12d, 20
    jne  .no_move_probe
    call player_move_probe
.no_move_probe:

    ; ---- M105: sheep / wool 23 full-loop probe (playtest, frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_wool_probe
    cmp  r12d, 20
    jne  .no_wool_probe
    call wool_probe
.no_wool_probe:

    ; ---- M109: relative mouse look helper probe (playtest, frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_mouse_probe
    cmp  r12d, 20
    jne  .no_mouse_probe
    call mouse_probe
.no_mouse_probe:

    ; ---- M112: mouse-wheel hotbar cycling probe (playtest, frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_wheel_probe
    cmp  r12d, 20
    jne  .no_wheel_probe
    call wheel_probe
.no_wheel_probe:

    ; ---- M115: Q-key drop and pickup-delay probe (playtest, frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_drop_probe
    cmp  r12d, 20
    jne  .no_drop_probe
    call drop_probe
.no_drop_probe:

    ; ---- M123: creeper approach/fuse/explosion/removal closure probe (playtest, frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_creeper_probe
    cmp  r12d, 20
    jne  .no_creeper_probe
    call creeper_probe
.no_creeper_probe:

    ; ---- M124: /summon isolated closure probe (playtest, frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_summon_probe
    cmp  r12d, 20
    jne  .no_summon_probe
    call summon_probe
.no_summon_probe:

    ; ---- M126: /weather forced-weather isolated closure probe (playtest, frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_weather_probe
    cmp  r12d, 20
    jne  .no_weather_probe
    call weather_probe
.no_weather_probe:

    ; ---- M128: Skeleton ranged combat closure probe (playtest, frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_skeleton_probe
    cmp  r12d, 20
    jne  .no_skeleton_probe
    call skeleton_probe
.no_skeleton_probe:

    ; ---- M129: /give 1..23 + atomic add_n isolated closure probe (playtest, frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_giveall_probe
    cmp  r12d, 20
    jne  .no_giveall_probe
    call giveall_probe
.no_giveall_probe:

    ; ---- M131: bounded /fill isolated closure probe (playtest, frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_fill_probe
    cmp  r12d, 20
    jne  .no_fill_probe
    call fill_probe
.no_fill_probe:

    ; ---- M132: /heal, /clear and two-line /help isolated closure probe (frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_qol_probe
    cmp  r12d, 20
    jne  .no_qol_probe
    call qol_probe
.no_qol_probe:

    ; ---- M133: Spider (type6) isolated closure probe (playtest, frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_spider_probe
    cmp  r12d, 20
    jne  .no_spider_probe
    call spider_probe
.no_spider_probe:

    ; ---- M134: leather right-click armour repair isolated closure probe (frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_repair_probe
    cmp  r12d, 20
    jne  .no_repair_probe
    call repair_probe
.no_repair_probe:

    ; ---- M136: Chicken (type7) isolated closure probe (playtest, frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_chicken_probe
    cmp  r12d, 20
    jne  .no_chicken_probe
    call chicken_probe
.no_chicken_probe:

    ; ---- M137: natural daytime chicken spawn isolated closure probe (frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_natchick_probe
    cmp  r12d, 20
    jne  .no_natchick_probe
    call natchick_probe
.no_natchick_probe:

    ; ---- M138: number keys 1..6 direct hotbar selection isolated closure probe (frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_hotkeys_probe
    cmp  r12d, 20
    jne  .no_hotkeys_probe
    call hotkeys_probe
.no_hotkeys_probe:

    ; ---- M139: Shift+Q whole-stack drop isolated closure probe (frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_dropstack_probe
    cmp  r12d, 20
    jne  .no_dropstack_probe
    call dropstack_probe
.no_dropstack_probe:

    ; ---- M140: /time named aliases isolated closure probe (frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_timename_probe
    cmp  r12d, 20
    jne  .no_timename_probe
    call timename_probe
.no_timename_probe:

    ; ---- M141: middle-click pick block isolated closure probe (frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_pickblock_probe
    cmp  r12d, 20
    jne  .no_pickblock_probe
    call pick_block_probe
.no_pickblock_probe:

    ; ---- M142: chat input Up/Down history isolated closure probe (frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_chathist_probe
    cmp  r12d, 20
    jne  .no_chathist_probe
    call chat_history_probe
.no_chathist_probe:

    ; ---- M143: /tp relative coordinates isolated closure probe (frame 20)
    cmp  qword [rsp+0x28], 0
    je   .no_tprel_probe
    cmp  r12d, 20
    jne  .no_tprel_probe
    call tprel_probe
.no_tprel_probe:

    ; ---- physics trace (playtest only)
    cmp  qword [rsp+0x28], 0
    je   .no_trace
    cmp  r12d, 30
    jne  .t60
    movss xmm0, [pY]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    mov  [y30], eax
.t60:
    cmp  r12d, 60
    jne  .t90
    movss xmm0, [pY]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    mov  [y60], eax
.t90:
    cmp  r12d, 90
    jne  .no_trace
    movss xmm0, [pY]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    mov  [y90], eax
    movss xmm0, [pVY]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    mov  [vy90], eax
.no_trace:

    ; ---- scripted world edits (playtest only)
    cmp  qword [rsp+0x28], 0
    je   .no_script
    cmp  r12d, 100
    jne  .sc_place
    ; look straight down from where we stand. The old absolute pose
    ; (24.5, 26, 24.5) was the centre of the 3x3 world; after the map grew to
    ; 5x5 that point is empty sky, the probe dug nothing and place_ok went 0.
    movss xmm0, [posePitch]
    movss [pPitch], xmm0
    mov  dword [pYaw], 0
    movss xmm0, [pX]
    movss [pEyeX], xmm0
    movss xmm0, [pY]
    addss xmm0, [one62]
    movss [pEyeY], xmm0
    movss xmm0, [pZ]
    movss [pEyeZ], xmm0
    call ray_hit
    test eax, eax
    jz   .sc_place
    mov  ecx, [hitX]
    mov  edx, [hitY]
    mov  r8d, [hitZ]
    call world_get_block
    mov  [blkBefore], eax
    ; ---- go through the real dig path (drop item, settle, sound) instead of
    ;      poking world_set_block directly: the probe then exercises what a
    ;      player actually does
    call dig_selected
    jmp  .no_script
.sc_place:
    cmp  r12d, 110
    jne  .sc_over
    call ray_hit
    test eax, eax
    jz   .no_script
    mov  ecx, [hitX]
    mov  edx, [hitY]
    inc  edx
    mov  r8d, [hitZ]
    mov  r9d, 1
    call world_set_block
    call world_rebuild
    mov  ecx, [hitX]
    mov  edx, [hitY]
    inc  edx
    mov  r8d, [hitZ]
    call world_get_block
    mov  [blkAfter], eax
.sc_over:
    ; ---- scripted sand drop (playtest only, frame 105): drop four sand
    ;      blocks in mid-air at (28, 40..43, 28) and let world_update_sand
    ;      settle them, so census/log can prove the update rule ran.
    cmp  qword [rsp+0x28], 0
    je   .no_sand
    cmp  r12d, 105
    jne  .no_sand
    xor  r13d, r13d
.sd_place:
    mov  ecx, 28
    mov  edx, r13d
    add  edx, 40
    mov  r8d, 28
    mov  r9d, 4                     ; B_SAND
    call world_set_block
    inc  r13d
    cmp  r13d, 4
    jl   .sd_place
    call world_update_sand
    mov  [sandFell], eax
    call world_rebuild
.no_sand:
    ; ---- scripted place probe (playtest only, frame 104): pick cobblestone,
    ;      place it through the real hotbar path, then count cobble in census[9]
    cmp  qword [rsp+0x28], 0
    je   .no_place
    cmp  r12d, 104
    jne  .no_place
    ; ---- the bag starts empty now, so the probe first acquires the cobble
    ;      the way a player does: through add_to_hotbar (the pickup path), then
    ;      selects it through the real slot lookup
    mov  ecx, 9
    call add_to_hotbar
    mov  ecx, 9
    call set_sel_block
    call world_census
    mov  eax, [census+36]
    mov  [cobbleBefore], eax
    ; ---- M31: count the quads the chunk rebuild emits for the placed block.
    ;      A block skipped by the mesh pass changes the census but not the
    ;      face list, so place_ok alone never noticed the bug.
    mov  eax, [quadCount]
    mov  [probeQuads], eax
    call place_selected
    mov  eax, [quadCount]
    sub  eax, [probeQuads]
    mov  [placeQuads], eax
    call world_census
    mov  eax, [census+36]
    sub  eax, [cobbleBefore]
    mov  [placeOk], eax
.no_place:
    ; ---- pickup (playtest only, frames 106/107). With a survival bag the
    ;      drop-to-bag path is the only supply chain, so it gets tested instead
    ;      of assumed: widen the radius for two frames, then look in the bag.
    cmp  qword [rsp+0x28], 0
    je   .no_pick_probe
    cmp  r12d, 106
    jne  .pick_check
    movss xmm0, [itemReach2]
    movss [reachSave], xmm0
    movss xmm0, [bigReach]
    movss [itemReach2], xmm0
    jmp  .no_pick_probe
.pick_check:
    cmp  r12d, 107
    jne  .no_pick_probe
    mov  ecx, 3                     ; the dig probe at frame 100 breaks grass
    call hotbar_count_of
    mov  [pickupOk], eax
    ; ---- put the radius back: leaving it at 1e9 vacuums up every item spawned
    ;      afterwards, which would make the item-persistence probe meaningless
    movss xmm0, [reachSave]
    movss [itemReach2], xmm0
.no_pick_probe:

    ; ---- inventory rules (playtest only, frame 108). The bag is survival
    ;      now, so these check the rules: stacking, "no stock places nothing",
    ;      and crafting that actually consumes its input.
    cmp  qword [rsp+0x28], 0
    je   .no_inv_probe
    cmp  r12d, 108
    jne  .no_inv_probe

    ; ---- 1) two cobble stack into one slot, count 2
    xor  r13d, r13d
.inv_clear1:
    cmp  r13d, 6
    jge  .inv_clear1_done
    lea  rax, [hotbar]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarCount]
    mov  dword [rax + r13*4], 0
    inc  r13d
    jmp  .inv_clear1
.inv_clear1_done:
    mov  ecx, 9
    call add_to_hotbar
    mov  ecx, 9
    call add_to_hotbar
    mov  ecx, 9
    call hotbar_count_of
    cmp  eax, 2
    sete al
    movzx eax, al
    mov  [invStack], eax

    ; ---- 2) empty the slot but keep the block id, then try to place
    mov  ecx, 9
    call hotbar_slot_of
    mov  [probeSlot], eax
    mov  edx, eax
    lea  rax, [hotbarCount]
    mov  dword [rax + rdx*4], 0
    mov  ecx, 9
    call set_sel_block
    call world_census
    mov  eax, [census+36]
    mov  [cobbleBefore], eax
    call place_selected
    call world_census
    mov  eax, [census+36]
    sub  eax, [cobbleBefore]
    test eax, eax                   ; no stock -> the world must not change
    sete al
    movzx eax, al
    mov  [invEmpty], eax

    ; ---- 3) crafting consumes one input and yields one output
    xor  r13d, r13d
.inv_clear2:
    cmp  r13d, 6
    jge  .inv_clear2_done
    lea  rax, [hotbar]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarCount]
    mov  dword [rax + r13*4], 0
    inc  r13d
    jmp  .inv_clear2
.inv_clear2_done:
    mov  ecx, 5                     ; one log
    call add_to_hotbar
    xor  ecx, ecx                   ; recipe 0: log -> planks
    call recipe_take
    mov  [probeCraft], eax
    mov  ecx, 10
    call hotbar_count_of
    mov  [probeOut], eax
    mov  ecx, 5
    call hotbar_count_of            ; input must be gone
    test eax, eax
    jnz  .inv_craft_bad
    mov  eax, [probeOut]
    cmp  eax, 4                     ; M37: one log now yields four planks
    jne  .inv_craft_bad
    mov  eax, [probeCraft]
    mov  [invCraft], eax
    ; ---- M76: recipe 0 (log -> planks) showed "CRAFTED PLANKS": toastT>0,
    ;      toastStr points at toastBuf, and the buffer matches byte for byte
    mov  eax, [toastT]
    test eax, eax
    setg al
    movzx eax, al
    and  [invCraft], eax
    lea  rdx, [toastBuf]
    cmp  [toastStr], rdx
    sete al
    movzx eax, al
    and  [invCraft], eax
    lea  r8, [toastBuf]
    lea  r9, [szCraftExpect]
.ic_cmp:
    mov  al, [r8]
    cmp  al, [r9]
    jne  .inv_craft_bad
    inc  r8
    inc  r9
    test al, al
    jnz  .ic_cmp
    ; ---- M79: chat command "/craft 3" (recipe 3: 1 plank -> 2 sticks).  The
    ;      bag now has 4 planks; chat_exec runs recipe_take, the reply line and
    ;      the toast both read "CRAFTED STICK" (toastBuf), planks 4->3 and
    ;      sticks 2 appear.
    mov  eax, [chatCount]
    mov  [probeOut], eax            ; chat lines before
    lea  rcx, [szProbeCraftCmd]
    call chat_exec
    mov  ecx, 16
    call hotbar_count_of
    cmp  eax, 2
    jne  .inv_craft_bad
    mov  ecx, 10
    call hotbar_count_of
    cmp  eax, 3
    jne  .inv_craft_bad
    mov  eax, [chatCount]
    mov  ecx, [probeOut]
    inc  ecx
    cmp  eax, ecx                   ; exactly one chat line from the command
    jne  .inv_craft_bad
    lea  rdx, [toastBuf]
    cmp  [toastStr], rdx
    jne  .inv_craft_bad
    lea  r8, [toastBuf]
    lea  r9, [szCraftExpectStick]
.ic_cmp_stick:
    mov  al, [r8]
    cmp  al, [r9]
    jne  .inv_craft_bad
    inc  r8
    inc  r9
    test al, al
    jnz  .ic_cmp_stick
    ; ---- "/craft 42" (no such recipe) and "/craft 9" (needs 4 leather) are
    ;      refused with one chat line each and leave planks 3 / sticks 2 alone
    lea  rcx, [szProbeCraftBad]
    call chat_exec
    lea  rcx, [szProbeCraftFail]
    call chat_exec
    mov  eax, [chatCount]
    mov  ecx, [probeOut]
    add  ecx, 3
    cmp  eax, ecx
    jne  .inv_craft_bad
    mov  ecx, 16
    call hotbar_count_of
    cmp  eax, 2
    jne  .inv_craft_bad
    mov  ecx, 10
    call hotbar_count_of
    cmp  eax, 3
    jne  .inv_craft_bad
    ; ---- M80: 32-bit wraparound must not sneak past the range checks.
    ;      "/craft 4294967299" wraps to recipe 3 (craftable: planks 3 -> sticks)
    ;      and "/give 9 4294967297" wraps to count 1; both have to be refused
    ;      with one chat line each and leave planks 3 / sticks 2 / cobble 0.
    lea  rcx, [szProbeCraftWrap]
    call chat_exec
    lea  rcx, [szProbeGiveWrap]
    call chat_exec
    mov  eax, [chatCount]
    mov  ecx, [probeOut]
    add  ecx, 5
    cmp  eax, ecx
    jne  .inv_craft_bad
    mov  ecx, 16
    call hotbar_count_of
    cmp  eax, 2
    jne  .inv_craft_bad
    mov  ecx, 10
    call hotbar_count_of
    cmp  eax, 3
    jne  .inv_craft_bad
    mov  ecx, 9
    call hotbar_count_of
    test eax, eax
    jnz  .inv_craft_bad
    ; ---- M81: recipe by output name and the no-argument recipe list.
    ;      "/craft stick" (lower case) -> recipe 3: planks 3->2, sticks 2->4,
    ;      one chat line, toast+buffer "CRAFTED STICK"; "/craft workbench" is a
    ;      valid name that fails on materials (needs 4 planks, bag has 2);
    ;      "/craft" alone prints 3 list lines; "/craft foo" is an unknown name.
    lea  rcx, [szProbeCraftStick]
    call chat_exec
    mov  ecx, 16
    call hotbar_count_of
    cmp  eax, 4
    jne  .inv_craft_bad
    mov  ecx, 10
    call hotbar_count_of
    cmp  eax, 2
    jne  .inv_craft_bad
    lea  rdx, [toastBuf]
    cmp  [toastStr], rdx
    jne  .inv_craft_bad
    lea  r8, [toastBuf]
    lea  r9, [szCraftExpectStick]
.ic_cmp_stick2:
    mov  al, [r8]
    cmp  al, [r9]
    jne  .inv_craft_bad
    inc  r8
    inc  r9
    test al, al
    jnz  .ic_cmp_stick2
    lea  rcx, [szProbeCraftWbName]
    call chat_exec
    lea  rcx, [szProbeCraftList]
    call chat_exec
    lea  rcx, [szProbeCraftUnknown]
    call chat_exec
    mov  eax, [chatCount]
    mov  ecx, [probeOut]
    add  ecx, 11                    ; 5 earlier + stick + workbench + list(3) + foo
    cmp  eax, ecx
    jne  .inv_craft_bad
    mov  ecx, 16
    call hotbar_count_of
    cmp  eax, 4
    jne  .inv_craft_bad
    mov  ecx, 10
    call hotbar_count_of
    cmp  eax, 2
    jne  .inv_craft_bad
    mov  ecx, 9
    call hotbar_count_of
    test eax, eax
    jnz  .inv_craft_bad
    ; ---- M82: "/craft stick" + 20 trailing spaces (raw 25 > 23) still trims
    ;      to STICK and crafts (the 23-char limit is on the trimmed name):
    ;      planks 2->1, sticks 4->6, one chat line.
    lea  rcx, [szProbeCraftPad]
    call chat_exec
    mov  ecx, 16
    call hotbar_count_of
    cmp  eax, 6
    jne  .inv_craft_bad
    mov  ecx, 10
    call hotbar_count_of
    cmp  eax, 1
    jne  .inv_craft_bad
    ; ---- M82: a bad /time prints the help text (first char '/'; it used to
    ;      answer UNKNOWN COMMAND, first char 'U') and leaves dayTime alone.
    mov  eax, [dayTime]
    mov  [probeTmp], eax
    lea  rcx, [szProbeTimeWrap]
    call chat_exec
    mov  eax, [dayTime]
    cmp  eax, [probeTmp]
    jne  .inv_craft_bad
    mov  eax, [chatCount]
    dec  eax
    xor  edx, edx
    mov  ecx, CHATMAX
    div  ecx                        ; edx = last ring slot (works for any CHATMAX)
    mov  eax, edx
    imul eax, eax, CHATLEN
    lea  rdx, [chatLines]
    cmp  byte [rdx + rax], '/'
    jne  .inv_craft_bad
    mov  eax, [chatCount]
    mov  ecx, [probeOut]
    add  ecx, 13                    ; +11 M81, +1 padded stick, +1 bad /time
    cmp  eax, ecx
    jne  .inv_craft_bad
    mov  ecx, 16
    call hotbar_count_of
    cmp  eax, 6
    jne  .inv_craft_bad
    mov  ecx, 10
    call hotbar_count_of
    cmp  eax, 1
    jne  .inv_craft_bad
    mov  ecx, 9
    call hotbar_count_of
    test eax, eax
    jnz  .inv_craft_bad
    ; ---- M84: "/time" with no number and "/time 50x" (trailing junk) must
    ;      print the help text (first char '/') and leave dayTime alone.
    ;      Before: "/time" was UNKNOWN COMMAND, "/time 50x" set midnight/50.
    mov  eax, [dayTime]
    mov  [probeTmp], eax
    lea  rcx, [szProbeTimeEmpty]
    call chat_exec
    lea  rcx, [szProbeTimeJunk]
    call chat_exec
    mov  eax, [dayTime]
    cmp  eax, [probeTmp]
    jne  .inv_craft_bad
    mov  eax, [chatCount]
    dec  eax
    xor  edx, edx
    mov  ecx, CHATMAX
    div  ecx
    mov  eax, edx
    imul eax, eax, CHATLEN
    lea  rdx, [chatLines]
    cmp  byte [rdx + rax], '/'
    jne  .inv_craft_bad
    mov  eax, [chatCount]
    mov  ecx, [probeOut]
    add  ecx, 15                    ; +13 M82, +1 empty /time, +1 trailing junk
    cmp  eax, ecx
    jne  .inv_craft_bad
    mov  ecx, 16
    call hotbar_count_of
    cmp  eax, 6
    jne  .inv_craft_bad
    mov  ecx, 10
    call hotbar_count_of
    cmp  eax, 1
    jne  .inv_craft_bad
    mov  ecx, 9
    call hotbar_count_of
    test eax, eax
    jnz  .inv_craft_bad
    ; ---- M99: numeric /craft junk must be refused with no effect.  Before,
    ;      the tail was ignored and "/craft 3x" crafted recipe 3 (planks 1->0,
    ;      sticks 6->8); each form now adds one "CRAFT NEEDS/CRAFT FAILED"
    ;      line (a ' ' at +5, never CRAFTED's 'E') and the bag stays 6/1/0.
    mov  eax, [chatCount]
    mov  [rsp+0x68], eax
    lea  rcx, [szProbeCraftJunk1]
    call chat_exec
    lea  rcx, [szProbeCraftJunk2]
    call chat_exec
    lea  rcx, [szProbeCraftJunk3]
    call chat_exec
    mov  ecx, 16
    call hotbar_count_of
    cmp  eax, 6
    jne  .inv_craft_bad
    mov  ecx, 10
    call hotbar_count_of
    cmp  eax, 1
    jne  .inv_craft_bad
    mov  ecx, 9
    call hotbar_count_of
    test eax, eax
    jnz  .inv_craft_bad
    mov  eax, [chatCount]
    mov  ecx, [rsp+0x68]
    add  ecx, 3
    cmp  eax, ecx
    jne  .inv_craft_bad
    mov  eax, [chatCount]
    dec  eax
    xor  edx, edx
    mov  ecx, CHATMAX
    div  ecx
    mov  eax, edx
    imul eax, eax, CHATLEN
    lea  rdx, [chatLines]
    cmp  byte [rdx+rax], 'C'
    jne  .inv_craft_bad
    cmp  byte [rdx+rax+5], ' '
    jne  .inv_craft_bad
    jmp  .inv_craft_done
.inv_craft_bad:
    mov  dword [invCraft], 0
.inv_craft_done:
    ; ---- 4) M37: sticks and a pickaxe — multi-output and two-input recipes
    xor  r13d, r13d
.inv_clear3:
    cmp  r13d, 6
    jge  .inv_clear3_done
    lea  rax, [hotbar]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarCount]
    mov  dword [rax + r13*4], 0
    inc  r13d
    jmp  .inv_clear3
.inv_clear3_done:
    mov  ecx, 10
    mov  edx, 3
    call add_n
    mov  ecx, 16
    mov  edx, 2
    call add_n
    mov  ecx, 4                     ; recipe 4: 3 planks + 2 sticks -> wood pick
    call recipe_take
    mov  [probeCraft], eax
    mov  ecx, 17
    call hotbar_count_of
    mov  [probeOut], eax
    mov  ecx, 10
    call hotbar_count_of
    test eax, eax
    jnz  .inv_pick_bad
    mov  ecx, 16
    call hotbar_count_of
    test eax, eax
    jnz  .inv_pick_bad
    mov  eax, [probeOut]
    cmp  eax, 1
    jne  .inv_pick_bad
    mov  eax, [probeCraft]
    mov  [invPick], eax
    jmp  .inv_pick_done
.inv_pick_bad:
    mov  dword [invPick], 0
.inv_pick_done:
    ; ---- and the pick hits for two: tool_punch_power reads the selection
    call tool_punch_power
    cmp  eax, 2
    sete al
    movzx eax, al
    and  [invPick], eax
    ; ---- 4b) M40: mining rules. The wood pick (13) is in hand right now.
    mov  ecx, 1
    call can_mine
    cmp  eax, 1
    sete al
    movzx eax, al
    mov  [invHard], eax
    mov  ecx, 12                    ; M49: bricks need a pick too
    call can_mine
    cmp  eax, 1
    sete al
    movzx eax, al
    and  [invHard], eax
    mov  ecx, 3
    call can_mine
    cmp  eax, 1
    sete al
    movzx eax, al
    and  [invHard], eax
    mov  ecx, 1
    call dig_drop
    cmp  eax, 9
    sete al
    movzx eax, al
    and  [invHard], eax
    mov  eax, [selBlock]
    mov  [probeSlot], eax
    mov  dword [selBlock], 0        ; bare hands cannot break stone
    mov  ecx, 1
    call can_mine
    test eax, eax
    sete al
    movzx eax, al
    and  [invHard], eax
    mov  ecx, 12                    ; M49: bare hands cannot break bricks either
    call can_mine
    test eax, eax
    sete al
    movzx eax, al
    and  [invHard], eax
    mov  eax, [probeSlot]
    mov  [selBlock], eax
    ; ---- durability: one use left on the wood pick, then it breaks
    mov  ecx, 17
    call hotbar_slot_of
    mov  [probeSlot], eax
    lea  rdx, [hotbarDur]
    mov  eax, [probeSlot]
    mov  dword [rdx + rax*4], 1
    call tool_use
    mov  ecx, 17
    call hotbar_count_of
    test eax, eax
    sete al
    movzx eax, al
    mov  [invDur], eax
    ; ---- 4c) M41: healing — 100 x 0.1 s from 15 health must reach the cap 20
    mov  eax, [pHealth]
    mov  [probeSlot], eax
    mov  dword [pHealth], 15
    mov  dword [regenT], 0
    xor  r13d, r13d
.reg_loop:
    movss xmm0, [oneTenth]
    call regen_step
    inc  r13d
    cmp  r13d, 100
    jl   .reg_loop
    mov  eax, [pHealth]
    cmp  eax, 20
    sete al
    movzx eax, al
    mov  [regenOk], eax
    mov  eax, [probeSlot]
    mov  [pHealth], eax
    mov  dword [regenT], 0
    mov  dword [invPick2], 0
    ; ---- 5) M39: stone pick needs a workbench nearby — cobble x3 + stick x2 -> item 13, hits for 3
    xor  r13d, r13d
.inv_clear4:
    cmp  r13d, 6
    jge  .inv_clear4_done
    lea  rax, [hotbar]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarCount]
    mov  dword [rax + r13*4], 0
    inc  r13d
    jmp  .inv_clear4
.inv_clear4_done:
    mov  ecx, 9
    mov  edx, 3
    call add_n
    mov  ecx, 16
    mov  edx, 2
    call add_n
    ; ---- first without a workbench: must fail and consume nothing
    mov  ecx, 5                     ; recipe 5: 3 cobble + 2 sticks -> stone pick
    call recipe_take
    test eax, eax
    jnz  .inv_pick2_done
    mov  ecx, 9
    call hotbar_count_of
    cmp  eax, 3
    jne  .inv_pick2_done
    mov  ecx, 16
    call hotbar_count_of
    cmp  eax, 2
    jne  .inv_pick2_done
    ; ---- put a workbench beside the player, craft, then take it away again
    call probe_wb_place
    mov  ecx, 5
    call recipe_take
    mov  [probeCraft], eax
    call probe_wb_clear
    mov  ecx, 18
    call hotbar_count_of
    mov  [probeOut], eax
    mov  ecx, 9
    call hotbar_count_of
    test eax, eax
    jnz  .inv_pick2_done
    mov  ecx, 16
    call hotbar_count_of
    test eax, eax
    jnz  .inv_pick2_done
    mov  eax, [probeOut]
    cmp  eax, 1
    jne  .inv_pick2_done
    mov  eax, [probeCraft]
    mov  [invPick2], eax
    call tool_punch_power
    cmp  eax, 3
    sete al
    movzx eax, al
    and  [invPick2], eax
.inv_pick2_done:
    ; ---- 4d) M43/M51: hold-to-mine. Stone with a stone pick: 3.0/4 = 0.75 s
    ;      (M51 tier: stone pick quarters what wood halves) -> 8 steps of
    ;      0.1 s (allow the rounding neighbour 7).
    mov  dword [hitX], 111
    mov  dword [hitY], 112
    mov  dword [hitZ], 113
    mov  dword [mineTX], -999
    mov  dword [mineProg], 0
    xor  r13d, r13d
.mine_loop:
    mov  ecx, 1
    movss xmm0, [oneTenth]
    call mine_step
    inc  r13d
    test eax, eax
    jnz  .mine_broke
    cmp  r13d, 40
    jl   .mine_loop
    mov  r13d, 0
    jmp  .mine_done
.mine_broke:
.mine_done:
    mov  [invMine], r13d
    cmp  r13d, 7
    jl   .mine_range_bad
    cmp  r13d, 8
    jle  .mine_range_ok
.mine_range_bad:
    mov  dword [invMine], 0
.mine_range_ok:
    ; ---- M48 review: bare hand on stone -> mine_step reports "denied" (2),
    ;      which is what drives the STONE NEEDS A PICKAXE line in play
    mov  eax, [selBlock]
    mov  [probeSlot], eax
    mov  dword [selBlock], 0
    mov  dword [mineTX], -999
    mov  ecx, 1
    movss xmm0, [oneTenth]
    call mine_step
    cmp  eax, 2
    je   .mine_denied_ok
    mov  dword [invMine], 0
.mine_denied_ok:
    mov  eax, [probeSlot]
    mov  [selBlock], eax
    ; ---- and an unaimed hand (no target) must not accumulate: reset the probe
    mov  dword [mineTX], -999
    mov  dword [mineProg], 0
    mov  dword [hitX], 0
    mov  dword [hitY], 0
    mov  dword [hitZ], 0
    ; ---- 4e) M45: leaves drop apples about one time in four (LCG)
    ; NOTE: r12 is the frame counter here - never use it as a scratch counter.
    xor  r13d, r13d
    mov  dword [leafApples], 0
.leaf_loop:
    mov  eax, 6
    call dig_drop
    cmp  eax, 19
    jne  .leaf_next
    inc  dword [leafApples]
.leaf_next:
    inc  r13d
    cmp  r13d, 64
    jl   .leaf_loop
    ; ---- eating: 2 apples -> +4 twice from 10 health, then no more
    mov  eax, [pHealth]
    mov  [probeSlot], eax
    mov  dword [pHealth], 10
    mov  ecx, 19
    mov  edx, 2
    call add_n
    mov  ecx, 19
    call set_sel_block
    call eat_selected
    call eat_selected
    call eat_selected                ; no apple left -> health must not move
    mov  eax, [pHealth]
    cmp  eax, 18
    sete al
    movzx eax, al
    mov  [invEat], eax               ; first full write: initialises inv_eat
    ; ---- M70/M73: the successful apple eats showed the ATE APPLE toast.
    ;      M73 review: these `and [invEat],eax` checks used to sit BEFORE the
    ;      initialiser above, so they ANDed into BSS zero and were lost the
    ;      moment invEat was overwritten.  They must come after it.
    mov  eax, [toastT]
    test eax, eax
    setg al
    movzx eax, al
    and  [invEat], eax
    lea  rdx, [szToastApple]
    cmp  [toastStr], rdx
    sete al
    movzx eax, al
    and  [invEat], eax
    mov  ecx, 19
    call hotbar_count_of
    test eax, eax
    sete al
    movzx eax, al
    and  [invEat], eax
    cmp  dword [selBlock], 0        ; M58: the emptied slot leaves nothing selected
    sete al
    movzx eax, al
    and  [invEat], eax
    ; ---- M48 review: an apple in hand is not a tool. tool_use (called from
    ;      dig_selected on any swing) must leave the stack and selBlock alone.
    mov  ecx, 19
    mov  edx, 1
    call add_n
    mov  ecx, 19
    call set_sel_block
    call tool_use
    mov  ecx, 19
    call hotbar_count_of
    cmp  eax, 1
    sete al
    movzx eax, al
    mov  [invTool], eax
    cmp  dword [selBlock], 19
    sete al
    movzx eax, al
    and  [invTool], eax
    mov  ecx, 19
    call hotbar_take_one           ; drop the probe apple
    ; ---- M51: porkchop (21) heals 6; leather (20) is not food
    mov  dword [pHealth], 10
    mov  ecx, 21
    mov  edx, 1
    call add_n
    mov  ecx, 21
    call set_sel_block
    call eat_selected
    mov  eax, [pHealth]
    cmp  eax, 16
    sete al
    movzx eax, al
    and  [invEat], eax
    mov  ecx, 21
    call hotbar_count_of
    test eax, eax
    sete al
    movzx eax, al
    and  [invEat], eax
    cmp  dword [selBlock], 0        ; M58: same rule for the last porkchop
    sete al
    movzx eax, al
    and  [invEat], eax
    ; ---- M70: porkchop showed its own toast
    mov  eax, [toastT]
    test eax, eax
    setg al
    movzx eax, al
    and  [invEat], eax
    lea  rdx, [szToastPork]
    cmp  [toastStr], rdx
    sete al
    movzx eax, al
    and  [invEat], eax
    mov  ecx, 20
    mov  edx, 1
    call add_n
    mov  ecx, 20
    call set_sel_block
    call eat_selected                ; leather: no heal, stays in the bag
    mov  eax, [pHealth]
    cmp  eax, 16
    sete al
    movzx eax, al
    and  [invEat], eax
    mov  ecx, 20
    call hotbar_count_of
    cmp  eax, 1
    sete al
    movzx eax, al
    and  [invEat], eax
    mov  ecx, 20
    call hotbar_take_one           ; drop the probe leather
    call refresh_selection
    cmp  dword [selBlock], 0        ; M58: slot empty again -> nothing selected
    sete al
    movzx eax, al
    and  [invEat], eax
    ; ---- M70: at full health an apple is not eaten and HEALTH FULL is shown
    mov  dword [pHealth], 20
    mov  ecx, 19
    mov  edx, 1
    call add_n
    mov  ecx, 19
    call set_sel_block
    call eat_selected
    mov  eax, [pHealth]
    cmp  eax, 20
    sete al
    movzx eax, al
    and  [invEat], eax
    mov  ecx, 19
    call hotbar_count_of
    cmp  eax, 1
    sete al
    movzx eax, al
    and  [invEat], eax
    cmp  dword [selBlock], 19
    sete al
    movzx eax, al
    and  [invEat], eax
    mov  eax, [toastT]
    test eax, eax
    setg al
    movzx eax, al
    and  [invEat], eax
    lea  rdx, [szToastFull]
    cmp  [toastStr], rdx
    sete al
    movzx eax, al
    and  [invEat], eax
    mov  ecx, 19                    ; drop the probe apple again
    call hotbar_take_one
    call refresh_selection
    mov  dword [toastT], 0
    mov  qword [toastStr], 0
    mov  eax, [probeSlot]
    mov  [pHealth], eax
    mov  dword [regenT], 0
    ; ---- 4f) M47: night spawn. Dark + 8 s -> one zombie on the ground 6..18
    ;          blocks away; daylight -> nothing and the timer resets.
    mov  dword [nightOk], 0
    mov  eax, [dayFactor]
    mov  [probeSlot], eax
    mov  eax, [nightT]
    mov  [probeTmp], eax
    mov  eax, [mobCount]
    mov  [probeMob], eax            ; count before the spawn
    mov  dword [dayFactor], 0x3DCCCCCD   ; 0.1f: dark
    mov  dword [nightT], 0
    movss xmm0, [nightEvery]
    call night_spawn_tick
    mov  eax, [mobCount]
    mov  ecx, [probeMob]
    inc  ecx
    cmp  eax, ecx                   ; exactly one new mob
    jne  .night_cleanup
    mov  ecx, eax
    dec  ecx
    lea  rdx, [mobType]
    cmp  dword [rdx + rcx*4], 1
    jne  .night_cleanup
    lea  rdx, [mobY]
    movss xmm0, [rdx + rcx*4]
    movss xmm1, [one]
    comiss xmm0, xmm1
    jb   .night_cleanup
    cvtsi2ss xmm1, dword [syDim]
    comiss xmm0, xmm1
    jae  .night_cleanup
    lea  rdx, [mobX]
    movss xmm0, [rdx + rcx*4]
    subss xmm0, [pX]
    mulss xmm0, xmm0
    lea  rdx, [mobZ]
    movss xmm1, [rdx + rcx*4]
    subss xmm1, [pZ]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    comiss xmm0, [thirtySix]
    jb   .night_cleanup
    comiss xmm0, [threeTwentyFour]
    ja   .night_cleanup
    ; ---- daytime: no spawn and the timer is back to 0
    mov  dword [dayFactor], 0x3F666666   ; 0.9f: day
    mov  dword [nightT], 0
    movss xmm0, [nightEvery]
    call night_spawn_tick
    mov  eax, [mobCount]
    mov  ecx, [probeMob]
    inc  ecx
    cmp  eax, ecx                   ; still the one probe zombie, no second
    jne  .night_cleanup
    cmp  dword [nightT], 0
    jne  .night_cleanup
    mov  dword [nightOk], 1
.night_cleanup:
    mov  eax, [probeMob]
    mov  [mobCount], eax             ; drop the probe zombie (it was appended last)
    mov  eax, [probeSlot]
    mov  [dayFactor], eax
    mov  eax, [probeTmp]
    mov  [nightT], eax
    ; ---- 4i) M54: daylight burns zombies. A temporary zombie appended at
    ;          mobCount with 1 hp proves the death branch (mob_damage, no drop);
    ;          the three real zombies only lose 1 hp each and get it back.
    ;          Night: the timer resets and nobody loses hp.
    mov  dword [burnOk], 0
    mov  eax, [dayFactor]
    mov  [probeTmp2], eax
    mov  eax, [burnT]
    mov  [probeBurnT], eax
    mov  eax, [mobKilled]
    mov  [probeKilled], eax
    mov  eax, [mobHits]
    mov  [probeHits], eax
    mov  eax, [sfxPlays]
    mov  [probeSfx], eax
    ; ---- M58 review: snapshot every mob's real hp (the frame loop already
    ;      burned the zombies once, so they are at 2, not 3) and restore exactly
    ;      what was found. Also refuse the temp append when the herd is full.
    xor  r13d, r13d
.bp_z:
    cmp  r13d, [mobCount]
    jge  .bp_z_done
    lea  rdx, [mobHp]
    mov  eax, [rdx + r13*4]
    lea  rcx, [probeZHp]
    mov  [rcx + r13*4], eax
    lea  rdx, [mobType]
    cmp  dword [rdx + r13*4], 1
    jne  .bp_z_next
    lea  rdx, [mobHp]
    mov  dword [rdx + r13*4], 3     ; force full hp for the 1-point burn test
.bp_z_next:
    inc  r13d
    jmp  .bp_z
.bp_z_done:
    mov  r13d, [mobCount]
    cmp  r13d, [mobMax]
    jge  .burn_restore              ; full herd: cannot append the 1-hp zombie
    lea  rdx, [mobType]
    mov  dword [rdx + r13*4], 1
    lea  rdx, [mobHp]
    mov  dword [rdx + r13*4], 1
    lea  rdx, [mobX]
    movss xmm0, [pX]
    addss xmm0, [one]
    movss [rdx + r13*4], xmm0
    lea  rdx, [mobY]
    movss xmm0, [pY]
    movss [rdx + r13*4], xmm0
    lea  rdx, [mobZ]
    movss xmm0, [pZ]
    movss [rdx + r13*4], xmm0
    lea  rdx, [mobFlee]             ; M101: calm at birth
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobFuse]             ; M123: unlit at birth
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobShootCd]
    mov  dword [rdx + r13*4], 0
    inc  dword [mobCount]
    ; ---- daylight: burnT 1.4 + dt 0.2 crosses the 1.5 s tick
    mov  dword [dayFactor], 0x3F666666   ; 0.9f: day
    mov  dword [burnT], 0x3FB33333       ; 1.4f
    movss xmm0, [burnDt]
    call zombie_burn_tick
    mov  eax, [mobCount]
    mov  ecx, [probeMob]
    cmp  eax, ecx                   ; the temp zombie died: count is back
    jne  .burn_restore
    mov  eax, [mobKilled]
    mov  ecx, [probeKilled]
    inc  ecx
    cmp  eax, ecx
    jne  .burn_restore
    mov  eax, [mobHits]
    mov  ecx, [probeHits]
    inc  ecx
    cmp  eax, ecx
    jne  .burn_restore
    xor  r13d, r13d
.bp_chk:
    cmp  r13d, [mobCount]
    jge  .bp_chk_done
    lea  rdx, [mobType]
    cmp  dword [rdx + r13*4], 1
    jne  .bp_chk_next
    lea  rdx, [mobHp]
    cmp  dword [rdx + r13*4], 2
    jne  .burn_restore
.bp_chk_next:
    inc  r13d
    jmp  .bp_chk
.bp_chk_done:
    ; ---- night: 0.1 day factor resets the timer and burns nobody
    mov  dword [dayFactor], 0x3DCCCCCD   ; 0.1f: dark
    mov  dword [burnT], 0x3FB33333       ; 1.4f
    movss xmm0, [burnDt]
    call zombie_burn_tick
    cmp  dword [burnT], 0
    jne  .burn_restore
    xor  r13d, r13d
.bp_chk2:
    cmp  r13d, [mobCount]
    jge  .bp_chk2_done
    lea  rdx, [mobType]
    cmp  dword [rdx + r13*4], 1
    jne  .bp_chk2_next
    lea  rdx, [mobHp]
    cmp  dword [rdx + r13*4], 2
    jne  .burn_restore
.bp_chk2_next:
    inc  r13d
    jmp  .bp_chk2
.bp_chk2_done:
    mov  dword [burnOk], 1
.burn_restore:
    ; ---- unconditional: drop any leftover temp slot, then put every real
    ;      mob's hp back to the value observed before the probe
    mov  eax, [probeMob]
    mov  [mobCount], eax
    xor  r13d, r13d
.bp_r:
    cmp  r13d, eax
    jge  .bp_r_done
    lea  rdx, [mobHp]
    lea  rcx, [probeZHp]
    mov  edx, [rcx + r13*4]
    lea  rcx, [mobHp]
    mov  [rcx + r13*4], edx
    inc  r13d
    jmp  .bp_r
.bp_r_done:
    mov  eax, [probeMob]            ; clear the temp slot behind mobCount
    cmp  eax, [mobMax]
    jge  .bp_temp_clear_done
    lea  rdx, [mobType]
    mov  dword [rdx + rax*4], 0
    lea  rdx, [mobHp]
    mov  dword [rdx + rax*4], 0
    lea  rdx, [mobFuse]
    mov  dword [rdx + rax*4], 0
    lea  rdx, [mobShootCd]
    mov  dword [rdx + rax*4], 0
.bp_temp_clear_done:
    mov  eax, [probeTmp2]
    mov  [dayFactor], eax
    mov  eax, [probeBurnT]
    mov  [burnT], eax
    mov  eax, [probeKilled]
    mov  [mobKilled], eax
    mov  eax, [probeHits]
    mov  [mobHits], eax
    mov  eax, [probeSfx]
    mov  [sfxPlays], eax
    ; ---- 4j) M60: rain window [0.12, 0.20): wet at 0.16, dry at 0.10 and 0.28;
    ;          the clock and day time are put back afterwards
    mov  dword [rainOk], 0
    mov  eax, [rainT]
    mov  [probeRainT], eax
    mov  eax, [dayTime]
    mov  [probeRainDay], eax
    mov  eax, [sfxPlays]
    mov  [probeSfx], eax
    mov  dword [lightning], 0
    mov  dword [dayTime], 0x3E23D70A   ; 0.16f: mid-morning
    movss xmm0, [rainDt]
    call rain_tick
    cmp  dword [rainOn], 1
    jne  .rain_restore
    cmp  dword [rainFade], 0x3F800000   ; M77: mid-window fade == 1.0 exactly
    jne  .rain_restore
    mov  dword [dayTime], 0x3DCCCCCD   ; 0.10f: just before the window
    movss xmm0, [rainDt]
    call rain_tick
    cmp  dword [rainOn], 0
    jne  .rain_restore
    cmp  dword [rainFade], 0            ; M77: dry -> fade 0
    jne  .rain_restore
    mov  dword [dayTime], 0x3E8F5C29   ; 0.28f: after the window (playtest time)
    movss xmm0, [rainDt]
    call rain_tick
    cmp  dword [rainOn], 0
    jne  .rain_restore
    ; ---- M77: 0.127f is inside the window near its start: rain is on and the
    ;      edge fade is part-way ((0.127-0.12)/0.015 ~ 0.467); 0.30 < fade < 0.60
    mov  dword [dayTime], 0x3E020C4A   ; 0.127f
    movss xmm0, [rainDt]
    call rain_tick
    cmp  dword [rainOn], 1
    jne  .rain_restore
    movss xmm0, [rainFade]
    comiss xmm0, [fadeLo]
    jb   .rain_restore
    comiss xmm0, [fadeHi]
    ja   .rain_restore
    ; ---- M61: lightning windows on the rain clock: 1.35f flashes and fires one
    ;      thunder (sfxPlays is restored below); 0.50f is clear. dayTime has to
    ;      be back inside the rain window for rain_tick to look at the clock.
    mov  dword [dayTime], 0x3E23D70A   ; 0.16f: wet again
    mov  dword [lightning], 0
    mov  dword [rainT], 0x3FACCCCD   ; 1.35f
    movss xmm0, [rainDt]
    call rain_tick
    cmp  dword [lightning], 1
    jne  .rain_restore
    mov  eax, [sfxPlays]             ; the rising edge fired exactly one thunder
    mov  ecx, [probeSfx]
    inc  ecx
    cmp  eax, ecx
    jne  .rain_restore
    mov  dword [rainT], 0x3F000000   ; 0.50f
    movss xmm0, [rainDt]
    call rain_tick
    cmp  dword [lightning], 0
    jne  .rain_restore
    mov  eax, [sfxPlays]             ; clear sky: no second thunder
    mov  ecx, [probeSfx]
    inc  ecx
    cmp  eax, ecx                    ; clear sky: no second thunder
    jne  .rain_restore
    ; ---- M74: the shared landing-surface helper used by rain and snow:
    ;      the clean grass column (40,40) from y=30 -> groundTop 25 (note: the
    ;      spawn column (40,36) is under the tree at (39,37), whose leaves at
    ;      y=28 make it 29 - a good reminder that this is the topmost non-air
    ;      block); pond (11,11) -> water surface 15; glass tower (14,8) -> glass
    ;      top 18; x = -0.7 / z = 40 and x = 40 / z = -0.7 -> all-air fallback 1
    ;      (each axis on its own: truncating -0.7 to 0 would land on column
    ;      (0,40) with groundTop 19 / (40,0) with groundTop 21 - not 1, so
    ;      both floor branches are checked); a ytop below the surface
    ;      (40,40,10) -> 11 (first non-air below ytop).
    movss xmm0, [wstX40]
    movss xmm1, [wstZ40]
    mov  ecx, 30
    call world_surface_top
    cmp  eax, 25
    jne  .rain_restore
    movss xmm0, [wstX11]
    movss xmm1, [wstX11]
    mov  ecx, 30
    call world_surface_top
    cmp  eax, 15
    jne  .rain_restore
    movss xmm0, [wstX14]
    movss xmm1, [wstZ8]
    mov  ecx, 30
    call world_surface_top
    cmp  eax, 18
    jne  .rain_restore
    movss xmm0, [wstNeg]
    movss xmm1, [wstZ40]
    mov  ecx, 30
    call world_surface_top
    cmp  eax, 1
    jne  .rain_restore
    movss xmm0, [wstX40]
    movss xmm1, [wstNeg]
    mov  ecx, 30
    call world_surface_top
    cmp  eax, 1
    jne  .rain_restore
    movss xmm0, [wstX40]
    movss xmm1, [wstZ40]
    mov  ecx, 10
    call world_surface_top
    cmp  eax, 11
    jne  .rain_restore
    mov  dword [rainOk], 1
.rain_restore:
    mov  eax, [probeRainDay]
    mov  [dayTime], eax
    mov  eax, [probeRainT]
    mov  [rainT], eax
    mov  eax, [probeSfx]
    mov  [sfxPlays], eax
    mov  dword [lightning], 0
    movss xmm0, [rainDt]
    call rain_tick
    ; ---- 4k) M63: snow window [0.44, 0.50): snowing at 0.47, dry at 0.42 and
    ;          0.52; the rain window must stay clear at 0.47; clock restored
    mov  dword [snowOk], 0
    mov  eax, [snowT]
    mov  [probeSnowT], eax
    mov  eax, [dayTime]
    mov  [probeSnowDay], eax
    mov  dword [dayTime], 0x3EF0A3D7   ; 0.47f: dusk
    movss xmm0, [snowDt]
    call snow_tick
    cmp  dword [snowOn], 1
    jne  .snow_restore
    cmp  dword [snowFade], 0x3F800000   ; M77: mid-window fade == 1.0 exactly
    jne  .snow_restore
    movss xmm0, [rainDt]
    call rain_tick                   ; 0.47 is outside the rain window
    cmp  dword [rainOn], 0
    jne  .snow_restore
    mov  dword [dayTime], 0x3ED70A3D   ; 0.42f: before the snow window
    movss xmm0, [snowDt]
    call snow_tick
    cmp  dword [snowOn], 0
    jne  .snow_restore
    cmp  dword [snowFade], 0            ; M77: dry -> fade 0
    jne  .snow_restore
    ; ---- M77: 0.447f is inside the snow window near its start: snow is on and
    ;      the edge fade is part-way ((0.447-0.44)/0.015 ~ 0.467); 0.30 < f < 0.60
    mov  dword [dayTime], 0x3EE4DD2F   ; 0.447f
    movss xmm0, [snowDt]
    call snow_tick
    cmp  dword [snowOn], 1
    jne  .snow_restore
    movss xmm0, [snowFade]
    comiss xmm0, [fadeLo]
    jb   .snow_restore
    comiss xmm0, [fadeHi]
    ja   .snow_restore
    mov  dword [dayTime], 0x3F051EB8   ; 0.52f: after the snow window
    movss xmm0, [snowDt]
    call snow_tick
    cmp  dword [snowOn], 0
    jne  .snow_restore
    mov  dword [snowOk], 1
.snow_restore:
    mov  eax, [probeSnowDay]
    mov  [dayTime], eax
    mov  eax, [probeSnowT]
    mov  [snowT], eax
    movss xmm0, [snowDt]
    call snow_tick
    ; ---- 4h) M51/M105: kill a synthetic cow (appended last) through the real
    ;          mob_damage path and check that leather (20) drops. The real herd
    ;          now ends with sheep (type 3), so the probe appends its own cow
    ;          and snapshots counters; the item slot is freed again afterwards.
    mov  dword [mobDropOk], 0
    mov  eax, [mobCount]
    mov  [killIdx], eax             ; synthetic slot = old mobCount
    cmp  eax, [mobMax]
    jge  .kd_done
    mov  r13d, eax
    lea  rdx, [mobX]
    movss xmm0, [pX]
    movss [rdx + r13*4], xmm0
    lea  rdx, [mobY]
    movss xmm0, [pY]
    movss [rdx + r13*4], xmm0
    lea  rdx, [mobZ]
    movss xmm0, [pZ]
    movss [rdx + r13*4], xmm0
    lea  rdx, [mobYaw]
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobType]
    mov  dword [rdx + r13*4], 2     ; cow
    lea  rdx, [mobHp]
    mov  dword [rdx + r13*4], 1     ; one punch left
    lea  rdx, [mobTimer]
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobMoving]
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobLegPhase]
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobFlee]
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobDetour]
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobDetourSide]
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobFuse]
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobShootCd]
    mov  dword [rdx + r13*4], 0
    inc  dword [mobCount]
    mov  eax, [mobHits]
    mov  [killHits], eax
    mov  eax, [mobKilled]
    mov  [killKilled], eax
    mov  eax, [itemSpawned]
    mov  [killSpawned], eax
    mov  ecx, [killIdx]
    call mob_damage
    mov  [killRet], eax
    mov  dword [killFound], 0
    mov  dword [killSlot], -1
    ; ---- one fewer synthetic mob (the kill decremented mobCount), and an item
    ;      of type 20 somewhere in itemT
    mov  eax, [mobCount]
    mov  ecx, [killIdx]
    cmp  eax, ecx
    jne  .kd_restore
    xor  r13d, r13d
.kd_find:
    cmp  r13d, 16
    jge  .kd_restore
    lea  rax, [itemT]
    cmp  dword [rax + r13*4], 20
    jne  .kd_next
    mov  dword [killFound], 1
    mov  [killSlot], r13d
.kd_next:
    inc  r13d
    jmp  .kd_find
.kd_restore:
    mov  eax, [killSlot]
    cmp  eax, 0
    jl   .kd_noitem
    lea  rdx, [itemT]
    mov  dword [rdx + rax*4], 0     ; free the probe drop slot
.kd_noitem:
    ; ---- clear the synthetic slot and restore counters / mobCount
    mov  r13d, [killIdx]
    lea  rdx, [mobType]
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobHp]
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobFlee]
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobFuse]
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobShootCd]
    mov  dword [rdx + r13*4], 0
    mov  eax, [killSpawned]
    mov  [itemSpawned], eax
    mov  eax, [killHits]
    mov  [mobHits], eax
    mov  eax, [killKilled]
    mov  [mobKilled], eax
    mov  eax, [killIdx]
    mov  [mobCount], eax
    ; ---- mapping helper: pig -> 21, zombie -> 0, cow -> 20, sheep -> 23
    mov  ecx, 0
    call mob_drop_item
    cmp  eax, 21
    jne  .kd_done
    mov  ecx, 1
    call mob_drop_item
    test eax, eax
    jnz  .kd_done
    mov  ecx, 2
    call mob_drop_item
    cmp  eax, 20
    jne  .kd_done
    mov  ecx, 3
    call mob_drop_item
    cmp  eax, B_WOOL
    jne  .kd_done
    cmp  dword [killRet], 0
    je   .kd_done
    cmp  dword [killFound], 0
    je   .kd_done
    mov  dword [mobDropOk], 1
.kd_done:
    ; ---- 4g) M48 review: craft rollback / consume-then-add.
    ;      (1) full bag, but the inputs themselves free the two slots the wood
    ;          pick needs -> the craft must SUCCEED
    ;      (2) full bag, input slot stays occupied, no room for the output ->
    ;          the craft must FAIL and leave every material untouched
    mov  dword [invRcp], 0
    mov  ecx, 18
    call set_sel_block
    xor  r13d, r13d
.bag_snap:
    cmp  r13d, 6
    jge  .bag_snap_done
    lea  rax, [hotbar]
    mov  eax, [rax + r13*4]
    lea  rdx, [probeBagIds]
    mov  [rdx + r13*4], eax
    lea  rax, [hotbarCount]
    mov  eax, [rax + r13*4]
    lea  rdx, [probeBagCnt]
    mov  [rdx + r13*4], eax
    lea  rax, [hotbarDur]
    mov  eax, [rax + r13*4]
    lea  rdx, [probeBagDur]
    mov  [rdx + r13*4], eax
    inc  r13d
    jmp  .bag_snap
.bag_snap_done:
    ; ---- (1) full bag: planks3 sticks2 cobble dirt sand stone
    xor  r13d, r13d
.bag_clr1:
    cmp  r13d, 6
    jge  .bag_clr1_done
    lea  rax, [hotbar]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarCount]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarDur]
    mov  dword [rax + r13*4], 0
    inc  r13d
    jmp  .bag_clr1
.bag_clr1_done:
    mov  ecx, 10
    mov  edx, 3
    call add_n
    mov  ecx, 16
    mov  edx, 2
    call add_n
    mov  ecx, 9
    mov  edx, 1
    call add_n
    mov  ecx, 2
    mov  edx, 1
    call add_n
    mov  ecx, 4
    mov  edx, 1
    call add_n
    mov  ecx, 1
    mov  edx, 1
    call add_n
    mov  ecx, 4
    call recipe_take
    mov  [invRcp], eax
    mov  ecx, 17
    call hotbar_count_of
    cmp  eax, 1
    sete al
    movzx eax, al
    and  [invRcp], eax
    ; ---- (2) full bag: log2 stone dirt sand cobble workbench; recipe 0
    xor  r13d, r13d
.bag_clr2:
    cmp  r13d, 6
    jge  .bag_clr2_done
    lea  rax, [hotbar]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarCount]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarDur]
    mov  dword [rax + r13*4], 0
    inc  r13d
    jmp  .bag_clr2
.bag_clr2_done:
    mov  ecx, 5
    mov  edx, 2
    call add_n
    mov  ecx, 1
    mov  edx, 1
    call add_n
    mov  ecx, 2
    mov  edx, 1
    call add_n
    mov  ecx, 4
    mov  edx, 1
    call add_n
    mov  ecx, 9
    mov  edx, 1
    call add_n
    mov  ecx, 11
    mov  edx, 1
    call add_n
    xor  ecx, ecx                    ; recipe 0: log -> planks
    call recipe_take
    test eax, eax
    jnz  .rcp_bad
    mov  ecx, 5
    call hotbar_count_of
    cmp  eax, 2
    jne  .rcp_bad
    mov  ecx, 10
    call hotbar_count_of
    test eax, eax
    jnz  .rcp_bad
    jmp  .rcp_done
.rcp_bad:
    mov  dword [invRcp], 0
.rcp_done:
    ; ---- (3) M49: 4 cobblestone -> 4 stone bricks (block 12)
    mov  dword [invBrick], 0
    xor  r13d, r13d
.bag_clr3:
    cmp  r13d, 6
    jge  .bag_clr3_done
    lea  rax, [hotbar]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarCount]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarDur]
    mov  dword [rax + r13*4], 0
    inc  r13d
    jmp  .bag_clr3
.bag_clr3_done:
    mov  ecx, 9
    mov  edx, 4
    call add_n
    mov  ecx, 7                     ; recipe 7: 4 cobble -> 4 stone bricks
    call recipe_take
    mov  [invBrick], eax
    mov  ecx, 12
    call hotbar_count_of
    cmp  eax, 4
    sete al
    movzx eax, al
    and  [invBrick], eax
    cmp  dword [selBlock], 12
    sete al
    movzx eax, al
    and  [invBrick], eax
    mov  ecx, 9
    call hotbar_count_of
    test eax, eax
    sete al
    movzx eax, al
    and  [invBrick], eax
    ; ---- and a fresh wood pick can mine the bricks (17 in hand)
    mov  ecx, 17
    mov  edx, 1
    call add_n
    mov  ecx, 17
    call set_sel_block
    mov  ecx, 12
    call can_mine
    cmp  eax, 1
    sete al
    movzx eax, al
    and  [invBrick], eax
    ; ---- (4) M53: 4 sand -> 4 sandstone (block 13, hand-mineable, drops itself)
    mov  dword [invSst], 0
    xor  r13d, r13d
.bag_clr4:
    cmp  r13d, 6
    jge  .bag_clr4_done
    lea  rax, [hotbar]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarCount]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarDur]
    mov  dword [rax + r13*4], 0
    inc  r13d
    jmp  .bag_clr4
.bag_clr4_done:
    mov  ecx, 4
    mov  edx, 4
    call add_n
    mov  ecx, 8                     ; recipe 8: 4 sand -> 4 sandstone
    call recipe_take
    mov  [invSst], eax
    mov  ecx, 13
    call hotbar_count_of
    cmp  eax, 4
    sete al
    movzx eax, al
    and  [invSst], eax
    cmp  dword [selBlock], 13
    sete al
    movzx eax, al
    and  [invSst], eax
    mov  ecx, 4
    call hotbar_count_of
    test eax, eax
    sete al
    movzx eax, al
    and  [invSst], eax
    mov  dword [selBlock], 0        ; bare hands: sandstone is soft
    mov  ecx, 13
    call can_mine
    cmp  eax, 1
    sete al
    movzx eax, al
    and  [invSst], eax
    mov  eax, 13
    call dig_drop
    cmp  eax, 13
    sete al
    movzx eax, al
    and  [invSst], eax
    ; ---- (5) M56: 4 leather -> leather tunic (22); wear it; damage reduction
    mov  dword [armorOk], 0
    xor  r13d, r13d
.bag_clr5:
    cmp  r13d, 6
    jge  .bag_clr5_done
    lea  rax, [hotbar]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarCount]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarDur]
    mov  dword [rax + r13*4], 0
    inc  r13d
    jmp  .bag_clr5
.bag_clr5_done:
    mov  ecx, 20
    mov  edx, 4
    call add_n
    mov  ecx, 9                     ; recipe 9: 4 leather -> 1 leather tunic
    call recipe_take
    mov  [armorOk], eax
    mov  ecx, 22
    call hotbar_count_of
    cmp  eax, 1
    sete al
    movzx eax, al
    and  [armorOk], eax
    cmp  dword [selBlock], 22
    sete al
    movzx eax, al
    and  [armorOk], eax
    mov  ecx, 20
    call hotbar_count_of
    test eax, eax
    sete al
    movzx eax, al
    and  [armorOk], eax
    ; ---- snapshot the things player_hurt / equip_armor touch, then wear it
    mov  eax, [pHealth]
    mov  [probeHp], eax
    mov  eax, [armorHp]
    mov  [probeArmor], eax
    mov  eax, [hurtFlash]
    mov  [probeFlash], eax
    mov  eax, [sfxPlays]
    mov  [probeSfx], eax
    mov  eax, [regenT]
    mov  [probeRegen], eax
    mov  eax, [toastT]
    mov  [probeToastT], eax
    mov  rax, [toastStr]
    mov  [probeToastPtr], rax
    call equip_armor
    cmp  eax, 1
    sete al
    movzx eax, al
    and  [armorOk], eax
    cmp  dword [armorHp], 12
    sete al
    movzx eax, al
    and  [armorOk], eax
    mov  ecx, 22
    call hotbar_count_of
    test eax, eax
    sete al
    movzx eax, al
    and  [armorOk], eax
    cmp  dword [selBlock], 0        ; M58: the emptied slot leaves nothing selected
    sete al
    movzx eax, al
    and  [armorOk], eax
    ; ---- a 2-point bite: 20 -> 19 hp (halved, rounded up), tunic 12 -> 11
    mov  dword [pHealth], 20
    mov  ecx, 2
    call player_hurt
    mov  eax, [pHealth]
    cmp  eax, 19
    sete al
    movzx eax, al
    and  [armorOk], eax
    cmp  dword [armorHp], 11
    sete al
    movzx eax, al
    and  [armorOk], eax
    ; ---- the last tunic point still halves the hit; the next one is full
    mov  dword [armorHp], 1
    mov  dword [pHealth], 20
    mov  ecx, 2
    call player_hurt
    cmp  dword [armorHp], 0
    sete al
    movzx eax, al
    and  [armorOk], eax
    mov  eax, [pHealth]
    cmp  eax, 19
    sete al
    movzx eax, al
    and  [armorOk], eax
    ; ---- M65: the hit that broke the tunic showed the TUNIC BROKEN toast
    mov  eax, [toastT]
    test eax, eax
    setg al
    movzx eax, al
    and  [armorOk], eax
    lea  rdx, [szBrokenMsg]
    cmp  [toastStr], rdx
    sete al
    movzx eax, al
    and  [armorOk], eax
    ; ---- no armour left: a full hit must not show a break toast again
    mov  dword [toastT], 0
    mov  dword [pHealth], 20
    mov  ecx, 2
    call player_hurt
    mov  eax, [pHealth]
    cmp  eax, 18
    sete al
    movzx eax, al
    and  [armorOk], eax
    cmp  dword [toastT], 0
    sete al
    movzx eax, al
    and  [armorOk], eax
    ; ---- restore everything the hits touched
    mov  eax, [probeHp]
    mov  [pHealth], eax
    mov  eax, [probeArmor]
    mov  [armorHp], eax
    mov  eax, [probeFlash]
    mov  [hurtFlash], eax
    mov  eax, [probeRegen]
    mov  [regenT], eax
    mov  eax, [probeSfx]
    mov  [sfxPlays], eax
    mov  eax, [probeToastT]
    mov  [toastT], eax
    mov  rax, [probeToastPtr]
    mov  [toastStr], rax
    ; ---- (6) M57: 4 cobble + 1 leaves -> 4 mossy cobblestone (14); needs a pick
    mov  dword [invMossy], 0
    xor  r13d, r13d
.bag_clr6:
    cmp  r13d, 6
    jge  .bag_clr6_done
    lea  rax, [hotbar]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarCount]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarDur]
    mov  dword [rax + r13*4], 0
    inc  r13d
    jmp  .bag_clr6
.bag_clr6_done:
    mov  ecx, 9
    mov  edx, 4
    call add_n
    mov  ecx, 6
    mov  edx, 1
    call add_n
    mov  ecx, 10                    ; recipe 10: 4 cobble + 1 leaves -> 4 mossy
    call recipe_take
    mov  [invMossy], eax
    mov  ecx, 14
    call hotbar_count_of
    cmp  eax, 4
    sete al
    movzx eax, al
    and  [invMossy], eax
    cmp  dword [selBlock], 14
    sete al
    movzx eax, al
    and  [invMossy], eax
    mov  ecx, 9
    call hotbar_count_of
    test eax, eax
    sete al
    movzx eax, al
    and  [invMossy], eax
    mov  ecx, 6
    call hotbar_count_of
    test eax, eax
    sete al
    movzx eax, al
    and  [invMossy], eax
    mov  dword [selBlock], 0        ; bare hands: mossy cobble is stone-hard
    mov  ecx, 14
    call can_mine
    test eax, eax
    sete al
    movzx eax, al
    and  [invMossy], eax
    mov  dword [selBlock], 17       ; a wood pick handles it
    mov  ecx, 14
    call can_mine
    cmp  eax, 1
    sete al
    movzx eax, al
    and  [invMossy], eax
    mov  eax, 14
    call dig_drop
    cmp  eax, 14
    sete al
    movzx eax, al
    and  [invMossy], eax
    ; ---- (7) M57: 4 sandstone -> 4 chiseled sandstone (15, hand-mineable)
    mov  dword [invChis], 0
    xor  r13d, r13d
.bag_clr7:
    cmp  r13d, 6
    jge  .bag_clr7_done
    lea  rax, [hotbar]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarCount]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarDur]
    mov  dword [rax + r13*4], 0
    inc  r13d
    jmp  .bag_clr7
.bag_clr7_done:
    mov  ecx, 13
    mov  edx, 4
    call add_n
    mov  ecx, 11                    ; recipe 11: 4 sandstone -> 4 chiseled
    call recipe_take
    mov  [invChis], eax
    mov  ecx, 15
    call hotbar_count_of
    cmp  eax, 4
    sete al
    movzx eax, al
    and  [invChis], eax
    cmp  dword [selBlock], 15
    sete al
    movzx eax, al
    and  [invChis], eax
    mov  ecx, 13
    call hotbar_count_of
    test eax, eax
    sete al
    movzx eax, al
    and  [invChis], eax
    mov  dword [selBlock], 0
    mov  ecx, 15
    call can_mine
    cmp  eax, 1
    sete al
    movzx eax, al
    and  [invChis], eax
    mov  eax, 15
    call dig_drop
    cmp  eax, 15
    sete al
    movzx eax, al
    and  [invChis], eax
    ; ---- put the real bag and selection back
    xor  r13d, r13d
.bag_restore:
    cmp  r13d, 6
    jge  .bag_restore_done
    lea  rdx, [probeBagIds]
    mov  eax, [rdx + r13*4]
    lea  rdx, [hotbar]
    mov  [rdx + r13*4], eax
    lea  rdx, [probeBagCnt]
    mov  eax, [rdx + r13*4]
    lea  rdx, [hotbarCount]
    mov  [rdx + r13*4], eax
    lea  rdx, [probeBagDur]
    mov  eax, [rdx + r13*4]
    lea  rdx, [hotbarDur]
    mov  [rdx + r13*4], eax
    inc  r13d
    jmp  .bag_restore
.bag_restore_done:
    mov  ecx, 18
    call set_sel_block
    ; ---- keep one planks in the bag and select it: the save probe below checks
    ;      the pick survived, the punch probe needs a non-tool in hand
    mov  ecx, 10
    call add_to_hotbar
    mov  ecx, 10
    call set_sel_block

.no_inv_probe:
    ; ---- one chat line to the peer as soon as the link is up (playtest only),
    ;      so BOTH logs can show chat_rx=1: the direction has to be proved twice,
    ;      and a fixed frame number only works for whichever end connected first.
    cmp  qword [rsp+0x28], 0
    je   .no_chat_send
    cmp  dword [chatSent], 0
    jne  .no_chat_send
    cmp  dword [netConnected], 0
    je   .no_chat_send
    lea  rcx, [szProbeChat]
    call net_send_chat
    mov  dword [chatSent], 1
.no_chat_send:
    ; ---- chat commands (playtest only, frame 109): run the parser directly,
    ;      so "/give" and "/tp" are tested without a keyboard
    cmp  qword [rsp+0x28], 0
    je   .no_chat_probe
    cmp  r12d, 109
    jne  .no_chat_probe
    lea  rcx, [szProbeGive]
    call chat_exec
    mov  ecx, 9
    call hotbar_count_of
    cmp  eax, 7
    sete al
    movzx eax, al
    mov  [chatGive], eax
    ; ---- an absurd count must be refused, not loop 2^31 times
    mov  ecx, 9
    call hotbar_count_of
    mov  [rsp+0x58], eax            ; not [rsp+40]: that aliases the playtest flag at 0x28
    lea  rcx, [szProbeGiveBig]
    call chat_exec
    mov  ecx, 9
    call hotbar_count_of
    cmp  eax, [rsp+0x58]
    sete al
    movzx eax, al
    mov  [chatGiveBig], eax
    ; ---- M94: strict /give syntax: each malformed form adds exactly one
    ;      "GIVE NEEDS ..." line (starts with 'G'), gives nothing, leaves
    ;      cobblestone at 7 and the chat count +5; valid "/give 9 7" ran above.
    mov  eax, [chatCount]
    mov  [rsp+0x68], eax
    lea  rcx, [szProbeBadGive1]
    call chat_exec
    lea  rcx, [szProbeBadGive2]
    call chat_exec
    lea  rcx, [szProbeBadGive3]
    call chat_exec
    lea  rcx, [szProbeBadGive4]
    call chat_exec
    lea  rcx, [szProbeBadGive5]
    call chat_exec
    lea  rcx, [szProbeBadGive6]
    call chat_exec
    mov  ecx, 9
    call hotbar_count_of
    cmp  eax, 7
    jne  .bad_give_strict
    mov  eax, [chatCount]
    mov  ecx, [rsp+0x68]
    add  ecx, 6
    cmp  eax, ecx
    jne  .bad_give_strict
    ; last reply must be the GIVE error line, not UNKNOWN COMMAND
    mov  eax, [chatCount]
    dec  eax
    xor  edx, edx
    mov  ecx, CHATMAX
    div  ecx
    mov  eax, edx
    imul eax, eax, CHATLEN
    lea  rdx, [chatLines]
    cmp  byte [rdx+rax+1], 'I'     ; "GIVE NEEDS..." (not "GAVE ITEMS")
    jne  .bad_give_strict
    jmp  .give_strict_ok
.bad_give_strict:
    mov  dword [chatGive], 0
.give_strict_ok:
    lea  rcx, [szProbeTp]
    call chat_exec
    movss xmm0, [pX]
    cvttss2si eax, xmm0
    cmp  eax, 30
    jne  .chat_tp_bad
    movss xmm0, [pZ]
    cvttss2si eax, xmm0
    cmp  eax, 30
    jne  .chat_tp_bad
    mov  dword [chatTp], 1
    jmp  .chat_tp_clamp_test
.chat_tp_bad:
    mov  dword [chatTp], 0
.chat_tp_clamp_test:
    ; ---- M35: a teleport far outside the map must be clamped, not drop the
    ;      player into the void where the save loader later rejects the
    ;      position and the camera sits outside the world
    lea  rcx, [szProbeTpFar]
    call chat_exec
    movss xmm0, [pX]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jb   .chat_tpc_bad
    cvtsi2ss xmm1, dword [wxDim]
    comiss xmm0, xmm1
    jae  .chat_tpc_bad
    movss xmm0, [pZ]
    comiss xmm0, xmm1
    jae  .chat_tpc_bad
    movss xmm0, [pY]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jb   .chat_tpc_bad
    cvtsi2ss xmm1, dword [syDim]
    comiss xmm0, xmm1
    jae  .chat_tpc_bad
    mov  dword [chatTpClamp], 1
    jmp  .chat_tpc_restore
.chat_tpc_bad:
    mov  dword [chatTpClamp], 0
.chat_tpc_restore:
    ; ---- put the player back at (30.5, 26, 30.5) without another chat line
    mov  dword [pX], 0x41F40000
    mov  dword [pZ], 0x41F40000
    mov  dword [pY], 0x41D00000
    mov  dword [pEyeX], 0x41F40000
    mov  dword [pEyeZ], 0x41F40000
    ; ---- M94: strict /tp syntax: six malformed forms each add one
    ;      "TP NEEDS X Y Z" line (starts with 'T') and leave the restored
    ;      position (30.5, 26.0, 30.5) untouched (the old parser would have
    ;      moved x/z or defaulted missing coords to 0).
    ; ---- M95: "/tp30 26 30" (prefix leniency, no space) must parse x=30.
    ;      With the old [r12+4] offset it read "0 26 30" and moved x to 0.5;
    ;      the restored position is already (30.5, 26.0, 30.5), so it has to
    ;      stay exactly there and add one TELEPORTED line.
    mov  eax, [chatCount]
    mov  [rsp+0x68], eax
    lea  rcx, [szProbeTpNoSpace]
    call chat_exec
    cmp  dword [pX], 0x41F40000
    jne  .bad_tp_strict
    cmp  dword [pY], 0x41D00000
    jne  .bad_tp_strict
    cmp  dword [pZ], 0x41F40000
    jne  .bad_tp_strict
    mov  eax, [chatCount]
    mov  ecx, [rsp+0x68]
    add  ecx, 1
    cmp  eax, ecx
    jne  .bad_tp_strict
    ; ---- M96: the reply must be TELEPORTED ('E' at +1), not "TP NEEDS ..."
    ;      ('P'): since the target equals the restored pose, a parser that
    ;      REJECTED "/tp30" without moving would otherwise pass both the
    ;      position and the +1-line checks.
    mov  eax, [chatCount]
    dec  eax
    xor  edx, edx
    mov  ecx, CHATMAX
    div  ecx
    mov  eax, edx
    imul eax, eax, CHATLEN
    lea  rdx, [chatLines]
    cmp  byte [rdx+rax+1], 'E'
    jne  .bad_tp_strict
    ; ---- M95: bad forms include a buffer whose NUL is followed by a stale
    ;      tail ("/tp\0" + old "60 26 60"): the old +4 offset read past the
    ;      terminator and teleported; the fixed +3 starts at the NUL.
    mov  eax, [chatCount]
    mov  [rsp+0x68], eax
    lea  rcx, [szProbeBadTp1]
    call chat_exec
    lea  rcx, [szProbeBadTp2]
    call chat_exec
    lea  rcx, [szProbeBadTp3]
    call chat_exec
    lea  rcx, [szProbeBadTp4]
    call chat_exec
    lea  rcx, [szProbeBadTp5]
    call chat_exec
    lea  rcx, [szProbeBadTp6]
    call chat_exec
    lea  rcx, [szProbeBadTp7]
    call chat_exec
    cmp  dword [pX], 0x41F40000
    jne  .bad_tp_strict
    cmp  dword [pY], 0x41D00000
    jne  .bad_tp_strict
    cmp  dword [pZ], 0x41F40000
    jne  .bad_tp_strict
    mov  eax, [chatCount]
    mov  ecx, [rsp+0x68]
    add  ecx, 7
    cmp  eax, ecx
    jne  .bad_tp_strict
    mov  eax, [chatCount]
    dec  eax
    xor  edx, edx
    mov  ecx, CHATMAX
    div  ecx
    mov  eax, edx
    imul eax, eax, CHATLEN
    lea  rdx, [chatLines]
    cmp  byte [rdx+rax+1], 'P'     ; "TP NEEDS..." (not "TELEPORTED")
    jne  .bad_tp_strict
    jmp  .tp_strict_ok
.bad_tp_strict:
    mov  dword [chatTp], 0
.tp_strict_ok:
    ; ---- M95: a full bag must not print "GAVE ITEMS".  Save the real bag
    ;      (6 ids + 6 counts) in free frame slots, fill all six slots with
    ;      distinct blocks, "/give 15 1" (none present, no free slot) must
    ;      print "GIVE FAILED - BAG FULL" ('I' at +1, 'F' at +5), add one line
    ;      and leave the filled bag untouched; then restore the real bag.
    lea  rsi, [hotbar]
    lea  rdi, [rsp+0x70]
    mov  ecx, 6
.sv_hot:
    mov  eax, [rsi]
    mov  [rdi], eax
    add  rsi, 4
    add  rdi, 4
    dec  ecx
    jnz  .sv_hot
    lea  rsi, [hotbarCount]
    mov  ecx, 6
.sv_cnt:
    mov  eax, [rsi]
    mov  [rdi], eax
    add  rsi, 4
    add  rdi, 4
    dec  ecx
    jnz  .sv_cnt
    lea  rsi, [hotbar]
    mov  ecx, 6
.fill_hot:
    mov  eax, 7
    sub  eax, ecx                   ; 1..6: distinct blocks, none is 15
    mov  [rsi], eax
    add  rsi, 4
    dec  ecx
    jnz  .fill_hot
    lea  rsi, [hotbarCount]
    mov  ecx, 6
.fill_cnt:
    mov  dword [rsi], 1
    add  rsi, 4
    dec  ecx
    jnz  .fill_cnt
    mov  eax, [chatCount]
    mov  [rsp+0x68], eax
    lea  rcx, [szProbeGiveFull]
    call chat_exec
    ; one line, and it must be "GIVE FAILED - BAG FULL" (not "GAVE ITEMS")
    mov  eax, [chatCount]
    mov  ecx, [rsp+0x68]
    add  ecx, 1
    cmp  eax, ecx
    jne  .bad_give_full
    mov  eax, [chatCount]
    dec  eax
    xor  edx, edx
    mov  ecx, CHATMAX
    div  ecx
    mov  eax, edx
    imul eax, eax, CHATLEN
    lea  rdx, [chatLines]
    cmp  byte [rdx+rax+1], 'I'
    jne  .bad_give_full
    cmp  byte [rdx+rax+5], 'F'
    jne  .bad_give_full
    ; the filled bag must be untouched (ids 1..6, counts 1)
    lea  rsi, [hotbar]
    mov  ecx, 1
.chk_hot:
    cmp  dword [rsi], ecx
    jne  .bad_give_full
    add  rsi, 4
    inc  ecx
    cmp  ecx, 7
    jb   .chk_hot
    lea  rsi, [hotbarCount]
    mov  ecx, 6
.chk_cnt:
    cmp  dword [rsi], 1
    jne  .bad_give_full
    add  rsi, 4
    dec  ecx
    jnz  .chk_cnt
    jmp  .give_full_ok
.bad_give_full:
    mov  dword [chatGive], 0
.give_full_ok:
    ; restore the real bag saved above
    lea  rsi, [rsp+0x70]
    lea  rdi, [hotbar]
    mov  ecx, 6
.rs_hot:
    mov  eax, [rsi]
    mov  [rdi], eax
    add  rsi, 4
    add  rdi, 4
    dec  ecx
    jnz  .rs_hot
    lea  rdi, [hotbarCount]
    mov  ecx, 6
.rs_cnt:
    mov  eax, [rsi]
    mov  [rdi], eax
    add  rsi, 4
    add  rdi, 4
    dec  ecx
    jnz  .rs_cnt
.no_chat_probe:

    ; ---- M28: the herd really hunts. Frames 30 and 96 sample the first
    ;      zombie's distance to the player (squared, x100); it has to shrink.
    ;      From 112 to 116 that zombie is dropped into the player's own cell
    ;      (every frame, so a teleport or a respawn cannot move the target away),
    ;      and frame 118 records what the bite cost - one bite, 2 health, and
    ;      health is put back so the fall-damage acceptance still reads 20.
    cmp  qword [rsp+0x28], 0
    je   .no_zprobe
    cmp  r12d, 30
    jne  .zp_b
    call zdist2
    mov  [zdist30], eax
    jmp  .no_zprobe
.zp_b:
    cmp  r12d, 96
    jne  .zp_c1
    call zdist2
    mov  [zdist96], eax
    jmp  .no_zprobe
.zp_c1:
    cmp  r12d, 111
    jne  .zp_c2
    mov  dword [pHealth], 20
    mov  dword [mobHurt], 0
    jmp  .no_zprobe
.zp_c2:
    cmp  r12d, 112
    jb   .no_zprobe
    cmp  r12d, 117
    ja   .zp_d
    lea  rax, [mobX]
    movss xmm0, [pX]
    movss [rax + 20], xmm0          ; index 5: the first zombie
    lea  rax, [mobZ]
    movss xmm0, [pZ]
    movss [rax + 20], xmm0
    lea  rax, [mobY]
    movss xmm0, [pY]
    movss [rax + 20], xmm0
    jmp  .no_zprobe
.zp_d:
    cmp  r12d, 118
    jne  .zp_e
    mov  eax, [pHealth]
    mov  [biteProof], eax
    mov  dword [pHealth], 20
    jmp  .no_zprobe
.zp_e:
    ; ---- last frame: stand a mob where the camera looks and swing three times.
    ;      Every mob has 3 hit points, so the third punch kills it and the herd
    ;      ends at 7 - the save/load probe at 108 has already proved a herd of 8
    ;      comes back from the file, and this is the last frame of the run.
    cmp  r12d, 119
    jne  .no_zprobe
    mov  ecx, 0
    call mob_place_front
    call mob_hit_scan
    mov  ecx, 0
    call mob_place_front
    call mob_hit_scan
    mov  ecx, 0
    call mob_place_front
    call mob_hit_scan
.no_zprobe:

    ; ---- scripted save/load roundtrip (playtest only, frame 108)
    cmp  qword [rsp+0x28], 0
    je   .no_save
    cmp  r12d, 108
    jne  .no_save
    ; ---- M53: park one sandstone block in the air so the save/load round trip
    ;      also covers block 13 through the RLE array; placed before the census
    ;      snapshot so reload_ok checks it too
    mov  ecx, 10
    mov  edx, 50
    mov  r8d, 42
    mov  r9d, 13
    call world_set_block
    mov  ecx, 8                     ; M57: mossy cobblestone
    mov  edx, 50
    mov  r8d, 42
    mov  r9d, 14
    call world_set_block
    mov  ecx, 13                    ; M57: chiseled sandstone
    mov  edx, 50
    mov  r8d, 42
    mov  r9d, 15
    call world_set_block
    ; ---- M105: park wool (23) too, remembering the cell so it can be put
    ;      back after the round trip; snapshot the bag/selection before adding
    ;      the probe wool stack.
    mov  ecx, 11
    mov  edx, 50
    mov  r8d, 42
    call world_get_block
    mov  [woolPrevBlk], eax
    mov  ecx, 11
    mov  edx, 50
    mov  r8d, 42
    mov  r9d, B_WOOL
    call world_set_block
    xor  r13d, r13d
.ws_bag_snap:
    cmp  r13d, 6
    jge  .ws_bag_snap_done
    lea  rax, [hotbar]
    mov  eax, [rax + r13*4]
    lea  rdx, [saveBagIds]
    mov  [rdx + r13*4], eax
    lea  rax, [hotbarCount]
    mov  eax, [rax + r13*4]
    lea  rdx, [saveBagCnt]
    mov  [rdx + r13*4], eax
    lea  rax, [hotbarDur]
    mov  eax, [rax + r13*4]
    lea  rdx, [saveBagDur]
    mov  [rdx + r13*4], eax
    inc  r13d
    jmp  .ws_bag_snap
.ws_bag_snap_done:
    mov  eax, [selBlock]
    mov  [saveProbeSel], eax
    mov  eax, [selSlot]
    mov  [saveProbeSlot], eax
    mov  dword [woolSaveProof], 0
    call world_census
    lea  rsi, [census]
    lea  rdi, [censusA]
    mov  ecx, 24                    ; M105: census ids 0..23
    rep  movsd
    ; ---- park the real player state first: the probe below deliberately moves
    ;      pX out of the world to prove the position round-trips through the file
    movss xmm0, [pX]
    movss [probePX], xmm0
    movss xmm0, [pY]
    movss [probePY], xmm0
    movss xmm0, [pZ]
    movss [probePZ], xmm0
    movss xmm0, [pYaw]
    movss [probePYaw], xmm0
    movss xmm0, [pPitch]
    movss [probePPitch], xmm0
    mov  dword [pX], 0x42240000     ; 41.0f probe position, inside the world so
                                    ; world_load does not reject it as corrupt
    ; ---- M105: add a wool stack through the real pickup path and select it,
    ;      so the save/load proves bag id 23 and selected id 23 as well
    mov  ecx, B_WOOL
    call add_to_hotbar
    mov  ecx, B_WOOL
    call set_sel_block
    ; ---- drop an item out of reach so the file carries one, and remember
    ;      where the first mob is: both have to come back from the load
    mov  eax, B_WOOL                ; M105: dropped item id 23 must survive the load
    movss xmm0, [pX]
    addss xmm0, [fiveF]
    movss xmm1, [pY]
    addss xmm1, [twoF]
    movss xmm2, [pZ]
    call item_spawn
    movss xmm0, [mobX]
    movss [mobSaveX], xmm0
    ; ---- M42: prove the time of day round-trips through the file
    mov  eax, [dayTime]
    mov  [dayOrig], eax
    movss xmm0, [probeDay]
    movss [dayTime], xmm0
    mov  dword [armorHp], 7          ; M56: a half-worn tunic must round-trip
    call do_save
    mov  [saveBytes], eax
    mov  ecx, 4
    mov  edx, 40
    mov  r8d, 4
    mov  r9d, 1
    call world_set_block
    call world_load
    mov  [loadOk], eax
    ; ---- M62 review regression: census[14]/[15] must be independent counters.
    ;      Before the declaration fix they aliased `written` (set by the save's
    ;      WriteFile) and `saveSelBlock` (set by the load), so after a save+load
    ;      they held the byte count / selection instead of the two parked blocks.
    mov  eax, [census+56]
    cmp  eax, 1
    sete al
    movzx eax, al
    mov  [decoSaved], eax
    mov  eax, [census+60]
    cmp  eax, 1
    sete al
    movzx eax, al
    and  [decoSaved], eax
    movss xmm0, [dayTime]
    ucomiss xmm0, [probeDay]
    sete al
    movzx eax, al
    mov  [daySaved], eax
    mov  eax, [dayOrig]
    mov  [dayTime], eax
    ; ---- M42 review: a pick restored from disk must come back with full
    ;      durability, not zero (the old bug broke it on its first use)
    mov  ecx, 18
    call hotbar_slot_of
    lea  rdx, [hotbarDur]
    mov  eax, [rdx + rax*4]
    cmp  eax, 64
    sete al
    movzx eax, al
    mov  [durLoaded], eax
    mov  eax, [pX]
    cmp  eax, 0x42240000            ; 41.0f came back from the file
    sete al
    movzx eax, al
    mov  [posOk], eax
    call world_census
    lea  rsi, [census]
    lea  rdi, [censusA]
    mov  ecx, 24                    ; M105: census ids 0..23
    xor  eax, eax
.cmp1:
    mov  edx, [rsi]
    cmp  edx, [rdi]
    jne  .cmp_diff
    add  rsi, 4
    add  rdi, 4
    dec  ecx
    jnz  .cmp1
    mov  eax, 1
.cmp_diff:
    mov  [reloadOk], eax
    ; ---- M53: the parked sandstone came back as block 13
    mov  ecx, 10
    mov  edx, 50
    mov  r8d, 42
    call world_get_block
    cmp  eax, 13
    sete al
    movzx eax, al
    mov  [sstSaved], eax
    ; ---- M56: the worn tunic (7 points) came back from the 104-byte header
    mov  eax, [armorHp]
    cmp  eax, 7
    sete al
    movzx eax, al
    mov  [armorSaved], eax
    mov  dword [armorHp], 0         ; the probe tunic is not part of the real run
    ; ---- M57: the parked mossy cobble (8,50,42) and chiseled sandstone
    ;      (13,50,42) came back as blocks 14 / 15
    mov  ecx, 8
    mov  edx, 50
    mov  r8d, 42
    call world_get_block
    cmp  eax, 14
    sete al
    movzx eax, al
    and  [decoSaved], eax
    mov  ecx, 13
    mov  edx, 50
    mov  r8d, 42
    call world_get_block
    cmp  eax, 15
    sete al
    movzx eax, al
    and  [decoSaved], eax
    ; ---- M105: wool block 23, census[23], bag id 23, selected id 23 and the
    ;      two sheep types all survive the save/load round trip
    mov  ecx, 11
    mov  edx, 50
    mov  r8d, 42
    call world_get_block
    cmp  eax, B_WOOL
    sete al
    movzx eax, al
    mov  [woolSaveProof], eax
    mov  eax, [census+92]           ; census[23]
    cmp  eax, 1
    sete al
    movzx eax, al
    and  [woolSaveProof], eax
    mov  ecx, B_WOOL
    call hotbar_count_of
    cmp  eax, 1
    sete al
    movzx eax, al
    and  [woolSaveProof], eax
    mov  eax, [saveSelBlock]
    cmp  eax, B_WOOL
    sete al
    movzx eax, al
    and  [woolSaveProof], eax
    xor  eax, eax
    xor  edx, edx
    lea  rcx, [mobType]
.ws_sheep_loop:
    cmp  edx, [mobCount]
    jge  .ws_sheep_done
    cmp  dword [rcx + rdx*4], 3
    jne  .ws_sheep_next
    inc  eax
.ws_sheep_next:
    inc  edx
    jmp  .ws_sheep_loop
.ws_sheep_done:
    cmp  eax, 2
    sete al
    movzx eax, al
    and  [woolSaveProof], eax

    ; ---- mobs and items came back from the file
    movss xmm0, [mobX]
    ucomiss xmm0, [mobSaveX]
    sete al
    movzx eax, al
    mov  [mobSaved], eax
    mov  eax, [mobCount]
    cmp  eax, 12                    ; M105: 5 pigs + 3 zombies + 2 cows + 2 sheep
    sete al
    movzx eax, al
    and  [mobSaved], eax
    ; ---- M46: the two cows survived the round trip too
    xor  eax, eax
    xor  edx, edx
    lea  rcx, [mobType]
.cow_loop:
    cmp  edx, [mobCount]
    jge  .cow_done
    cmp  dword [rcx + rdx*4], 2
    jne  .cow_next
    inc  eax
.cow_next:
    inc  edx
    jmp  .cow_loop
.cow_done:
    mov  [cowCount], eax
    mov  dword [itemSaved], 0
    xor  ecx, ecx
.is23_loop:
    cmp  ecx, 16
    jge  .is23_done
    lea  rdx, [itemT]
    cmp  dword [rdx + rcx*4], B_WOOL
    jne  .is23_next
    mov  dword [itemSaved], 1
    jmp  .is23_done
.is23_next:
    inc  ecx
    jmp  .is23_loop
.is23_done:
    ; ---- and so does the bag: the craft probe left exactly one planks
    mov  ecx, 18                    ; M49: the crafted stone pick is in the bag
    call hotbar_count_of
    cmp  eax, 1
    sete al
    movzx eax, al
    mov  [invSaved], eax
    mov  ecx, 10
    call hotbar_count_of
    cmp  eax, 1
    sete al
    movzx eax, al
    and  [invSaved], eax
    ; ---- M105: remove the probe wool from the live world and restore the real
    ;      bag/selection so the final save carries the real state
    mov  ecx, 11
    mov  edx, 50
    mov  r8d, 42
    mov  r9d, [woolPrevBlk]
    call world_set_block
    xor  r13d, r13d
.ws_bag_restore:
    cmp  r13d, 6
    jge  .ws_bag_restore_done
    lea  rax, [saveBagIds]
    mov  eax, [rax + r13*4]
    lea  rdx, [hotbar]
    mov  [rdx + r13*4], eax
    lea  rax, [saveBagCnt]
    mov  eax, [rax + r13*4]
    lea  rdx, [hotbarCount]
    mov  [rdx + r13*4], eax
    lea  rax, [saveBagDur]
    mov  eax, [rax + r13*4]
    lea  rdx, [hotbarDur]
    mov  [rdx + r13*4], eax
    inc  r13d
    jmp  .ws_bag_restore
.ws_bag_restore_done:
    mov  eax, [saveProbeSel]
    mov  [selBlock], eax
    mov  eax, [saveProbeSlot]
    mov  [selSlot], eax
    ; ---- put the real player state back and rewrite the file. Until this point
    ;      the only save of the run held pX=100.0, a spawn outside the world;
    ;      every later interactive start loaded it and began in the void, with
    ;      no ground and nothing to collide with - which is the "no collision"
    ;      the player kept reporting.
    movss xmm0, [probePX]
    movss [pX], xmm0
    movss xmm0, [probePY]
    movss [pY], xmm0
    movss xmm0, [probePZ]
    movss [pZ], xmm0
    movss xmm0, [probePYaw]
    movss [pYaw], xmm0
    movss xmm0, [probePPitch]
    movss [pPitch], xmm0
    call do_save
    call world_rebuild

    ; ---- fault injection: the pre-M22 writer could leave a truncated save
    ;      behind. Wreck the real file on purpose and check that world_load
    ;      recovers from the .bak instead of reporting "no world at all".
    call do_save                    ; real + bak both valid
    call save_wreck                 ; truncate the real file to junk
    call world_load
    mov  [bakRecover], eax
    call do_save                    ; real is valid again, bak is now the wreck
    call do_save                    ; and this one copies the good real over it
    call world_rebuild
.no_save:
    cmp  qword [rsp+0x28], 0
    je   .no_script
    cmp  r12d, 112
    jne  .no_script
    movss xmm0, [poseX]
    movss [pX], xmm0
    movss xmm0, [overviewY]
    movss [pY], xmm0
    movss xmm0, [poseZ]
    movss [pZ], xmm0
    movss xmm0, [overviewPitch]
    movss [pPitch], xmm0
    movss xmm0, [poseX]
    movss [pEyeX], xmm0
    movss xmm0, [overviewY]
    addss xmm0, [one62]
    movss [pEyeY], xmm0
    movss xmm0, [poseZ]
    movss [pEyeZ], xmm0
.no_script:
    ; ---- M90 "break" photo: break the aimed block at frame 100, so the
    ;      debris (life 0.55..0.83 s) is still in the air on frame 120
    cmp  dword [photoBreak], 0
    je   .no_pbreak
    cmp  r12d, 100
    jne  .no_pbreak
    call dig_selected
.no_pbreak:
    ; ---- M92 "hit" photo: at frame 100 put the cow 1.7 blocks ahead, facing
    ;      like the "cows" shot, and punch it through the real dig path
    ;      (mob_hit_scan -> mob_damage -> particles_burst_at + knockback)
    cmp  dword [photoHit], 0
    je   .no_phit
    ; ---- M101: "hit" swings at frame 100 (cow held by mobFreeze); "flee"
    ;      swings at frame 96 instead and lets the cow run for 24 frames
    mov  eax, 100
    cmp  dword [photoFlee], 0
    je   .phit_frame
    mov  eax, 96
.phit_frame:
    cmp  r12d, eax
    jne  .no_phit
    cmp  dword [demoCowIdx], 0
    jl   .no_phit
    ; ---- M122: reuse the same placement helper as "cows": anchor at the
    ;      player's feet and step hitCowDist along camera forward.
    movss xmm0, [pX]
    movss xmm1, [pY]
    movss xmm2, [pZ]
    movss xmm3, [hitCowDist]
    mov  ecx, [demoCowIdx]
    call photo_place_cow
    call dig_selected
.no_phit:
    lea  rcx, [rsp+0x300]
    xor  edx, edx
    xor  r8d, r8d
    xor  r9d, r9d
    WINAPI1 PeekMessageA, PM_REMOVE
    test eax, eax
    jz   .draw
    cmp  dword [rsp+0x300+8], 0x12   ; WM_QUIT -> leave the loop
    je   .loop_exit
    lea  rcx, [rsp+0x300]
    WINAPI TranslateMessage
    lea  rcx, [rsp+0x300]
    WINAPI DispatchMessageA
.draw:
    ; ---- time of day: dayTime wraps, sin maps it to a 0..1 sun height, and
    ;      the sky fades between the night and day colours
    movss xmm0, [dayTime]
    movss xmm1, [entDt]
    mulss xmm1, [dayRate]
    addss xmm0, xmm1
    comiss xmm0, [one]
    jb   .day_wrapped
    subss xmm0, [one]
.day_wrapped:
    movss [dayTime], xmm0
    mulss xmm0, [twoPiMain]
    call sinf
    addss xmm0, [one]
    mulss xmm0, [half]
    movss [dayFactor], xmm0


    ; ---- the sun as one multiplier: 1.0 at noon, sunNight at midnight. The sky
    ;      already fades to its own night colour, so this scales the *blocks*
    ;      (and the entities) only - multiplying the clear colour too would make
    ;      the night sky dark twice.
    movss xmm1, [sunRange]
    mulss xmm1, xmm0
    addss xmm1, [sunNight]
    movss [sunMul], xmm1
    movss [sunAmb+0], xmm1
    movss [sunAmb+4], xmm1
    movss [sunAmb+8], xmm1

    ; ---- damage flash: 1 on impact, gone in about a third of a second. It is
    ;      drawn by draw_hud as one red frame-wide quad, so a bite has a
    ;      visible answer without a shader or a texture.
    movss xmm0, [hurtFlash]
    movss xmm1, [entDt]
    mulss xmm1, [flashFade]
    subss xmm0, xmm1
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    movss [hurtFlash], xmm0

    ; ---- M65: the transient HUD toast fades in real time (even while paused,
    ;      so it cannot stick on screen)
    movss xmm0, [toastT]
    movss xmm1, [entDt]
    subss xmm0, xmm1
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    movss [toastT], xmm0

    ; ---- the flash decay above consumed xmm0; the sky fade needs the day
    ;      factor that was stored before it. Reload it instead of trusting a
    ;      volatile register across a block of unrelated math (M30: without
    ;      this the sky was stuck at the night colour whenever nobody was hurt)
    movss xmm0, [dayFactor]
    movss xmm1, [skyR]
    subss xmm1, [nightSkyR]
    mulss xmm1, xmm0
    addss xmm1, [nightSkyR]
    movss [skyNowR], xmm1
    movss xmm1, [skyG]
    subss xmm1, [nightSkyG]
    mulss xmm1, xmm0
    addss xmm1, [nightSkyG]
    movss [skyNowG], xmm1
    movss xmm1, [skyB]
    subss xmm1, [nightSkyB]
    mulss xmm1, xmm0
    addss xmm1, [nightSkyB]
    movss [skyNowB], xmm1

    ; ---- M60/M77: overcast while raining: dim the sky colour, the sun
    ;      multiplier and its ambient so blocks and mobs go a little grey.
    ;      M77: scaled by rainFade -> factor = 1 - (1 - dim) * rainFade, so the
    ;      overcast fades in/out with the shower (at mid-window fade == 1 this
    ;      is exactly the old x0.80 / x0.88 multiply)
    cmp  dword [rainOn], 0
    je   .no_rain_dim
    movss xmm0, [one]
    subss xmm0, [rainSkyDim]
    mulss xmm0, [rainFade]
    movss xmm2, [one]
    subss xmm2, xmm0                ; sky factor
    movss xmm1, [skyNowR]
    mulss xmm1, xmm2
    movss [skyNowR], xmm1
    movss xmm1, [skyNowG]
    mulss xmm1, xmm2
    movss [skyNowG], xmm1
    movss xmm1, [skyNowB]
    mulss xmm1, xmm2
    movss [skyNowB], xmm1
    movss xmm0, [one]
    subss xmm0, [rainSunDim]
    mulss xmm0, [rainFade]
    movss xmm3, [one]
    subss xmm3, xmm0                ; sun/ambient factor
    movss xmm1, [sunMul]
    mulss xmm1, xmm3
    movss [sunMul], xmm1
    movss xmm1, [sunAmb+0]
    mulss xmm1, xmm3
    movss [sunAmb+0], xmm1
    movss xmm1, [sunAmb+4]
    mulss xmm1, xmm3
    movss [sunAmb+4], xmm1
    movss xmm1, [sunAmb+8]
    mulss xmm1, xmm3
    movss [sunAmb+8], xmm1
.no_rain_dim:

    ; ---- M63/M77: snow flurry = pale overcast: sky x0.86, sun/ambient x0.90
    ;      at mid-window; M77 scales both by snowFade like the rain dim
    cmp  dword [snowOn], 0
    je   .no_snow_dim
    movss xmm0, [one]
    subss xmm0, [snowSkyDim]
    mulss xmm0, [snowFade]
    movss xmm2, [one]
    subss xmm2, xmm0                ; sky factor
    movss xmm1, [skyNowR]
    mulss xmm1, xmm2
    movss [skyNowR], xmm1
    movss xmm1, [skyNowG]
    mulss xmm1, xmm2
    movss [skyNowG], xmm1
    movss xmm1, [skyNowB]
    mulss xmm1, xmm2
    movss [skyNowB], xmm1
    movss xmm0, [one]
    subss xmm0, [snowSunDim]
    mulss xmm0, [snowFade]
    movss xmm3, [one]
    subss xmm3, xmm0                ; sun/ambient factor
    movss xmm1, [sunMul]
    mulss xmm1, xmm3
    movss [sunMul], xmm1
    movss xmm1, [sunAmb+0]
    mulss xmm1, xmm3
    movss [sunAmb+0], xmm1
    movss xmm1, [sunAmb+4]
    mulss xmm1, xmm3
    movss [sunAmb+4], xmm1
    movss xmm1, [sunAmb+8]
    mulss xmm1, xmm3
    movss [sunAmb+8], xmm1
.no_snow_dim:

    ; ---- M61: a lightning flash lifts the (already overcast) sky toward white
    ;      and adds a little ambient so mobs and blocks flash too
    cmp  dword [lightning], 0
    je   .no_lightning
    movss xmm0, [one]
    movss xmm1, [skyNowR]
    subss xmm0, xmm1
    mulss xmm0, [lightSky]
    addss xmm1, xmm0
    movss [skyNowR], xmm1
    movss xmm0, [one]
    movss xmm1, [skyNowG]
    subss xmm0, xmm1
    mulss xmm0, [lightSky]
    addss xmm1, xmm0
    movss [skyNowG], xmm1
    movss xmm0, [one]
    movss xmm1, [skyNowB]
    subss xmm0, xmm1
    mulss xmm0, [lightSky]
    addss xmm1, xmm0
    movss [skyNowB], xmm1
    movss xmm0, [lightAmb]
    movss xmm1, [sunAmb+0]
    addss xmm1, xmm0
    movss [sunAmb+0], xmm1
    movss xmm1, [sunAmb+4]
    addss xmm1, xmm0
    movss [sunAmb+4], xmm1
    movss xmm1, [sunAmb+8]
    addss xmm1, xmm0
    movss [sunAmb+8], xmm1
    movss xmm1, [sunMul]
    addss xmm1, xmm0
    movss [sunMul], xmm1
.no_lightning:

    movss xmm0, [skyNowR]
    movss xmm1, [skyNowG]
    movss xmm2, [skyNowB]
    movss xmm3, [one]
    WINAPI glClearColor
    ; ---- xmm0-3 are volatile across the call above, so the fog colour is read
    ;      back from the globals rather than the leftovers
    movss xmm0, [skyNowR]
    movss [fogColor], xmm0
    movss xmm0, [skyNowG]
    movss [fogColor+4], xmm0
    movss xmm0, [skyNowB]
    movss [fogColor+8], xmm0
    mov  ecx, 0x0B66                ; GL_FOG_COLOR
    lea  rdx, [fogColor]
    WINAPI glFogfv

    xor  ecx, ecx
    xor  edx, edx
    mov  r8d, [vpW]
    mov  r9d, [vpH]
    WINAPI glViewport
    ; ---- one HUD unit is not a square: 0..1 spans 1264 px across and 681 px
    ;      down, so a font cell 4 px tall is 7.6 px wide and text came out
    ;      stretched. Glyph drawing multiplies its x step by this ratio.
    cmp  dword [vpW], 0
    je   .no_aspect
    cvtsi2ss xmm0, dword [vpH]
    cvtsi2ss xmm1, dword [vpW]
    divss xmm0, xmm1
    movss [hudAspect], xmm0
.no_aspect:
    mov  ecx, GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT
    WINAPI glClear

    WINAPI glLoadIdentity
    ; view = Rx(pitch) * Ry(yaw) * T(-eye)
    movss xmm0, [pPitch]
    mulss xmm0, [rad2deg]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss xmm0, xmm1
    movss xmm1, [one]
    movss xmm2, [zero]
    movss xmm3, [zero]
    WINAPI glRotatef
    movss xmm0, [pYaw]
    mulss xmm0, [rad2deg]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss xmm0, xmm1
    movss xmm1, [zero]
    movss xmm2, [one]
    movss xmm3, [zero]
    WINAPI glRotatef
    movss xmm0, [pEyeX]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss xmm0, xmm1
    movss xmm1, [pEyeY]
    xorps xmm2, xmm2
    subss xmm2, xmm1
    movss xmm1, xmm2
    movss xmm2, [pEyeZ]
    xorps xmm3, xmm3
    subss xmm3, xmm2
    movss xmm2, xmm3
    WINAPI glTranslatef

    ; ---- matrix dump (only with the "dump" argument, once at frame 5)
    cmp  dword [dumpMode], 0
    je   .nodump
    cmp  r12d, 100
    jne  .nodump
    mov  ecx, GL_PROJECTION_MATRIX
    lea  rdx, [matBuf]
    call qword [p_glGetFloatv]
    mov  ecx, GL_MODELVIEW_MATRIX
    lea  rdx, [matBuf+64]
    call qword [p_glGetFloatv]
    lea  rcx, [szMatPath]
    lea  rdx, [matBuf]
    mov  r8d, 128
    call file_write
.nodump:
.aftercam:
    ; ---- The orbit below is the selftest camera. It exists for one reason: the
    ;      framebuffer must change every frame so pixels_diff means something.
    ;      It used to run in the real game as well - 0.35 deg of spin per frame
    ;      stacked on top of the first-person camera, a permanent 22 deg tilt,
    ;      and a translation towards the world centre. That is exactly what the
    ;      player saw: the view slowly turning and orbiting no matter where the
    ;      mouse pointed, and nothing ever filling the screen because the camera
    ;      was not looking from the eye at all. Scripted modes keep it, the game
    ;      skips it.
    ; ---- "steady" keeps the camera exactly on the eye. The spinning camera is
    ;      a selftest device (it has to make the frame change); for a screenshot
    ;      of the crosshair and the block outline it has to get out of the way,
    ;      because the spin is not part of pYaw and the ray no longer matches
    ;      what the picture shows.
    cmp  dword [camSteady], 0
    jne  .nocamspin
    cmp  qword [rsp+0x30], 0        ; selftest
    jne  .camspin
    cmp  qword [rsp+0x28], 0        ; playtest
    jne  .camspin
    cmp  qword [rsp+0x50], 0        ; shot
    jne  .camspin
    jmp  .nocamspin
.camspin:
    cvtsi2ss xmm0, r12d
    mulss xmm0, [spinStep]
    movss xmm1, [zero]
    movss xmm2, [one]
    movss xmm3, [zero]
    WINAPI glRotatef
    movss xmm0, [tiltX]
    movss xmm1, [one]
    movss xmm2, [zero]
    movss xmm3, [zero]
    WINAPI glRotatef
    movss xmm0, [negCenter]
    movss xmm1, [negCenterY]
    movss xmm2, [negCenter]
    WINAPI glTranslatef
.nocamspin:
    ; ---- chunk-level cull: skip display lists that sit behind the camera
    movss xmm0, [pYaw]
    call sinf
    movss [cullS], xmm0
    movss xmm0, [pYaw]
    call cosf
    movss [cullC], xmm0
    movss xmm0, [pPitch]
    call cosf
    movss [cullCp], xmm0
    movss xmm0, [cullS]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    mulss xmm1, [cullCp]
    movss [fwdX], xmm1
    movss xmm0, [cullC]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    mulss xmm1, [cullCp]
    movss [fwdZ], xmm1
    ; ---- M68: night sky (stars + blocky moon) over the clear colour, before
    ;      the lit world; own GL state, restored inside
    call sky_draw

    ; ---- the 3D pass runs under GL lighting, where "lighting" means the one
    ;      ambient multiplier set above. The HUD pass below turns it off again.
    mov  ecx, GL_LIGHTING
    WINAPI glEnable
    mov  ecx, GL_LIGHT_MODEL_AMBIENT
    lea  rdx, [sunAmb]
    WINAPI glLightModelfv

    mov  dword [drawnChunks], 0
    mov  r13d, 1
.dl:
    lea  eax, [r13d - 1]
    xor  edx, edx
    mov  ecx, [world_nch]           ; chunk grid width, from world.asm
    div  ecx                        ; eax = cz, edx = cx
    mov  r8d, eax                   ; cz
    mov  r9d, edx                   ; cx

    ; ---- the chunk the camera stands in is never culled. Its centre can sit
    ;      behind the eye, and dropping it punched a hole in the ground under
    ;      the player - which is what made the world look like a floating
    ;      island seen from outside.
    movss  xmm1, [pEyeZ]
    mulss  xmm1, [inv16]
    cvttss2si eax, xmm1
    cmp  r8d, eax                   ; r8d = cz, compare against eye Z
    jne  .cull_test
    movss  xmm1, [pEyeX]
    mulss  xmm1, [inv16]
    cvttss2si eax, xmm1
    cmp  r9d, eax                   ; r9d = cx, compare against eye X
    je   .draw_chunk
.cull_test:
    mov  eax, r8d
    shl  eax, 4
    add  eax, 8
    cvtsi2ss xmm0, eax
    subss xmm0, [pEyeZ]             ; dz
    mov  edx, r9d
    shl  edx, 4
    add  edx, 8
    cvtsi2ss xmm1, edx
    subss xmm1, [pEyeX]             ; dx
    mulss xmm0, [fwdZ]
    mulss xmm1, [fwdX]
    addss xmm0, xmm1                ; dot(forward, eye->centre)
    comiss xmm0, [cullBehind]
    jbe  .culled
.draw_chunk:
    mov  ecx, r13d
    WINAPI glCallList
    inc  dword [drawnChunks]
.culled:
    inc  r13d
    cmp  r13d, [world_chunks]
    jle  .dl

    ; ---- M10: entities. Textures off, the pig is built from shaded quads.
    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable
    call pig_draw
    call mob_arrow_draw
    call item_draw
    call peer_draw
    ; ---- M90: block-break debris (opaque tiny cubes, under the same light)
    call particles_draw
    mov  ecx, GL_TEXTURE_2D
    WINAPI glEnable

    ; ---- transparent pass (M7): blend the water/glass list over the opaque
    ;      chunks. Depth writes are off so the faces inside the fluid do not
    ;      fight each other, but depth testing still hides what is behind.
    mov  ecx, GL_BLEND
    WINAPI glEnable
    mov  ecx, GL_SRC_ALPHA
    mov  edx, GL_ONE_MINUS_SRC_ALPHA
    WINAPI glBlendFunc
    xor  ecx, ecx
    WINAPI glDepthMask
    mov  ecx, 10
    WINAPI glCallList
    mov  ecx, 1
    WINAPI glDepthMask
    mov  ecx, GL_BLEND
    WINAPI glDisable
    ; ---- M60: rain streaks overlay the world (own GL state, restored inside)
    call rain_draw
    ; ---- M63: snow flakes overlay the world (own GL state, restored inside)
    call snow_draw
    ; ---- the HUD has its own colours (white text, red hearts) and must not be
    ;      dimmed by the sun multiplier
    mov  ecx, GL_LIGHTING
    WINAPI glDisable
    call draw_block_outline
    call draw_hud

    ; ---- pixel readback on the final selftest frame
    cmp  qword [rsp+0x30], 0
    je   .no_pix
    cmp  r12d, [frameLimit]
    ja   .no_pix
    mov  eax, [frameLimit]
    dec  eax
    cmp  r12d, eax
    jne  .no_pix
    mov  ecx, 320
    mov  edx, 40
    mov  r8d, READ_W
    mov  r9d, READ_H
    sub  rsp, 64
    mov  qword [rsp+32], GL_RGBA
    mov  qword [rsp+40], GL_UNSIGNED_BYTE
    lea  rax, [pixbuf]
    mov  [rsp+48], rax
    call qword [p_glReadPixels]
    add  rsp, 64
    WINAPI glGetError
    mov  [glErr], rax

    lea  rsi, [pixbuf]
    mov  ecx, READ_W*READ_H
    xor  r10d, r10d
.cnt:
    cmp  dword [rsi], 0xFFFFC79E
    je   .cnt2
    inc  r10d
.cnt2:
    add  rsi, 4
    dec  ecx
    jnz  .cnt
    mov  [pixDiff], r10
.no_pix:

    ; ---- shot mode: dump frame 3 and leave
    cmp  qword [rsp+0x50], 0
    je   .no_shot
    cmp  r12d, 3
    jne  .no_shot
    xor  ecx, ecx
    xor  edx, edx
    ; ---- pixbuf2 holds 1280x720 RGBA; the window can be resized, so clamp
    mov  eax, [vpW]
    cmp  eax, 1280
    jbe  .sh_w
    mov  eax, 1280
.sh_w:
    mov  [rbW], eax
    mov  r8d, eax
    mov  eax, [vpH]
    cmp  eax, 720
    jbe  .sh_h
    mov  eax, 720
.sh_h:
    mov  [rbH], eax
    mov  r9d, eax
    sub  rsp, 64
    mov  qword [rsp+32], GL_RGBA
    mov  qword [rsp+40], GL_UNSIGNED_BYTE
    lea  rax, [pixbuf2]
    mov  [rsp+48], rax
    call qword [p_glReadPixels]
    add  rsp, 64
    lea  rcx, [szShotPath]
    lea  rdx, [pixbuf2]
    mov  eax, [rbW]
    imul eax, [rbH]
    shl  eax, 2
    mov  r8d, eax
    call file_write
    xor  ecx, ecx
    WINAPI ExitProcess
.no_shot:

    cmp  dword [grabMode], 0
    je   .no_grab
    cmp  r12d, 120
    jb   .no_grab
    xor  ecx, ecx
    xor  edx, edx
    mov  eax, [vpW]
    cmp  eax, 1280
    jbe  .gr_w
    mov  eax, 1280
.gr_w:
    mov  [rbW], eax
    mov  r8d, eax
    mov  eax, [vpH]
    cmp  eax, 720
    jbe  .gr_h
    mov  eax, 720
.gr_h:
    mov  [rbH], eax
    mov  r9d, eax
    sub  rsp, 64
    mov  qword [rsp+32], GL_RGBA
    mov  qword [rsp+40], GL_UNSIGNED_BYTE
    lea  rax, [pixbuf2]
    mov  [rsp+48], rax
    call qword [p_glReadPixels]
    add  rsp, 64
    lea  rcx, [szGrabPath]
    lea  rdx, [pixbuf2]
    mov  eax, [rbW]
    imul eax, [rbH]
    shl  eax, 2
    mov  r8d, eax
    call file_write
    ; ---- fall through to the normal log builder instead of leaving silently:
    ;      a grab run then leaves the same counters in logs\m0.log as a
    ;      selftest, so photographic acceptance has numbers next to it
    jmp  .loop_done
.no_grab:

    mov  rcx, r14
    WINAPI SwapBuffers
    ; ---- M109: the real game has no vsync (no wglSwapIntervalEXT). Sleep(1)
    ;      rounds up to the default 15.6 ms Windows timer tick and pinned the
    ;      interactive loop near 64 fps; Sleep(0) yields the CPU slice without
    ;      tying the frame interval to that timer, so interactive play runs at
    ;      frame cost again (~3.3 ms/frame measured). Scripted modes
    ;      (selftest/playtest/grab) still nap not at all (fixed frame timing).
    ; ---- M114: every scripted mode (selftest/playtest/shot/grab) skips the
    ;      nap; interactive runs including server/connect still yield here.
    cmp  dword [scriptMode], 0
    jne  .no_nap
    xor  ecx, ecx
    WINAPI Sleep
.no_nap:
    inc  r12d

    cmp  qword [rsp+0x30], 0
    jne  .check_frame_limit
    cmp  dword [migrateMode], 0     ; M125: migrate is a finite scripted run too
    je   .frame
.check_frame_limit:
    cmp  r12d, [frameLimit]
    jb   .frame
    jmp  .loop_done

.loop_exit:
    ; closing the window: persist the world, then leave
    call do_save
    xor  ecx, ecx
    WINAPI ExitProcess
.loop_done:
    ; ---- M125: migrate mode loaded logs\world.mcsav through normal autoload;
    ;      persist it once through the same do_save as an interactive close.
    cmp  dword [migrateMode], 0
    je   .no_migrate_save
    mov  dword [saveDone], 1        ; M127: one save only; WM_DESTROY during
                                    ; teardown must not write a second time and
                                    ; overwrite .bak with this save's output
    call do_save
    mov  [saveBytes], eax           ; M127: report the real migrated save size
    test eax, eax
    jnz  .no_migrate_save
    mov  dword [runFail], 1         ; M127: a failed save must fail the run
.no_migrate_save:

    ; ---- build log text
    WINAPI GetTickCount64
    sub  rax, [rsp+0x38]
    mov  [elapsed], rax

    lea  rdi, [logbuf]
    lea  rsi, [strHead]
    call append_str
    mov  rax, r12
    call append_u64
    lea  rsi, [strMs]
    call append_str
    mov  rax, [elapsed]
    call append_u64
    lea  rsi, [strPf]
    call append_str
    mov  rax, [pfIndex]
    call append_u64
    lea  rsi, [strDepth]
    call append_str
    mov  rax, [pfDepth]
    call append_u64
    lea  rsi, [strColor]
    call append_str
    mov  rax, [pfColor]
    call append_u64
    lea  rsi, [strGlErr]
    call append_str
    mov  rax, [glErr]
    call append_u64
    lea  rsi, [strDiff]
    call append_str
    mov  rax, [pixDiff]
    call append_u64
    lea  rsi, [strVer]
    call append_str
    mov  ecx, GL_VERSION
    WINAPI glGetString
    mov  rsi, rax
    test rsi, rsi
    jz   .nov
    call append_str
.nov:
    ; ---- status is computed, not printed. It used to be the literal string
    ;      "status=OK" appended unconditionally, so a run whose probes all
    ;      reported zero still claimed OK and exited 0 - the whole acceptance
    ;      story was unverifiable.
    lea  rsi, [strStatusOk]
    cmp  qword [rsp+0x28], 0        ; probes only run in playtest
    je   .st_chosen
    mov  eax, [loadOk]
    and  eax, [reloadOk]
    and  eax, [placeOk]
    and  eax, [posOk]
    test eax, eax
    jnz  .st_chosen
    mov  dword [runFail], 1
    lea  rsi, [strStatusFail]
.st_chosen:
    call append_str
    lea  rsi, [strPT]
    call append_str
    mov  eax, [rsp+0x28]
    movsxd rax, eax
    call append_u64
    lea  rsi, [strPosX]
    call append_str
    movss xmm0, [pX]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    movsxd rax, eax
    call append_u64
    lea  rsi, [strPosY]
    call append_str
    movss xmm0, [pY]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    movsxd rax, eax
    call append_u64
    lea  rsi, [strPosZ]
    call append_str
    movss xmm0, [pZ]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    movsxd rax, eax
    call append_u64
    lea  rsi, [strMobs]
    call append_str
    mov  eax, [mobCount]
    call append_u64
    lea  rsi, [strPigX]
    call append_str
    movss xmm0, [mobX]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    movsxd rax, eax
    call append_u64
    lea  rsi, [strPigZ]
    call append_str
    movss xmm0, [mobZ]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    movsxd rax, eax
    call append_u64
    lea  rsi, [strPigMoved]
    call append_str
    mov  eax, [pigMoved]
    call append_u64
    call mob_count_zombies
    mov  [scratchProbe], eax
    lea  rsi, [strZombies]
    call append_str
    mov  eax, [scratchProbe]
    call append_u64
    lea  rsi, [strMobHurt]
    call append_str
    mov  eax, [mobHurt]
    call append_u64
    lea  rsi, [strZ30]
    call append_str
    mov  eax, [zdist30]
    call append_u64
    lea  rsi, [strZ96]
    call append_str
    mov  eax, [zdist96]
    call append_u64
    lea  rsi, [strBiteHp]
    call append_str
    mov  eax, [biteProof]
    call append_u64
    lea  rsi, [strMobHits]
    call append_str
    mov  eax, [mobHits]
    call append_u64
    lea  rsi, [strMobKill]
    call append_str
    mov  eax, [mobKilled]
    call append_u64
    lea  rsi, [strZTicks]
    call append_str
    mov  eax, [zombieTicks]
    call append_u64
    lea  rsi, [strPath]
    call append_str
    mov  eax, [pathX100]
    call append_u64
    lea  rsi, [strPathStep]
    call append_str
    mov  eax, [pathStepUps]
    call append_u64
    lea  rsi, [strPathGo]
    call append_str
    mov  eax, [pathDetours]
    call append_u64
    lea  rsi, [strSfxN]
    call append_str
    mov  eax, [sfxPlays]
    call append_u64
    lea  rsi, [strGroans]
    call append_str
    mov  eax, [mobGroans]
    call append_u64

    lea  rsi, [strMobFlee]
    call append_str
    mov  eax, [mobFleeProof]
    call append_u64
    lea  rsi, [strMobFleeD]
    call append_str
    mov  eax, [mobFleeDiagProof]
    call append_u64
    lea  rsi, [strSprint]
    call append_str
    mov  eax, [sprintProof]
    call append_u64
    lea  rsi, [strSneak]
    call append_str
    mov  eax, [sneakProof]
    call append_u64
    ; ---- M108: sneaking on the ground must not walk the AABB off its support
    lea  rsi, [strSneakEdge]
    call append_str
    mov  eax, [sneakEdgeProof]
    call append_u64
    ; ---- M109: accumulated relative mouse look + helper probe proof
    lea  rsi, [strMouse]
    call append_str
    mov  eax, [mouseProof]
    call append_u64
    ; ---- M112: mouse-wheel hotbar cycling proof
    lea  rsi, [strWheel]
    call append_str
    mov  eax, [wheelProof]
    call append_u64
    ; ---- M115: Q-key drop + pickup-delay proof
    lea  rsi, [strDrop]
    call append_str
    mov  eax, [dropProof]
    call append_u64
    ; ---- M105: live sheep count (type 3) and the sheep/wool closure proof
    lea  rsi, [strSheep]
    call append_str
    xor  eax, eax
    xor  edx, edx
    lea  rcx, [mobType]
.log_sheep_loop:
    cmp  edx, [mobCount]
    jge  .log_sheep_done
    cmp  dword [rcx + rdx*4], 3
    jne  .log_sheep_next
    inc  eax
.log_sheep_next:
    inc  edx
    jmp  .log_sheep_loop
.log_sheep_done:
    call append_u64
    lea  rsi, [strWool]
    call append_str
    mov  eax, [woolProof]
    and  eax, [woolSaveProof]
    call append_u64
    lea  rsi, [strMob5]
    call append_str
    lea  rax, [mobX]
    movss xmm0, [rax + 20]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    movsxd rax, eax
    call append_u64
    lea  rsi, [strCollide]
    call append_str
    mov  eax, [collideInside]
    call append_u64
    lea  rsi, [strCollideAir]
    call append_str
    mov  eax, [collideAir]
    call append_u64
    lea  rsi, [strQuads]
    call append_str
    mov  eax, [quadCount]
    call append_u64
    lea  rsi, [strTexLoaded]
    call append_str
    mov  eax, [texLoaded]
    call append_u64
    lea  rsi, [strCensus]
    call append_str
    mov  eax, [census+16]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [census+20]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [census+24]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [census+28]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [census+32]
    call append_u64
    lea  rsi, [strTrans]
    call append_str
    mov  eax, [transQuads]
    call append_u64
    lea  rsi, [strLeaf]
    call append_str
    mov  eax, [leafQuads]
    call append_u64
    lea  rsi, [strLeafTile]
    call append_str
    movzx eax, byte [dbgLeafTile]
    call append_u64
    lea  rsi, [strSand]
    call append_str
    mov  eax, [sandFell]
    call append_u64
    lea  rsi, [strSave]
    call append_str
    mov  eax, [saveBytes]
    call append_u64
    lea  rsi, [strLoadOk]
    call append_str
    mov  eax, [loadOk]
    call append_u64
    lea  rsi, [strReload]
    call append_str
    mov  eax, [reloadOk]
    call append_u64
    lea  rsi, [strSel]
    call append_str
    mov  eax, [selBlock]
    call append_u64
    lea  rsi, [strPlace]
    call append_str
    mov  eax, [placeOk]
    call append_u64
    lea  rsi, [strPlaceQuads]
    call append_str
    mov  eax, [placeQuads]
    call append_u64
    lea  rsi, [strPos]
    call append_str
    mov  eax, [posOk]
    call append_u64
    lea  rsi, [strSelSlot]
    call append_str
    mov  eax, [selSlot]
    call append_u64
    lea  rsi, [strHotC3]
    call append_str
    mov  eax, [hotbarCount+12]
    call append_u64
    lea  rsi, [strPicked]
    call append_str
    mov  eax, [itemPicked]
    call append_u64
    lea  rsi, [strDropped]
    call append_str
    mov  eax, [itemSpawned]
    call append_u64
    lea  rsi, [strHealth]
    call append_str
    mov  eax, [pHealth]
    call append_u64
    lea  rsi, [strDeaths]
    call append_str
    mov  eax, [pDeaths]
    call append_u64
    lea  rsi, [strNet]
    call append_str
    mov  eax, [netMode]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [netPeerLive]
    call append_u64
    lea  rsi, [strPeerPos]
    call append_str
    movss xmm0, [netPeerX]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    movsxd rax, eax
    call append_u64
    lea  rsi, [strComma]
    call append_str
    movss xmm0, [netPeerY]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    movsxd rax, eax
    call append_u64
    lea  rsi, [strComma]
    call append_str
    movss xmm0, [netPeerZ]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    movsxd rax, eax
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [netRxMessages]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [netTxMessages]
    call append_u64
    lea  rsi, [strNetReconn]
    call append_str
    mov  eax, [netReconnects]
    call append_u64
    lea  rsi, [strNetBlk]
    call append_str
    mov  eax, [netBlocksApplied]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [netLastBlock]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [netLastBlock+4]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [netLastBlock+8]
    call append_u64
    lea  rsi, [strVp]
    call append_str
    mov  eax, [vpW]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [vpH]
    call append_u64
    lea  rsi, [strFaces]
    call append_str
    mov  eax, [faceCount]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [faceCount+4]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [faceCount+8]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [faceCount+12]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [faceCount+16]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [faceCount+20]
    call append_u64
    lea  rsi, [strLit]
    call append_str
    mov  eax, [litFaces]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [shadowFaces]
    call append_u64
    lea  rsi, [strTexErr]
    call append_str
    mov  rax, [texErr]
    call append_u64
    lea  rsi, [strChunks]
    call append_str
    mov  eax, [world_chunks]
    call append_u64
    lea  rsi, [strDrawn]
    call append_str
    mov  eax, [drawnChunks]
    call append_u64
    lea  rsi, [strFrameMs]
    call append_str
    mov  rax, [rsp+0x48]
    cmp  dword [qpcOk], 0
    je   .log_ms_direct
    cmp  qword [qpcFreq], 0
    jle  .log_ms_direct
    mov  rcx, 1000
    mul  rcx                        ; ticks * 1000
    div  qword [qpcFreq]            ; 64-bit: -> ms (never reached if freq <= 0)
    jmp  .log_ms_put
.log_ms_direct:
    ; M114 fallback: qpcOk=0 means the accumulator already holds milliseconds
.log_ms_put:
    call append_u64
    lea  rsi, [strTrace]
    call append_str
    mov  eax, [y30]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [y60]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [y90]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [vy90]
    call append_u64
    lea  rsi, [strHit]
    call append_str
    mov  eax, [hitX]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [hitY]
    call append_u64
    lea  rsi, [strComma]
    call append_str
    mov  eax, [hitZ]
    call append_u64
    lea  rsi, [strBlkB]
    call append_str
    mov  rax, [blkBefore]
    call append_u64
    lea  rsi, [strBlkA]
    call append_str
    mov  rax, [blkAfter]
    call append_u64
    lea  rsi, [strPickupOk]
    call append_str
    mov  eax, [pickupOk]
    call append_u64
    lea  rsi, [strInvStack]
    call append_str
    mov  eax, [invStack]
    call append_u64
    lea  rsi, [strInvEmpty]
    call append_str
    mov  eax, [invEmpty]
    call append_u64
    lea  rsi, [strInvCraft]
    call append_str
    mov  eax, [invCraft]
    call append_u64
    lea  rsi, [strInvPick]
    call append_str
    mov  eax, [invPick]
    call append_u64
    lea  rsi, [strInvPick2]
    call append_str
    mov  eax, [invPick2]
    call append_u64
    lea  rsi, [strInvHard]
    call append_str
    mov  eax, [invHard]
    call append_u64
    lea  rsi, [strInvDur]
    call append_str
    mov  eax, [invDur]
    call append_u64
    lea  rsi, [strRegen]
    call append_str
    mov  eax, [regenOk]
    call append_u64
    lea  rsi, [strInvMine]
    call append_str
    mov  eax, [invMine]
    call append_u64
    lea  rsi, [strInvEat]
    call append_str
    mov  eax, [invEat]
    call append_u64
    lea  rsi, [strLeafApples]
    call append_str
    mov  eax, [leafApples]
    call append_u64
    lea  rsi, [strNightSpawn]
    call append_str
    mov  eax, [nightOk]
    call append_u64
    lea  rsi, [strBurn]
    call append_str
    mov  eax, [burnOk]
    call append_u64
    lea  rsi, [strRain]
    call append_str
    mov  eax, [rainOk]
    call append_u64
    lea  rsi, [strSnow]
    call append_str
    mov  eax, [snowOk]
    call append_u64
    lea  rsi, [strInvTool]
    call append_str
    mov  eax, [invTool]
    call append_u64
    lea  rsi, [strInvRcp]
    call append_str
    mov  eax, [invRcp]
    call append_u64
    lea  rsi, [strInvBrick]
    call append_str
    mov  eax, [invBrick]
    call append_u64
    lea  rsi, [strInvSst]
    call append_str
    mov  eax, [invSst]
    call append_u64
    lea  rsi, [strArmor]
    call append_str
    mov  eax, [armorOk]
    call append_u64
    lea  rsi, [strInvMossy]
    call append_str
    mov  eax, [invMossy]
    call append_u64
    lea  rsi, [strInvChis]
    call append_str
    mov  eax, [invChis]
    call append_u64
    lea  rsi, [strMobDrop]
    call append_str
    mov  eax, [mobDropOk]
    call append_u64
    ; ---- M51: the end-of-run punch kills the nearest mob in front; if that is
    ;      a pig or a cow it leaves porkchop (21) / leather (20) on the ground.
    ;      Report what item type is lying there (0 = none).
    xor  eax, eax
    xor  ecx, ecx
.kd_scan:
    cmp  ecx, 16
    jge  .kd_scan_done
    lea  rdx, [itemT]
    mov  edx, [rdx + rcx*4]
    cmp  edx, 20
    je   .kd_scan_hit
    cmp  edx, 21
    jne  .kd_scan_next
.kd_scan_hit:
    mov  eax, edx
    jmp  .kd_scan_done
.kd_scan_next:
    inc  ecx
    jmp  .kd_scan
.kd_scan_done:
    mov  [killDropType], eax
    lea  rsi, [strKillDrop]
    call append_str
    mov  eax, [killDropType]
    call append_u64
    lea  rsi, [strInvSaved]
    call append_str
    mov  eax, [invSaved]
    call append_u64
    lea  rsi, [strOutline]
    call append_str
    mov  eax, [outlineFrames]
    call append_u64
    lea  rsi, [strSun]
    call append_str
    movss xmm0, [sunMul]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    call append_u64
    ; ---- the sky colour is a separate path from the sun multiplier (M27),
    ;      and M29 broke it by reusing xmm0. Log it so the next regression is
    ;      a number in the selftest, not a dark screenshot nobody looks at.
    lea  rsi, [strSky]
    call append_str
    movss xmm0, [skyNowR]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    call append_u64
    lea  rsi, [strChatLines]
    call append_str
    mov  eax, [chatCount]
    call append_u64
    lea  rsi, [strChatLenLog]
    call append_str
    mov  eax, [chatLen]
    call append_u64
    lea  rsi, [strWndChars]
    call append_str
    mov  eax, [wndChars]
    call append_u64
    lea  rsi, [strChatRx]
    call append_str
    mov  eax, [chatRx]
    call append_u64
    lea  rsi, [strChatGive]
    call append_str
    mov  eax, [chatGive]
    call append_u64
    lea  rsi, [strChatTp]
    call append_str
    mov  eax, [chatTp]
    call append_u64
    lea  rsi, [strChatTpClamp]
    call append_str
    mov  eax, [chatTpClamp]
    call append_u64
    lea  rsi, [strChatBig]
    call append_str
    mov  eax, [chatGiveBig]
    call append_u64
    lea  rsi, [strMobSaved]
    call append_str
    mov  eax, [mobSaved]
    call append_u64
    lea  rsi, [strItemSaved]
    call append_str
    mov  eax, [itemSaved]
    call append_u64
    lea  rsi, [strDaySaved]
    call append_str
    mov  eax, [daySaved]
    call append_u64
    lea  rsi, [strCows]
    call append_str
    mov  eax, [cowCount]
    call append_u64
    lea  rsi, [strDurLoaded]
    call append_str
    mov  eax, [durLoaded]
    call append_u64
    lea  rsi, [strSstSaved]
    call append_str
    mov  eax, [sstSaved]
    call append_u64
    lea  rsi, [strArmorSaved]
    call append_str
    mov  eax, [armorSaved]
    call append_u64
    lea  rsi, [strDecoSaved]
    call append_str
    mov  eax, [decoSaved]
    call append_u64
    lea  rsi, [strDayX]
    call append_str
    movss xmm0, [dayTime]
    mulss xmm0, [thousandF]
    cvttss2si eax, xmm0
    call append_u64
    lea  rsi, [strSaveMode]
    call append_str
    mov  eax, [saveMode]
    call append_u64
    lea  rsi, [strSaveAtomic]
    call append_str
    mov  eax, [saveAtomic]
    call append_u64
    lea  rsi, [strSaveBak]
    call append_str
    mov  eax, [saveBakOk]
    call append_u64
    lea  rsi, [strLoadBak]
    call append_str
    mov  eax, [loadFromBak]
    call append_u64
    lea  rsi, [strBakRecover]
    call append_str
    mov  eax, [bakRecover]
    call append_u64
    lea  rsi, [strFont]
    call append_str
    mov  rax, fontGlyphCount
    call append_u64
    lea  rsi, [strProbe]
    call append_str
    mov  eax, [textProbe]
    call append_u64
    lea  rsi, [strCreeper]
    call append_str
    mov  eax, [creeperProof]
    call append_u64
    lea  rsi, [strSummon]
    call append_str
    mov  eax, [summonProof]
    call append_u64
    lea  rsi, [strWeather]
    call append_str
    mov  eax, [weatherProof]
    call append_u64
    lea  rsi, [strSkeleton]
    call append_str
    mov  eax, [skeletonProof]
    call append_u64
    lea  rsi, [strGiveAll]
    call append_str
    mov  eax, [giveallProof]
    call append_u64
    lea  rsi, [strFill]
    call append_str
    mov  eax, [fillProof]
    call append_u64
    lea  rsi, [strQol]
    call append_str
    mov  eax, [qolProof]
    call append_u64
    lea  rsi, [strSpider]
    call append_str
    mov  eax, [spiderProof]
    call append_u64
    lea  rsi, [strRepair]
    call append_str
    mov  eax, [repairProof]
    call append_u64
    lea  rsi, [strChicken]
    call append_str
    mov  eax, [chickenProof]
    call append_u64
    lea  rsi, [strNatChick]
    call append_str
    mov  eax, [natChickProof]
    call append_u64
    lea  rsi, [strHotkeys]
    call append_str
    mov  eax, [hotkeysProof]
    call append_u64
    lea  rsi, [strDropStack]
    call append_str
    mov  eax, [dropStackProof]
    call append_u64
    lea  rsi, [strTimeName]
    call append_str
    mov  eax, [timeNameProof]
    call append_u64
    lea  rsi, [strPickBlock]
    call append_str
    mov  eax, [pickBlockProof]
    call append_u64
    lea  rsi, [strChatHist]
    call append_str
    mov  eax, [chatHistProof]
    call append_u64
    lea  rsi, [strTprel]
    call append_str
    mov  eax, [tprelProof]
    call append_u64
    lea  rsi, [strLen]
    call append_str
    mov  rax, rdi
    lea  rcx, [logbuf]
    sub  rax, rcx
    call append_u64
    mov  rax, rdi
    lea  rcx, [logbuf]
    sub  rax, rcx
    mov  [logLen], rax

    ; ---- write log
    ; ---- a listening server writes its own log: two instances sharing
    ;      m0.log would overwrite each other and hide the evidence
    lea  rcx, [szLogPath]
    cmp  dword [netIsServer], 0
    je   .logpath_ok
    lea  rcx, [szLogSrvPath]
.logpath_ok:
    lea  rdx, [logbuf]
    mov  r8, [logLen]
    call file_write

    ; ---- dump raw RGBA
    lea  rcx, [szDumpPath]
    lea  rdx, [pixbuf]
    mov  r8d, READ_W*READ_H*4
    call file_write

    ; ---- teardown
    xor  ecx, ecx
    xor  edx, edx
    WINAPI wglMakeCurrent
    mov  rcx, r15
    WINAPI wglDeleteContext
    mov  rcx, [rsp+0x60]
    mov  rdx, r14
    WINAPI ReleaseDC
    mov  rcx, [rsp+0x60]
    WINAPI DestroyWindow
    mov  ecx, [runFail]             ; 1 when a playtest probe reported failure
    WINAPI ExitProcess

.fail:
    mov  ecx, 2
    WINAPI ExitProcess
.noimports:
    mov  ecx, 3
    WINAPI ExitProcess

; ---------------------------------------------------------------------------
; photo_cow_acquire - M122 shared by the "cows", "hit" and "flee" photos.
;   EAX = index of the first type-2 cow in mob[0..mobCount), or -1 when there
;   is no cow and the herd is already at mobMax. If there is no cow but the
;   herd has room, append a fresh calm cow at mobCount and grow mobCount.
;   Callers decide the full-herd policy: "cows" turns slot 0 into a cow,
;   while "hit"/"flee" leave demoCowIdx=-1 and skip the shot.
;   No calls, no stack, volatile registers only (EAX/ECX/EDX).
; ---------------------------------------------------------------------------
photo_cow_acquire:
    xor  ecx, ecx
.find:
    cmp  ecx, [mobCount]
    jge  .append
    lea  rdx, [mobType]
    cmp  dword [rdx + rcx*4], 2
    je   .found
    inc  ecx
    jmp  .find
.append:
    mov  ecx, [mobCount]
    cmp  ecx, [mobMax]
    jge  .none
    lea  rdx, [mobDetour]           ; M52 review: fresh append has no detour
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobDetourSide]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobType]
    mov  dword [rdx + rcx*4], 2
    lea  rdx, [mobHp]
    mov  dword [rdx + rcx*4], 3
    lea  rdx, [mobTimer]
    mov  dword [rdx + rcx*4], 0x3F000000
    lea  rdx, [mobMoving]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobLegPhase]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobFlee]             ; M101: a freshly appended cow is calm
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobFuse]             ; M123: no stale creeper fuse in a reused slot
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobShootCd]          ; M128: fresh append has no stale cooldown
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobSpiderCd]         ; M133: fresh append starts timers clear
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobSpiderLeap]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobSpiderBiteCd]
    mov  dword [rdx + rcx*4], 0
    inc  dword [mobCount]
.found:
    mov  eax, ecx
    ret
.none:
    mov  eax, -1
    ret

; ---------------------------------------------------------------------------
; photo_creeper_acquire - M123: EAX = index of the first type-4 creeper in
;   mob[0..mobCount). With no creeper and a free slot, appends a fully
;   initialized calm creeper at mobCount and grows mobCount. With a full herd
;   of non-creepers it turns slot 0 into a clean creeper so the photo always
;   shows one (photo mode never saves). No calls, no stack, volatile regs only.
; ---------------------------------------------------------------------------
photo_creeper_acquire:
    xor  ecx, ecx
.pca_find:
    cmp  ecx, [mobCount]
    jge  .pca_append
    lea  rdx, [mobType]
    cmp  dword [rdx + rcx*4], 4
    je   .pca_found
    inc  ecx
    jmp  .pca_find
.pca_append:
    mov  ecx, [mobCount]
    cmp  ecx, [mobMax]
    jl   .pca_grow
    xor  ecx, ecx                   ; full: reuse slot 0
    jmp  .pca_make
.pca_grow:
    inc  dword [mobCount]
.pca_make:
    lea  rdx, [mobDetour]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobDetourSide]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobType]
    mov  dword [rdx + rcx*4], 4
    lea  rdx, [mobHp]
    mov  dword [rdx + rcx*4], 3
    lea  rdx, [mobTimer]
    mov  dword [rdx + rcx*4], 0x3F000000
    lea  rdx, [mobMoving]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobLegPhase]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobFlee]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobFuse]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobShootCd]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobSpiderCd]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobSpiderLeap]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobSpiderBiteCd]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobX]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobY]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobZ]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobYaw]
    mov  dword [rdx + rcx*4], 0
.pca_found:
    mov  eax, ecx
    ret

; ---------------------------------------------------------------------------
; photo_skeleton_acquire - M128: EAX = first type-5 skeleton in the herd, else
;   append a fresh calm one at mobCount (or reuse slot 0 when full, since photo
;   mode never saves).  No calls, no stack, volatile registers only.
; ---------------------------------------------------------------------------
photo_skeleton_acquire:
    xor  ecx, ecx
.psa_find:
    cmp  ecx, [mobCount]
    jge  .psa_append
    lea  rdx, [mobType]
    cmp  dword [rdx + rcx*4], 5
    je   .psa_found
    inc  ecx
    jmp  .psa_find
.psa_append:
    mov  ecx, [mobCount]
    cmp  ecx, [mobMax]
    jl   .psa_grow
    xor  ecx, ecx
    jmp  .psa_make
.psa_grow:
    inc  dword [mobCount]
.psa_make:
    lea  rdx, [mobDetour]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobDetourSide]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobType]
    mov  dword [rdx + rcx*4], 5
    lea  rdx, [mobHp]
    mov  dword [rdx + rcx*4], 3
    lea  rdx, [mobTimer]
    mov  dword [rdx + rcx*4], 0x3F000000
    lea  rdx, [mobMoving]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobLegPhase]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobFlee]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobFuse]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobShootCd]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobSpiderCd]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobSpiderLeap]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobSpiderBiteCd]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobX]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobY]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobZ]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobYaw]
    mov  dword [rdx + rcx*4], 0
.psa_found:
    mov  eax, ecx
    ret

; ---------------------------------------------------------------------------
; photo_spider_acquire - M133: EAX = first type-6 spider in the herd, else
;   append a fresh calm one at mobCount (or reuse slot 0 when full, since photo
;   mode never saves).  No calls, no stack, volatile registers only.
; ---------------------------------------------------------------------------
photo_spider_acquire:
    xor  ecx, ecx
.psp_find:
    cmp  ecx, [mobCount]
    jge  .psp_append
    lea  rdx, [mobType]
    cmp  dword [rdx + rcx*4], 6
    je   .psp_found
    inc  ecx
    jmp  .psp_find
.psp_append:
    mov  ecx, [mobCount]
    cmp  ecx, [mobMax]
    jl   .psp_grow
    xor  ecx, ecx
    jmp  .psp_make
.psp_grow:
    inc  dword [mobCount]
.psp_make:
    lea  rdx, [mobDetour]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobDetourSide]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobType]
    mov  dword [rdx + rcx*4], 6
    lea  rdx, [mobHp]
    mov  dword [rdx + rcx*4], 3
    lea  rdx, [mobTimer]
    mov  dword [rdx + rcx*4], 0x3F000000
    lea  rdx, [mobMoving]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobLegPhase]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobFlee]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobFuse]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobShootCd]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobSpiderCd]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobSpiderLeap]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobSpiderBiteCd]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobX]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobY]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobZ]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobYaw]
    mov  dword [rdx + rcx*4], 0
.psp_found:
    mov  eax, ecx
    ret

; ---------------------------------------------------------------------------
; photo_chicken_acquire - M136: EAX = first type-7 chicken in the herd, else
;   append a fresh calm one at mobCount (or reuse slot 0 when full, since photo
;   mode never saves).  No calls, no stack, volatile registers only.
; ---------------------------------------------------------------------------
photo_chicken_acquire:
    xor  ecx, ecx
.pck_find:
    cmp  ecx, [mobCount]
    jge  .pck_append
    lea  rdx, [mobType]
    cmp  dword [rdx + rcx*4], 7
    je   .pck_found
    inc  ecx
    jmp  .pck_find
.pck_append:
    mov  ecx, [mobCount]
    cmp  ecx, [mobMax]
    jl   .pck_grow
    xor  ecx, ecx
    jmp  .pck_make
.pck_grow:
    inc  dword [mobCount]
.pck_make:
    lea  rdx, [mobDetour]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobDetourSide]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobType]
    mov  dword [rdx + rcx*4], 7
    lea  rdx, [mobHp]
    mov  dword [rdx + rcx*4], 3
    lea  rdx, [mobTimer]
    mov  dword [rdx + rcx*4], 0x3F000000
    lea  rdx, [mobMoving]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobLegPhase]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobFlee]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobFuse]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobShootCd]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobSpiderCd]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobSpiderLeap]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobSpiderBiteCd]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobX]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobY]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobZ]
    mov  dword [rdx + rcx*4], 0
    lea  rdx, [mobYaw]
    mov  dword [rdx + rcx*4], 0
.pck_found:
    mov  eax, ecx
    ret

; ---------------------------------------------------------------------------
; photo_forward - M122: demoFX = -sin(pYaw), demoFZ = -cos(pYaw).
;   Camera-relative photo placement shares this one direction calculation.
;   Calls sinf/cosf with 32 bytes of home space and RSP 16-byte aligned;
;   volatile registers only.
; ---------------------------------------------------------------------------
photo_forward:
    sub  rsp, 40                    ; home space + 8-byte call alignment
    movss xmm0, [pYaw]
    call sinf
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss [demoFX], xmm1
    movss xmm0, [pYaw]
    call cosf
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss [demoFZ], xmm1
    add  rsp, 40
    ret

; ---------------------------------------------------------------------------
; photo_place_cow - M122: place one mob relative to a photo anchor.
;   ECX = mob index, XMM0/1/2 = anchor X/Y/Z, XMM3 = signed distance along
;   the camera forward vector (negative = behind the anchor). Sets demoFX/FZ
;   via photo_forward and writes mobX/mobZ (anchor + forward*distance),
;   mobY = anchor Y, mobYaw = pYaw. "cows" anchors at the hit block's centre
;   with distance -1; "hit"/"flee" anchor at the player's feet with
;   hitCowDist. Uses stack locals with 32 bytes of home space for the call;
;   volatile registers only.
; ---------------------------------------------------------------------------
photo_place_cow:
    sub  rsp, 72                    ; entry rsp%16=8 -> aligned; home + 5 locals
    mov  [rsp+32], ecx              ; mob index
    movss [rsp+36], xmm0            ; anchor X
    movss [rsp+40], xmm1            ; anchor Y
    movss [rsp+44], xmm2            ; anchor Z
    movss [rsp+48], xmm3            ; signed distance along forward
    call photo_forward
    mov  eax, [rsp+32]
    movss xmm0, [rsp+36]
    movss xmm1, [demoFX]
    mulss xmm1, [rsp+48]
    addss xmm0, xmm1
    lea  rdx, [mobX]
    movss [rdx + rax*4], xmm0
    movss xmm0, [rsp+40]
    lea  rdx, [mobY]
    movss [rdx + rax*4], xmm0
    movss xmm0, [rsp+44]
    movss xmm1, [demoFZ]
    mulss xmm1, [rsp+48]
    addss xmm0, xmm1
    lea  rdx, [mobZ]
    movss [rdx + rax*4], xmm0
    movss xmm0, [pYaw]
    lea  rdx, [mobYaw]
    movss [rdx + rax*4], xmm0
    add  rsp, 72
    ret

; ---------------------------------------------------------------------------
; file_write: RCX = path, RDX = buffer, R8 = length -> EAX = 1 on success
; Resolves CreateFileA/WriteFile/CloseHandle on the spot (the import slots have
; proven unreliable late in the process lifetime).
; ---------------------------------------------------------------------------
file_write:
    push rbx
    push rbp
    push r12
    push r13
    sub  rsp, 40

    mov  r12, rcx                   ; path
    mov  r13, rdx                   ; buffer
    mov  rbp, r8                    ; length

    lea  rcx, [szKernel32]
    WINAPI LoadLibraryA
    mov  rbx, rax
    test rax, rax
    jz   .fail

    mov  rcx, rbx
    lea  rdx, [szCreateFileA]
    WINAPI GetProcAddress
    test rax, rax
    jz   .fail
    mov  [fpCreate], rax

    mov  rcx, rbx
    lea  rdx, [szWriteFileN]
    WINAPI GetProcAddress
    mov  [fpWrite], rax
    mov  rcx, rbx
    lea  rdx, [szCloseHandleN]
    WINAPI GetProcAddress
    mov  [fpClose], rax

    mov  rcx, r12
    mov  edx, GENERIC_WRITE
    xor  r8d, r8d
    xor  r9d, r9d
    sub  rsp, 64
    mov  qword [rsp+32], CREATE_ALWAYS
    mov  qword [rsp+40], FILE_ATTRIBUTE_NORMAL
    mov  qword [rsp+48], 0
    call qword [fpCreate]
    add  rsp, 64
    mov  rbx, rax
    cmp  rbx, -1
    je   .fail

    mov  rcx, rbx
    mov  rdx, r13
    mov  r8,  rbp
    lea  r9,  [written]
    sub  rsp, 48
    mov  qword [rsp+32], 0
    call qword [fpWrite]
    add  rsp, 48
    mov  r12d, eax

    mov  rcx, rbx
    call qword [fpClose]

    mov  eax, r12d
    jmp  .ret
.fail:
    xor  eax, eax
.ret:
    add  rsp, 40
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ===========================================================================
; M128 skeleton_probe - isolated closure probe for the type-5 Skeleton
;   (playtest frame 20, right after weather_probe).
;   Real paths:
;     A) /summon skeleton -> SUMMONED SKELETON, type 5, clean init, count +1
;     B) real pig_tick: skeleton fires one arrow (head -> torso, speed ~12),
;        2.0 s cooldown decrements on real dt and refills; 13-block chase at
;        1.3 through the shared movement path; no zombie bite
;     C) mob_arrow_tick hit -> real player_hurt(4): 20 -> 16, arrow removed,
;        second pass deals no extra damage
;     D) armour branch: armorHp=1 -> 0, damage 4 halves to 2 (20 -> 18),
;        TUNIC BROKEN toast, hurtFlash set
;     E) miss stays alive; life expiry removes; a solid block removes with no
;        damage (read-only world, no temporary blocks)
;     F) mob_drop_item(5)=0; non-lethal mob_damage does not set flee; lethal
;        mob_damage compacts slot 1 into slot 0 with every field including
;        mobFuse/mobShootCd and spawns no drop
;     G) natural night_spawn_tick successful sequence 1,1,4,1,5,4 and spawn
;        15 (divisible by both 3 and 5) chooses skeleton
;   Every section ANDs into skeletonProof; all paths flow to the single
;   .skp_restore tail.  Player, mob arrays/count/scalars, arrows, items,
;   inventory, chat, particles, timers/counters/RNG/weather are restored.
; ===========================================================================
%define SKP_PX 32
%define SKP_PY 36
%define SKP_PZ 40
%define SKP_PYAW 44
%define SKP_PPITCH 48
%define SKP_PVX 52
%define SKP_PVY 56
%define SKP_PVZ 60
%define SKP_PEYEX 64
%define SKP_PEYEY 68
%define SKP_PEYEZ 72
%define SKP_PONGROUND 76
%define SKP_PHEALTH 80
%define SKP_PDEATHS 84
%define SKP_PFALLSTART 88
%define SKP_INWATER 92
%define SKP_DELTAT 96
%define SKP_GRAVITYDT 100
%define SKP_ARMORHP 104
%define SKP_HURTFLASH 108
%define SKP_REGENT 112
%define SKP_TOASTT 116
%define SKP_TOASTSTR 120
%define SKP_MOBCOUNT 128
%define SKP_CURMOBIDX 132
%define SKP_CHATCOUNT 136
%define SKP_CHATHOLD 140
%define SKP_CHATLEN 144
%define SKP_CHATOPEN 148
%define SKP_CHATPREV 152
%define SKP_SELSLOT 156
%define SKP_SELBLOCK 160
%define SKP_TMP0 164
%define SKP_TMP1 168
%define SKP_TMP2 172
%define SKP_TMP3 176
%define SKP_TMP4 180
%define SKP_TMP5 184
%define SKP_TMP6 188
%define SKP_MOBHITS 192
%define SKP_MOBKILLED 196
%define SKP_MOBHURT 200
%define SKP_SFXPLAYS 204
%define SKP_MOBSTEPUPS 208
%define SKP_MOBDETOURS 212
%define SKP_MOBGROANS 216
%define SKP_ZOMBIETICKS 220
%define SKP_RANDSEED 224
%define SKP_SHEEPRAND 228
%define SKP_SAVEDRAND 232
%define SKP_NIGHTRNG 236
%define SKP_NIGHTT 240
%define SKP_DAYFACTOR 244
%define SKP_SPAWNSEQ 248
%define SKP_BURNT 252
%define SKP_ITEMPICKED 256
%define SKP_ITEMSPAWNED 260
%define SKP_DAYTIME 264
%define SKP_WEATHERFORCE 268
%define SKP_RAINON 272
%define SKP_RAINT 276
%define SKP_RAINFADE 280
%define SKP_LIGHTNING 284
%define SKP_RAINFREEZE 288
%define SKP_SNOWON 292
%define SKP_SNOWT 296
%define SKP_SNOWFADE 300
%define SKP_BITECD 304
%define SKP_GROANCD 308
%define SKP_HERDMOVED 312
%define SKP_PIGMOVED 316
%define SKP_SCRIPTMODE 320
%define SKP_MUTED 324
%define SKP_PIG_BASE 384
%define SKP_MOB_BASE 448
%define SKP_ARROW_BASE 1344
%define SKP_ITEM_BASE 1856
%define SKP_INV_BASE 2368
%define SKP_CHATLINES 2448
%define SKP_CHATBUF 2736
%define SKP_CMDTOK 2808
%define SKP_PART_BASE 2832
%define SKP_PARTNEXT 4944
%define SKP_PSPD 4948
%define SKP_FRAME 4968

skeleton_arrows_save:
    cld
    lea  rsi, [arrowX]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [arrowY]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [arrowZ]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [arrowVX]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [arrowVY]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [arrowVZ]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [arrowLife]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [arrowActive]
    mov  ecx, 64
    rep  movsb
    ret

skeleton_arrows_restore:
    cld
    lea  rdi, [arrowX]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [arrowY]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [arrowZ]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [arrowVX]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [arrowVY]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [arrowVZ]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [arrowLife]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [arrowActive]
    mov  ecx, 64
    rep  movsb
    ret

skp_arrow_count:
    xor  eax, eax
    xor  edx, edx
    lea  rcx, [arrowActive]
.sac_loop:
    cmp  edx, 16
    jge  .sac_done
    cmp  dword [rcx + rdx*4], 0
    je   .sac_next
    inc  eax
.sac_next:
    inc  edx
    jmp  .sac_loop
.sac_done:
    ret

; skp_make_skeleton - ECX=slot, XMM0/1/2=x/y/z, XMM3=shoot cooldown. Leaf.
skp_make_skeleton:
    lea  rax, [mobX]
    movss [rax + rcx*4], xmm0
    lea  rax, [mobY]
    movss [rax + rcx*4], xmm1
    lea  rax, [mobZ]
    movss [rax + rcx*4], xmm2
    lea  rax, [mobYaw]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobTimer]
    mov  dword [rax + rcx*4], 0x3F000000
    lea  rax, [mobMoving]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobLegPhase]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobType]
    mov  dword [rax + rcx*4], 5
    lea  rax, [mobHp]
    mov  dword [rax + rcx*4], 3
    lea  rax, [mobFlee]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobFuse]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobShootCd]
    movss [rax + rcx*4], xmm3
    lea  rax, [mobDetour]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobDetourSide]
    mov  dword [rax + rcx*4], 0
    ret

; skp_set_arrow - ECX=slot, XMM0..6 = x,y,z,vx,vy,vz,life. Leaf.
skp_set_arrow:
    lea  rax, [arrowX]
    movss [rax + rcx*4], xmm0
    lea  rax, [arrowY]
    movss [rax + rcx*4], xmm1
    lea  rax, [arrowZ]
    movss [rax + rcx*4], xmm2
    lea  rax, [arrowVX]
    movss [rax + rcx*4], xmm3
    lea  rax, [arrowVY]
    movss [rax + rcx*4], xmm4
    lea  rax, [arrowVZ]
    movss [rax + rcx*4], xmm5
    lea  rax, [arrowLife]
    movss [rax + rcx*4], xmm6
    lea  rax, [arrowActive]
    mov  dword [rax + rcx*4], 1
    ret

skeleton_probe:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, SKP_FRAME             ; 6 pushes (8) + 4968 (8) -> rsp 0 mod 16
    cld
    mov  dword [skeletonProof], 1
    ; ---- player state snapshot
    mov  eax, [pX]
    mov  [rsp+SKP_PX], eax
    mov  eax, [pY]
    mov  [rsp+SKP_PY], eax
    mov  eax, [pZ]
    mov  [rsp+SKP_PZ], eax
    mov  eax, [pYaw]
    mov  [rsp+SKP_PYAW], eax
    mov  eax, [pPitch]
    mov  [rsp+SKP_PPITCH], eax
    mov  eax, [pVX]
    mov  [rsp+SKP_PVX], eax
    mov  eax, [pVY]
    mov  [rsp+SKP_PVY], eax
    mov  eax, [pVZ]
    mov  [rsp+SKP_PVZ], eax
    mov  eax, [pEyeX]
    mov  [rsp+SKP_PEYEX], eax
    mov  eax, [pEyeY]
    mov  [rsp+SKP_PEYEY], eax
    mov  eax, [pEyeZ]
    mov  [rsp+SKP_PEYEZ], eax
    mov  eax, [pOnGround]
    mov  [rsp+SKP_PONGROUND], eax
    mov  eax, [pHealth]
    mov  [rsp+SKP_PHEALTH], eax
    mov  eax, [pDeaths]
    mov  [rsp+SKP_PDEATHS], eax
    mov  eax, [pFallStart]
    mov  [rsp+SKP_PFALLSTART], eax
    mov  eax, [inWater]
    mov  [rsp+SKP_INWATER], eax
    mov  eax, [deltaT]
    mov  [rsp+SKP_DELTAT], eax
    mov  eax, [gravityDt]
    mov  [rsp+SKP_GRAVITYDT], eax
    mov  eax, [armorHp]
    mov  [rsp+SKP_ARMORHP], eax
    mov  eax, [hurtFlash]
    mov  [rsp+SKP_HURTFLASH], eax
    mov  eax, [regenT]
    mov  [rsp+SKP_REGENT], eax
    mov  eax, [toastT]
    mov  [rsp+SKP_TOASTT], eax
    mov  rax, [toastStr]
    mov  [rsp+SKP_TOASTSTR], rax
    ; ---- misc state
    mov  eax, [mobCount]
    mov  [rsp+SKP_MOBCOUNT], eax
    mov  eax, [curMobIdx]
    mov  [rsp+SKP_CURMOBIDX], eax
    mov  eax, [chatCount]
    mov  [rsp+SKP_CHATCOUNT], eax
    mov  eax, [chatHold]
    mov  [rsp+SKP_CHATHOLD], eax
    mov  eax, [chatLen]
    mov  [rsp+SKP_CHATLEN], eax
    mov  eax, [chatOpen]
    mov  [rsp+SKP_CHATOPEN], eax
    mov  eax, [chatPrev]
    mov  [rsp+SKP_CHATPREV], eax
    mov  eax, [selSlot]
    mov  [rsp+SKP_SELSLOT], eax
    mov  eax, [selBlock]
    mov  [rsp+SKP_SELBLOCK], eax
    ; ---- counters, ticks, RNG, weather
    mov  eax, [mobHits]
    mov  [rsp+SKP_MOBHITS], eax
    mov  eax, [mobKilled]
    mov  [rsp+SKP_MOBKILLED], eax
    mov  eax, [mobHurt]
    mov  [rsp+SKP_MOBHURT], eax
    mov  eax, [sfxPlays]
    mov  [rsp+SKP_SFXPLAYS], eax
    mov  eax, [mobStepUps]
    mov  [rsp+SKP_MOBSTEPUPS], eax
    mov  eax, [mobDetours]
    mov  [rsp+SKP_MOBDETOURS], eax
    mov  eax, [mobGroans]
    mov  [rsp+SKP_MOBGROANS], eax
    mov  eax, [zombieTicks]
    mov  [rsp+SKP_ZOMBIETICKS], eax
    mov  eax, [randSeed]
    mov  [rsp+SKP_RANDSEED], eax
    mov  eax, [sheepRandSeed]
    mov  [rsp+SKP_SHEEPRAND], eax
    mov  eax, [savedRand]
    mov  [rsp+SKP_SAVEDRAND], eax
    mov  eax, [nightRng]
    mov  [rsp+SKP_NIGHTRNG], eax
    mov  eax, [nightT]
    mov  [rsp+SKP_NIGHTT], eax
    mov  eax, [dayFactor]
    mov  [rsp+SKP_DAYFACTOR], eax
    mov  eax, [creeperSpawnSeq]
    mov  [rsp+SKP_SPAWNSEQ], eax
    mov  eax, [burnT]
    mov  [rsp+SKP_BURNT], eax
    mov  eax, [itemPicked]
    mov  [rsp+SKP_ITEMPICKED], eax
    mov  eax, [itemSpawned]
    mov  [rsp+SKP_ITEMSPAWNED], eax
    mov  eax, [dayTime]
    mov  [rsp+SKP_DAYTIME], eax
    mov  eax, [weatherForce]
    mov  [rsp+SKP_WEATHERFORCE], eax
    mov  eax, [rainOn]
    mov  [rsp+SKP_RAINON], eax
    mov  eax, [rainT]
    mov  [rsp+SKP_RAINT], eax
    mov  eax, [rainFade]
    mov  [rsp+SKP_RAINFADE], eax
    mov  eax, [lightning]
    mov  [rsp+SKP_LIGHTNING], eax
    mov  eax, [rainFreeze]
    mov  [rsp+SKP_RAINFREEZE], eax
    mov  eax, [snowOn]
    mov  [rsp+SKP_SNOWON], eax
    mov  eax, [snowT]
    mov  [rsp+SKP_SNOWT], eax
    mov  eax, [snowFade]
    mov  [rsp+SKP_SNOWFADE], eax
    mov  eax, [biteCd]
    mov  [rsp+SKP_BITECD], eax
    mov  eax, [groanCd]
    mov  [rsp+SKP_GROANCD], eax
    mov  eax, [herdMoved]
    mov  [rsp+SKP_HERDMOVED], eax
    mov  eax, [pigMoved]
    mov  [rsp+SKP_PIGMOVED], eax
    mov  eax, [scriptMode]
    mov  [rsp+SKP_SCRIPTMODE], eax
    mov  eax, [muted]
    mov  [rsp+SKP_MUTED], eax
    ; ---- pig scalars
    mov  eax, [pigX]
    mov  [rsp+SKP_PIG_BASE+0], eax
    mov  eax, [pigY]
    mov  [rsp+SKP_PIG_BASE+4], eax
    mov  eax, [pigZ]
    mov  [rsp+SKP_PIG_BASE+8], eax
    mov  eax, [pigYaw]
    mov  [rsp+SKP_PIG_BASE+12], eax
    mov  eax, [pigTimer]
    mov  [rsp+SKP_PIG_BASE+16], eax
    mov  eax, [pigMoving]
    mov  [rsp+SKP_PIG_BASE+20], eax
    mov  eax, [pigLegPhase]
    mov  [rsp+SKP_PIG_BASE+24], eax
    mov  eax, [pigType]
    mov  [rsp+SKP_PIG_BASE+28], eax
    mov  eax, [pigHp]
    mov  [rsp+SKP_PIG_BASE+32], eax
    mov  eax, [pigFlee]
    mov  [rsp+SKP_PIG_BASE+36], eax
    mov  eax, [pigFuse]
    mov  [rsp+SKP_PIG_BASE+40], eax
    mov  eax, [pigShootCd]
    mov  [rsp+SKP_PIG_BASE+44], eax
    mov  eax, [pigSpeedNow]
    mov  [rsp+SKP_PIG_BASE+48], eax
    ; ---- mob / arrow / item / inventory / chat / particles snapshots
    lea  rdi, [rsp+SKP_MOB_BASE]
    call summon_mobs_save
    lea  rdi, [rsp+SKP_ARROW_BASE]
    call skeleton_arrows_save
    lea  rdi, [rsp+SKP_ITEM_BASE]
    call summon_items_save
    lea  rdi, [rsp+SKP_INV_BASE]
    lea  rsi, [hotbar]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [hotbarCount]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [hotbarDur]
    mov  ecx, 6
    rep  movsd
    mov  eax, [selSlot]
    mov  [rdi], eax
    add  rdi, 4
    mov  eax, [selBlock]
    mov  [rdi], eax
    lea  rsi, [chatLines]
    lea  rdi, [rsp+SKP_CHATLINES]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [chatBuf]
    lea  rdi, [rsp+SKP_CHATBUF]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [cmdTok]
    lea  rdi, [rsp+SKP_CMDTOK]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rel pArr]
    lea  rdi, [rsp+SKP_PART_BASE]
    mov  ecx, 48*44
    rep  movsb
    mov  eax, [partNext]
    mov  [rsp+SKP_PARTNEXT], eax
    mov  eax, [pSpd]
    mov  [rsp+SKP_PSPD], eax

    ; ================= A) /summon skeleton through chat_exec ==============
    mov  dword [mobCount], 0
    mov  dword [curMobIdx], 0
    mov  eax, [chatCount]
    mov  [rsp+SKP_TMP0], eax
    lea  rcx, [skpCmdSummonSkeleton]
    call chat_exec
    mov  ebx, 1
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, [rsp+SKP_TMP0]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    call summon_last_line_ptr
    mov  rcx, rax
    lea  rdx, [skpReplySkeleton]
    call summon_streq
    and  ebx, eax
    cmp  dword [mobCount], 1
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [curMobIdx], 0
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobType]
    cmp  dword [rax], 5
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobHp]
    cmp  dword [rax], 3
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobTimer]
    cmp  dword [rax], 0x3F000000
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobMoving]
    cmp  dword [rax], 0
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobLegPhase]
    cmp  dword [rax], 0
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobFlee]
    cmp  dword [rax], 0
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobFuse]
    cmp  dword [rax], 0
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobShootCd]
    cmp  dword [rax], 0
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobDetour]
    cmp  dword [rax], 0
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobDetourSide]
    cmp  dword [rax], 0
    sete al
    movzx eax, al
    and  ebx, eax
    xor  ecx, ecx
    call summon_probe_slot_safe
    and  ebx, eax
    and  [skeletonProof], ebx

    ; ================= B) real pig_tick skeleton AI ========================
    movss xmm0, [skpX40]
    movss [pX], xmm0
    movss xmm0, [skpZ40]
    movss [pZ], xmm0
    ; ---- stand both on the natural ground of the skeleton's firing column
    ;      (x=45,z=40), so later cooldown ticks do not fall out of the vertical
    ;      firing band; read-only world scan.
    mov  r12d, 54
.skp_bshoot_scan:
    cmp  r12d, 2
    jl   .skp_bshoot_noground
    mov  ecx, 45
    mov  edx, r12d
    mov  r8d, 40
    call world_get_block
    test eax, eax
    jz   .skp_bshoot_next
    lea  rdx, [blockDef]            ; leaves (id 6) are non-solid: keep scanning
    movzx eax, byte [rdx + rax*4]
    test eax, eax
    jnz  .skp_bshoot_ground
.skp_bshoot_next:
    dec  r12d
    jmp  .skp_bshoot_scan
.skp_bshoot_ground:
    inc  r12d                       ; feet on the solid block top
    cvtsi2ss xmm0, r12d
    movss [pY], xmm0
    jmp  .skp_bshoot_havey
.skp_bshoot_noground:
    movss xmm0, [skpY26]
    movss [pY], xmm0
.skp_bshoot_havey:
    mov  dword [pYaw], 0
    mov  dword [pHealth], 20
    mov  dword [armorHp], 0
    mov  dword [hurtFlash], 0
    call mob_arrow_clear
    mov  dword [mobCount], 1
    mov  dword [curMobIdx], 0
    movss xmm0, [pX]
    addss xmm0, [skpFive]
    movss xmm1, [pY]
    movss xmm2, [pZ]
    xorps xmm3, xmm3
    xor  ecx, ecx
    call skp_make_skeleton
    movss xmm0, [skpDt]
    call pig_tick
    mov  ebx, 1
    call skp_arrow_count
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [arrowActive]
    cmp  dword [rax], 1
    sete al
    movzx eax, al
    and  ebx, eax
    ; origin = skeleton head (pX+5, pY+1.72, pZ)
    movss xmm0, [pX]
    addss xmm0, [skpFive]
    lea  rax, [arrowX]
    subss xmm0, [rax]
    andps xmm0, [absMask]
    comiss xmm0, [skpEps]
    setbe al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [pY]
    addss xmm0, [skpHeadAimY]
    lea  rax, [arrowY]
    subss xmm0, [rax]
    andps xmm0, [absMask]
    comiss xmm0, [skpEps]
    setbe al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [pZ]
    lea  rax, [arrowZ]
    subss xmm0, [rax]
    andps xmm0, [absMask]
    comiss xmm0, [skpEps]
    setbe al
    movzx eax, al
    and  ebx, eax
    ; direction: strongly toward player (-x), slightly down, level z
    movss xmm0, [arrowVX]
    comiss xmm0, [skpVxThresh]
    setb al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [arrowVY]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    setb al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [arrowVZ]
    andps xmm0, [absMask]
    comiss xmm0, [skpVzAbs]
    setbe al
    movzx eax, al
    and  ebx, eax
    ; speed squared in [143, 145] (12 blocks/s)
    movss xmm0, [arrowVX]
    mulss xmm0, xmm0
    movss xmm1, [arrowVY]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    movss xmm1, [arrowVZ]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    comiss xmm0, [skpSpeedLo2]
    setae al
    movzx eax, al
    and  ebx, eax
    comiss xmm0, [skpSpeedHi2]
    setbe al
    movzx eax, al
    and  ebx, eax
    ; shot cooldown reset to 2.0 s
    movss xmm0, [mobShootCd]
    subss xmm0, [skpTwo]
    andps xmm0, [absMask]
    comiss xmm0, [skpEps]
    setbe al
    movzx eax, al
    and  ebx, eax
    and  [skeletonProof], ebx

    ; ---- cooldown decrements by real dt (0.5 s), no second arrow yet
    movss xmm0, [skpHalf]
    call pig_tick
    mov  ebx, 1
    call skp_arrow_count
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [mobShootCd]
    subss xmm0, [skpOnePointFive]
    andps xmm0, [absMask]
    comiss xmm0, [skpEps]
    setbe al
    movzx eax, al
    and  ebx, eax
    and  [skeletonProof], ebx

    ; ---- enough real dt elapses (1.6 s) -> cooldown fires a second arrow
    movss xmm0, [skpDtRefill]
    call pig_tick
    mov  ebx, 1
    call skp_arrow_count
    cmp  eax, 2
    sete al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [mobShootCd]
    subss xmm0, [skpTwo]
    andps xmm0, [absMask]
    comiss xmm0, [skpEps]
    setbe al
    movzx eax, al
    and  ebx, eax
    and  [skeletonProof], ebx

    ; ---- 12.01..<=14 blocks: real chase at 1.3, no arrow while out of range
    call mob_arrow_clear
    movss xmm0, [pX]
    addss xmm0, [skpChaseDX]
    movss [rsp+SKP_TMP0], xmm0      ; skeleton x
    mov  r12d, 54
.skp_chase_scan:
    cmp  r12d, 2
    jl   .skp_chase_fail
    mov  ecx, 52
    mov  edx, r12d
    mov  r8d, 40
    call world_get_block
    test eax, eax
    jz   .skp_chase_next
    lea  rdx, [blockDef]
    movzx eax, byte [rdx + rax*4]
    test eax, eax
    jnz  .skp_chase_ground
.skp_chase_next:
    dec  r12d
    jmp  .skp_chase_scan
.skp_chase_ground:
    inc  r12d                       ; feet on the solid block top
    cvtsi2ss xmm1, r12d
    movss xmm0, [rsp+SKP_TMP0]
    movss xmm2, [pZ]
    xorps xmm3, xmm3
    mov  dword [mobCount], 1
    mov  dword [curMobIdx], 0
    xor  ecx, ecx
    call skp_make_skeleton
    movss xmm0, [skpDt]
    call pig_tick
    mov  ebx, 1
    call skp_arrow_count
    test eax, eax
    sete al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [rsp+SKP_TMP0]
    subss xmm0, [mobX]
    comiss xmm0, [skpMoveLo]
    seta al
    movzx eax, al
    and  ebx, eax
    comiss xmm0, [skpMoveHi]
    setb al
    movzx eax, al
    and  ebx, eax
    cmp  dword [mobMoving], 1
    sete al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [pigSpeedNow]
    subss xmm0, [skpOnePointThree]
    andps xmm0, [absMask]
    comiss xmm0, [skpEps]
    setbe al
    movzx eax, al
    and  ebx, eax
    jmp  .skp_chase_done
.skp_chase_fail:
    xor  ebx, ebx
.skp_chase_done:
    and  [skeletonProof], ebx

    ; ---- type 5 never bites at touching distance (shoot cd still cooling)
    call mob_arrow_clear
    movss xmm0, [pX]
    addss xmm0, [skpHalf]
    movss xmm1, [pY]
    movss xmm2, [pZ]
    movss xmm3, [skpTwo]
    mov  dword [mobCount], 1
    mov  dword [curMobIdx], 0
    mov  dword [pHealth], 20
    mov  dword [armorHp], 0
    xor  ecx, ecx
    call skp_make_skeleton
    movss xmm0, [skpDt]
    call pig_tick
    mov  ebx, 1
    cmp  dword [pHealth], 20
    sete al
    movzx eax, al
    and  ebx, eax
    call skp_arrow_count
    test eax, eax
    sete al
    movzx eax, al
    and  ebx, eax
    and  [skeletonProof], ebx

; ---------------------------------------------------------------------------
    ; ================= C) arrow hits player -> real player_hurt(4) =========
    call mob_arrow_clear
    mov  dword [mobCount], 0
    movss xmm0, [skpX40]
    movss [pX], xmm0
    movss xmm0, [skpY26]
    movss [pY], xmm0
    movss xmm0, [skpZ40]
    movss [pZ], xmm0
    mov  dword [pHealth], 20
    mov  dword [armorHp], 0
    mov  dword [hurtFlash], 0
    mov  dword [regenT], 0x3F800000
    mov  dword [toastT], 0
    mov  qword [toastStr], 0
    xor  ecx, ecx
    movss xmm0, [pX]
    addss xmm0, [skpOnePointTwo]
    movss xmm1, [pY]
    addss xmm1, [skpTorsoY]
    movss xmm2, [pZ]
    movss xmm3, [skpNegTwelve]
    xorps xmm4, xmm4
    xorps xmm5, xmm5
    movss xmm6, [skpLife3]
    call skp_set_arrow
    mov  r12d, 5
.skp_c_hit_ticks:
    movss xmm0, [skpDt]
    call mob_arrow_tick
    dec  r12d
    jnz  .skp_c_hit_ticks
    mov  ebx, 1
    cmp  dword [pHealth], 16
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [armorHp], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [hurtFlash], 0x3F800000
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [regenT], 0
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [pDeaths]
    cmp  eax, [rsp+SKP_PDEATHS]
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [arrowActive]
    cmp  dword [rdx], 0
    sete al
    movzx eax, al
    and  ebx, eax
    call skp_arrow_count
    test eax, eax
    sete al
    movzx eax, al
    and  ebx, eax
    ; ---- arrow already removed: more ticks must not hurt again
    mov  r12d, 5
.skp_c_again:
    movss xmm0, [skpDt]
    call mob_arrow_tick
    dec  r12d
    jnz  .skp_c_again
    cmp  dword [pHealth], 16
    sete al
    movzx eax, al
    and  ebx, eax
    and  [skeletonProof], ebx

    ; ================= D) armour branch: armorHp 1 -> 0, 20 -> 18 ==========
    call mob_arrow_clear
    mov  dword [pHealth], 20
    mov  dword [armorHp], 1
    mov  dword [hurtFlash], 0
    mov  dword [regenT], 0x3F000000
    mov  dword [toastT], 0
    mov  qword [toastStr], 0
    xor  ecx, ecx
    movss xmm0, [pX]
    addss xmm0, [skpOnePointTwo]
    movss xmm1, [pY]
    addss xmm1, [skpTorsoY]
    movss xmm2, [pZ]
    movss xmm3, [skpNegTwelve]
    xorps xmm4, xmm4
    xorps xmm5, xmm5
    movss xmm6, [skpLife3]
    call skp_set_arrow
    mov  r12d, 5
.skp_d_hit_ticks:
    movss xmm0, [skpDt]
    call mob_arrow_tick
    dec  r12d
    jnz  .skp_d_hit_ticks
    mov  ebx, 1
    cmp  dword [armorHp], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [pHealth], 18
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [hurtFlash], 0x3F800000
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [regenT], 0
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [toastT]
    test eax, eax
    setg al
    movzx eax, al
    and  ebx, eax
    mov  rax, [toastStr]
    lea  rdx, [szBrokenMsg]
    cmp  rax, rdx
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [arrowActive]
    cmp  dword [rdx], 0
    sete al
    movzx eax, al
    and  ebx, eax
    mov  r12d, 5
.skp_d_again:
    movss xmm0, [skpDt]
    call mob_arrow_tick
    dec  r12d
    jnz  .skp_d_again
    cmp  dword [pHealth], 18
    sete al
    movzx eax, al
    and  ebx, eax
    and  [skeletonProof], ebx

    ; ================= E) miss / lifetime expiry / solid block =============
    ; ---- E1: a level miss keeps flying and does no damage
    call mob_arrow_clear
    movss xmm0, [skpX40]
    movss [pX], xmm0
    movss xmm0, [skpY26]
    movss [pY], xmm0
    movss xmm0, [skpZ40]
    movss [pZ], xmm0
    mov  dword [pHealth], 20
    mov  dword [armorHp], 0
    xor  ecx, ecx
    movss xmm0, [pX]
    addss xmm0, [skpFive]
    movss xmm1, [pY]
    addss xmm1, [skpTorsoY]
    movss xmm2, [pZ]
    movss xmm3, [skpPosTwelve]
    xorps xmm4, xmm4
    xorps xmm5, xmm5
    movss xmm6, [skpLife3]
    call skp_set_arrow
    movss xmm0, [skpDtTenth]
    call mob_arrow_tick
    mov  ebx, 1
    lea  rdx, [arrowActive]
    cmp  dword [rdx], 1
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [pHealth], 20
    sete al
    movzx eax, al
    and  ebx, eax
    call skp_arrow_count
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    and  [skeletonProof], ebx
    ; ---- E2: lifetime reaches zero -> removed, still no damage
    lea  rdx, [arrowLife]
    mov  eax, [skpLifeShort]
    mov  [rdx], eax
    movss xmm0, [skpDtTenth]
    call mob_arrow_tick
    mov  ebx, 1
    lea  rdx, [arrowActive]
    cmp  dword [rdx], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [pHealth], 20
    sete al
    movzx eax, al
    and  ebx, eax
    call skp_arrow_count
    test eax, eax
    sete al
    movzx eax, al
    and  ebx, eax
    and  [skeletonProof], ebx
    ; ---- E3: downward arrow into the natural ground at (40,40) -> removed
    call mob_arrow_clear
    movss xmm0, [skpX35]
    movss [pX], xmm0
    movss xmm0, [skpY26]
    movss [pY], xmm0
    movss xmm0, [skpX35]
    movss [pZ], xmm0
    mov  dword [pHealth], 20
    xor  ecx, ecx
    movss xmm0, [skpX40]
    movss xmm1, [skpY265]
    movss xmm2, [skpZ40]
    xorps xmm3, xmm3
    movss xmm4, [skpNegTwelve]
    xorps xmm5, xmm5
    movss xmm6, [skpLife3]
    call skp_set_arrow
    movss xmm0, [skpDtTenth]
    call mob_arrow_tick
    movss xmm0, [skpDtTenth]
    call mob_arrow_tick
    mov  ebx, 1
    lea  rdx, [arrowActive]
    cmp  dword [rdx], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [pHealth], 20
    sete al
    movzx eax, al
    and  ebx, eax
    call skp_arrow_count
    test eax, eax
    sete al
    movzx eax, al
    and  ebx, eax
    and  [skeletonProof], ebx

    ; ================= F) drops / no flee / lethal compaction ==============
    mov  ecx, 5
    call mob_drop_item
    mov  ebx, 1
    test eax, eax
    sete al
    movzx eax, al
    and  ebx, eax
    and  [skeletonProof], ebx

    ; ---- non-lethal mob_damage: survives and mobFlee stays 0
    call mob_arrow_clear
    mov  dword [mobCount], 1
    mov  dword [curMobIdx], 0
    movss xmm0, [skpX40]
    movss xmm1, [skpY26]
    movss xmm2, [skpZ40]
    xorps xmm3, xmm3
    xor  ecx, ecx
    call skp_make_skeleton
    mov  eax, [mobKilled]
    mov  [rsp+SKP_TMP0], eax
    xor  ecx, ecx
    call mob_damage
    mov  ebx, 1
    lea  rax, [mobHp]
    cmp  dword [rax], 0
    setg al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobFlee]
    mov  eax, [rax]
    test eax, eax
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [mobKilled]
    cmp  eax, [rsp+SKP_TMP0]
    sete al
    movzx eax, al
    and  ebx, eax
    and  [skeletonProof], ebx

    ; ---- lethal mob_damage on slot 0 skeleton: no drop, slot 1 compacts in
    xor  eax, eax
    xor  r12d, r12d
    lea  rdx, [itemT]
.skp_clear_items:
    cmp  r12d, 16
    jge  .skp_clear_items_done
    mov  [rdx + r12*4], eax
    inc  r12d
    jmp  .skp_clear_items
.skp_clear_items_done:
    mov  eax, [itemSpawned]
    mov  [rsp+SKP_TMP0], eax
    mov  eax, [mobKilled]
    mov  [rsp+SKP_TMP1], eax
    mov  dword [mobCount], 2
    mov  dword [curMobIdx], 0
    movss xmm0, [skpX40]
    movss xmm1, [skpY26]
    movss xmm2, [skpZ40]
    xorps xmm3, xmm3
    xor  ecx, ecx
    call skp_make_skeleton
    lea  rax, [mobHp]
    mov  dword [rax], 1
    ; ---- marker mob in slot 1, distinct in every field
    lea  rax, [mobX]
    mov  dword [rax+4], 0x41280000  ; 10.5
    lea  rax, [mobY]
    mov  dword [rax+4], 0x41400000  ; 12.0
    lea  rax, [mobZ]
    mov  dword [rax+4], 0x41680000  ; 14.5
    lea  rax, [mobYaw]
    mov  dword [rax+4], 0x3DCCCCCD  ; 0.1
    lea  rax, [mobTimer]
    mov  dword [rax+4], 0x3F000000  ; 0.5
    lea  rax, [mobMoving]
    mov  dword [rax+4], 1
    lea  rax, [mobLegPhase]
    mov  dword [rax+4], 0x3ECCCCCD  ; 0.4
    lea  rax, [mobType]
    mov  dword [rax+4], 2
    lea  rax, [mobHp]
    mov  dword [rax+4], 3
    lea  rax, [mobFlee]
    mov  dword [rax+4], 0x3E4CCCCD  ; 0.2
    lea  rax, [mobFuse]
    mov  dword [rax+4], 0x3FA00000  ; 1.25
    lea  rax, [mobShootCd]
    mov  dword [rax+4], 0x3F400000  ; 0.75
    lea  rax, [mobDetour]
    mov  dword [rax+4], 0x3E99999A  ; 0.3
    lea  rax, [mobDetourSide]
    mov  dword [rax+4], -1
    xor  ecx, ecx
    call mob_damage
    mov  ebx, 1
    cmp  dword [mobCount], 1
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobType]
    cmp  dword [rax], 2
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobHp]
    cmp  dword [rax], 3
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobX]
    cmp  dword [rax], 0x41280000
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobY]
    cmp  dword [rax], 0x41400000
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobZ]
    cmp  dword [rax], 0x41680000
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobYaw]
    cmp  dword [rax], 0x3DCCCCCD
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobTimer]
    cmp  dword [rax], 0x3F000000
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobMoving]
    cmp  dword [rax], 1
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobLegPhase]
    cmp  dword [rax], 0x3ECCCCCD
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobFlee]
    cmp  dword [rax], 0x3E4CCCCD
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobFuse]
    cmp  dword [rax], 0x3FA00000
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobShootCd]
    cmp  dword [rax], 0x3F400000
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobDetour]
    cmp  dword [rax], 0x3E99999A
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobDetourSide]
    cmp  dword [rax], -1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [mobKilled]
    mov  ecx, [rsp+SKP_TMP1]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [itemSpawned]
    cmp  eax, [rsp+SKP_TMP0]
    sete al
    movzx eax, al
    and  ebx, eax
    xor  r12d, r12d
    lea  rdx, [itemT]
.skp_items_zero:
    cmp  r12d, 16
    jge  .skp_items_zero_done
    cmp  dword [rdx + r12*4], 0
    sete al
    movzx eax, al
    and  ebx, eax
    inc  r12d
    jmp  .skp_items_zero
.skp_items_zero_done:
    and  [skeletonProof], ebx

    ; ================= G) natural night spawn scheduling ==================
    mov  dword [mobCount], 0
    mov  dword [creeperSpawnSeq], 0
    mov  dword [dayFactor], 0       ; pitch dark (< nightDark)
    mov  ebx, 1
    xor  r14d, r14d
.skp_night_loop:
    cmp  r14d, 6
    jge  .skp_night_done
    mov  eax, [nightEvery]
    mov  [nightT], eax
    mov  eax, [mobCount]
    mov  [rsp+SKP_TMP0], eax
    movss xmm0, [nightEvery]
    call night_spawn_tick
    mov  eax, [mobCount]
    mov  ecx, [rsp+SKP_TMP0]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    mov  ecx, [rsp+SKP_TMP0]
    lea  rdx, [mobType]
    mov  eax, [rdx + rcx*4]
    lea  rdx, [skpNightExpect]
    movzx edx, byte [rdx + r14]
    cmp  eax, edx
    sete al
    movzx eax, al
    and  ebx, eax
    inc  r14d
    jmp  .skp_night_loop
.skp_night_done:
    cmp  dword [creeperSpawnSeq], 6
    sete al
    movzx eax, al
    and  ebx, eax
    and  [skeletonProof], ebx
    ; ---- spawn N=15 is divisible by 3 and 5: skeleton must win
    mov  dword [mobCount], 0
    mov  dword [creeperSpawnSeq], 14
    mov  eax, [nightEvery]
    mov  [nightT], eax
    movss xmm0, [nightEvery]
    call night_spawn_tick
    mov  ebx, 1
    cmp  dword [mobCount], 1
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [creeperSpawnSeq], 15
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [mobType]
    cmp  dword [rdx], 5
    sete al
    movzx eax, al
    and  ebx, eax
    and  [skeletonProof], ebx

    ; ================= single unify restore tail ===========================
.skp_restore:
    cld
    lea  rsi, [rsp+SKP_MOB_BASE]
    call summon_mobs_restore
    lea  rsi, [rsp+SKP_ARROW_BASE]
    call skeleton_arrows_restore
    lea  rsi, [rsp+SKP_ITEM_BASE]
    call summon_items_restore
    ; ---- inventory
    lea  rsi, [rsp+SKP_INV_BASE]
    lea  rdi, [hotbar]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [rsp+SKP_INV_BASE+24]
    lea  rdi, [hotbarCount]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [rsp+SKP_INV_BASE+48]
    lea  rdi, [hotbarDur]
    mov  ecx, 6
    rep  movsd
    mov  eax, [rsp+SKP_INV_BASE+72]
    mov  [selSlot], eax
    mov  eax, [rsp+SKP_INV_BASE+76]
    mov  [selBlock], eax
    ; ---- chat
    lea  rsi, [rsp+SKP_CHATLINES]
    lea  rdi, [chatLines]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [rsp+SKP_CHATBUF]
    lea  rdi, [chatBuf]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [rsp+SKP_CMDTOK]
    lea  rdi, [cmdTok]
    mov  ecx, 24
    rep  movsb
    mov  eax, [rsp+SKP_CHATCOUNT]
    mov  [chatCount], eax
    mov  eax, [rsp+SKP_CHATHOLD]
    mov  [chatHold], eax
    mov  eax, [rsp+SKP_CHATLEN]
    mov  [chatLen], eax
    mov  eax, [rsp+SKP_CHATOPEN]
    mov  [chatOpen], eax
    mov  eax, [rsp+SKP_CHATPREV]
    mov  [chatPrev], eax
    ; ---- mob count / scalar pig state
    mov  eax, [rsp+SKP_MOBCOUNT]
    mov  [mobCount], eax
    mov  eax, [rsp+SKP_CURMOBIDX]
    mov  [curMobIdx], eax
    mov  eax, [rsp+SKP_PIG_BASE+0]
    mov  [pigX], eax
    mov  eax, [rsp+SKP_PIG_BASE+4]
    mov  [pigY], eax
    mov  eax, [rsp+SKP_PIG_BASE+8]
    mov  [pigZ], eax
    mov  eax, [rsp+SKP_PIG_BASE+12]
    mov  [pigYaw], eax
    mov  eax, [rsp+SKP_PIG_BASE+16]
    mov  [pigTimer], eax
    mov  eax, [rsp+SKP_PIG_BASE+20]
    mov  [pigMoving], eax
    mov  eax, [rsp+SKP_PIG_BASE+24]
    mov  [pigLegPhase], eax
    mov  eax, [rsp+SKP_PIG_BASE+28]
    mov  [pigType], eax
    mov  eax, [rsp+SKP_PIG_BASE+32]
    mov  [pigHp], eax
    mov  eax, [rsp+SKP_PIG_BASE+36]
    mov  [pigFlee], eax
    mov  eax, [rsp+SKP_PIG_BASE+40]
    mov  [pigFuse], eax
    mov  eax, [rsp+SKP_PIG_BASE+44]
    mov  [pigShootCd], eax
    mov  eax, [rsp+SKP_PIG_BASE+48]
    mov  [pigSpeedNow], eax
    ; ---- particles
    lea  rsi, [rsp+SKP_PART_BASE]
    lea  rdi, [rel pArr]
    mov  ecx, 48*44
    rep  movsb
    mov  eax, [rsp+SKP_PARTNEXT]
    mov  [partNext], eax
    mov  eax, [rsp+SKP_PSPD]
    mov  [pSpd], eax
    ; ---- counters / timers / RNG / weather
    mov  eax, [rsp+SKP_MOBHITS]
    mov  [mobHits], eax
    mov  eax, [rsp+SKP_MOBKILLED]
    mov  [mobKilled], eax
    mov  eax, [rsp+SKP_MOBHURT]
    mov  [mobHurt], eax
    mov  eax, [rsp+SKP_SFXPLAYS]
    mov  [sfxPlays], eax
    mov  eax, [rsp+SKP_MOBSTEPUPS]
    mov  [mobStepUps], eax
    mov  eax, [rsp+SKP_MOBDETOURS]
    mov  [mobDetours], eax
    mov  eax, [rsp+SKP_MOBGROANS]
    mov  [mobGroans], eax
    mov  eax, [rsp+SKP_ZOMBIETICKS]
    mov  [zombieTicks], eax
    mov  eax, [rsp+SKP_RANDSEED]
    mov  [randSeed], eax
    mov  eax, [rsp+SKP_SHEEPRAND]
    mov  [sheepRandSeed], eax
    mov  eax, [rsp+SKP_SAVEDRAND]
    mov  [savedRand], eax
    mov  eax, [rsp+SKP_NIGHTRNG]
    mov  [nightRng], eax
    mov  eax, [rsp+SKP_NIGHTT]
    mov  [nightT], eax
    mov  eax, [rsp+SKP_DAYFACTOR]
    mov  [dayFactor], eax
    mov  eax, [rsp+SKP_SPAWNSEQ]
    mov  [creeperSpawnSeq], eax
    mov  eax, [rsp+SKP_BURNT]
    mov  [burnT], eax
    mov  eax, [rsp+SKP_ITEMPICKED]
    mov  [itemPicked], eax
    mov  eax, [rsp+SKP_ITEMSPAWNED]
    mov  [itemSpawned], eax
    mov  eax, [rsp+SKP_DAYTIME]
    mov  [dayTime], eax
    mov  eax, [rsp+SKP_WEATHERFORCE]
    mov  [weatherForce], eax
    mov  eax, [rsp+SKP_RAINON]
    mov  [rainOn], eax
    mov  eax, [rsp+SKP_RAINT]
    mov  [rainT], eax
    mov  eax, [rsp+SKP_RAINFADE]
    mov  [rainFade], eax
    mov  eax, [rsp+SKP_LIGHTNING]
    mov  [lightning], eax
    mov  eax, [rsp+SKP_RAINFREEZE]
    mov  [rainFreeze], eax
    mov  eax, [rsp+SKP_SNOWON]
    mov  [snowOn], eax
    mov  eax, [rsp+SKP_SNOWT]
    mov  [snowT], eax
    mov  eax, [rsp+SKP_SNOWFADE]
    mov  [snowFade], eax
    mov  eax, [rsp+SKP_BITECD]
    mov  [biteCd], eax
    mov  eax, [rsp+SKP_GROANCD]
    mov  [groanCd], eax
    mov  eax, [rsp+SKP_HERDMOVED]
    mov  [herdMoved], eax
    mov  eax, [rsp+SKP_PIGMOVED]
    mov  [pigMoved], eax
    mov  eax, [rsp+SKP_SCRIPTMODE]
    mov  [scriptMode], eax
    mov  eax, [rsp+SKP_MUTED]
    mov  [muted], eax
    ; ---- player state
    mov  eax, [rsp+SKP_PX]
    mov  [pX], eax
    mov  eax, [rsp+SKP_PY]
    mov  [pY], eax
    mov  eax, [rsp+SKP_PZ]
    mov  [pZ], eax
    mov  eax, [rsp+SKP_PYAW]
    mov  [pYaw], eax
    mov  eax, [rsp+SKP_PPITCH]
    mov  [pPitch], eax
    mov  eax, [rsp+SKP_PVX]
    mov  [pVX], eax
    mov  eax, [rsp+SKP_PVY]
    mov  [pVY], eax
    mov  eax, [rsp+SKP_PVZ]
    mov  [pVZ], eax
    mov  eax, [rsp+SKP_PEYEX]
    mov  [pEyeX], eax
    mov  eax, [rsp+SKP_PEYEY]
    mov  [pEyeY], eax
    mov  eax, [rsp+SKP_PEYEZ]
    mov  [pEyeZ], eax
    mov  eax, [rsp+SKP_PONGROUND]
    mov  [pOnGround], eax
    mov  eax, [rsp+SKP_PHEALTH]
    mov  [pHealth], eax
    mov  eax, [rsp+SKP_PDEATHS]
    mov  [pDeaths], eax
    mov  eax, [rsp+SKP_PFALLSTART]
    mov  [pFallStart], eax
    mov  eax, [rsp+SKP_INWATER]
    mov  [inWater], eax
    mov  eax, [rsp+SKP_DELTAT]
    mov  [deltaT], eax
    mov  eax, [rsp+SKP_GRAVITYDT]
    mov  [gravityDt], eax
    mov  eax, [rsp+SKP_ARMORHP]
    mov  [armorHp], eax
    mov  eax, [rsp+SKP_HURTFLASH]
    mov  [hurtFlash], eax
    mov  eax, [rsp+SKP_REGENT]
    mov  [regenT], eax
    mov  eax, [rsp+SKP_TOASTT]
    mov  [toastT], eax
    mov  rax, [rsp+SKP_TOASTSTR]
    mov  [toastStr], rax
    add  rsp, SKP_FRAME
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ===========================================================================
; M129 giveall_probe - isolated closure probe for /give 1..23 and atomic add_n
;   (playtest frame 20, right after skeleton_probe).
;   Real paths: chat_exec -> add_n -> add_to_hotbar and set_sel_block.
;   A) clear the bag, loop ids 1..23 with count=id (17/18 count=1): every
;      /give replies GAVE ITEMS, adds exactly one chat line with chatHold=600,
;      puts id/count/dur in slot 0 and leaves slots 1..5 empty; /give leaves
;      selection unchanged (0/0), then real set_sel_block(id) selects slot 0
;      with selBlock=id. Counts 1..16,19..23 stack in slot 0; 17 has dur 32,
;      18 has dur 64 (both count 1).
;   B) 17 2 on an empty bag succeeds in slots 0/1 (id17 count1 dur32); 17 7 on
;      an empty bag fails BAG FULL with all six id/count/dur slots zero; 17 7
;      with only five free slots (prefilled slot0=10x3 selected) fails BAG FULL
;      and the whole 72 B bag is byte-identical to its snapshot, selection
;      unchanged.
;   C) 10 malformed /give lines each reply the exact error line (never GAVE
;      ITEMS), add one chat line and change neither the 72 B bag nor selection.
;   D) /help equals szChatHelp, starts with "/GIVE 1-23 N" and is <= 71 chars.
;   Every section ANDs strictly into giveallProof (set to 1 at entry); every
;   path reaches the single .ga_restore tail, which restores the entry snapshot:
;   hotbar/hotbarCount/hotbarDur (72 B), selSlot/selBlock/invHit, chatLines/
;   chatBuf/cmdTok/chatCount/chatHold/chatLen/chatOpen/chatPrev, toastT/
;   toastStr and the RNG globals. World, player and mobs are never touched.
;   Frame: 6 pushes (48) + 664 = 712 -> rsp 0 mod 16 at every call; [rsp..31]
;   stays free as Win64 home space, locals start at +32 (592..663 = known-bag
;   snapshot; total locals end at 664).
; ===========================================================================
%define GA_CMD        32
%define GA_BAG_SNAP   56
%define GA_CHATLINES  128
%define GA_CHATBUF    416
%define GA_CMDTOK     488
%define GA_SELSLOT    512
%define GA_SELBLOCK   516
%define GA_INVHIT     520
%define GA_CHATCOUNT  524
%define GA_CHATHOLD   528
%define GA_CHATLEN_O  532
%define GA_CHATOPEN   536
%define GA_CHATPREV   540
%define GA_TOASTT     544
%define GA_TOASTSTR   552
%define GA_RANDSEED   560
%define GA_SHEEPRAND  564
%define GA_SAVEDRAND  568
%define GA_NIGHTRNG   572
%define GA_TMP0       576
%define GA_TMP1       580
%define GA_KNOWN_BAG  592
%define GA_FRAME      664
%define GA_BAD_COUNT  10

; ga_make_give - RCX = dest buffer, EDX = id, R8D = count. Writes
;   "/give <id> <count>" NUL-terminated. Leaf, volatile registers only.
ga_make_give:
    sub  rsp, 16
    mov  rdi, rcx
    mov  r10d, edx
    mov  r9d, r8d
    lea  rsi, [szCmdGive]
.gmg_prefix:
    mov  al, [rsi]
    test al, al
    jz   .gmg_space1
    mov  [rdi], al
    inc  rsi
    inc  rdi
    jmp  .gmg_prefix
.gmg_space1:
    mov  byte [rdi], ' '
    inc  rdi
    mov  eax, r10d
    lea  r11, [rsp+15]
    mov  byte [r11], 0
    mov  r8d, 10
.gmg_id_div:
    xor  edx, edx
    div  r8d
    add  dl, '0'
    dec  r11
    mov  [r11], dl
    test eax, eax
    jnz  .gmg_id_div
.gmg_id_copy:
    mov  al, [r11]
    test al, al
    jz   .gmg_space2
    mov  [rdi], al
    inc  rdi
    inc  r11
    jmp  .gmg_id_copy
.gmg_space2:
    mov  byte [rdi], ' '
    inc  rdi
    mov  eax, r9d
    lea  r11, [rsp+15]
    mov  byte [r11], 0
    mov  r8d, 10
.gmg_cnt_div:
    xor  edx, edx
    div  r8d
    add  dl, '0'
    dec  r11
    mov  [r11], dl
    test eax, eax
    jnz  .gmg_cnt_div
.gmg_cnt_copy:
    mov  al, [r11]
    test al, al
    jz   .gmg_done
    mov  [rdi], al
    inc  rdi
    inc  r11
    jmp  .gmg_cnt_copy
.gmg_done:
    mov  byte [rdi], 0
    add  rsp, 16
    ret

; ga_clear_bag - zero hotbar/count/dur for all six slots, selSlot, selBlock.
ga_clear_bag:
    xor  eax, eax
    xor  ecx, ecx
.gcb_loop:
    lea  rdx, [hotbar]
    mov  [rdx + rcx*4], eax
    lea  rdx, [hotbarCount]
    mov  [rdx + rcx*4], eax
    lea  rdx, [hotbarDur]
    mov  [rdx + rcx*4], eax
    inc  ecx
    cmp  ecx, 6
    jb   .gcb_loop
    mov  [selSlot], eax
    mov  [selBlock], eax
    ret

; ga_save_bag - RCX = 72 B destination: ids[6], counts[6], durs[6].
ga_save_bag:
    lea  r8, [hotbar]
    xor  r9d, r9d
.gsb_ids:
    mov  eax, [r8 + r9*4]
    mov  [rcx + r9*4], eax
    inc  r9d
    cmp  r9d, 6
    jb   .gsb_ids
    lea  r8, [hotbarCount]
    xor  r9d, r9d
.gsb_cnt:
    mov  eax, [r8 + r9*4]
    mov  [rcx + r9*4 + 24], eax
    inc  r9d
    cmp  r9d, 6
    jb   .gsb_cnt
    lea  r8, [hotbarDur]
    xor  r9d, r9d
.gsb_dur:
    mov  eax, [r8 + r9*4]
    mov  [rcx + r9*4 + 48], eax
    inc  r9d
    cmp  r9d, 6
    jb   .gsb_dur
    ret

; ga_bag_eq_snap - RCX = 72 B snapshot. EAX=1 when the live bag is byte-equal.
ga_bag_eq_snap:
    cld
    lea  rsi, [hotbar]
    mov  rdi, rcx
    mov  ecx, 24
    repe cmpsb
    jne  .gbeq_no
    lea  rsi, [hotbarCount]
    mov  ecx, 24
    repe cmpsb
    jne  .gbeq_no
    lea  rsi, [hotbarDur]
    mov  ecx, 24
    repe cmpsb
    jne  .gbeq_no
    mov  eax, 1
    ret
.gbeq_no:
    xor  eax, eax
    ret

; ga_check_slot - ECX=slot, EDX=id, R8D=count, R9D=dur. EAX=1 when all match.
ga_check_slot:
    lea  rax, [hotbar]
    cmp  dword [rax + rcx*4], edx
    sete al
    movzx eax, al
    lea  r10, [hotbarCount]
    cmp  dword [r10 + rcx*4], r8d
    sete r11b
    movzx r11d, r11b
    and  eax, r11d
    lea  r10, [hotbarDur]
    cmp  dword [r10 + rcx*4], r9d
    sete r11b
    movzx r11d, r11b
    and  eax, r11d
    ret

; ga_empty_slots - EDX = first slot index. EAX=1 when slots EDX..5 are all zero
;   in hotbar, hotbarCount and hotbarDur.
ga_empty_slots:
    mov  ecx, edx
.ges_loop:
    cmp  ecx, 6
    jge  .ges_yes
    lea  rax, [hotbar]
    cmp  dword [rax + rcx*4], 0
    jne  .ges_no
    lea  rax, [hotbarCount]
    cmp  dword [rax + rcx*4], 0
    jne  .ges_no
    lea  rax, [hotbarDur]
    cmp  dword [rax + rcx*4], 0
    jne  .ges_no
    inc  ecx
    jmp  .ges_loop
.ges_yes:
    mov  eax, 1
    ret
.ges_no:
    xor  eax, eax
    ret

; ga_sel_eq - ECX=expected slot, EDX=expected selBlock. EAX=1 when both match.
ga_sel_eq:
    cmp  dword [selSlot], ecx
    sete al
    movzx eax, al
    cmp  dword [selBlock], edx
    sete r8b
    movzx r8d, r8b
    and  eax, r8d
    ret

; ga_line_eq - RDX = expected string. EAX=1 when the latest chat line equals it.
;   Leaf; computes the ring tail itself (same math as summon_last_line_ptr).
ga_line_eq:
    mov  r10, rdx
    mov  eax, [chatCount]
    dec  eax
    xor  edx, edx
    mov  ecx, CHATMAX
    div  ecx
    mov  eax, edx
    imul eax, eax, CHATLEN
    lea  rcx, [chatLines]
    add  rcx, rax
    mov  rdx, r10
.gle_cmp:
    mov  al, [rcx]
    cmp  al, [rdx]
    jne  .gle_no
    test al, al
    jz   .gle_yes
    inc  rcx
    inc  rdx
    jmp  .gle_cmp
.gle_yes:
    mov  eax, 1
    ret
.gle_no:
    xor  eax, eax
    ret

; ga_starts_with - RCX=haystack, RDX=needle. EAX=1 when haystack starts with it.
ga_starts_with:
.gsw_loop:
    mov  al, [rdx]
    test al, al
    jz   .gsw_yes
    cmp  al, [rcx]
    jne  .gsw_no
    inc  rcx
    inc  rdx
    jmp  .gsw_loop
.gsw_yes:
    mov  eax, 1
    ret
.gsw_no:
    xor  eax, eax
    ret

; ga_strlen - RCX = NUL-terminated string -> EAX = length.
ga_strlen:
    xor  eax, eax
.gsl_loop:
    cmp  byte [rcx + rax], 0
    je   .gsl_done
    inc  eax
    jmp  .gsl_loop
.gsl_done:
    ret

giveall_probe:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, GA_FRAME
    cld
    mov  dword [giveallProof], 1
    ; ---- entry snapshot: bag + selection + panel hover
    lea  rcx, [rsp+GA_BAG_SNAP]
    call ga_save_bag
    mov  eax, [selSlot]
    mov  [rsp+GA_SELSLOT], eax
    mov  eax, [selBlock]
    mov  [rsp+GA_SELBLOCK], eax
    mov  eax, [invHit]
    mov  [rsp+GA_INVHIT], eax
    ; ---- entry snapshot: chat scrollback/input/scratch + toast + RNG
    lea  rsi, [chatLines]
    lea  rdi, [rsp+GA_CHATLINES]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [chatBuf]
    lea  rdi, [rsp+GA_CHATBUF]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [cmdTok]
    lea  rdi, [rsp+GA_CMDTOK]
    mov  ecx, 24
    rep  movsb
    mov  eax, [chatCount]
    mov  [rsp+GA_CHATCOUNT], eax
    mov  eax, [chatHold]
    mov  [rsp+GA_CHATHOLD], eax
    mov  eax, [chatLen]
    mov  [rsp+GA_CHATLEN_O], eax
    mov  eax, [chatOpen]
    mov  [rsp+GA_CHATOPEN], eax
    mov  eax, [chatPrev]
    mov  [rsp+GA_CHATPREV], eax
    mov  eax, [toastT]
    mov  [rsp+GA_TOASTT], eax
    mov  rax, [toastStr]
    mov  [rsp+GA_TOASTSTR], rax
    mov  eax, [randSeed]
    mov  [rsp+GA_RANDSEED], eax
    mov  eax, [sheepRandSeed]
    mov  [rsp+GA_SHEEPRAND], eax
    mov  eax, [savedRand]
    mov  [rsp+GA_SAVEDRAND], eax
    mov  eax, [nightRng]
    mov  [rsp+GA_NIGHTRNG], eax

    ; ================= A) /give 1..23 from an empty bag ====================
    mov  r13d, 1
    mov  ebx, 1
.ga_a_loop:
    call ga_clear_bag
    ; expected count = id, except non-stacking picks 17/18 take 1
    mov  r14d, r13d
    cmp  r13d, 17
    je   .ga_a_pick
    cmp  r13d, 18
    jne  .ga_a_dur
.ga_a_pick:
    mov  r14d, 1
.ga_a_dur:
    xor  r15d, r15d
    cmp  r13d, 17
    jne  .ga_a_dur18
    mov  r15d, 32
    jmp  .ga_a_cmd
.ga_a_dur18:
    cmp  r13d, 18
    jne  .ga_a_cmd
    mov  r15d, 64
.ga_a_cmd:
    lea  rcx, [rsp+GA_CMD]
    mov  edx, r13d
    mov  r8d, r14d
    call ga_make_give
    mov  ebp, [chatCount]
    lea  rcx, [rsp+GA_CMD]
    call chat_exec
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, ebp
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [szChatGiven]
    call ga_line_eq
    and  ebx, eax
    ; slot 0 carries the item; slots 1..5 stay empty
    xor  ecx, ecx
    mov  edx, r13d
    mov  r8d, r14d
    mov  r9d, r15d
    call ga_check_slot
    and  ebx, eax
    mov  edx, 1
    call ga_empty_slots
    and  ebx, eax
    ; /give itself leaves selection (0/0) alone, then real selection finds it
    xor  ecx, ecx
    xor  edx, edx
    call ga_sel_eq
    and  ebx, eax
    mov  ecx, r13d
    call set_sel_block
    xor  ecx, ecx
    mov  edx, r13d
    call ga_sel_eq
    and  ebx, eax
    inc  r13d
    cmp  r13d, 23
    jbe  .ga_a_loop
    and  [giveallProof], ebx

    ; ================= B1) /give 17 2 -> two pick slots ====================
    call ga_clear_bag
    mov  ebp, [chatCount]
    lea  rcx, [rsp+GA_CMD]
    mov  edx, 17
    mov  r8d, 2
    call ga_make_give
    lea  rcx, [rsp+GA_CMD]
    call chat_exec
    mov  ebx, 1
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, ebp
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [szChatGiven]
    call ga_line_eq
    and  ebx, eax
    xor  ecx, ecx
    mov  edx, 17
    mov  r8d, 1
    mov  r9d, 32
    call ga_check_slot
    and  ebx, eax
    mov  ecx, 1
    mov  edx, 17
    mov  r8d, 1
    mov  r9d, 32
    call ga_check_slot
    and  ebx, eax
    mov  edx, 2
    call ga_empty_slots
    and  ebx, eax
    xor  ecx, ecx
    xor  edx, edx
    call ga_sel_eq
    and  ebx, eax
    and  [giveallProof], ebx

    ; ================= B2) /give 17 7 on empty bag fails + rollback ========
    call ga_clear_bag
    mov  ebp, [chatCount]
    lea  rcx, [rsp+GA_CMD]
    mov  edx, 17
    mov  r8d, 7
    call ga_make_give
    lea  rcx, [rsp+GA_CMD]
    call chat_exec
    mov  ebx, 1
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, ebp
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [szChatBadFull]
    call ga_line_eq
    and  ebx, eax
    xor  edx, edx
    call ga_empty_slots
    and  ebx, eax
    xor  ecx, ecx
    xor  edx, edx
    call ga_sel_eq
    and  ebx, eax
    and  [giveallProof], ebx

    ; ================= B3) /give 17 7 with only five free slots ===========
    call ga_clear_bag
    lea  rax, [hotbar]
    mov  dword [rax], 10             ; planks x3 in slot 0
    lea  rax, [hotbarCount]
    mov  dword [rax], 3
    mov  ecx, 10
    call set_sel_block               ; selSlot=0, selBlock=10
    lea  rcx, [rsp+GA_KNOWN_BAG]
    call ga_save_bag
    mov  ebp, [chatCount]
    lea  rcx, [rsp+GA_CMD]
    mov  edx, 17
    mov  r8d, 7
    call ga_make_give
    lea  rcx, [rsp+GA_CMD]
    call chat_exec
    mov  ebx, 1
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, ebp
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [szChatBadFull]
    call ga_line_eq
    and  ebx, eax
    lea  rcx, [rsp+GA_KNOWN_BAG]
    call ga_bag_eq_snap
    and  ebx, eax
    xor  ecx, ecx
    mov  edx, 10
    mov  r8d, 3
    xor  r9d, r9d
    call ga_check_slot
    and  ebx, eax
    mov  edx, 1
    call ga_empty_slots
    and  ebx, eax
    xor  ecx, ecx
    mov  edx, 10
    call ga_sel_eq
    and  ebx, eax
    and  [giveallProof], ebx

    ; ================= C) malformed /give: exact error, zero mutation ======
    xor  r13d, r13d
    mov  ebx, 1
.ga_c_loop:
    call ga_clear_bag
    lea  rax, [hotbar]
    mov  dword [rax], 16             ; stick x5 in slot 0
    mov  dword [rax+4], 17           ; wood pick dur32 in slot 1
    lea  rax, [hotbarCount]
    mov  dword [rax], 5
    mov  dword [rax+4], 1
    lea  rax, [hotbarDur]
    mov  dword [rax+4], 32
    mov  ecx, 16
    call set_sel_block               ; selSlot=0, selBlock=16
    lea  rcx, [rsp+GA_KNOWN_BAG]
    call ga_save_bag
    lea  rax, [gaBadCmds]
    mov  rcx, [rax + r13*8]
    mov  ebp, [chatCount]
    call chat_exec
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, ebp
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [gaBadErrs]
    mov  rdx, [rax + r13*8]
    call ga_line_eq
    and  ebx, eax
    lea  rcx, [rsp+GA_KNOWN_BAG]
    call ga_bag_eq_snap
    and  ebx, eax
    xor  ecx, ecx
    mov  edx, 16
    call ga_sel_eq
    and  ebx, eax
    inc  r13d
    cmp  r13d, GA_BAD_COUNT
    jb   .ga_c_loop
    and  [giveallProof], ebx

    ; ================= D) /help is two lines; first advertises /GIVE ========
    ; M132: chat_exec /help now adds both szChatHelp (second-last) and
    ; szChatHelp2 (last); check chatCount+2, both lines byte-exact and <=71.
    mov  ebp, [chatCount]
    lea  rcx, [gaHelpCmd]
    call chat_exec
    mov  ebx, 1
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, ebp
    add  ecx, 2
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    call summon_prev_line_ptr
    mov  r15, rax
    mov  rcx, r15
    lea  rdx, [szChatHelp]
    call summon_streq
    and  ebx, eax
    mov  rcx, r15
    lea  rdx, [gaHelpNeedle]
    call ga_starts_with
    and  ebx, eax
    call summon_last_line_ptr
    mov  rcx, rax
    lea  rdx, [szChatHelp2]
    call summon_streq
    and  ebx, eax
    lea  rcx, [szChatHelp]
    call ga_strlen
    cmp  eax, 71
    setbe al
    movzx eax, al
    and  ebx, eax
    lea  rcx, [szChatHelp2]
    call ga_strlen
    cmp  eax, 71
    setbe al
    movzx eax, al
    and  ebx, eax
    and  [giveallProof], ebx

    ; ================= single unified restore tail =========================
.ga_restore:
    cld
    lea  rsi, [rsp+GA_BAG_SNAP]
    lea  rdi, [hotbar]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rsp+GA_BAG_SNAP+24]
    lea  rdi, [hotbarCount]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rsp+GA_BAG_SNAP+48]
    lea  rdi, [hotbarDur]
    mov  ecx, 24
    rep  movsb
    mov  eax, [rsp+GA_SELSLOT]
    mov  [selSlot], eax
    mov  eax, [rsp+GA_SELBLOCK]
    mov  [selBlock], eax
    mov  eax, [rsp+GA_INVHIT]
    mov  [invHit], eax
    lea  rsi, [rsp+GA_CHATLINES]
    lea  rdi, [chatLines]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [rsp+GA_CHATBUF]
    lea  rdi, [chatBuf]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [rsp+GA_CMDTOK]
    lea  rdi, [cmdTok]
    mov  ecx, 24
    rep  movsb
    mov  eax, [rsp+GA_CHATCOUNT]
    mov  [chatCount], eax
    mov  eax, [rsp+GA_CHATHOLD]
    mov  [chatHold], eax
    mov  eax, [rsp+GA_CHATLEN_O]
    mov  [chatLen], eax
    mov  eax, [rsp+GA_CHATOPEN]
    mov  [chatOpen], eax
    mov  eax, [rsp+GA_CHATPREV]
    mov  [chatPrev], eax
    mov  eax, [rsp+GA_TOASTT]
    mov  [toastT], eax
    mov  rax, [rsp+GA_TOASTSTR]
    mov  [toastStr], rax
    mov  eax, [rsp+GA_RANDSEED]
    mov  [randSeed], eax
    mov  eax, [rsp+GA_SHEEPRAND]
    mov  [sheepRandSeed], eax
    mov  eax, [rsp+GA_SAVEDRAND]
    mov  [savedRand], eax
    mov  eax, [rsp+GA_NIGHTRNG]
    mov  [nightRng], eax
    add  rsp, GA_FRAME
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ===========================================================================
; M131/M135 fill_probe - isolated closure probe for bounded /fill
;   (playtest frame 20, right after giveall_probe).
;   Real path: chat_exec -> strict 7/8-arg parse -> world_set_block loop ->
;   world_rebuild (runtime-only worldRebuildCount proves call count).
;   Snapshot: 3200 world cells x60..79, y48..63, z70..79 (byte each), the
;   72 B bag, selection, chatLines/chatBuf/cmdTok/chat scalars, toast and the
;   RNG globals.  A) four real chat_exec 7-arg successes: forward 3x2x2 id12,
;   fully reversed endpoints id23, multiple/trailing spaces id23 expanding to
;   4x2x2, and exact volume boundary 16x8x4=512 id12.  Each checks return 1,
;   chatCount+1, chatHold=600, last line FILLED, rebuild delta exactly 1,
;   the whole 3200-cell region equals the expected filled box (outside keeps
;   its snapshot byte), and bag/selection untouched.  B) 36 malformed or
;   out-of-bounds/id/volume cases (including 8th-arg/9-arg forms), each exact
;   error line, chatCount+1, chatHold=600, rebuild delta 0 and all 3200 cells
;   still at their expected post-success bytes.  C) /help equals szChatHelp +
;   szChatHelp2, contains FILL, <=71 chars each, adds two lines, no rebuild,
;   world still expected.  D) M135 replaceId successes in a disjoint mixed-area
;   fixture: R1 lays 9; R2 overwrites the x=64 column to 12; R3 replaces 9->23
;   with reversed endpoints (x=64 stays 12, rest becomes 23); D4 lays the
;   x=69 half of Q to 14 after the probe set the x=68 half to air; D5 replaces
;   0->10 (air only, 14 untouched); D6 replaces 0->11 with no match (still
;   FILLED, one rebuild, nothing changed); D7 padded 8-arg replaces 23->11;
;   D8 replaces 12->23.  fp_check_tbl checks all 3200 cells against ordered
;   overlay boxes (Base12 box + R/Q sub-boxes), so any over-broad write fails.
;   Every check strictly ANDs into ebx and fillProof (set to 1 at entry); one
;   restore tail writes all 3200 cells back from the snapshot, calls
;   world_rebuild once, verifies quadCount is back to the saved entry snapshot
;   and total rebuild delta is 13 (12 chat fills + restore), then restores bag/
;   selection/chat/toast/cmdTok/RNG.  Six pushes (48) + 4008 = 4056 -> rsp 0
;   mod 16 at every call; [rsp..31] stays free Win64 home space, locals start
;   at +32.
; ===========================================================================
%define FP_CHATLINES 32
%define FP_CHATBUF   320
%define FP_CMDTOK    392
%define FP_BAG       416
%define FP_TOASTSTR  488
%define FP_CHATCOUNT 496
%define FP_CHATHOLD  500
%define FP_CHATLEN_O 504
%define FP_CHATOPEN  508
%define FP_CHATPREV  512
%define FP_TOASTT    516
%define FP_RANDSEED  520
%define FP_SHEEPRAND 524
%define FP_SAVEDRAND 528
%define FP_NIGHTRNG  532
%define FP_SELSLOT   536
%define FP_SELBLOCK  540
%define FP_QUADS     544
%define FP_REBUILDS  548
%define FP_OLDREB    552
%define FP_BOX       560
%define FP_WORLD     592
%define FP_FRAME     4008
%define FILL_OK_COUNT 4
%define FILL_BAD_COUNT 36
%define FILL_REP_COUNT 8

; fp_save_world - RCX = 3200-byte destination. Copies the live world block ids
;   at x60..79, y48..63, z70..79 in x/y/z loop order (byte each).
fp_save_world:
    push rbx
    push r12
    push r13
    push r14
    sub  rsp, 40
    mov  rbx, rcx
    mov  r12d, 60
.fsw_x:
    cmp  r12d, 79
    jg   .fsw_done
    mov  r13d, 48
.fsw_y:
    cmp  r13d, 63
    jg   .fsw_next_x
    mov  r14d, 70
.fsw_z:
    cmp  r14d, 79
    jg   .fsw_next_y
    mov  ecx, r12d
    mov  edx, r13d
    mov  r8d, r14d
    call world_get_block
    mov  [rbx], al
    inc  rbx
    inc  r14d
    jmp  .fsw_z
.fsw_next_y:
    inc  r13d
    jmp  .fsw_y
.fsw_next_x:
    inc  r12d
    jmp  .fsw_x
.fsw_done:
    add  rsp, 40
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; fp_restore_world - RCX = 3200-byte snapshot. Writes every cell back through
;   real world_set_block (same loop order as fp_save_world).
fp_restore_world:
    push rbx
    push r12
    push r13
    push r14
    sub  rsp, 40
    mov  rbx, rcx
    mov  r12d, 60
.frw_x:
    cmp  r12d, 79
    jg   .frw_done
    mov  r13d, 48
.frw_y:
    cmp  r13d, 63
    jg   .frw_next_x
    mov  r14d, 70
.frw_z:
    cmp  r14d, 79
    jg   .frw_next_y
    movzx r9d, byte [rbx]
    mov  ecx, r12d
    mov  edx, r13d
    mov  r8d, r14d
    call world_set_block
    inc  rbx
    inc  r14d
    jmp  .frw_z
.frw_next_y:
    inc  r13d
    jmp  .frw_y
.frw_next_x:
    inc  r12d
    jmp  .frw_x
.frw_done:
    add  rsp, 40
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; fp_check_box - RCX = snapshot, RDX = box params (xlo,xhi,ylo,yhi,zlo,zhi,id).
;   EAX=1 when all 3200 live cells equal id inside the box and the snapshot
;   byte outside it.  A box with xlo > xhi is empty (all cells snapshot).
fp_check_box:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 40
    mov  rbx, rcx
    mov  rbp, rdx
    mov  r12d, 60
.fcb_x:
    cmp  r12d, 79
    jg   .fcb_yes
    mov  r13d, 48
.fcb_y:
    cmp  r13d, 63
    jg   .fcb_next_x
    mov  r14d, 70
.fcb_z:
    cmp  r14d, 79
    jg   .fcb_next_y
    movzx r15d, byte [rbx]
    cmp  r12d, [rbp]
    jl   .fcb_keep
    cmp  r12d, [rbp+4]
    jg   .fcb_keep
    cmp  r13d, [rbp+8]
    jl   .fcb_keep
    cmp  r13d, [rbp+12]
    jg   .fcb_keep
    cmp  r14d, [rbp+16]
    jl   .fcb_keep
    cmp  r14d, [rbp+20]
    jg   .fcb_keep
    mov  r15d, [rbp+24]
.fcb_keep:
    mov  ecx, r12d
    mov  edx, r13d
    mov  r8d, r14d
    call world_get_block
    cmp  eax, r15d
    jne  .fcb_no
    inc  rbx
    inc  r14d
    jmp  .fcb_z
.fcb_next_y:
    inc  r13d
    jmp  .fcb_y
.fcb_next_x:
    inc  r12d
    jmp  .fcb_x
.fcb_yes:
    mov  eax, 1
    jmp  .fcb_out
.fcb_no:
    xor  eax, eax
.fcb_out:
    add  rsp, 40
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; fp_check_tbl - M135: RCX = 3200-byte snapshot, RDX = table of 28-byte overlay
;   boxes (xlo,xhi,ylo,yhi,zlo,zhi,id), R8D = box count.  EAX=1 when every live
;   cell equals the id of the last table box containing it, or the snapshot byte
;   when no box contains it.  Ordered overlays let catch mixed states (Base12 +
;   R/Q sub-boxes) across the whole snapshot instead of one uniform box.
fp_check_tbl:
    push rbx
    push rbp
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 40
    mov  rbx, rcx
    mov  rbp, rdx
    mov  esi, r8d
    mov  r12d, 60
.fctb_x:
    cmp  r12d, 79
    jg   .fctb_yes
    mov  r13d, 48
.fctb_y:
    cmp  r13d, 63
    jg   .fctb_next_x
    mov  r14d, 70
.fctb_z:
    cmp  r14d, 79
    jg   .fctb_next_y
    movzx r15d, byte [rbx]
    xor  edi, edi
.fctb_box:
    cmp  edi, esi
    jae  .fctb_boxes_done
    imul rax, rdi, 28
    lea  rdx, [rbp + rax]
    cmp  r12d, [rdx]
    jl   .fctb_next_box
    cmp  r12d, [rdx+4]
    jg   .fctb_next_box
    cmp  r13d, [rdx+8]
    jl   .fctb_next_box
    cmp  r13d, [rdx+12]
    jg   .fctb_next_box
    cmp  r14d, [rdx+16]
    jl   .fctb_next_box
    cmp  r14d, [rdx+20]
    jg   .fctb_next_box
    mov  r15d, [rdx+24]
.fctb_next_box:
    inc  edi
    jmp  .fctb_box
.fctb_boxes_done:
    mov  ecx, r12d
    mov  edx, r13d
    mov  r8d, r14d
    call world_get_block
    cmp  eax, r15d
    jne  .fctb_no
    inc  rbx
    inc  r14d
    jmp  .fctb_z
.fctb_next_y:
    inc  r13d
    jmp  .fctb_y
.fctb_next_x:
    inc  r12d
    jmp  .fctb_x
.fctb_yes:
    mov  eax, 1
    jmp  .fctb_out
.fctb_no:
    xor  eax, eax
.fctb_out:
    add  rsp, 40
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rdi
    pop  rsi
    pop  rbp
    pop  rbx
    ret

; fp_contains - RCX = haystack, RDX = needle. EAX=1 when needle occurs in it.
fp_contains:
    mov  r8, rcx
.fct_outer:
    mov  al, [r8]
    test al, al
    jz   .fct_no
    mov  r9, r8
    mov  r10, rdx
.fct_inner:
    mov  al, [r10]
    test al, al
    jz   .fct_yes
    cmp  al, [r9]
    jne  .fct_next
    inc  r9
    inc  r10
    jmp  .fct_inner
.fct_next:
    inc  r8
    jmp  .fct_outer
.fct_yes:
    mov  eax, 1
    ret
.fct_no:
    xor  eax, eax
    ret

fill_probe:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, FP_FRAME
    cld
    mov  dword [fillProof], 1
    mov  ebx, 1
    ; ---- entry snapshot: bag, selection, chat state, toast, RNG, counters
    lea  rcx, [rsp+FP_BAG]
    call ga_save_bag
    mov  eax, [selSlot]
    mov  [rsp+FP_SELSLOT], eax
    mov  eax, [selBlock]
    mov  [rsp+FP_SELBLOCK], eax
    lea  rsi, [chatLines]
    lea  rdi, [rsp+FP_CHATLINES]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [chatBuf]
    lea  rdi, [rsp+FP_CHATBUF]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [cmdTok]
    lea  rdi, [rsp+FP_CMDTOK]
    mov  ecx, 24
    rep  movsb
    mov  eax, [chatCount]
    mov  [rsp+FP_CHATCOUNT], eax
    mov  eax, [chatHold]
    mov  [rsp+FP_CHATHOLD], eax
    mov  eax, [chatLen]
    mov  [rsp+FP_CHATLEN_O], eax
    mov  eax, [chatOpen]
    mov  [rsp+FP_CHATOPEN], eax
    mov  eax, [chatPrev]
    mov  [rsp+FP_CHATPREV], eax
    mov  eax, [toastT]
    mov  [rsp+FP_TOASTT], eax
    mov  rax, [toastStr]
    mov  [rsp+FP_TOASTSTR], rax
    mov  eax, [randSeed]
    mov  [rsp+FP_RANDSEED], eax
    mov  eax, [sheepRandSeed]
    mov  [rsp+FP_SHEEPRAND], eax
    mov  eax, [savedRand]
    mov  [rsp+FP_SAVEDRAND], eax
    mov  eax, [nightRng]
    mov  [rsp+FP_NIGHTRNG], eax
    mov  eax, [quadCount]
    mov  [rsp+FP_QUADS], eax
    mov  eax, [worldRebuildCount]
    mov  [rsp+FP_REBUILDS], eax
    lea  rcx, [rsp+FP_WORLD]
    call fp_save_world

    ; ================= A) four real /fill successes ========================
    xor  r13d, r13d
.fp_ok_loop:
    imul eax, r13d, 28
    lea  rsi, [fillOkBoxes]
    add  rsi, rax
    lea  rdi, [rsp+FP_BOX]
    mov  ecx, 7
    rep  movsd
    lea  rax, [fillOkCmds]
    mov  rcx, [rax + r13*8]
    mov  ebp, [chatCount]
    mov  eax, [worldRebuildCount]
    mov  [rsp+FP_OLDREB], eax
    call chat_exec
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, ebp
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [szChatFilled]
    call ga_line_eq
    and  ebx, eax
    mov  eax, [worldRebuildCount]
    sub  eax, [rsp+FP_OLDREB]
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rcx, [rsp+FP_WORLD]
    lea  rdx, [rsp+FP_BOX]
    call fp_check_box
    and  ebx, eax
    lea  rcx, [rsp+FP_BAG]
    call ga_bag_eq_snap
    and  ebx, eax
    mov  eax, [selSlot]
    cmp  eax, [rsp+FP_SELSLOT]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [selBlock]
    cmp  eax, [rsp+FP_SELBLOCK]
    sete al
    movzx eax, al
    and  ebx, eax
    inc  r13d
    cmp  r13d, FILL_OK_COUNT
    jb   .fp_ok_loop
    and  [fillProof], ebx

    ; ================= B) 24 refused forms: exact error, no rebuild, ========
    ; =================    and all 3200 cells still at the post-fill state ====
    ; Expected live state after case A4: box x60..75,y48..55,z70..73 = 12,
    ; every other snapshot cell still its entry byte.
    mov  dword [rsp+FP_BOX], 60
    mov  dword [rsp+FP_BOX+4], 75
    mov  dword [rsp+FP_BOX+8], 48
    mov  dword [rsp+FP_BOX+12], 55
    mov  dword [rsp+FP_BOX+16], 70
    mov  dword [rsp+FP_BOX+20], 73
    mov  dword [rsp+FP_BOX+24], 12
    xor  r13d, r13d
.fp_bad_loop:
    lea  rax, [fillBadCmds]
    mov  rcx, [rax + r13*8]
    mov  ebp, [chatCount]
    mov  eax, [worldRebuildCount]
    mov  [rsp+FP_OLDREB], eax
    call chat_exec
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, ebp
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [fillBadErrs]
    mov  rdx, [rax + r13*8]
    call ga_line_eq
    and  ebx, eax
    mov  eax, [worldRebuildCount]
    sub  eax, [rsp+FP_OLDREB]
    test eax, eax
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rcx, [rsp+FP_WORLD]
    lea  rdx, [rsp+FP_BOX]
    call fp_check_box
    and  ebx, eax
    inc  r13d
    cmp  r13d, FILL_BAD_COUNT
    jb   .fp_bad_loop
    and  [fillProof], ebx

    ; ================= C) /help is two lines; last advertises /FILL ==========
    ; M132: previous line == szChatHelp, last line == szChatHelp2 and both
    ; fit CHATLEN=72 (<=71 chars).
    lea  rcx, [fpHelpCmd]
    mov  ebp, [chatCount]
    mov  eax, [worldRebuildCount]
    mov  [rsp+FP_OLDREB], eax
    call chat_exec
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, ebp
    add  ecx, 2
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [szChatHelp2]
    call ga_line_eq
    and  ebx, eax
    call summon_prev_line_ptr
    mov  rcx, rax
    lea  rdx, [szChatHelp]
    call summon_streq
    and  ebx, eax
    call summon_last_line_ptr
    mov  rcx, rax
    lea  rdx, [fpHelpNeedle]
    call fp_contains
    and  ebx, eax
    lea  rcx, [szChatHelp]
    call ga_strlen
    cmp  eax, 71
    setbe al
    movzx eax, al
    and  ebx, eax
    lea  rcx, [szChatHelp2]
    call ga_strlen
    cmp  eax, 71
    setbe al
    movzx eax, al
    and  ebx, eax
    mov  eax, [worldRebuildCount]
    sub  eax, [rsp+FP_OLDREB]
    test eax, eax
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rcx, [rsp+FP_WORLD]
    lea  rdx, [rsp+FP_BOX]
    call fp_check_box
    and  ebx, eax
    and  [fillProof], ebx

    ; ================= D) M135 optional replaceId (8-arg) successes ========
    ; Disjoint fixture cells: R = x64..66,y57..58,z75..76 (outside Base12),
    ; Q = x68..69,y59..60,z77..78.  Set Q's x=68 half to air directly (no
    ; rebuild; restored with the whole 3200-cell snapshot at the tail) so that
    ; replaceId=0 has known air cells to target.  Every command below goes
    ; through real chat_exec and checks return 1, chatCount+1, chatHold=600,
    ; last line FILLED, rebuild delta exactly 1, all 3200 cells against the
    ; ordered overlay table, and bag/selection untouched.
    mov  ecx, 68
    mov  edx, 59
    mov  r8d, 77
    xor  r9d, r9d
    call world_set_block
    mov  ecx, 68
    mov  edx, 59
    mov  r8d, 78
    xor  r9d, r9d
    call world_set_block
    mov  ecx, 68
    mov  edx, 60
    mov  r8d, 77
    xor  r9d, r9d
    call world_set_block
    mov  ecx, 68
    mov  edx, 60
    mov  r8d, 78
    xor  r9d, r9d
    call world_set_block
    xor  r13d, r13d
.fp_rep_loop:
    lea  rax, [fillRepCmds]
    mov  rcx, [rax + r13*8]
    mov  ebp, [chatCount]
    mov  eax, [worldRebuildCount]
    mov  [rsp+FP_OLDREB], eax
    call chat_exec
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, ebp
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [szChatFilled]
    call ga_line_eq
    and  ebx, eax
    mov  eax, [worldRebuildCount]
    sub  eax, [rsp+FP_OLDREB]
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [fillRepTbls]
    mov  rdx, [rax + r13*8]
    lea  rax, [fillRepCnts]
    mov  r8d, [rax + r13*4]
    lea  rcx, [rsp+FP_WORLD]
    call fp_check_tbl
    and  ebx, eax
    lea  rcx, [rsp+FP_BAG]
    call ga_bag_eq_snap
    and  ebx, eax
    mov  eax, [selSlot]
    cmp  eax, [rsp+FP_SELSLOT]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [selBlock]
    cmp  eax, [rsp+FP_SELBLOCK]
    sete al
    movzx eax, al
    and  ebx, eax
    inc  r13d
    cmp  r13d, FILL_REP_COUNT
    jb   .fp_rep_loop
    and  [fillProof], ebx

    ; ================= single unified restore tail ==========================
.fp_restore:
    cld
    lea  rcx, [rsp+FP_WORLD]
    call fp_restore_world
    call world_rebuild
    ; ---- after the one final rebuild: quads back to the entry snapshot,
    ;      live region byte-identical to snapshot, total rebuilds = 4 + 1
    mov  eax, [quadCount]
    cmp  eax, [rsp+FP_QUADS]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  dword [rsp+FP_BOX], 1
    mov  dword [rsp+FP_BOX+4], 0
    lea  rcx, [rsp+FP_WORLD]
    lea  rdx, [rsp+FP_BOX]
    call fp_check_box
    and  ebx, eax
    mov  eax, [worldRebuildCount]
    sub  eax, [rsp+FP_REBUILDS]
    cmp  eax, FILL_OK_COUNT+FILL_REP_COUNT+1
    sete al
    movzx eax, al
    and  ebx, eax
    and  [fillProof], ebx
    ; ---- restore bag, selection
    lea  rsi, [rsp+FP_BAG]
    lea  rdi, [hotbar]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rsp+FP_BAG+24]
    lea  rdi, [hotbarCount]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rsp+FP_BAG+48]
    lea  rdi, [hotbarDur]
    mov  ecx, 24
    rep  movsb
    mov  eax, [rsp+FP_SELSLOT]
    mov  [selSlot], eax
    mov  eax, [rsp+FP_SELBLOCK]
    mov  [selBlock], eax
    ; ---- restore chat scrollback/input/cmdTok/scalars, toast and RNG
    lea  rsi, [rsp+FP_CHATLINES]
    lea  rdi, [chatLines]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [rsp+FP_CHATBUF]
    lea  rdi, [chatBuf]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [rsp+FP_CMDTOK]
    lea  rdi, [cmdTok]
    mov  ecx, 24
    rep  movsb
    mov  eax, [rsp+FP_CHATCOUNT]
    mov  [chatCount], eax
    mov  eax, [rsp+FP_CHATHOLD]
    mov  [chatHold], eax
    mov  eax, [rsp+FP_CHATLEN_O]
    mov  [chatLen], eax
    mov  eax, [rsp+FP_CHATOPEN]
    mov  [chatOpen], eax
    mov  eax, [rsp+FP_CHATPREV]
    mov  [chatPrev], eax
    mov  eax, [rsp+FP_TOASTT]
    mov  [toastT], eax
    mov  rax, [rsp+FP_TOASTSTR]
    mov  [toastStr], rax
    mov  eax, [rsp+FP_RANDSEED]
    mov  [randSeed], eax
    mov  eax, [rsp+FP_SHEEPRAND]
    mov  [sheepRandSeed], eax
    mov  eax, [rsp+FP_SAVEDRAND]
    mov  [savedRand], eax
    mov  eax, [rsp+FP_NIGHTRNG]
    mov  [nightRng], eax
    add  rsp, FP_FRAME
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ===========================================================================
; M132 qol_probe - isolated closure probe for /heal, /clear and two-line /help
;   (playtest frame 20, right after fill_probe).  Every command goes through
;   the real chat_exec:
;     A) /heal at pHealth=5 -> return 1, one reply line HEALED, chatHold=600,
;        pHealth=20, regenT cleared to 0; hurtFlash/armor/position/bag/selection
;        untouched.  The trailing-spaces form "/heal   " also succeeds.
;        Six malformed forms ("/heal x", "/heal 1 2", "/heal 20", "/heal0",
;        "/heal 5x", "/heal   x") each return 1, reply HEAL TAKES NO
;        ARGUMENTS and leave pHealth=5, regenT sentinel, hurtFlash, armor and
;        the entry bag byte-identical.
;     B) Six real /give commands fill all six hotbar slots (17x1 dur32, 18x1
;        dur64, 16x2, 19x3, 10x4, 23x5); select slot 3.  "/clear" then returns
;        1, replies CLEARED, chatHold=600 and zeroes all six ids/counts/durs
;        plus selSlot/selBlock=0, leaving sentinel health/regenT/hurtFlash,
;        world rebuild/quad counters and item counters untouched.  The trailing
;        spaces form "/clear   " succeeds too.  Six malformed forms ("/clear
;        x", "/clear 1", "/clear 3x", "/clearx", "/clear   x", "/clear 1 2")
;        each reply CLEAR TAKES NO ARGUMENTS, keep the whole 72-byte bag,
;        selection (slot 3, id 19) and sentinel player fields unchanged.
;     C) "/help" returns 1, chatCount+2, chatHold=600; the last two ring lines
;        are byte-exact szChatHelp then szChatHelp2, both <= 71 chars; line 1
;        advertises GIVE/TP/TIME/CRAFT/SUMMON/WEATHER and line 2 contains
;        /FILL and /HEAL /CLEAR.
;   Everything is snapshotted at entry and restored at the single .ql_restore
;   tail: player health/regenT/hurtFlash/armor/position/yaw/pitch, 72 B bag,
;   selSlot/selBlock, chatLines/chatBuf/cmdTok and all chat scalars, toastT/
;   toastStr, RNG globals and runtime counters.  After restoring, every field
;   is compared against its snapshot; qolProof is initialised to 0 and only
;   written from the strict AND accumulator ebx after all sections and the
;   restore verification.  No world, mob, item pool or sound call is made.
;   Six pushes (48) + 760 = 808 -> rsp 0 mod 16 at every call; [rsp..31] is
;   free Win64 home space and locals start at +32.
; ===========================================================================
%define QP_HEALTH      32
%define QP_REGENT      36
%define QP_HURTFLASH   40
%define QP_ARMOR       44
%define QP_PX          48
%define QP_PY          52
%define QP_PZ          56
%define QP_PYAW        60
%define QP_PPITCH      64
%define QP_TMP0        72
%define QP_TMP1        76
%define QP_BAG         80
%define QP_CHATBUF     152
%define QP_CMDTOK      224
%define QP_CHATLINES   248
%define QP_SELSLOT     536
%define QP_SELBLOCK    540
%define QP_CHATCOUNT   544
%define QP_CHATHOLD    548
%define QP_CHATLEN_O   552
%define QP_CHATOPEN    556
%define QP_CHATPREV    560
%define QP_TOASTT      564
%define QP_TOASTSTR    568
%define QP_RANDSEED    576
%define QP_SHEEPRAND   580
%define QP_SAVEDRAND   584
%define QP_NIGHTRNG    588
%define QP_APPLERNG    592
%define QP_QUADS       596
%define QP_REBUILDS    600
%define QP_MOBHITS     604
%define QP_MOBKILLED   608
%define QP_MOBHURT     612
%define QP_SFX         616
%define QP_MOBSTEPUPS  620
%define QP_MOBDETOURS  624
%define QP_MOBGROANS   628
%define QP_ZOMBIETICKS 632
%define QP_ITEMPICKED  636
%define QP_ITEMSPAWNED 640
%define QP_CHATGIVE    644
%define QP_CHATGIVEBIG 648
%define QP_CHATTP      652
%define QP_CHATTPCLAMP 656
%define QP_CHATRX      660
%define QP_CHATSENT    664
%define QP_WNDCHARS    668
%define QP_TMPCOUNT    672
%define QP_KNOWNBAG    680
%define QP_FRAME       760
%define QOL_HEAL_BAD_COUNT 6
%define QOL_CLEAR_BAD_COUNT 6

%macro QP_AND_EQ32 2
    mov  eax, %1
    cmp  eax, %2
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro

%macro QP_AND_EQ64 2
    mov  rax, %1
    cmp  rax, %2
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro

; qp_memeq - RCX=live bytes, RDX=snapshot bytes, R8D=length. EAX=1 when equal.
;   Leaf, volatile registers only; EBX is preserved.
qp_memeq:
    test r8d, r8d
    jz   .yes
.loop:
    mov  r9b, [rcx]
    cmp  r9b, [rdx]
    jne  .no
    inc  rcx
    inc  rdx
    dec  r8d
    jnz  .loop
.yes:
    mov  eax, 1
    ret
.no:
    xor  eax, eax
    ret

; qp_feed_bag - fill the bag with six real /give commands through chat_exec.
;   EAX=1 when all six returned 1; chat effects (six reply lines) stay visible
;   to the caller's assertions.  RBX/R12 saved.
qp_feed_bag:
    push rbx
    push r12
    sub  rsp, 40
    mov  ebx, 1
    xor  r12d, r12d
.feed_loop:
    lea  rax, [qolGiveCmds]
    mov  rcx, [rax + r12*8]
    call chat_exec
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    inc  r12d
    cmp  r12d, 6
    jb   .feed_loop
    mov  eax, ebx
    add  rsp, 40
    pop  r12
    pop  rbx
    ret

qol_probe:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, QP_FRAME
    cld
    mov  dword [qolProof], 0
    mov  ebx, 1
    ; ---- entry snapshot: player/position/armor
    mov  eax, [pHealth]
    mov  [rsp+QP_HEALTH], eax
    mov  eax, [regenT]
    mov  [rsp+QP_REGENT], eax
    mov  eax, [hurtFlash]
    mov  [rsp+QP_HURTFLASH], eax
    mov  eax, [armorHp]
    mov  [rsp+QP_ARMOR], eax
    mov  eax, [pX]
    mov  [rsp+QP_PX], eax
    mov  eax, [pY]
    mov  [rsp+QP_PY], eax
    mov  eax, [pZ]
    mov  [rsp+QP_PZ], eax
    mov  eax, [pYaw]
    mov  [rsp+QP_PYAW], eax
    mov  eax, [pPitch]
    mov  [rsp+QP_PPITCH], eax
    ; ---- entry snapshot: bag + selection
    lea  rcx, [rsp+QP_BAG]
    call ga_save_bag
    mov  eax, [selSlot]
    mov  [rsp+QP_SELSLOT], eax
    mov  eax, [selBlock]
    mov  [rsp+QP_SELBLOCK], eax
    ; ---- entry snapshot: chat scrollback/input/scratch + scalars
    lea  rsi, [chatLines]
    lea  rdi, [rsp+QP_CHATLINES]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [chatBuf]
    lea  rdi, [rsp+QP_CHATBUF]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [cmdTok]
    lea  rdi, [rsp+QP_CMDTOK]
    mov  ecx, 24
    rep  movsb
    mov  eax, [chatCount]
    mov  [rsp+QP_CHATCOUNT], eax
    mov  eax, [chatHold]
    mov  [rsp+QP_CHATHOLD], eax
    mov  eax, [chatLen]
    mov  [rsp+QP_CHATLEN_O], eax
    mov  eax, [chatOpen]
    mov  [rsp+QP_CHATOPEN], eax
    mov  eax, [chatPrev]
    mov  [rsp+QP_CHATPREV], eax
    mov  eax, [toastT]
    mov  [rsp+QP_TOASTT], eax
    mov  rax, [toastStr]
    mov  [rsp+QP_TOASTSTR], rax
    ; ---- entry snapshot: RNG + counters
    mov  eax, [randSeed]
    mov  [rsp+QP_RANDSEED], eax
    mov  eax, [sheepRandSeed]
    mov  [rsp+QP_SHEEPRAND], eax
    mov  eax, [savedRand]
    mov  [rsp+QP_SAVEDRAND], eax
    mov  eax, [nightRng]
    mov  [rsp+QP_NIGHTRNG], eax
    mov  eax, [appleRng]
    mov  [rsp+QP_APPLERNG], eax
    mov  eax, [quadCount]
    mov  [rsp+QP_QUADS], eax
    mov  eax, [worldRebuildCount]
    mov  [rsp+QP_REBUILDS], eax
    mov  eax, [mobHits]
    mov  [rsp+QP_MOBHITS], eax
    mov  eax, [mobKilled]
    mov  [rsp+QP_MOBKILLED], eax
    mov  eax, [mobHurt]
    mov  [rsp+QP_MOBHURT], eax
    mov  eax, [sfxPlays]
    mov  [rsp+QP_SFX], eax
    mov  eax, [mobStepUps]
    mov  [rsp+QP_MOBSTEPUPS], eax
    mov  eax, [mobDetours]
    mov  [rsp+QP_MOBDETOURS], eax
    mov  eax, [mobGroans]
    mov  [rsp+QP_MOBGROANS], eax
    mov  eax, [zombieTicks]
    mov  [rsp+QP_ZOMBIETICKS], eax
    mov  eax, [itemPicked]
    mov  [rsp+QP_ITEMPICKED], eax
    mov  eax, [itemSpawned]
    mov  [rsp+QP_ITEMSPAWNED], eax
    mov  eax, [chatGive]
    mov  [rsp+QP_CHATGIVE], eax
    mov  eax, [chatGiveBig]
    mov  [rsp+QP_CHATGIVEBIG], eax
    mov  eax, [chatTp]
    mov  [rsp+QP_CHATTP], eax
    mov  eax, [chatTpClamp]
    mov  [rsp+QP_CHATTPCLAMP], eax
    mov  eax, [chatRx]
    mov  [rsp+QP_CHATRX], eax
    mov  eax, [chatSent]
    mov  [rsp+QP_CHATSENT], eax
    mov  eax, [wndChars]
    mov  [rsp+QP_WNDCHARS], eax

    ; ================= A1) /heal: pHealth 5 -> 20, regenT cleared ==========
    mov  dword [pHealth], 5
    mov  dword [regenT], 0x3F000000     ; sentinel 0.5f
    mov  dword [hurtFlash], 0x3F000000  ; must stay untouched
    mov  dword [armorHp], 7             ; must stay untouched
    mov  ebp, [chatCount]
    lea  rcx, [qolCmdHeal]
    call chat_exec
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, ebp
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [szChatHealed]
    call ga_line_eq
    and  ebx, eax
    cmp  dword [pHealth], 20
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [regenT]
    test eax, eax
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [hurtFlash], 0x3F000000
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [armorHp], 7
    sete al
    movzx eax, al
    and  ebx, eax
    QP_AND_EQ32 [pX], [rsp+QP_PX]
    QP_AND_EQ32 [pY], [rsp+QP_PY]
    QP_AND_EQ32 [pZ], [rsp+QP_PZ]
    lea  rcx, [rsp+QP_BAG]
    call ga_bag_eq_snap
    and  ebx, eax
    mov  ecx, [rsp+QP_SELSLOT]
    mov  edx, [rsp+QP_SELBLOCK]
    call ga_sel_eq
    and  ebx, eax

    ; ================= A2) "/heal   " (trailing spaces) also succeeds ======
    mov  dword [pHealth], 5
    mov  dword [regenT], 0x3F000000
    mov  dword [hurtFlash], 0x3F000000
    mov  dword [armorHp], 7
    mov  ebp, [chatCount]
    lea  rcx, [qolCmdHealPad]
    call chat_exec
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, ebp
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [szChatHealed]
    call ga_line_eq
    and  ebx, eax
    cmp  dword [pHealth], 20
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [regenT]
    test eax, eax
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [hurtFlash], 0x3F000000
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [armorHp], 7
    sete al
    movzx eax, al
    and  ebx, eax

    ; ================= A3) malformed /heal: exact error, health kept ========
    mov  dword [pHealth], 5
    mov  dword [regenT], 0x3F000000
    mov  dword [hurtFlash], 0x3F000000
    mov  dword [armorHp], 7
    xor  r13d, r13d
.ql_heal_bad:
    mov  dword [pHealth], 5
    mov  dword [regenT], 0x3F000000
    lea  rax, [qolHealBadCmds]
    mov  rcx, [rax + r13*8]
    mov  ebp, [chatCount]
    call chat_exec
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, ebp
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [szChatHealArgs]
    call ga_line_eq
    and  ebx, eax
    cmp  dword [pHealth], 5
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [regenT], 0x3F000000
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [hurtFlash], 0x3F000000
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [armorHp], 7
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rcx, [rsp+QP_BAG]
    call ga_bag_eq_snap
    and  ebx, eax
    inc  r13d
    cmp  r13d, QOL_HEAL_BAD_COUNT
    jb   .ql_heal_bad

    ; ================= B1) six real /give commands, then /clear ============
    call ga_clear_bag
    mov  ebp, [chatCount]
    call qp_feed_bag
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, ebp
    add  ecx, 6
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    ; all six slots must be non-empty with the exact ids/counts/durs
    xor  ecx, ecx
    mov  edx, 17
    mov  r8d, 1
    mov  r9d, 32
    call ga_check_slot
    and  ebx, eax
    mov  ecx, 1
    mov  edx, 18
    mov  r8d, 1
    mov  r9d, 64
    call ga_check_slot
    and  ebx, eax
    mov  ecx, 2
    mov  edx, 16
    mov  r8d, 2
    xor  r9d, r9d
    call ga_check_slot
    and  ebx, eax
    mov  ecx, 3
    mov  edx, 19
    mov  r8d, 3
    xor  r9d, r9d
    call ga_check_slot
    and  ebx, eax
    mov  ecx, 4
    mov  edx, 10
    mov  r8d, 4
    xor  r9d, r9d
    call ga_check_slot
    and  ebx, eax
    mov  ecx, 5
    mov  edx, 23
    mov  r8d, 5
    xor  r9d, r9d
    call ga_check_slot
    and  ebx, eax
    ; select slot 3 (id 19) so clearing must reset a non-zero selection
    mov  ecx, 19
    call set_sel_block
    mov  ecx, 3
    mov  edx, 19
    call ga_sel_eq
    and  ebx, eax
    ; player sentinels must survive /clear
    mov  dword [pHealth], 13
    mov  dword [regenT], 0x3F000000
    mov  dword [hurtFlash], 0x3F400000
    mov  ebp, [chatCount]
    lea  rcx, [qolCmdClear]
    call chat_exec
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, ebp
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [szChatCleared]
    call ga_line_eq
    and  ebx, eax
    xor  edx, edx
    call ga_empty_slots
    and  ebx, eax
    xor  ecx, ecx
    xor  edx, edx
    call ga_sel_eq
    and  ebx, eax
    cmp  dword [pHealth], 13
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [regenT], 0x3F000000
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [hurtFlash], 0x3F400000
    sete al
    movzx eax, al
    and  ebx, eax
    QP_AND_EQ32 [worldRebuildCount], [rsp+QP_REBUILDS]
    QP_AND_EQ32 [quadCount], [rsp+QP_QUADS]
    QP_AND_EQ32 [itemPicked], [rsp+QP_ITEMPICKED]
    QP_AND_EQ32 [itemSpawned], [rsp+QP_ITEMSPAWNED]

    ; ================= B2) "/clear   " (trailing spaces) also succeeds =====
    call ga_clear_bag
    call qp_feed_bag
    and  ebx, eax
    mov  ecx, 19
    call set_sel_block
    mov  ebp, [chatCount]
    lea  rcx, [qolCmdClearPad]
    call chat_exec
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, ebp
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [szChatCleared]
    call ga_line_eq
    and  ebx, eax
    xor  edx, edx
    call ga_empty_slots
    and  ebx, eax
    xor  ecx, ecx
    xor  edx, edx
    call ga_sel_eq
    and  ebx, eax

    ; ================= B3) malformed /clear: exact error, bag unchanged =====
    call ga_clear_bag
    call qp_feed_bag
    and  ebx, eax
    mov  ecx, 19
    call set_sel_block
    lea  rcx, [rsp+QP_KNOWNBAG]
    call ga_save_bag
    mov  dword [pHealth], 13
    mov  dword [regenT], 0x3F000000
    mov  dword [hurtFlash], 0x3F400000
    xor  r13d, r13d
.ql_clear_bad:
    lea  rax, [qolClearBadCmds]
    mov  rcx, [rax + r13*8]
    mov  ebp, [chatCount]
    call chat_exec
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, ebp
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [szChatClearArgs]
    call ga_line_eq
    and  ebx, eax
    lea  rcx, [rsp+QP_KNOWNBAG]
    call ga_bag_eq_snap
    and  ebx, eax
    mov  ecx, 3
    mov  edx, 19
    call ga_sel_eq
    and  ebx, eax
    cmp  dword [pHealth], 13
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [regenT], 0x3F000000
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [hurtFlash], 0x3F400000
    sete al
    movzx eax, al
    and  ebx, eax
    inc  r13d
    cmp  r13d, QOL_CLEAR_BAD_COUNT
    jb   .ql_clear_bad

    ; ================= C) /help: two byte-exact lines, chatCount+2 ==========
    mov  eax, [chatCount]
    mov  [rsp+QP_TMPCOUNT], eax
    lea  rcx, [qolCmdHelp]
    call chat_exec
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, [rsp+QP_TMPCOUNT]
    add  ecx, 2
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    call summon_prev_line_ptr
    mov  r15, rax
    mov  rcx, r15
    lea  rdx, [szChatHelp]
    call summon_streq
    and  ebx, eax
    mov  rcx, r15
    lea  rdx, [qolNeedleGive]
    call fp_contains
    and  ebx, eax
    mov  rcx, r15
    lea  rdx, [qolNeedleTp]
    call fp_contains
    and  ebx, eax
    mov  rcx, r15
    lea  rdx, [qolNeedleTime]
    call fp_contains
    and  ebx, eax
    mov  rcx, r15
    lea  rdx, [qolNeedleCraft]
    call fp_contains
    and  ebx, eax
    mov  rcx, r15
    lea  rdx, [qolNeedleSummon]
    call fp_contains
    and  ebx, eax
    mov  rcx, r15
    lea  rdx, [qolNeedleWeather]
    call fp_contains
    and  ebx, eax
    call summon_last_line_ptr
    mov  r14, rax
    mov  rcx, r14
    lea  rdx, [szChatHelp2]
    call summon_streq
    and  ebx, eax
    mov  rcx, r14
    lea  rdx, [qolNeedleHealClear]
    call fp_contains
    and  ebx, eax
    mov  rcx, r14
    lea  rdx, [qolNeedleFill]
    call fp_contains
    and  ebx, eax
    lea  rcx, [szChatHelp]
    call ga_strlen
    cmp  eax, 71
    setbe al
    movzx eax, al
    and  ebx, eax
    lea  rcx, [szChatHelp2]
    call ga_strlen
    cmp  eax, 71
    setbe al
    movzx eax, al
    and  ebx, eax

    ; ================= single unified restore tail ==========================
.ql_restore:
    cld
    ; ---- restore bag + selection
    lea  rsi, [rsp+QP_BAG]
    lea  rdi, [hotbar]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rsp+QP_BAG+24]
    lea  rdi, [hotbarCount]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rsp+QP_BAG+48]
    lea  rdi, [hotbarDur]
    mov  ecx, 24
    rep  movsb
    mov  eax, [rsp+QP_SELSLOT]
    mov  [selSlot], eax
    mov  eax, [rsp+QP_SELBLOCK]
    mov  [selBlock], eax
    ; ---- restore chat scrollback/input/scratch + scalars
    lea  rsi, [rsp+QP_CHATLINES]
    lea  rdi, [chatLines]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [rsp+QP_CHATBUF]
    lea  rdi, [chatBuf]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [rsp+QP_CMDTOK]
    lea  rdi, [cmdTok]
    mov  ecx, 24
    rep  movsb
    mov  eax, [rsp+QP_CHATCOUNT]
    mov  [chatCount], eax
    mov  eax, [rsp+QP_CHATHOLD]
    mov  [chatHold], eax
    mov  eax, [rsp+QP_CHATLEN_O]
    mov  [chatLen], eax
    mov  eax, [rsp+QP_CHATOPEN]
    mov  [chatOpen], eax
    mov  eax, [rsp+QP_CHATPREV]
    mov  [chatPrev], eax
    mov  eax, [rsp+QP_TOASTT]
    mov  [toastT], eax
    mov  rax, [rsp+QP_TOASTSTR]
    mov  [toastStr], rax
    ; ---- restore player/armor/position
    mov  eax, [rsp+QP_HEALTH]
    mov  [pHealth], eax
    mov  eax, [rsp+QP_REGENT]
    mov  [regenT], eax
    mov  eax, [rsp+QP_HURTFLASH]
    mov  [hurtFlash], eax
    mov  eax, [rsp+QP_ARMOR]
    mov  [armorHp], eax
    mov  eax, [rsp+QP_PX]
    mov  [pX], eax
    mov  eax, [rsp+QP_PY]
    mov  [pY], eax
    mov  eax, [rsp+QP_PZ]
    mov  [pZ], eax
    mov  eax, [rsp+QP_PYAW]
    mov  [pYaw], eax
    mov  eax, [rsp+QP_PPITCH]
    mov  [pPitch], eax
    ; ---- restore RNG + counters
    mov  eax, [rsp+QP_RANDSEED]
    mov  [randSeed], eax
    mov  eax, [rsp+QP_SHEEPRAND]
    mov  [sheepRandSeed], eax
    mov  eax, [rsp+QP_SAVEDRAND]
    mov  [savedRand], eax
    mov  eax, [rsp+QP_NIGHTRNG]
    mov  [nightRng], eax
    mov  eax, [rsp+QP_APPLERNG]
    mov  [appleRng], eax
    mov  eax, [rsp+QP_QUADS]
    mov  [quadCount], eax
    mov  eax, [rsp+QP_REBUILDS]
    mov  [worldRebuildCount], eax
    mov  eax, [rsp+QP_MOBHITS]
    mov  [mobHits], eax
    mov  eax, [rsp+QP_MOBKILLED]
    mov  [mobKilled], eax
    mov  eax, [rsp+QP_MOBHURT]
    mov  [mobHurt], eax
    mov  eax, [rsp+QP_SFX]
    mov  [sfxPlays], eax
    mov  eax, [rsp+QP_MOBSTEPUPS]
    mov  [mobStepUps], eax
    mov  eax, [rsp+QP_MOBDETOURS]
    mov  [mobDetours], eax
    mov  eax, [rsp+QP_MOBGROANS]
    mov  [mobGroans], eax
    mov  eax, [rsp+QP_ZOMBIETICKS]
    mov  [zombieTicks], eax
    mov  eax, [rsp+QP_ITEMPICKED]
    mov  [itemPicked], eax
    mov  eax, [rsp+QP_ITEMSPAWNED]
    mov  [itemSpawned], eax
    mov  eax, [rsp+QP_CHATGIVE]
    mov  [chatGive], eax
    mov  eax, [rsp+QP_CHATGIVEBIG]
    mov  [chatGiveBig], eax
    mov  eax, [rsp+QP_CHATTP]
    mov  [chatTp], eax
    mov  eax, [rsp+QP_CHATTPCLAMP]
    mov  [chatTpClamp], eax
    mov  eax, [rsp+QP_CHATRX]
    mov  [chatRx], eax
    mov  eax, [rsp+QP_CHATSENT]
    mov  [chatSent], eax
    mov  eax, [rsp+QP_WNDCHARS]
    mov  [wndChars], eax
    ; ---- verify the restored state is byte-identical to the entry snapshot
    lea  rcx, [rsp+QP_BAG]
    call ga_bag_eq_snap
    and  ebx, eax
    mov  ecx, [rsp+QP_SELSLOT]
    mov  edx, [rsp+QP_SELBLOCK]
    call ga_sel_eq
    and  ebx, eax
    lea  rcx, [chatLines]
    lea  rdx, [rsp+QP_CHATLINES]
    mov  r8d, CHATMAX*CHATLEN
    call qp_memeq
    and  ebx, eax
    lea  rcx, [chatBuf]
    lea  rdx, [rsp+QP_CHATBUF]
    mov  r8d, CHATLEN
    call qp_memeq
    and  ebx, eax
    lea  rcx, [cmdTok]
    lea  rdx, [rsp+QP_CMDTOK]
    mov  r8d, 24
    call qp_memeq
    and  ebx, eax
    QP_AND_EQ32 [pHealth], [rsp+QP_HEALTH]
    QP_AND_EQ32 [regenT], [rsp+QP_REGENT]
    QP_AND_EQ32 [hurtFlash], [rsp+QP_HURTFLASH]
    QP_AND_EQ32 [armorHp], [rsp+QP_ARMOR]
    QP_AND_EQ32 [pX], [rsp+QP_PX]
    QP_AND_EQ32 [pY], [rsp+QP_PY]
    QP_AND_EQ32 [pZ], [rsp+QP_PZ]
    QP_AND_EQ32 [pYaw], [rsp+QP_PYAW]
    QP_AND_EQ32 [pPitch], [rsp+QP_PPITCH]
    QP_AND_EQ32 [chatCount], [rsp+QP_CHATCOUNT]
    QP_AND_EQ32 [chatHold], [rsp+QP_CHATHOLD]
    QP_AND_EQ32 [chatLen], [rsp+QP_CHATLEN_O]
    QP_AND_EQ32 [chatOpen], [rsp+QP_CHATOPEN]
    QP_AND_EQ32 [chatPrev], [rsp+QP_CHATPREV]
    QP_AND_EQ32 [toastT], [rsp+QP_TOASTT]
    QP_AND_EQ64 [toastStr], [rsp+QP_TOASTSTR]
    QP_AND_EQ32 [randSeed], [rsp+QP_RANDSEED]
    QP_AND_EQ32 [sheepRandSeed], [rsp+QP_SHEEPRAND]
    QP_AND_EQ32 [savedRand], [rsp+QP_SAVEDRAND]
    QP_AND_EQ32 [nightRng], [rsp+QP_NIGHTRNG]
    QP_AND_EQ32 [appleRng], [rsp+QP_APPLERNG]
    QP_AND_EQ32 [quadCount], [rsp+QP_QUADS]
    QP_AND_EQ32 [worldRebuildCount], [rsp+QP_REBUILDS]
    QP_AND_EQ32 [mobHits], [rsp+QP_MOBHITS]
    QP_AND_EQ32 [mobKilled], [rsp+QP_MOBKILLED]
    QP_AND_EQ32 [mobHurt], [rsp+QP_MOBHURT]
    QP_AND_EQ32 [sfxPlays], [rsp+QP_SFX]
    QP_AND_EQ32 [mobStepUps], [rsp+QP_MOBSTEPUPS]
    QP_AND_EQ32 [mobDetours], [rsp+QP_MOBDETOURS]
    QP_AND_EQ32 [mobGroans], [rsp+QP_MOBGROANS]
    QP_AND_EQ32 [zombieTicks], [rsp+QP_ZOMBIETICKS]
    QP_AND_EQ32 [itemPicked], [rsp+QP_ITEMPICKED]
    QP_AND_EQ32 [itemSpawned], [rsp+QP_ITEMSPAWNED]
    QP_AND_EQ32 [chatGive], [rsp+QP_CHATGIVE]
    QP_AND_EQ32 [chatGiveBig], [rsp+QP_CHATGIVEBIG]
    QP_AND_EQ32 [chatTp], [rsp+QP_CHATTP]
    QP_AND_EQ32 [chatTpClamp], [rsp+QP_CHATTPCLAMP]
    QP_AND_EQ32 [chatRx], [rsp+QP_CHATRX]
    QP_AND_EQ32 [chatSent], [rsp+QP_CHATSENT]
    QP_AND_EQ32 [wndChars], [rsp+QP_WNDCHARS]
    mov  [qolProof], ebx            ; 1 only when every section AND restore passed
    add  rsp, QP_FRAME
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ===========================================================================
; M133 spider_probe - isolated closure probe for the type-6 Spider
;   (playtest frame 20, right after qol_probe).
;   A) real chat_exec("/summon spider") -> SUMMONED SPIDER, type 6, clean
;      initialization including the three runtime timers, mobCount+1, safe slot
;   B) real pig_tick: zombie vs spider from the same flat start; spider pounce
;      gives 3.4 speed for 0.5 s (mobSpiderLeap/ pigSpeedNow observed), then
;      returns to 2.1 while mobSpiderCd still runs; spider displacement clearly
;      exceeds zombie and no arrow is fired
;   C) touching spider bites through real player_hurt(3): 20->17, per-mob 1.0 s
;      cooldown blocks further bites, then refires (17->14); armor 1 -> 0 and
;      20->18 with TUNIC BROKEN toast
;   D) spider ignored by mob_count_zombies / zombie_burn_tick (day and night),
;      drops nothing, does not flee when damaged, never shoots; lethal
;      mob_damage compacts a marker mob with all new timers copied
;   E) natural night spawn N=6->6, N=12->6, N=15->5 (5 beats 6/3), N=7->1
;   Every assertion ANDs into ebx (start 1); all paths reach the single
;   .sd_restore tail, which restores the entry snapshot and verifies it before
;   writing [spiderProof].  Frame layout keeps [rsp..31] free.
; ===========================================================================
%define SDP_PX 32
%define SDP_PY 36
%define SDP_PZ 40
%define SDP_PYAW 44
%define SDP_PPITCH 48
%define SDP_PVX 52
%define SDP_PVY 56
%define SDP_PVZ 60
%define SDP_PEYEX 64
%define SDP_PEYEY 68
%define SDP_PEYEZ 72
%define SDP_PONGROUND 76
%define SDP_PHEALTH 80
%define SDP_PDEATHS 84
%define SDP_PFALLSTART 88
%define SDP_INWATER 92
%define SDP_DELTAT 96
%define SDP_GRAVITYDT 100
%define SDP_ARMORHP 104
%define SDP_HURTFLASH 108
%define SDP_REGENT 112
%define SDP_TOASTT 116
%define SDP_TOASTSTR 120
%define SDP_MOBCOUNT 128
%define SDP_CURMOBIDX 132
%define SDP_CHATCOUNT 136
%define SDP_CHATHOLD 140
%define SDP_CHATLEN 144
%define SDP_CHATOPEN 148
%define SDP_CHATPREV 152
%define SDP_SELSLOT 156
%define SDP_SELBLOCK 160
%define SDP_TMP0 164
%define SDP_TMP1 168
%define SDP_TMP2 172
%define SDP_TMP3 176
%define SDP_TMP4 180
%define SDP_MOBHITS 192
%define SDP_MOBKILLED 196
%define SDP_MOBHURT 200
%define SDP_SFXPLAYS 204
%define SDP_MOBSTEPUPS 208
%define SDP_MOBDETOURS 212
%define SDP_MOBGROANS 216
%define SDP_ZOMBIETICKS 220
%define SDP_RANDSEED 224
%define SDP_SHEEPRAND 228
%define SDP_SAVEDRAND 232
%define SDP_NIGHTRNG 236
%define SDP_NIGHTT 240
%define SDP_DAYFACTOR 244
%define SDP_SPAWNSEQ 248
%define SDP_BURNT 252
%define SDP_ITEMPICKED 256
%define SDP_ITEMSPAWNED 260
%define SDP_DAYTIME 264
%define SDP_WEATHERFORCE 268
%define SDP_RAINON 272
%define SDP_RAINT 276
%define SDP_RAINFADE 280
%define SDP_LIGHTNING 284
%define SDP_RAINFREEZE 288
%define SDP_SNOWON 292
%define SDP_SNOWT 296
%define SDP_SNOWFADE 300
%define SDP_BITECD 304
%define SDP_GROANCD 308
%define SDP_HERDMOVED 312
%define SDP_PIGMOVED 316
%define SDP_SCRIPTMODE 320
%define SDP_MUTED 324
%define SDP_APPLERNG 328
%define SDP_STARTX 332
%define SDP_DISPZ 336
%define SDP_DISPS 340
%define SDP_PIG_BASE 384
%define SDP_MOB_BASE 448
%define SDP_NEW_BASE 1344
%define SDP_ARROW_BASE 1536
%define SDP_ITEM_BASE 2048
%define SDP_INV_BASE 2560
%define SDP_CHATLINES 2640
%define SDP_CHATBUF 2928
%define SDP_CMDTOK 3000
%define SDP_PART_BASE 3024
%define SDP_PARTNEXT 5136
%define SDP_PSPD 5140
%define SDP_FRAME 5240

%macro SD_EQ 2
    mov  eax, %1
    cmp  eax, %2
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro
%macro SD_EQM 2
    mov  eax, [%1]
    cmp  eax, [%2]
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro
%macro SD_Z 1
    cmp  dword %1, 0
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro

spider_new_save:
    cld
    lea  rsi, [mobSpiderCd]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobSpiderLeap]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobSpiderBiteCd]
    mov  ecx, 64
    rep  movsb
    ret

spider_new_restore:
    cld
    lea  rdi, [mobSpiderCd]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [mobSpiderLeap]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [mobSpiderBiteCd]
    mov  ecx, 64
    rep  movsb
    ret

spider_new_equal:
    cld
    lea  rdi, [mobSpiderCd]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [mobSpiderLeap]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [mobSpiderBiteCd]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    mov  eax, 1
    ret
.no:
    xor  eax, eax
    ret

; sp_make_mob - ECX=slot, EDX=type, XMM0/1/2=x/y/z. Leaf, volatile only.
sp_make_mob:
    lea  rax, [mobX]
    movss [rax + rcx*4], xmm0
    lea  rax, [mobY]
    movss [rax + rcx*4], xmm1
    lea  rax, [mobZ]
    movss [rax + rcx*4], xmm2
    lea  rax, [mobYaw]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobTimer]
    mov  dword [rax + rcx*4], 0x3F000000
    lea  rax, [mobMoving]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobLegPhase]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobType]
    mov  [rax + rcx*4], edx
    lea  rax, [mobHp]
    mov  dword [rax + rcx*4], 3
    lea  rax, [mobFlee]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobFuse]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobShootCd]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobSpiderCd]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobSpiderLeap]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobSpiderBiteCd]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobDetour]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobDetourSide]
    mov  dword [rax + rcx*4], 0
    ret

; spider_find_flat - read-only world scan: find 7 consecutive +x columns with
;   the same top solid height and two free cells above it.  Stores the first
;   column centre and feet height into spiderFlatX/Y/Z; EAX=1 when found.
spider_find_flat:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 40
    mov  r12d, 2
.xloop:
    mov  eax, [wxDim]
    sub  eax, 8
    cmp  r12d, eax
    jg   .none
    mov  r13d, 2
.zloop:
    mov  eax, [wzDim]
    sub  eax, 3
    cmp  r13d, eax
    jg   .xnext
    mov  r14d, [syDim]
    sub  r14d, 3
.yloop:
    cmp  r14d, 1
    jl   .znext
    mov  ecx, r12d
    mov  edx, r14d
    mov  r8d, r13d
    call summon_solid_at
    test eax, eax
    jz   .ydec
    mov  ecx, r12d
    lea  edx, [r14d + 1]
    mov  r8d, r13d
    call summon_solid_at
    test eax, eax
    jnz  .ydec
    mov  ecx, r12d
    lea  edx, [r14d + 2]
    mov  r8d, r13d
    call summon_solid_at
    test eax, eax
    jnz  .ydec
    ; ---- candidate surface: check the next six columns at the same height
    mov  r15d, 1
.kloop:
    cmp  r15d, 7
    jge  .found
    lea  ecx, [r12d + r15d]
    mov  edx, r14d
    mov  r8d, r13d
    call summon_solid_at
    test eax, eax
    jz   .znext
    lea  ecx, [r12d + r15d]
    lea  edx, [r14d + 1]
    mov  r8d, r13d
    call summon_solid_at
    test eax, eax
    jnz  .znext
    lea  ecx, [r12d + r15d]
    lea  edx, [r14d + 2]
    mov  r8d, r13d
    call summon_solid_at
    test eax, eax
    jnz  .znext
    inc  r15d
    jmp  .kloop
.found:
    cvtsi2ss xmm0, r12d
    addss xmm0, [half]
    movss [spiderFlatX], xmm0
    cvtsi2ss xmm0, r14d
    addss xmm0, [one]
    movss [spiderFlatY], xmm0
    cvtsi2ss xmm0, r13d
    addss xmm0, [half]
    movss [spiderFlatZ], xmm0
    mov  eax, 1
    jmp  .out
.ydec:
    dec  r14d
    jmp  .yloop
.znext:
    inc  r13d
    jmp  .zloop
.xnext:
    inc  r12d
    jmp  .xloop
.none:
    xor  eax, eax
.out:
    add  rsp, 40
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; sd_setup_bite_spider - one spider at pX+1 / pY / pZ, timers far from pounce
;   and bite cooldown ready (0).  Volatile regs only; rsp aligned for calls.
sd_setup_bite_spider:
    sub  rsp, 40
    mov  dword [mobCount], 1
    mov  dword [curMobIdx], 0
    xor  ecx, ecx
    mov  edx, 6
    movss xmm0, [pX]
    addss xmm0, [sdOne]
    movss xmm1, [pY]
    movss xmm2, [pZ]
    call sp_make_mob
    lea  rax, [mobSpiderCd]
    mov  dword [rax], 0x42C80000    ; 100.0
    lea  rax, [mobSpiderLeap]
    mov  dword [rax], 0x42C80000
    lea  rax, [mobSpiderBiteCd]
    mov  dword [rax], 0
    add  rsp, 40
    ret

sd_repos_bite_spider:
    movss xmm0, [pX]
    addss xmm0, [sdOne]
    movss [mobX], xmm0
    movss xmm0, [pY]
    movss [mobY], xmm0
    movss xmm0, [pZ]
    movss [mobZ], xmm0
    mov  dword [mobYaw], 0
    mov  dword [mobMoving], 0
    ret

spider_probe:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, SDP_FRAME
    cld
    mov  dword [spiderProof], 0
    mov  ebx, 1
    ; ---- player snapshot
    mov  eax, [pX]
    mov  [rsp+SDP_PX], eax
    mov  eax, [pY]
    mov  [rsp+SDP_PY], eax
    mov  eax, [pZ]
    mov  [rsp+SDP_PZ], eax
    mov  eax, [pYaw]
    mov  [rsp+SDP_PYAW], eax
    mov  eax, [pPitch]
    mov  [rsp+SDP_PPITCH], eax
    mov  eax, [pVX]
    mov  [rsp+SDP_PVX], eax
    mov  eax, [pVY]
    mov  [rsp+SDP_PVY], eax
    mov  eax, [pVZ]
    mov  [rsp+SDP_PVZ], eax
    mov  eax, [pEyeX]
    mov  [rsp+SDP_PEYEX], eax
    mov  eax, [pEyeY]
    mov  [rsp+SDP_PEYEY], eax
    mov  eax, [pEyeZ]
    mov  [rsp+SDP_PEYEZ], eax
    mov  eax, [pOnGround]
    mov  [rsp+SDP_PONGROUND], eax
    mov  eax, [pHealth]
    mov  [rsp+SDP_PHEALTH], eax
    mov  eax, [pDeaths]
    mov  [rsp+SDP_PDEATHS], eax
    mov  eax, [pFallStart]
    mov  [rsp+SDP_PFALLSTART], eax
    mov  eax, [inWater]
    mov  [rsp+SDP_INWATER], eax
    mov  eax, [deltaT]
    mov  [rsp+SDP_DELTAT], eax
    mov  eax, [gravityDt]
    mov  [rsp+SDP_GRAVITYDT], eax
    mov  eax, [armorHp]
    mov  [rsp+SDP_ARMORHP], eax
    mov  eax, [hurtFlash]
    mov  [rsp+SDP_HURTFLASH], eax
    mov  eax, [regenT]
    mov  [rsp+SDP_REGENT], eax
    mov  eax, [toastT]
    mov  [rsp+SDP_TOASTT], eax
    mov  rax, [toastStr]
    mov  [rsp+SDP_TOASTSTR], rax
    ; ---- misc state
    mov  eax, [mobCount]
    mov  [rsp+SDP_MOBCOUNT], eax
    mov  eax, [curMobIdx]
    mov  [rsp+SDP_CURMOBIDX], eax
    mov  eax, [chatCount]
    mov  [rsp+SDP_CHATCOUNT], eax
    mov  eax, [chatHold]
    mov  [rsp+SDP_CHATHOLD], eax
    mov  eax, [chatLen]
    mov  [rsp+SDP_CHATLEN], eax
    mov  eax, [chatOpen]
    mov  [rsp+SDP_CHATOPEN], eax
    mov  eax, [chatPrev]
    mov  [rsp+SDP_CHATPREV], eax
    mov  eax, [selSlot]
    mov  [rsp+SDP_SELSLOT], eax
    mov  eax, [selBlock]
    mov  [rsp+SDP_SELBLOCK], eax
    ; ---- counters, ticks, RNG, weather
    mov  eax, [mobHits]
    mov  [rsp+SDP_MOBHITS], eax
    mov  eax, [mobKilled]
    mov  [rsp+SDP_MOBKILLED], eax
    mov  eax, [mobHurt]
    mov  [rsp+SDP_MOBHURT], eax
    mov  eax, [sfxPlays]
    mov  [rsp+SDP_SFXPLAYS], eax
    mov  eax, [mobStepUps]
    mov  [rsp+SDP_MOBSTEPUPS], eax
    mov  eax, [mobDetours]
    mov  [rsp+SDP_MOBDETOURS], eax
    mov  eax, [mobGroans]
    mov  [rsp+SDP_MOBGROANS], eax
    mov  eax, [zombieTicks]
    mov  [rsp+SDP_ZOMBIETICKS], eax
    mov  eax, [randSeed]
    mov  [rsp+SDP_RANDSEED], eax
    mov  eax, [sheepRandSeed]
    mov  [rsp+SDP_SHEEPRAND], eax
    mov  eax, [savedRand]
    mov  [rsp+SDP_SAVEDRAND], eax
    mov  eax, [nightRng]
    mov  [rsp+SDP_NIGHTRNG], eax
    mov  eax, [nightT]
    mov  [rsp+SDP_NIGHTT], eax
    mov  eax, [dayFactor]
    mov  [rsp+SDP_DAYFACTOR], eax
    mov  eax, [creeperSpawnSeq]
    mov  [rsp+SDP_SPAWNSEQ], eax
    mov  eax, [burnT]
    mov  [rsp+SDP_BURNT], eax
    mov  eax, [itemPicked]
    mov  [rsp+SDP_ITEMPICKED], eax
    mov  eax, [itemSpawned]
    mov  [rsp+SDP_ITEMSPAWNED], eax
    mov  eax, [dayTime]
    mov  [rsp+SDP_DAYTIME], eax
    mov  eax, [weatherForce]
    mov  [rsp+SDP_WEATHERFORCE], eax
    mov  eax, [rainOn]
    mov  [rsp+SDP_RAINON], eax
    mov  eax, [rainT]
    mov  [rsp+SDP_RAINT], eax
    mov  eax, [rainFade]
    mov  [rsp+SDP_RAINFADE], eax
    mov  eax, [lightning]
    mov  [rsp+SDP_LIGHTNING], eax
    mov  eax, [rainFreeze]
    mov  [rsp+SDP_RAINFREEZE], eax
    mov  eax, [snowOn]
    mov  [rsp+SDP_SNOWON], eax
    mov  eax, [snowT]
    mov  [rsp+SDP_SNOWT], eax
    mov  eax, [snowFade]
    mov  [rsp+SDP_SNOWFADE], eax
    mov  eax, [biteCd]
    mov  [rsp+SDP_BITECD], eax
    mov  eax, [groanCd]
    mov  [rsp+SDP_GROANCD], eax
    mov  eax, [herdMoved]
    mov  [rsp+SDP_HERDMOVED], eax
    mov  eax, [pigMoved]
    mov  [rsp+SDP_PIGMOVED], eax
    mov  eax, [scriptMode]
    mov  [rsp+SDP_SCRIPTMODE], eax
    mov  eax, [muted]
    mov  [rsp+SDP_MUTED], eax
    mov  eax, [appleRng]
    mov  [rsp+SDP_APPLERNG], eax
    ; ---- pig scalars (including the three M133 spider timers)
    mov  eax, [pigX]
    mov  [rsp+SDP_PIG_BASE+0], eax
    mov  eax, [pigY]
    mov  [rsp+SDP_PIG_BASE+4], eax
    mov  eax, [pigZ]
    mov  [rsp+SDP_PIG_BASE+8], eax
    mov  eax, [pigYaw]
    mov  [rsp+SDP_PIG_BASE+12], eax
    mov  eax, [pigTimer]
    mov  [rsp+SDP_PIG_BASE+16], eax
    mov  eax, [pigMoving]
    mov  [rsp+SDP_PIG_BASE+20], eax
    mov  eax, [pigLegPhase]
    mov  [rsp+SDP_PIG_BASE+24], eax
    mov  eax, [pigType]
    mov  [rsp+SDP_PIG_BASE+28], eax
    mov  eax, [pigHp]
    mov  [rsp+SDP_PIG_BASE+32], eax
    mov  eax, [pigFlee]
    mov  [rsp+SDP_PIG_BASE+36], eax
    mov  eax, [pigFuse]
    mov  [rsp+SDP_PIG_BASE+40], eax
    mov  eax, [pigShootCd]
    mov  [rsp+SDP_PIG_BASE+44], eax
    mov  eax, [pigSpeedNow]
    mov  [rsp+SDP_PIG_BASE+48], eax
    mov  eax, [pigSpiderCd]
    mov  [rsp+SDP_PIG_BASE+52], eax
    mov  eax, [pigSpiderLeap]
    mov  [rsp+SDP_PIG_BASE+56], eax
    mov  eax, [pigSpiderBiteCd]
    mov  [rsp+SDP_PIG_BASE+60], eax
    ; ---- mob / arrow / item / inventory / chat / particle snapshots
    lea  rdi, [rsp+SDP_MOB_BASE]
    call summon_mobs_save
    lea  rdi, [rsp+SDP_NEW_BASE]
    call spider_new_save
    lea  rdi, [rsp+SDP_ARROW_BASE]
    call skeleton_arrows_save
    lea  rdi, [rsp+SDP_ITEM_BASE]
    call summon_items_save
    lea  rdi, [rsp+SDP_INV_BASE]
    lea  rsi, [hotbar]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [hotbarCount]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [hotbarDur]
    mov  ecx, 6
    rep  movsd
    mov  eax, [selSlot]
    mov  [rdi], eax
    add  rdi, 4
    mov  eax, [selBlock]
    mov  [rdi], eax
    lea  rsi, [chatLines]
    lea  rdi, [rsp+SDP_CHATLINES]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [chatBuf]
    lea  rdi, [rsp+SDP_CHATBUF]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [cmdTok]
    lea  rdi, [rsp+SDP_CMDTOK]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rel pArr]
    lea  rdi, [rsp+SDP_PART_BASE]
    mov  ecx, 48*44
    rep  movsb
    mov  eax, [partNext]
    mov  [rsp+SDP_PARTNEXT], eax
    mov  eax, [pSpd]
    mov  [rsp+SDP_PSPD], eax

    ; ================= A) /summon spider through real chat_exec ===========
    mov  dword [mobCount], 0
    mov  eax, [summonProbeX]
    mov  [pX], eax
    mov  eax, [summonProbeZ]
    mov  [pZ], eax
    mov  dword [pYaw], 0
    mov  eax, [chatCount]
    mov  [rsp+SDP_TMP0], eax
    lea  rcx, [sdCmdSummonSpider]
    call chat_exec
    SD_EQ eax, 1
    mov  eax, [chatCount]
    mov  ecx, [rsp+SDP_TMP0]
    inc  ecx
    SD_EQ eax, ecx
    SD_EQ [chatHold], 600
    SD_EQ [mobCount], 1
    call summon_last_line_ptr
    mov  rcx, rax
    lea  rdx, [sdReplySummonSpider]
    call summon_streq
    and  ebx, eax
    xor  ecx, ecx
    call summon_probe_slot_safe
    and  ebx, eax
    lea  rax, [mobType]
    SD_EQ [rax], 6
    lea  rax, [mobHp]
    SD_EQ [rax], 3
    lea  rax, [mobTimer]
    SD_EQ [rax], 0x3F000000
    lea  rax, [mobMoving]
    SD_Z [rax]
    lea  rax, [mobLegPhase]
    SD_Z [rax]
    lea  rax, [mobFlee]
    SD_Z [rax]
    lea  rax, [mobFuse]
    SD_Z [rax]
    lea  rax, [mobShootCd]
    SD_Z [rax]
    lea  rax, [mobSpiderCd]
    SD_Z [rax]
    lea  rax, [mobSpiderLeap]
    SD_Z [rax]
    lea  rax, [mobSpiderBiteCd]
    SD_Z [rax]
    lea  rax, [mobDetour]
    SD_Z [rax]
    lea  rax, [mobDetourSide]
    SD_Z [rax]

    ; ================= B) real pig_tick: chase speed + pounce =============
    call spider_find_flat
    test eax, eax
    jnz  .sd_flat_ok
    xor  ebx, ebx
    jmp  .sd_restore
.sd_flat_ok:
    movss xmm0, [spiderFlatX]
    movss [pX], xmm0
    movss xmm0, [spiderFlatY]
    movss [pY], xmm0
    movss xmm0, [spiderFlatZ]
    movss [pZ], xmm0
    mov  dword [pYaw], 0
    mov  dword [pPitch], 0
    mov  dword [pHealth], 20
    mov  dword [armorHp], 0
    movss xmm0, [pX]
    addss xmm0, [sdSix]
    movss [rsp+SDP_STARTX], xmm0
    ; ---- zombie baseline: 12 ticks x 0.05 s
    mov  dword [mobCount], 1
    mov  dword [curMobIdx], 0
    xor  ecx, ecx
    mov  edx, 1
    movss xmm0, [rsp+SDP_STARTX]
    movss xmm1, [pY]
    movss xmm2, [pZ]
    call sp_make_mob
    mov  dword [rsp+SDP_TMP0], 12
.sd_z_loop:
    movss xmm0, [sdDt]
    call pig_tick
    dec  dword [rsp+SDP_TMP0]
    jnz  .sd_z_loop
    movss xmm0, [rsp+SDP_STARTX]
    subss xmm0, [mobX]
    movss [rsp+SDP_DISPZ], xmm0
    ; ---- zombie moved toward the player between 0.5 and 1.2 blocks
    comiss xmm0, [sdPointFive]
    seta al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [rsp+SDP_DISPZ]
    comiss xmm0, [sdOnePointTwo]
    setb al
    movzx eax, al
    and  ebx, eax
    ; ---- spider from the identical start
    mov  dword [mobCount], 1
    mov  dword [curMobIdx], 0
    xor  ecx, ecx
    mov  edx, 6
    movss xmm0, [rsp+SDP_STARTX]
    movss xmm1, [pY]
    movss xmm2, [pZ]
    call sp_make_mob
    movss xmm0, [sdDt]
    call pig_tick
    ; pounce fired on the first tick: leap timer, cooldown, speed 3.4,
    ; displacement > 0.12 in the first 0.05 s
    movss xmm0, [mobSpiderLeap]
    comiss xmm0, [sdPointFour]
    setae al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [mobSpiderCd]
    comiss xmm0, [sdTwoPointFour]
    setae al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [pigSpeedNow]
    subss xmm0, [sdThreePointFour]
    andps xmm0, [absMask]
    comiss xmm0, [sdEps]
    setbe al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [rsp+SDP_STARTX]
    subss xmm0, [mobX]
    comiss xmm0, [sdPointTwelve]
    seta al
    movzx eax, al
    and  ebx, eax
    mov  dword [rsp+SDP_TMP0], 11
.sd_s_loop:
    movss xmm0, [sdDt]
    call pig_tick
    dec  dword [rsp+SDP_TMP0]
    jnz  .sd_s_loop
    movss xmm0, [rsp+SDP_STARTX]
    subss xmm0, [mobX]
    movss [rsp+SDP_DISPS], xmm0
    ; spider displacement > 1.5 and > 1.5x zombie
    comiss xmm0, [sdOnePointFive]
    seta al
    movzx eax, al
    and  ebx, eax
    movss xmm1, [rsp+SDP_DISPZ]
    mulss xmm1, [sdOnePointFive]
    movss xmm0, [rsp+SDP_DISPS]
    comiss xmm0, xmm1
    seta al
    movzx eax, al
    and  ebx, eax
    ; leap expired, cooldown still positive, base speed restored
    movss xmm0, [mobSpiderLeap]
    andps xmm0, [absMask]
    comiss xmm0, [sdEps]
    setbe al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [mobSpiderCd]
    comiss xmm0, [sdOnePointFive]
    seta al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [pigSpeedNow]
    subss xmm0, [sdTwoPointOne]
    andps xmm0, [absMask]
    comiss xmm0, [sdEps]
    setbe al
    movzx eax, al
    and  ebx, eax
    call skp_arrow_count
    test eax, eax
    sete al
    movzx eax, al
    and  ebx, eax

    ; ================= C) touching bite -> real player_hurt(3) ============
    movss xmm0, [spiderFlatX]
    movss [pX], xmm0
    movss xmm0, [spiderFlatY]
    movss [pY], xmm0
    movss xmm0, [spiderFlatZ]
    movss [pZ], xmm0
    mov  dword [pYaw], 0
    mov  dword [pHealth], 20
    mov  dword [armorHp], 0
    mov  dword [hurtFlash], 0
    mov  dword [regenT], 0x3F000000
    mov  dword [toastT], 0
    mov  qword [toastStr], 0
    mov  eax, [mobHurt]
    mov  [rsp+SDP_TMP1], eax
    call sd_setup_bite_spider
    movss xmm0, [sdDt]
    call pig_tick
    SD_EQ [pHealth], 17
    SD_Z [armorHp]
    SD_EQ [hurtFlash], 0x3F800000
    SD_Z [regenT]
    mov  eax, [mobHurt]
    mov  ecx, [rsp+SDP_TMP1]
    inc  ecx
    SD_EQ eax, ecx
    lea  rax, [mobSpiderBiteCd]
    SD_EQ [rax], 0x3F800000
    SD_EQ [mobCount], 1
    ; ---- cooldown 0.95 s left after one more 0.05 tick: no second bite
    call sd_repos_bite_spider
    movss xmm0, [sdDt]
    call pig_tick
    SD_EQ [pHealth], 17
    mov  eax, [mobHurt]
    mov  ecx, [rsp+SDP_TMP1]
    inc  ecx
    SD_EQ eax, ecx
    lea  rax, [mobSpiderBiteCd]
    movss xmm0, [rax]
    subss xmm0, [sdBiteAfter]
    andps xmm0, [absMask]
    comiss xmm0, [sdEps]
    setbe al
    movzx eax, al
    and  ebx, eax
    ; ---- another 0.5 s: cooldown 0.45 still blocks
    call sd_repos_bite_spider
    movss xmm0, [sdPointFive]
    call pig_tick
    SD_EQ [pHealth], 17
    ; ---- 0.6 s more: cooldown expires and the spider bites again (17 -> 14)
    call sd_repos_bite_spider
    movss xmm0, [sdPointSix]
    call pig_tick
    SD_EQ [pHealth], 14
    mov  eax, [mobHurt]
    mov  ecx, [rsp+SDP_TMP1]
    add  ecx, 2
    SD_EQ eax, ecx
    lea  rax, [mobSpiderBiteCd]
    SD_EQ [rax], 0x3F800000
    ; ---- armour branch: armorHp 1 -> 0, damage 3 rounds up to 2 (20 -> 18)
    mov  dword [pHealth], 20
    mov  dword [armorHp], 1
    mov  dword [hurtFlash], 0
    mov  dword [regenT], 0x3F000000
    mov  dword [toastT], 0
    mov  qword [toastStr], 0
    mov  eax, [mobHurt]
    mov  [rsp+SDP_TMP1], eax
    call sd_setup_bite_spider
    movss xmm0, [sdDt]
    call pig_tick
    SD_EQ [pHealth], 18
    SD_Z [armorHp]
    SD_EQ [hurtFlash], 0x3F800000
    SD_Z [regenT]
    mov  eax, [toastT]
    test eax, eax
    setg al
    movzx eax, al
    and  ebx, eax
    mov  rax, [toastStr]
    lea  rdx, [szBrokenMsg]
    cmp  rax, rdx
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [mobHurt]
    mov  ecx, [rsp+SDP_TMP1]
    inc  ecx
    SD_EQ eax, ecx
    lea  rax, [mobSpiderBiteCd]
    SD_EQ [rax], 0x3F800000

    ; ================= D) burns / groans / drop / damage / compaction ======
    call sd_setup_bite_spider
    call mob_count_zombies
    test eax, eax
    sete al
    movzx eax, al
    and  ebx, eax
    mov  dword [dayFactor], 0x3F666666   ; 0.9 day
    mov  dword [burnT], 0x3FB33333       ; 1.4
    mov  eax, [mobKilled]
    mov  [rsp+SDP_TMP1], eax
    movss xmm0, [burnDt]
    call zombie_burn_tick
    lea  rax, [mobHp]
    SD_EQ [rax], 3
    mov  eax, [mobKilled]
    cmp  eax, [rsp+SDP_TMP1]
    sete al
    movzx eax, al
    and  ebx, eax
    SD_EQ [mobCount], 1
    mov  dword [dayFactor], 0x3DCCCCCD   ; 0.1 night
    mov  dword [burnT], 0x3FB33333
    movss xmm0, [burnDt]
    call zombie_burn_tick
    SD_Z [burnT]
    lea  rax, [mobHp]
    SD_EQ [rax], 3
    ; ---- drops nothing
    mov  ecx, 6
    call mob_drop_item
    test eax, eax
    sete al
    movzx eax, al
    and  ebx, eax
    ; ---- non-lethal mob_damage: survives, never flees
    call sd_setup_bite_spider
    lea  rax, [mobHp]
    mov  dword [rax], 3
    lea  rax, [mobFlee]
    mov  dword [rax], 0
    mov  eax, [mobKilled]
    mov  [rsp+SDP_TMP1], eax
    xor  ecx, ecx
    call mob_damage
    test eax, eax
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobHp]
    mov  eax, [rax]
    test eax, eax
    setg al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobFlee]
    SD_Z [rax]
    mov  eax, [mobKilled]
    cmp  eax, [rsp+SDP_TMP1]
    sete al
    movzx eax, al
    and  ebx, eax
    ; ---- lethal mob_damage: no drop, marker mob in slot 1 compacts to slot 0
    xor  eax, eax
    xor  r12d, r12d
    lea  rdx, [itemT]
.sd_clr_items:
    cmp  r12d, 16
    jge  .sd_clr_done
    mov  [rdx + r12*4], eax
    inc  r12d
    jmp  .sd_clr_items
.sd_clr_done:
    mov  eax, [itemSpawned]
    mov  [rsp+SDP_TMP2], eax
    mov  eax, [mobKilled]
    mov  [rsp+SDP_TMP3], eax
    mov  dword [mobCount], 2
    mov  dword [curMobIdx], 0
    xor  ecx, ecx
    mov  edx, 6
    movss xmm0, [spiderFlatX]
    movss xmm1, [spiderFlatY]
    movss xmm2, [spiderFlatZ]
    call sp_make_mob
    lea  rax, [mobHp]
    mov  dword [rax], 1
    mov  ecx, 1
    mov  edx, 2
    movss xmm0, [sdTenHalf]
    movss xmm1, [sdTwelve]
    movss xmm2, [sdFourteenHalf]
    call sp_make_mob
    lea  rax, [mobYaw]
    mov  dword [rax+4], 0x3DCCCCCD
    lea  rax, [mobMoving]
    mov  dword [rax+4], 1
    lea  rax, [mobLegPhase]
    mov  dword [rax+4], 0x3ECCCCCD
    lea  rax, [mobFlee]
    mov  dword [rax+4], 0x3E4CCCCD
    lea  rax, [mobFuse]
    mov  dword [rax+4], 0x3FA00000
    lea  rax, [mobShootCd]
    mov  dword [rax+4], 0x3F400000
    lea  rax, [mobDetour]
    mov  dword [rax+4], 0x3E99999A
    lea  rax, [mobDetourSide]
    mov  dword [rax+4], -1
    lea  rax, [mobSpiderCd]
    mov  dword [rax+4], 0x3FC00000   ; 1.5
    lea  rax, [mobSpiderLeap]
    mov  dword [rax+4], 0x3ECCCCCD   ; 0.4
    lea  rax, [mobSpiderBiteCd]
    mov  dword [rax+4], 0x3F4CCCCD   ; 0.8
    xor  ecx, ecx
    call mob_damage
    SD_EQ eax, 1
    SD_EQ [mobCount], 1
    mov  eax, [mobKilled]
    mov  ecx, [rsp+SDP_TMP3]
    inc  ecx
    SD_EQ eax, ecx
    mov  eax, [itemSpawned]
    cmp  eax, [rsp+SDP_TMP2]
    sete al
    movzx eax, al
    and  ebx, eax
    xor  r12d, r12d
    lea  rdx, [itemT]
.sd_items_zero:
    cmp  r12d, 16
    jge  .sd_items_zero_done
    cmp  dword [rdx + r12*4], 0
    sete al
    movzx eax, al
    and  ebx, eax
    inc  r12d
    jmp  .sd_items_zero
.sd_items_zero_done:
    lea  rax, [mobType]
    SD_EQ [rax], 2
    lea  rax, [mobHp]
    SD_EQ [rax], 3
    lea  rax, [mobX]
    SD_EQ [rax], 0x41280000
    lea  rax, [mobY]
    SD_EQ [rax], 0x41400000
    lea  rax, [mobZ]
    SD_EQ [rax], 0x41680000
    lea  rax, [mobYaw]
    SD_EQ [rax], 0x3DCCCCCD
    lea  rax, [mobTimer]
    SD_EQ [rax], 0x3F000000
    lea  rax, [mobMoving]
    SD_EQ [rax], 1
    lea  rax, [mobLegPhase]
    SD_EQ [rax], 0x3ECCCCCD
    lea  rax, [mobFlee]
    SD_EQ [rax], 0x3E4CCCCD
    lea  rax, [mobFuse]
    SD_EQ [rax], 0x3FA00000
    lea  rax, [mobShootCd]
    SD_EQ [rax], 0x3F400000
    lea  rax, [mobDetour]
    SD_EQ [rax], 0x3E99999A
    lea  rax, [mobDetourSide]
    SD_EQ [rax], -1
    lea  rax, [mobSpiderCd]
    SD_EQ [rax], 0x3FC00000
    lea  rax, [mobSpiderLeap]
    SD_EQ [rax], 0x3ECCCCCD
    lea  rax, [mobSpiderBiteCd]
    SD_EQ [rax], 0x3F4CCCCD

    ; ================= E) natural night spawn scheduling =================
    movss xmm0, [skpX35]
    movss [pX], xmm0
    movss xmm0, [skpY265]
    movss [pY], xmm0
    movss xmm0, [skpX35]
    movss [pZ], xmm0
    mov  dword [pYaw], 0
    ; ---- N=6 -> spider, clean initialization
    mov  dword [mobCount], 0
    mov  dword [creeperSpawnSeq], 5
    mov  dword [dayFactor], 0
    mov  eax, [nightEvery]
    mov  [nightT], eax
    movss xmm0, [nightEvery]
    call night_spawn_tick
    SD_EQ [mobCount], 1
    SD_EQ [creeperSpawnSeq], 6
    lea  rax, [mobType]
    SD_EQ [rax], 6
    lea  rax, [mobHp]
    SD_EQ [rax], 3
    lea  rax, [mobTimer]
    SD_EQ [rax], 0x3F000000
    lea  rax, [mobMoving]
    SD_Z [rax]
    lea  rax, [mobLegPhase]
    SD_Z [rax]
    lea  rax, [mobFlee]
    SD_Z [rax]
    lea  rax, [mobFuse]
    SD_Z [rax]
    lea  rax, [mobShootCd]
    SD_Z [rax]
    lea  rax, [mobSpiderCd]
    SD_Z [rax]
    lea  rax, [mobSpiderLeap]
    SD_Z [rax]
    lea  rax, [mobSpiderBiteCd]
    SD_Z [rax]
    lea  rax, [mobDetour]
    SD_Z [rax]
    lea  rax, [mobDetourSide]
    SD_Z [rax]
    ; ---- N=12 -> spider (6 beats 3)
    mov  dword [mobCount], 0
    mov  dword [creeperSpawnSeq], 11
    mov  eax, [nightEvery]
    mov  [nightT], eax
    movss xmm0, [nightEvery]
    call night_spawn_tick
    SD_EQ [mobCount], 1
    SD_EQ [creeperSpawnSeq], 12
    lea  rax, [mobType]
    SD_EQ [rax], 6
    ; ---- N=15 -> skeleton (5 beats 6 and 3)
    mov  dword [mobCount], 0
    mov  dword [creeperSpawnSeq], 14
    mov  eax, [nightEvery]
    mov  [nightT], eax
    movss xmm0, [nightEvery]
    call night_spawn_tick
    SD_EQ [mobCount], 1
    SD_EQ [creeperSpawnSeq], 15
    lea  rax, [mobType]
    SD_EQ [rax], 5
    ; ---- N=7 -> ordinary zombie
    mov  dword [mobCount], 0
    mov  dword [creeperSpawnSeq], 6
    mov  eax, [nightEvery]
    mov  [nightT], eax
    movss xmm0, [nightEvery]
    call night_spawn_tick
    SD_EQ [mobCount], 1
    SD_EQ [creeperSpawnSeq], 7
    lea  rax, [mobType]
    SD_EQ [rax], 1

    ; ================= single restore tail ================================
.sd_restore:
    cld
    lea  rsi, [rsp+SDP_MOB_BASE]
    call summon_mobs_restore
    lea  rsi, [rsp+SDP_NEW_BASE]
    call spider_new_restore
    lea  rsi, [rsp+SDP_ARROW_BASE]
    call skeleton_arrows_restore
    lea  rsi, [rsp+SDP_ITEM_BASE]
    call summon_items_restore
    lea  rsi, [rsp+SDP_INV_BASE]
    lea  rdi, [hotbar]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [rsp+SDP_INV_BASE+24]
    lea  rdi, [hotbarCount]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [rsp+SDP_INV_BASE+48]
    lea  rdi, [hotbarDur]
    mov  ecx, 6
    rep  movsd
    mov  eax, [rsp+SDP_INV_BASE+72]
    mov  [selSlot], eax
    mov  eax, [rsp+SDP_INV_BASE+76]
    mov  [selBlock], eax
    lea  rsi, [rsp+SDP_CHATLINES]
    lea  rdi, [chatLines]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [rsp+SDP_CHATBUF]
    lea  rdi, [chatBuf]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [rsp+SDP_CMDTOK]
    lea  rdi, [cmdTok]
    mov  ecx, 24
    rep  movsb
    mov  eax, [rsp+SDP_CHATCOUNT]
    mov  [chatCount], eax
    mov  eax, [rsp+SDP_CHATHOLD]
    mov  [chatHold], eax
    mov  eax, [rsp+SDP_CHATLEN]
    mov  [chatLen], eax
    mov  eax, [rsp+SDP_CHATOPEN]
    mov  [chatOpen], eax
    mov  eax, [rsp+SDP_CHATPREV]
    mov  [chatPrev], eax
    ; ---- particles
    lea  rsi, [rsp+SDP_PART_BASE]
    lea  rdi, [rel pArr]
    mov  ecx, 48*44
    rep  movsb
    mov  eax, [rsp+SDP_PARTNEXT]
    mov  [partNext], eax
    mov  eax, [rsp+SDP_PSPD]
    mov  [pSpd], eax
    ; ---- mob count / scalar pig state
    mov  eax, [rsp+SDP_MOBCOUNT]
    mov  [mobCount], eax
    mov  eax, [rsp+SDP_CURMOBIDX]
    mov  [curMobIdx], eax
    mov  eax, [rsp+SDP_PIG_BASE+0]
    mov  [pigX], eax
    mov  eax, [rsp+SDP_PIG_BASE+4]
    mov  [pigY], eax
    mov  eax, [rsp+SDP_PIG_BASE+8]
    mov  [pigZ], eax
    mov  eax, [rsp+SDP_PIG_BASE+12]
    mov  [pigYaw], eax
    mov  eax, [rsp+SDP_PIG_BASE+16]
    mov  [pigTimer], eax
    mov  eax, [rsp+SDP_PIG_BASE+20]
    mov  [pigMoving], eax
    mov  eax, [rsp+SDP_PIG_BASE+24]
    mov  [pigLegPhase], eax
    mov  eax, [rsp+SDP_PIG_BASE+28]
    mov  [pigType], eax
    mov  eax, [rsp+SDP_PIG_BASE+32]
    mov  [pigHp], eax
    mov  eax, [rsp+SDP_PIG_BASE+36]
    mov  [pigFlee], eax
    mov  eax, [rsp+SDP_PIG_BASE+40]
    mov  [pigFuse], eax
    mov  eax, [rsp+SDP_PIG_BASE+44]
    mov  [pigShootCd], eax
    mov  eax, [rsp+SDP_PIG_BASE+48]
    mov  [pigSpeedNow], eax
    mov  eax, [rsp+SDP_PIG_BASE+52]
    mov  [pigSpiderCd], eax
    mov  eax, [rsp+SDP_PIG_BASE+56]
    mov  [pigSpiderLeap], eax
    mov  eax, [rsp+SDP_PIG_BASE+60]
    mov  [pigSpiderBiteCd], eax
    ; ---- counters / timers / RNG / weather
    mov  eax, [rsp+SDP_MOBHITS]
    mov  [mobHits], eax
    mov  eax, [rsp+SDP_MOBKILLED]
    mov  [mobKilled], eax
    mov  eax, [rsp+SDP_MOBHURT]
    mov  [mobHurt], eax
    mov  eax, [rsp+SDP_SFXPLAYS]
    mov  [sfxPlays], eax
    mov  eax, [rsp+SDP_MOBSTEPUPS]
    mov  [mobStepUps], eax
    mov  eax, [rsp+SDP_MOBDETOURS]
    mov  [mobDetours], eax
    mov  eax, [rsp+SDP_MOBGROANS]
    mov  [mobGroans], eax
    mov  eax, [rsp+SDP_ZOMBIETICKS]
    mov  [zombieTicks], eax
    mov  eax, [rsp+SDP_RANDSEED]
    mov  [randSeed], eax
    mov  eax, [rsp+SDP_SHEEPRAND]
    mov  [sheepRandSeed], eax
    mov  eax, [rsp+SDP_SAVEDRAND]
    mov  [savedRand], eax
    mov  eax, [rsp+SDP_NIGHTRNG]
    mov  [nightRng], eax
    mov  eax, [rsp+SDP_NIGHTT]
    mov  [nightT], eax
    mov  eax, [rsp+SDP_DAYFACTOR]
    mov  [dayFactor], eax
    mov  eax, [rsp+SDP_SPAWNSEQ]
    mov  [creeperSpawnSeq], eax
    mov  eax, [rsp+SDP_BURNT]
    mov  [burnT], eax
    mov  eax, [rsp+SDP_ITEMPICKED]
    mov  [itemPicked], eax
    mov  eax, [rsp+SDP_ITEMSPAWNED]
    mov  [itemSpawned], eax
    mov  eax, [rsp+SDP_DAYTIME]
    mov  [dayTime], eax
    mov  eax, [rsp+SDP_WEATHERFORCE]
    mov  [weatherForce], eax
    mov  eax, [rsp+SDP_RAINON]
    mov  [rainOn], eax
    mov  eax, [rsp+SDP_RAINT]
    mov  [rainT], eax
    mov  eax, [rsp+SDP_RAINFADE]
    mov  [rainFade], eax
    mov  eax, [rsp+SDP_LIGHTNING]
    mov  [lightning], eax
    mov  eax, [rsp+SDP_RAINFREEZE]
    mov  [rainFreeze], eax
    mov  eax, [rsp+SDP_SNOWON]
    mov  [snowOn], eax
    mov  eax, [rsp+SDP_SNOWT]
    mov  [snowT], eax
    mov  eax, [rsp+SDP_SNOWFADE]
    mov  [snowFade], eax
    mov  eax, [rsp+SDP_BITECD]
    mov  [biteCd], eax
    mov  eax, [rsp+SDP_GROANCD]
    mov  [groanCd], eax
    mov  eax, [rsp+SDP_HERDMOVED]
    mov  [herdMoved], eax
    mov  eax, [rsp+SDP_PIGMOVED]
    mov  [pigMoved], eax
    mov  eax, [rsp+SDP_SCRIPTMODE]
    mov  [scriptMode], eax
    mov  eax, [rsp+SDP_MUTED]
    mov  [muted], eax
    mov  eax, [rsp+SDP_APPLERNG]
    mov  [appleRng], eax
    ; ---- player state
    mov  eax, [rsp+SDP_PX]
    mov  [pX], eax
    mov  eax, [rsp+SDP_PY]
    mov  [pY], eax
    mov  eax, [rsp+SDP_PZ]
    mov  [pZ], eax
    mov  eax, [rsp+SDP_PYAW]
    mov  [pYaw], eax
    mov  eax, [rsp+SDP_PPITCH]
    mov  [pPitch], eax
    mov  eax, [rsp+SDP_PVX]
    mov  [pVX], eax
    mov  eax, [rsp+SDP_PVY]
    mov  [pVY], eax
    mov  eax, [rsp+SDP_PVZ]
    mov  [pVZ], eax
    mov  eax, [rsp+SDP_PEYEX]
    mov  [pEyeX], eax
    mov  eax, [rsp+SDP_PEYEY]
    mov  [pEyeY], eax
    mov  eax, [rsp+SDP_PEYEZ]
    mov  [pEyeZ], eax
    mov  eax, [rsp+SDP_PONGROUND]
    mov  [pOnGround], eax
    mov  eax, [rsp+SDP_PHEALTH]
    mov  [pHealth], eax
    mov  eax, [rsp+SDP_PDEATHS]
    mov  [pDeaths], eax
    mov  eax, [rsp+SDP_PFALLSTART]
    mov  [pFallStart], eax
    mov  eax, [rsp+SDP_INWATER]
    mov  [inWater], eax
    mov  eax, [rsp+SDP_DELTAT]
    mov  [deltaT], eax
    mov  eax, [rsp+SDP_GRAVITYDT]
    mov  [gravityDt], eax
    mov  eax, [rsp+SDP_ARMORHP]
    mov  [armorHp], eax
    mov  eax, [rsp+SDP_HURTFLASH]
    mov  [hurtFlash], eax
    mov  eax, [rsp+SDP_REGENT]
    mov  [regenT], eax
    mov  eax, [rsp+SDP_TOASTT]
    mov  [toastT], eax
    mov  rax, [rsp+SDP_TOASTSTR]
    mov  [toastStr], rax
    ; ---- verify the restored state matches the entry snapshot
    lea  rsi, [rsp+SDP_MOB_BASE]
    call summon_mobs_equal
    and  ebx, eax
    lea  rsi, [rsp+SDP_NEW_BASE]
    call spider_new_equal
    and  ebx, eax
    lea  rsi, [rsp+SDP_ITEM_BASE]
    call summon_items_equal
    and  ebx, eax
    SD_EQM mobCount, rsp+SDP_MOBCOUNT
    SD_EQM curMobIdx, rsp+SDP_CURMOBIDX
    SD_EQM pHealth, rsp+SDP_PHEALTH
    SD_EQM armorHp, rsp+SDP_ARMORHP
    SD_EQM hurtFlash, rsp+SDP_HURTFLASH
    SD_EQM regenT, rsp+SDP_REGENT
    SD_EQM toastT, rsp+SDP_TOASTT
    SD_EQM mobHits, rsp+SDP_MOBHITS
    SD_EQM mobKilled, rsp+SDP_MOBKILLED
    SD_EQM mobHurt, rsp+SDP_MOBHURT
    SD_EQM sfxPlays, rsp+SDP_SFXPLAYS
    SD_EQM mobGroans, rsp+SDP_MOBGROANS
    SD_EQM zombieTicks, rsp+SDP_ZOMBIETICKS
    SD_EQM randSeed, rsp+SDP_RANDSEED
    SD_EQM sheepRandSeed, rsp+SDP_SHEEPRAND
    SD_EQM nightRng, rsp+SDP_NIGHTRNG
    SD_EQM nightT, rsp+SDP_NIGHTT
    SD_EQM dayFactor, rsp+SDP_DAYFACTOR
    SD_EQM creeperSpawnSeq, rsp+SDP_SPAWNSEQ
    SD_EQM burnT, rsp+SDP_BURNT
    SD_EQM dayTime, rsp+SDP_DAYTIME
    SD_EQM weatherForce, rsp+SDP_WEATHERFORCE
    SD_EQM rainOn, rsp+SDP_RAINON
    SD_EQM rainT, rsp+SDP_RAINT
    SD_EQM snowOn, rsp+SDP_SNOWON
    SD_EQM snowT, rsp+SDP_SNOWT
    SD_EQM biteCd, rsp+SDP_BITECD
    SD_EQM groanCd, rsp+SDP_GROANCD
    SD_EQM herdMoved, rsp+SDP_HERDMOVED
    SD_EQM pigSpiderCd, rsp+SDP_PIG_BASE+52
    SD_EQM pigSpiderLeap, rsp+SDP_PIG_BASE+56
    SD_EQM pigSpiderBiteCd, rsp+SDP_PIG_BASE+60
    ; toastStr 64-bit
    mov  rax, [toastStr]
    cmp  rax, [rsp+SDP_TOASTSTR]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  [spiderProof], ebx
    add  rsp, SDP_FRAME
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ===========================================================================
; M134 repair_probe - isolated closure probe for leather right-click repair
;   (playtest frame 20, right after spider_probe).  A-E and F1 drive the real
;   right-click dispatch use_selected; F2 drives repair_armor directly with a
;   non-leather selection while leather is in the bag.
;     A) armor 0, leather 1: no repair, everything untouched
;     B) armor 12, leather 2: no repair, leather kept
;     C) armor 10, leather 2: armor 12 (cap), leather 1, selBlock 20,
;        TUNIC REPAIRED pointer+bytes, toastT>0, sfx +1
;     D) armor 3, leather 1: armor 7, slot emptied, refresh selBlock=0,
;        toast + sfx +1
;     E) armor 1, leather 3: armor 5 (not capped), leather 2, toast + sfx +1
;     F1) armor 5, no leather, leather selected via dispatch: untouched
;     F2) armor 5, leather 2 in bag, stick (17) selected via repair_armor:
;        EAX 0, untouched
;   Every check ANDs into ebx (start 1); all paths reach the single restore
;   tail, which puts back bag 72 B, selSlot/selBlock, armorHp, pHealth, regenT,
;   hurtFlash, toastStr/toastT, sfxPlays, rayOk/hitX/hitY/hitZ and the 40 B
;   ray_hit scratch block, then verifies the restore before writing
;   [repairProof].  No world, player position or sound API is touched.
;   Six pushes (48) + 440 = 488 -> rsp 0 mod 16 at every call; locals start
;   at +32 so the Win64 home area [rsp..31] stays free.
; ===========================================================================
%define RPP_ARMOR     32
%define RPP_HEALTH    36
%define RPP_REGENT    40
%define RPP_HURTFLASH 44
%define RPP_SFX       48
%define RPP_TOASTT    52
%define RPP_SELSLOT   56
%define RPP_SELBLOCK  60
%define RPP_TOASTSTR  64
%define RPP_RAYOK     72
%define RPP_HITX      76
%define RPP_HITY      80
%define RPP_HITZ      84
%define RPP_TMP0      88
%define RPP_TMP1      92
%define RPP_BAG       96
%define RPP_RAY       168
%define RPP_FRAME     440

%macro RPP_AND_IMM 2
    mov  eax, %1
    cmp  eax, %2
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro

%macro RPP_AND_MEM 2
    mov  eax, [%1]
    cmp  eax, [%2]
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro

%macro RPP_BAG_LEATHER 1
    call rp_zero_bag
    mov  dword [hotbar], 20
    mov  dword [hotbarCount], %1
    mov  dword [hotbarDur], 0
    mov  dword [selSlot], 0
    mov  dword [selBlock], 20
%endmacro

%macro RPP_TOAST_SENT_SET 0
    lea  rax, [szToastEquip]
    mov  [toastStr], rax
    mov  dword [toastT], 0x3e800000
%endmacro

%macro RPP_TOAST_SENT 0
    mov  rax, [toastStr]
    lea  rdx, [szToastEquip]
    cmp  rax, rdx
    sete al
    movzx eax, al
    and  ebx, eax
    RPP_AND_IMM [toastT], 0x3e800000
%endmacro

%macro RPP_TOAST_OK 0
    mov  rax, [toastStr]
    lea  rdx, [szToastRepair]
    cmp  rax, rdx
    sete al
    movzx eax, al
    and  ebx, eax
    mov  rcx, [toastStr]
    lea  rdx, [szRepairExpect]
    call rp_streq
    and  ebx, eax
    mov  eax, [toastT]
    test eax, eax
    setg al
    movzx eax, al
    and  ebx, eax
%endmacro

%macro RPP_SFX_PLUS1 0
    mov  eax, [rsp+RPP_TMP0]
    inc  eax
    cmp  [sfxPlays], eax
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro

%macro RPP_PLAYER_SENT 0
    RPP_AND_IMM [pHealth], 13
    RPP_AND_IMM [regenT], 0x12345678
    RPP_AND_IMM [hurtFlash], 0x11223344
%endmacro

; rp_zero_bag - zero hotbar/hotbarCount/hotbarDur for all six slots.
rp_zero_bag:
    cld
    xor  eax, eax
    lea  rdi, [hotbar]
    mov  ecx, 6
    rep  stosd
    lea  rdi, [hotbarCount]
    mov  ecx, 6
    rep  stosd
    lea  rdi, [hotbarDur]
    mov  ecx, 6
    rep  stosd
    ret

; rp_rest_zero - EAX=1 when slots 1..5 have id/count/dur all zero.
rp_rest_zero:
    mov  r9d, 1
    mov  r10d, 1
.rz_loop:
    cmp  r10d, 6
    jge  .rz_done
    lea  rax, [hotbar]
    mov  ecx, [rax + r10*4]
    xor  edx, edx
    test ecx, ecx
    sete dl
    and  r9d, edx
    lea  rax, [hotbarCount]
    mov  ecx, [rax + r10*4]
    xor  edx, edx
    test ecx, ecx
    sete dl
    and  r9d, edx
    lea  rax, [hotbarDur]
    mov  ecx, [rax + r10*4]
    xor  edx, edx
    test ecx, ecx
    sete dl
    and  r9d, edx
    inc  r10d
    jmp  .rz_loop
.rz_done:
    mov  eax, r9d
    ret

; rp_streq - RCX, RDX NUL-terminated strings (RCX may be 0). EAX=1 equal.
rp_streq:
    test rcx, rcx
    jz   .no
    test rdx, rdx
    jz   .no
.loop:
    mov  al, [rcx]
    cmp  al, [rdx]
    jne  .no
    test al, al
    jz   .yes
    inc  rcx
    inc  rdx
    jmp  .loop
.yes:
    mov  eax, 1
    ret
.no:
    xor  eax, eax
    ret

; rp_memeq - RCX live, RDX snapshot, R8D length. EAX=1 when equal.
rp_memeq:
    test r8d, r8d
    jz   .yes
.loop:
    mov  al, [rcx]
    cmp  al, [rdx]
    jne  .no
    inc  rcx
    inc  rdx
    dec  r8d
    jnz  .loop
.yes:
    mov  eax, 1
    ret
.no:
    xor  eax, eax
    ret

repair_probe:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, RPP_FRAME
    cld
    mov  dword [repairProof], 0
    mov  ebx, 1
    ; ---- entry snapshot
    mov  eax, [armorHp]
    mov  [rsp+RPP_ARMOR], eax
    mov  eax, [pHealth]
    mov  [rsp+RPP_HEALTH], eax
    mov  eax, [regenT]
    mov  [rsp+RPP_REGENT], eax
    mov  eax, [hurtFlash]
    mov  [rsp+RPP_HURTFLASH], eax
    mov  eax, [sfxPlays]
    mov  [rsp+RPP_SFX], eax
    mov  eax, [toastT]
    mov  [rsp+RPP_TOASTT], eax
    mov  eax, [selSlot]
    mov  [rsp+RPP_SELSLOT], eax
    mov  eax, [selBlock]
    mov  [rsp+RPP_SELBLOCK], eax
    mov  rax, [toastStr]
    mov  [rsp+RPP_TOASTSTR], rax
    mov  eax, [rayOk]
    mov  [rsp+RPP_RAYOK], eax
    mov  eax, [hitX]
    mov  [rsp+RPP_HITX], eax
    mov  eax, [hitY]
    mov  [rsp+RPP_HITY], eax
    mov  eax, [hitZ]
    mov  [rsp+RPP_HITZ], eax
    lea  rsi, [hotbar]
    lea  rdi, [rsp+RPP_BAG]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [hotbarCount]
    lea  rdi, [rsp+RPP_BAG+24]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [hotbarDur]
    lea  rdi, [rsp+RPP_BAG+48]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rayScratch]
    lea  rdi, [rsp+RPP_RAY]
    mov  ecx, 40
    rep  movsb

    ; ---- sentinel player fields that repair must never touch
    mov  dword [pHealth], 13
    mov  dword [regenT], 0x12345678
    mov  dword [hurtFlash], 0x11223344

    ; ================= A) armor 0, leather 1: failure, no change ============
    RPP_BAG_LEATHER 1
    mov  dword [armorHp], 0
    RPP_TOAST_SENT_SET
    mov  eax, [sfxPlays]
    mov  [rsp+RPP_TMP0], eax
    call use_selected
    mov  [rsp+RPP_TMP1], eax
    RPP_AND_IMM [rsp+RPP_TMP1], 0
    RPP_AND_IMM [armorHp], 0
    RPP_AND_IMM [hotbar], 20
    RPP_AND_IMM [hotbarCount], 1
    RPP_AND_IMM [hotbarDur], 0
    RPP_AND_IMM [selSlot], 0
    RPP_AND_IMM [selBlock], 20
    call rp_rest_zero
    and  ebx, eax
    RPP_TOAST_SENT
    RPP_AND_MEM sfxPlays, rsp+RPP_TMP0
    RPP_PLAYER_SENT

    ; ================= B) armor 12, leather 2: failure, no change ===========
    RPP_BAG_LEATHER 2
    mov  dword [armorHp], 12
    RPP_TOAST_SENT_SET
    mov  eax, [sfxPlays]
    mov  [rsp+RPP_TMP0], eax
    call use_selected
    mov  [rsp+RPP_TMP1], eax
    RPP_AND_IMM [rsp+RPP_TMP1], 0
    RPP_AND_IMM [armorHp], 12
    RPP_AND_IMM [hotbar], 20
    RPP_AND_IMM [hotbarCount], 2
    RPP_AND_IMM [hotbarDur], 0
    RPP_AND_IMM [selSlot], 0
    RPP_AND_IMM [selBlock], 20
    call rp_rest_zero
    and  ebx, eax
    RPP_TOAST_SENT
    RPP_AND_MEM sfxPlays, rsp+RPP_TMP0
    RPP_PLAYER_SENT

    ; ================= C) armor 10 + leather 2 -> armor 12, leather 1 =======
    RPP_BAG_LEATHER 2
    mov  dword [armorHp], 10
    mov  qword [toastStr], 0
    mov  dword [toastT], 0
    mov  eax, [sfxPlays]
    mov  [rsp+RPP_TMP0], eax
    call use_selected
    mov  [rsp+RPP_TMP1], eax
    RPP_AND_IMM [rsp+RPP_TMP1], 1
    RPP_AND_IMM [armorHp], 12
    RPP_AND_IMM [hotbar], 20
    RPP_AND_IMM [hotbarCount], 1
    RPP_AND_IMM [hotbarDur], 0
    RPP_AND_IMM [selSlot], 0
    RPP_AND_IMM [selBlock], 20
    call rp_rest_zero
    and  ebx, eax
    RPP_TOAST_OK
    RPP_SFX_PLUS1
    RPP_PLAYER_SENT

    ; ================= D) armor 3 + leather 1 -> armor 7, slot empty ========
    RPP_BAG_LEATHER 1
    mov  dword [armorHp], 3
    mov  qword [toastStr], 0
    mov  dword [toastT], 0
    mov  eax, [sfxPlays]
    mov  [rsp+RPP_TMP0], eax
    call use_selected
    mov  [rsp+RPP_TMP1], eax
    RPP_AND_IMM [rsp+RPP_TMP1], 1
    RPP_AND_IMM [armorHp], 7
    RPP_AND_IMM [hotbar], 0
    RPP_AND_IMM [hotbarCount], 0
    RPP_AND_IMM [hotbarDur], 0
    RPP_AND_IMM [selSlot], 0
    RPP_AND_IMM [selBlock], 0
    call rp_rest_zero
    and  ebx, eax
    RPP_TOAST_OK
    RPP_SFX_PLUS1
    RPP_PLAYER_SENT

    ; ================= E) armor 1 + leather 3 -> armor 5, leather 2 =========
    RPP_BAG_LEATHER 3
    mov  dword [armorHp], 1
    mov  qword [toastStr], 0
    mov  dword [toastT], 0
    mov  eax, [sfxPlays]
    mov  [rsp+RPP_TMP0], eax
    call use_selected
    mov  [rsp+RPP_TMP1], eax
    RPP_AND_IMM [rsp+RPP_TMP1], 1
    RPP_AND_IMM [armorHp], 5
    RPP_AND_IMM [hotbar], 20
    RPP_AND_IMM [hotbarCount], 2
    RPP_AND_IMM [hotbarDur], 0
    RPP_AND_IMM [selSlot], 0
    RPP_AND_IMM [selBlock], 20
    call rp_rest_zero
    and  ebx, eax
    RPP_TOAST_OK
    RPP_SFX_PLUS1
    RPP_PLAYER_SENT

    ; ================= F1) armor 5, no leather, selected leather -> fail ====
    call rp_zero_bag
    mov  dword [selSlot], 0
    mov  dword [selBlock], 20
    mov  dword [armorHp], 5
    RPP_TOAST_SENT_SET
    mov  eax, [sfxPlays]
    mov  [rsp+RPP_TMP0], eax
    call use_selected
    mov  [rsp+RPP_TMP1], eax
    RPP_AND_IMM [rsp+RPP_TMP1], 0
    RPP_AND_IMM [armorHp], 5
    RPP_AND_IMM [hotbar], 0
    RPP_AND_IMM [hotbarCount], 0
    RPP_AND_IMM [hotbarDur], 0
    RPP_AND_IMM [selSlot], 0
    RPP_AND_IMM [selBlock], 20
    call rp_rest_zero
    and  ebx, eax
    RPP_TOAST_SENT
    RPP_AND_MEM sfxPlays, rsp+RPP_TMP0
    RPP_PLAYER_SENT

    ; ================= F2) armor 5, leather in bag, stick selected ===========
    call rp_zero_bag
    mov  dword [hotbar], 20
    mov  dword [hotbarCount], 2
    mov  dword [hotbarDur], 0
    mov  dword [hotbar+4], 17
    mov  dword [hotbarCount+4], 1
    mov  dword [hotbarDur+4], 0
    mov  dword [selSlot], 1
    mov  dword [selBlock], 17
    mov  dword [armorHp], 5
    RPP_TOAST_SENT_SET
    mov  eax, [sfxPlays]
    mov  [rsp+RPP_TMP0], eax
    call repair_armor
    mov  [rsp+RPP_TMP1], eax
    RPP_AND_IMM [rsp+RPP_TMP1], 0
    RPP_AND_IMM [armorHp], 5
    RPP_AND_IMM [hotbar], 20
    RPP_AND_IMM [hotbarCount], 2
    RPP_AND_IMM [hotbarDur], 0
    RPP_AND_IMM [hotbar+4], 17
    RPP_AND_IMM [hotbarCount+4], 1
    RPP_AND_IMM [hotbarDur+4], 0
    RPP_AND_IMM [selSlot], 1
    RPP_AND_IMM [selBlock], 17
    RPP_TOAST_SENT
    RPP_AND_MEM sfxPlays, rsp+RPP_TMP0
    RPP_PLAYER_SENT

    ; ================= single unified restore tail ==========================
.rp_restore:
    cld
    lea  rsi, [rsp+RPP_BAG]
    lea  rdi, [hotbar]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rsp+RPP_BAG+24]
    lea  rdi, [hotbarCount]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rsp+RPP_BAG+48]
    lea  rdi, [hotbarDur]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rsp+RPP_RAY]
    lea  rdi, [rayScratch]
    mov  ecx, 40
    rep  movsb
    mov  eax, [rsp+RPP_ARMOR]
    mov  [armorHp], eax
    mov  eax, [rsp+RPP_HEALTH]
    mov  [pHealth], eax
    mov  eax, [rsp+RPP_REGENT]
    mov  [regenT], eax
    mov  eax, [rsp+RPP_HURTFLASH]
    mov  [hurtFlash], eax
    mov  eax, [rsp+RPP_SFX]
    mov  [sfxPlays], eax
    mov  eax, [rsp+RPP_TOASTT]
    mov  [toastT], eax
    mov  eax, [rsp+RPP_SELSLOT]
    mov  [selSlot], eax
    mov  eax, [rsp+RPP_SELBLOCK]
    mov  [selBlock], eax
    mov  rax, [rsp+RPP_TOASTSTR]
    mov  [toastStr], rax
    mov  eax, [rsp+RPP_RAYOK]
    mov  [rayOk], eax
    mov  eax, [rsp+RPP_HITX]
    mov  [hitX], eax
    mov  eax, [rsp+RPP_HITY]
    mov  [hitY], eax
    mov  eax, [rsp+RPP_HITZ]
    mov  [hitZ], eax
    ; ---- verify the restored state matches the entry snapshot
    lea  rcx, [hotbar]
    lea  rdx, [rsp+RPP_BAG]
    mov  r8d, 24
    call rp_memeq
    and  ebx, eax
    lea  rcx, [hotbarCount]
    lea  rdx, [rsp+RPP_BAG+24]
    mov  r8d, 24
    call rp_memeq
    and  ebx, eax
    lea  rcx, [hotbarDur]
    lea  rdx, [rsp+RPP_BAG+48]
    mov  r8d, 24
    call rp_memeq
    and  ebx, eax
    lea  rcx, [rayScratch]
    lea  rdx, [rsp+RPP_RAY]
    mov  r8d, 40
    call rp_memeq
    and  ebx, eax
    RPP_AND_MEM armorHp, rsp+RPP_ARMOR
    RPP_AND_MEM pHealth, rsp+RPP_HEALTH
    RPP_AND_MEM regenT, rsp+RPP_REGENT
    RPP_AND_MEM hurtFlash, rsp+RPP_HURTFLASH
    RPP_AND_MEM sfxPlays, rsp+RPP_SFX
    RPP_AND_MEM toastT, rsp+RPP_TOASTT
    RPP_AND_MEM selSlot, rsp+RPP_SELSLOT
    RPP_AND_MEM selBlock, rsp+RPP_SELBLOCK
    RPP_AND_MEM rayOk, rsp+RPP_RAYOK
    RPP_AND_MEM hitX, rsp+RPP_HITX
    RPP_AND_MEM hitY, rsp+RPP_HITY
    RPP_AND_MEM hitZ, rsp+RPP_HITZ
    mov  rax, [toastStr]
    cmp  rax, [rsp+RPP_TOASTSTR]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  [repairProof], ebx
    add  rsp, RPP_FRAME
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ============================================================================
; M136 chicken_probe - isolated closure probe for the type-7 Chicken
;   (playtest frame 20, right after repair_probe).
;   A) real chat_exec("/summon chicken") -> SUMMONED CHICKEN, type 7, clean
;      init, mobCount+1, safe slot; "/summon chickens" -> full NEEDS reply with
;      CHICKEN and no state change
;   B) real pig_tick for 120 x 0.05 s with the player 0.25 blocks away: position
;      changes, per-step displacement proves 1.3..1.6 speed, pHealth/mobHurt
;      unchanged, no arrows, zombieTicks unchanged, randSeed/sheepRandSeed
;      untouched (only chickenRandSeed advances)
;   C) non-lethal mob_damage sets mobFlee and the chicken runs away (+x) for
;      8 ticks at flee speed; player still unhurt
;   D) mob_drop_item(7)=0; lethal mob_damage kills it, spawns no item and
;      compacts a marker mob (all fields) into slot 0; no drop, mobKilled+1
;   E) daylight zombie_burn_tick leaves a chicken at 3 hp; mob_count_zombies=0
;   Every assertion ANDs into ebx (start 1); every path reaches the single
;   .cp_restore tail which restores the entry snapshot, verifies it, and only
;   then writes [chickenProof].  Frame keeps [rsp..31] home space free.
; ============================================================================
%define CDP_PX 32
%define CDP_PY 36
%define CDP_PZ 40
%define CDP_PYAW 44
%define CDP_PPITCH 48
%define CDP_PVX 52
%define CDP_PVY 56
%define CDP_PVZ 60
%define CDP_PEYEX 64
%define CDP_PEYEY 68
%define CDP_PEYEZ 72
%define CDP_PONGROUND 76
%define CDP_PHEALTH 80
%define CDP_PDEATHS 84
%define CDP_PFALLSTART 88
%define CDP_INWATER 92
%define CDP_DELTAT 96
%define CDP_GRAVITYDT 100
%define CDP_ARMORHP 104
%define CDP_HURTFLASH 108
%define CDP_REGENT 112
%define CDP_TOASTT 116
%define CDP_TOASTSTR 120
%define CDP_MOBCOUNT 128
%define CDP_CURMOBIDX 132
%define CDP_CHATCOUNT 136
%define CDP_CHATHOLD 140
%define CDP_CHATLEN 144
%define CDP_CHATOPEN 148
%define CDP_CHATPREV 152
%define CDP_SELSLOT 156
%define CDP_SELBLOCK 160
%define CDP_TMP0 164
%define CDP_TMP1 168
%define CDP_TMP2 172
%define CDP_TMP3 176
%define CDP_TMP4 180
%define CDP_TMP5 184
%define CDP_TMP6 188
%define CDP_MOBHITS 192
%define CDP_MOBKILLED 196
%define CDP_MOBHURT 200
%define CDP_SFXPLAYS 204
%define CDP_MOBSTEPUPS 208
%define CDP_MOBDETOURS 212
%define CDP_MOBGROANS 216
%define CDP_ZOMBIETICKS 220
%define CDP_RANDSEED 224
%define CDP_SHEEPRAND 228
%define CDP_SAVEDRAND 232
%define CDP_NIGHTRNG 236
%define CDP_NIGHTT 240
%define CDP_DAYFACTOR 244
%define CDP_SPAWNSEQ 248
%define CDP_BURNT 252
%define CDP_ITEMPICKED 256
%define CDP_ITEMSPAWNED 260
%define CDP_DAYTIME 264
%define CDP_WEATHERFORCE 268
%define CDP_RAINON 272
%define CDP_RAINT 276
%define CDP_RAINFADE 280
%define CDP_LIGHTNING 284
%define CDP_RAINFREEZE 288
%define CDP_SNOWON 292
%define CDP_SNOWT 296
%define CDP_SNOWFADE 300
%define CDP_BITECD 304
%define CDP_GROANCD 308
%define CDP_HERDMOVED 312
%define CDP_PIGMOVED 316
%define CDP_SCRIPTMODE 320
%define CDP_MUTED 324
%define CDP_APPLERNG 328
%define CDP_STARTX 332
%define CDP_DISPZ 336
%define CDP_DISPS 340
%define CDP_CHICKENRAND 344
%define CDP_L0 348
%define CDP_L1 352
%define CDP_L2 356
%define CDP_L3 360
%define CDP_L4 364
%define CDP_L5 368
%define CDP_L6 372
%define CDP_L7 376
%define CDP_PIG_BASE 384
%define CDP_MOB_BASE 448
%define CDP_NEW_BASE 1344
%define CDP_ARROW_BASE 1536
%define CDP_ITEM_BASE 2048
%define CDP_INV_BASE 2560
%define CDP_CHATLINES 2640
%define CDP_CHATBUF 2928
%define CDP_CMDTOK 3000
%define CDP_PART_BASE 3024
%define CDP_PARTNEXT 5136
%define CDP_PSPD 5140
%define CDP_FRAME 5240

%macro CP_EQ 2
    mov  eax, %1
    cmp  eax, %2
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro
%macro CP_EQM 2
    mov  eax, [%1]
    cmp  eax, [%2]
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro
%macro CP_FGT 2                     ; [float mem] > [float mem] (ordered)
    movss xmm0, %1
    comiss xmm0, %2
    seta al
    movzx eax, al
    and  ebx, eax
%endmacro

; cp_make_mob - ECX=slot, EDX=type, XMM0/1/2=x/y/z. Leaf, volatile only.
cp_make_mob:
    lea  rax, [mobX]
    movss [rax + rcx*4], xmm0
    lea  rax, [mobY]
    movss [rax + rcx*4], xmm1
    lea  rax, [mobZ]
    movss [rax + rcx*4], xmm2
    lea  rax, [mobYaw]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobTimer]
    mov  dword [rax + rcx*4], 0x3F000000
    lea  rax, [mobMoving]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobLegPhase]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobType]
    mov  [rax + rcx*4], edx
    lea  rax, [mobHp]
    mov  dword [rax + rcx*4], 3
    lea  rax, [mobFlee]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobFuse]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobShootCd]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobSpiderCd]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobSpiderLeap]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobSpiderBiteCd]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobDetour]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobDetourSide]
    mov  dword [rax + rcx*4], 0
    ret

chicken_probe:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, CDP_FRAME
    cld
    mov  dword [chickenProof], 0
    mov  ebx, 1
    ; ---- player snapshot
    mov  eax, [pX]
    mov  [rsp+CDP_PX], eax
    mov  eax, [pY]
    mov  [rsp+CDP_PY], eax
    mov  eax, [pZ]
    mov  [rsp+CDP_PZ], eax
    mov  eax, [pYaw]
    mov  [rsp+CDP_PYAW], eax
    mov  eax, [pPitch]
    mov  [rsp+CDP_PPITCH], eax
    mov  eax, [pVX]
    mov  [rsp+CDP_PVX], eax
    mov  eax, [pVY]
    mov  [rsp+CDP_PVY], eax
    mov  eax, [pVZ]
    mov  [rsp+CDP_PVZ], eax
    mov  eax, [pEyeX]
    mov  [rsp+CDP_PEYEX], eax
    mov  eax, [pEyeY]
    mov  [rsp+CDP_PEYEY], eax
    mov  eax, [pEyeZ]
    mov  [rsp+CDP_PEYEZ], eax
    mov  eax, [pOnGround]
    mov  [rsp+CDP_PONGROUND], eax
    mov  eax, [pHealth]
    mov  [rsp+CDP_PHEALTH], eax
    mov  eax, [pDeaths]
    mov  [rsp+CDP_PDEATHS], eax
    mov  eax, [pFallStart]
    mov  [rsp+CDP_PFALLSTART], eax
    mov  eax, [inWater]
    mov  [rsp+CDP_INWATER], eax
    mov  eax, [deltaT]
    mov  [rsp+CDP_DELTAT], eax
    mov  eax, [gravityDt]
    mov  [rsp+CDP_GRAVITYDT], eax
    mov  eax, [armorHp]
    mov  [rsp+CDP_ARMORHP], eax
    mov  eax, [hurtFlash]
    mov  [rsp+CDP_HURTFLASH], eax
    mov  eax, [regenT]
    mov  [rsp+CDP_REGENT], eax
    mov  eax, [toastT]
    mov  [rsp+CDP_TOASTT], eax
    mov  rax, [toastStr]
    mov  [rsp+CDP_TOASTSTR], rax
    ; ---- misc state
    mov  eax, [mobCount]
    mov  [rsp+CDP_MOBCOUNT], eax
    mov  eax, [curMobIdx]
    mov  [rsp+CDP_CURMOBIDX], eax
    mov  eax, [chatCount]
    mov  [rsp+CDP_CHATCOUNT], eax
    mov  eax, [chatHold]
    mov  [rsp+CDP_CHATHOLD], eax
    mov  eax, [chatLen]
    mov  [rsp+CDP_CHATLEN], eax
    mov  eax, [chatOpen]
    mov  [rsp+CDP_CHATOPEN], eax
    mov  eax, [chatPrev]
    mov  [rsp+CDP_CHATPREV], eax
    mov  eax, [selSlot]
    mov  [rsp+CDP_SELSLOT], eax
    mov  eax, [selBlock]
    mov  [rsp+CDP_SELBLOCK], eax
    ; ---- counters, ticks, RNG, weather, timers
    mov  eax, [mobHits]
    mov  [rsp+CDP_MOBHITS], eax
    mov  eax, [mobKilled]
    mov  [rsp+CDP_MOBKILLED], eax
    mov  eax, [mobHurt]
    mov  [rsp+CDP_MOBHURT], eax
    mov  eax, [sfxPlays]
    mov  [rsp+CDP_SFXPLAYS], eax
    mov  eax, [mobStepUps]
    mov  [rsp+CDP_MOBSTEPUPS], eax
    mov  eax, [mobDetours]
    mov  [rsp+CDP_MOBDETOURS], eax
    mov  eax, [mobGroans]
    mov  [rsp+CDP_MOBGROANS], eax
    mov  eax, [zombieTicks]
    mov  [rsp+CDP_ZOMBIETICKS], eax
    mov  eax, [randSeed]
    mov  [rsp+CDP_RANDSEED], eax
    mov  eax, [sheepRandSeed]
    mov  [rsp+CDP_SHEEPRAND], eax
    mov  eax, [savedRand]
    mov  [rsp+CDP_SAVEDRAND], eax
    mov  eax, [chickenRandSeed]
    mov  [rsp+CDP_CHICKENRAND], eax
    mov  eax, [nightRng]
    mov  [rsp+CDP_NIGHTRNG], eax
    mov  eax, [nightT]
    mov  [rsp+CDP_NIGHTT], eax
    mov  eax, [dayFactor]
    mov  [rsp+CDP_DAYFACTOR], eax
    mov  eax, [creeperSpawnSeq]
    mov  [rsp+CDP_SPAWNSEQ], eax
    mov  eax, [burnT]
    mov  [rsp+CDP_BURNT], eax
    mov  eax, [itemPicked]
    mov  [rsp+CDP_ITEMPICKED], eax
    mov  eax, [itemSpawned]
    mov  [rsp+CDP_ITEMSPAWNED], eax
    mov  eax, [dayTime]
    mov  [rsp+CDP_DAYTIME], eax
    mov  eax, [weatherForce]
    mov  [rsp+CDP_WEATHERFORCE], eax
    mov  eax, [rainOn]
    mov  [rsp+CDP_RAINON], eax
    mov  eax, [rainT]
    mov  [rsp+CDP_RAINT], eax
    mov  eax, [rainFade]
    mov  [rsp+CDP_RAINFADE], eax
    mov  eax, [lightning]
    mov  [rsp+CDP_LIGHTNING], eax
    mov  eax, [rainFreeze]
    mov  [rsp+CDP_RAINFREEZE], eax
    mov  eax, [snowOn]
    mov  [rsp+CDP_SNOWON], eax
    mov  eax, [snowT]
    mov  [rsp+CDP_SNOWT], eax
    mov  eax, [snowFade]
    mov  [rsp+CDP_SNOWFADE], eax
    mov  eax, [biteCd]
    mov  [rsp+CDP_BITECD], eax
    mov  eax, [groanCd]
    mov  [rsp+CDP_GROANCD], eax
    mov  eax, [herdMoved]
    mov  [rsp+CDP_HERDMOVED], eax
    mov  eax, [pigMoved]
    mov  [rsp+CDP_PIGMOVED], eax
    mov  eax, [scriptMode]
    mov  [rsp+CDP_SCRIPTMODE], eax
    mov  eax, [muted]
    mov  [rsp+CDP_MUTED], eax
    mov  eax, [appleRng]
    mov  [rsp+CDP_APPLERNG], eax
    ; ---- pig scalars (all fields incl. the M133 timers)
    mov  eax, [pigX]
    mov  [rsp+CDP_PIG_BASE+0], eax
    mov  eax, [pigY]
    mov  [rsp+CDP_PIG_BASE+4], eax
    mov  eax, [pigZ]
    mov  [rsp+CDP_PIG_BASE+8], eax
    mov  eax, [pigYaw]
    mov  [rsp+CDP_PIG_BASE+12], eax
    mov  eax, [pigTimer]
    mov  [rsp+CDP_PIG_BASE+16], eax
    mov  eax, [pigMoving]
    mov  [rsp+CDP_PIG_BASE+20], eax
    mov  eax, [pigLegPhase]
    mov  [rsp+CDP_PIG_BASE+24], eax
    mov  eax, [pigType]
    mov  [rsp+CDP_PIG_BASE+28], eax
    mov  eax, [pigHp]
    mov  [rsp+CDP_PIG_BASE+32], eax
    mov  eax, [pigFlee]
    mov  [rsp+CDP_PIG_BASE+36], eax
    mov  eax, [pigFuse]
    mov  [rsp+CDP_PIG_BASE+40], eax
    mov  eax, [pigShootCd]
    mov  [rsp+CDP_PIG_BASE+44], eax
    mov  eax, [pigSpeedNow]
    mov  [rsp+CDP_PIG_BASE+48], eax
    mov  eax, [pigSpiderCd]
    mov  [rsp+CDP_PIG_BASE+52], eax
    mov  eax, [pigSpiderLeap]
    mov  [rsp+CDP_PIG_BASE+56], eax
    mov  eax, [pigSpiderBiteCd]
    mov  [rsp+CDP_PIG_BASE+60], eax
    ; ---- mob (17 arrays) / arrow / item / inventory / chat / particle pools
    lea  rdi, [rsp+CDP_MOB_BASE]
    call summon_mobs_save
    lea  rdi, [rsp+CDP_NEW_BASE]
    call spider_new_save
    lea  rdi, [rsp+CDP_ARROW_BASE]
    call skeleton_arrows_save
    lea  rdi, [rsp+CDP_ITEM_BASE]
    call summon_items_save
    lea  rdi, [rsp+CDP_INV_BASE]
    lea  rsi, [hotbar]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [hotbarCount]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [hotbarDur]
    mov  ecx, 6
    rep  movsd
    mov  eax, [selSlot]
    mov  [rdi], eax
    add  rdi, 4
    mov  eax, [selBlock]
    mov  [rdi], eax
    lea  rsi, [chatLines]
    lea  rdi, [rsp+CDP_CHATLINES]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [chatBuf]
    lea  rdi, [rsp+CDP_CHATBUF]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [cmdTok]
    lea  rdi, [rsp+CDP_CMDTOK]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rel pArr]
    lea  rdi, [rsp+CDP_PART_BASE]
    mov  ecx, 48*44
    rep  movsb
    mov  eax, [partNext]
    mov  [rsp+CDP_PARTNEXT], eax
    mov  eax, [pSpd]
    mov  [rsp+CDP_PSPD], eax

    ; ================= A) /summon chicken + full NEEDS reply ===============
    mov  dword [mobCount], 0
    mov  dword [curMobIdx], 0
    mov  eax, [summonProbeX]
    mov  [pX], eax
    mov  eax, [summonProbeZ]
    mov  [pZ], eax
    mov  dword [pYaw], 0
    mov  eax, [chatCount]
    mov  [rsp+CDP_TMP0], eax
    lea  rcx, [szCmdSummonChicken]
    call chat_exec
    CP_EQ eax, 1
    mov  eax, [chatCount]
    mov  ecx, [rsp+CDP_TMP0]
    inc  ecx
    CP_EQ eax, ecx
    CP_EQ [chatHold], 600
    CP_EQ [mobCount], 1
    call summon_last_line_ptr
    mov  rcx, rax
    lea  rdx, [ckReplySummonChicken]
    call summon_streq
    and  ebx, eax
    xor  ecx, ecx
    call summon_probe_slot_safe
    and  ebx, eax
    lea  rdx, [mobType]
    CP_EQ [rdx], 7
    lea  rdx, [mobHp]
    CP_EQ [rdx], 3
    lea  rdx, [mobTimer]
    CP_EQ [rdx], 0x3F000000
    lea  rdx, [mobMoving]
    CP_EQ [rdx], 0
    lea  rdx, [mobLegPhase]
    CP_EQ [rdx], 0
    lea  rdx, [mobFlee]
    CP_EQ [rdx], 0
    lea  rdx, [mobFuse]
    CP_EQ [rdx], 0
    lea  rdx, [mobShootCd]
    CP_EQ [rdx], 0
    lea  rdx, [mobDetour]
    CP_EQ [rdx], 0
    lea  rdx, [mobDetourSide]
    CP_EQ [rdx], 0
    lea  rdx, [mobSpiderCd]
    CP_EQ [rdx], 0
    lea  rdx, [mobSpiderLeap]
    CP_EQ [rdx], 0
    lea  rdx, [mobSpiderBiteCd]
    CP_EQ [rdx], 0
    ; ---- unknown name: full NEEDS text (with /CHICKEN), no state change
    mov  eax, [chatCount]
    mov  [rsp+CDP_TMP0], eax
    mov  eax, [mobCount]
    mov  [rsp+CDP_TMP1], eax
    lea  rcx, [ckCmdBadChicken]
    call chat_exec
    CP_EQ eax, 1
    mov  eax, [chatCount]
    mov  ecx, [rsp+CDP_TMP0]
    inc  ecx
    CP_EQ eax, ecx
    CP_EQM mobCount, rsp+CDP_TMP1
    call summon_last_line_ptr
    mov  rcx, rax
    lea  rdx, [szChatSummonNeeds]
    call summon_streq
    and  ebx, eax

    ; ================= B) real pig_tick wander, player overlap =============
    call spider_find_flat
    and  ebx, eax
    test eax, eax
    jz   .cp_restore
    mov  dword [mobCount], 1
    mov  dword [curMobIdx], 0
    ; player 0.25 blocks from the chicken, same feet height
    movss xmm0, [spiderFlatX]
    addss xmm0, [ckNear]
    movss [pX], xmm0
    movss xmm0, [spiderFlatY]
    movss [pY], xmm0
    movss xmm0, [spiderFlatZ]
    movss [pZ], xmm0
    mov  dword [pYaw], 0
    mov  dword [pHealth], 20
    xor  ecx, ecx
    mov  edx, 7
    movss xmm0, [spiderFlatX]
    movss xmm1, [spiderFlatY]
    movss xmm2, [spiderFlatZ]
    call cp_make_mob
    mov  dword [chickenRandSeed], 0x13579BDF
    mov  eax, [mobX]
    mov  [rsp+CDP_STARTX], eax
    mov  eax, [mobX]
    mov  [rsp+CDP_L0], eax          ; prev x
    mov  eax, [mobZ]
    mov  [rsp+CDP_STARTX+4], eax    ; start z (housed in DISPZ slot)
    mov  eax, [mobZ]
    mov  [rsp+CDP_L1], eax          ; prev z
    mov  dword [rsp+CDP_L2], 0      ; max step dist^2 bits (non-negative float)
    mov  eax, [zombieTicks]
    mov  [rsp+CDP_TMP2], eax
    mov  eax, [mobHurt]
    mov  [rsp+CDP_TMP3], eax
    mov  eax, [randSeed]
    mov  [rsp+CDP_TMP4], eax
    mov  eax, [sheepRandSeed]
    mov  [rsp+CDP_TMP5], eax
    mov  eax, [chickenRandSeed]
    mov  [rsp+CDP_TMP6], eax
    mov  eax, [mobHits]
    mov  [rsp+CDP_L6], eax
    xor  r13d, r13d
.cp_walk_loop:
    cmp  r13d, 120
    jge  .cp_walk_done
    mov  eax, [mobX]
    mov  [rsp+CDP_L0], eax
    mov  eax, [mobZ]
    mov  [rsp+CDP_L1], eax
    movss xmm0, [ckDt]
    call pig_tick
    movss xmm0, [mobX]
    subss xmm0, [rsp+CDP_L0]
    mulss xmm0, xmm0
    movss xmm1, [mobZ]
    subss xmm1, [rsp+CDP_L1]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    maxss xmm0, [rsp+CDP_L2]
    movss [rsp+CDP_L2], xmm0
    inc  r13d
    jmp  .cp_walk_loop
.cp_walk_done:
    CP_EQ [mobCount], 1
    lea  rdx, [mobType]
    CP_EQ [rdx], 7
    lea  rdx, [mobHp]
    CP_EQ [rdx], 3
    CP_EQ [pHealth], 20
    CP_EQM mobHurt, rsp+CDP_TMP3
    CP_EQM zombieTicks, rsp+CDP_TMP2
    CP_EQM mobHits, rsp+CDP_L6
    CP_EQM randSeed, rsp+CDP_TMP4
    CP_EQM sheepRandSeed, rsp+CDP_TMP5
    ; ---- chicken stream must have advanced
    mov  eax, [chickenRandSeed]
    cmp  eax, [rsp+CDP_TMP6]
    setne al
    movzx eax, al
    and  ebx, eax
    ; ---- no arrow was fired by the chicken
    call skp_arrow_count
    CP_EQ eax, 0
    ; ---- total wander displacement^2 from the start > ckMinDisp2
    movss xmm0, [mobX]
    subss xmm0, [rsp+CDP_STARTX]
    mulss xmm0, xmm0
    movss xmm1, [mobZ]
    subss xmm1, [rsp+CDP_STARTX+4]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    comiss xmm0, [ckMinDisp2]
    seta al
    movzx eax, al
    and  ebx, eax
    ; ---- fastest single tick must sit in the 1.3..1.6 blocks/s band
    movss xmm0, [rsp+CDP_L2]
    comiss xmm0, [ckMinStep2]
    setae al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [rsp+CDP_L2]
    comiss xmm0, [ckMaxStep2]
    setbe al
    movzx eax, al
    and  ebx, eax

    ; ================= C) non-lethal mob_damage -> flee away ===============
    mov  dword [mobCount], 1
    mov  dword [curMobIdx], 0
    movss xmm0, [spiderFlatX]
    subss xmm0, [ckGap]
    movss [pX], xmm0
    movss xmm0, [spiderFlatY]
    movss [pY], xmm0
    movss xmm0, [spiderFlatZ]
    movss [pZ], xmm0
    mov  dword [pHealth], 20
    xor  ecx, ecx
    mov  edx, 7
    movss xmm0, [spiderFlatX]
    movss xmm1, [spiderFlatY]
    movss xmm2, [spiderFlatZ]
    call cp_make_mob
    mov  dword [chickenRandSeed], 0x2468ACE1
    mov  eax, [mobHurt]
    mov  [rsp+CDP_TMP2], eax
    mov  eax, [mobKilled]
    mov  [rsp+CDP_TMP3], eax
    xor  ecx, ecx
    call mob_damage
    CP_EQ eax, 0
    lea  rdx, [mobType]
    CP_EQ [rdx], 7
    lea  rdx, [mobHp]
    mov  eax, [rdx]
    cmp  eax, 0
    setg al
    movzx eax, al
    and  ebx, eax
    mov  eax, [rdx]
    cmp  eax, 3
    setl al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [mobFlee]
    CP_FGT [rdx], [ckZero]
    lea  rdx, [mobFlee]
    CP_FGT [ckFleeTime], [rdx]
    CP_EQ [mobCount], 1
    mov  eax, [mobHits]
    mov  [rsp+CDP_L6], eax
    mov  eax, [mobX]
    mov  [rsp+CDP_L0], eax
    mov  eax, [mobZ]
    mov  [rsp+CDP_L1], eax
    xor  r13d, r13d
.cp_flee_loop:
    cmp  r13d, 8
    jge  .cp_flee_done
    movss xmm0, [ckDt]
    call pig_tick
    inc  r13d
    jmp  .cp_flee_loop
.cp_flee_done:
    CP_EQ [mobCount], 1
    CP_EQ [pHealth], 20
    CP_EQM mobHurt, rsp+CDP_TMP2
    CP_EQM mobKilled, rsp+CDP_TMP3
    lea  rdx, [mobType]
    CP_EQ [rdx], 7
    lea  rdx, [mobHp]
    mov  eax, [rdx]
    cmp  eax, 0
    setg al
    movzx eax, al
    and  ebx, eax
    mov  eax, [rdx]
    cmp  eax, 3
    setl al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [mobFlee]
    CP_FGT [rdx], [ckZero]
    CP_FGT [ckFleeTime], [rdx]
    ; moved away (+x) from the post-knockback position and from the player
    movss xmm0, [mobX]
    subss xmm0, [rsp+CDP_L0]
    comiss xmm0, [ckFleeMin]
    seta al
    movzx eax, al
    and  ebx, eax
    movss xmm1, [mobZ]
    subss xmm1, [rsp+CDP_L1]
    andps xmm1, [absMask]
    comiss xmm1, [ckZDriftMax]
    setbe al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [mobX]
    comiss xmm0, [pX]
    seta al
    movzx eax, al
    and  ebx, eax
    ; speedNow is the flee speed at the end of the tick (still fleeing)
    movss xmm0, [pigSpeedNow]
    subss xmm0, [ckFleeSpeed]
    andps xmm0, [absMask]
    comiss xmm0, [ckEps]
    setb al
    movzx eax, al
    and  ebx, eax

    ; ================= D) no drop + lethal kill compacts marker ============
    mov  dword [mobCount], 2
    mov  dword [curMobIdx], 0
    movss xmm0, [spiderFlatX]
    movss xmm1, [spiderFlatY]
    movss xmm2, [spiderFlatZ]
    xor  ecx, ecx
    mov  edx, 7
    call cp_make_mob
    lea  rdx, [mobHp]
    mov  dword [rdx], 1
    ; marker cow in slot 1 with every field distinct
    movss xmm0, [ckMx]
    movss xmm1, [ckMy]
    movss xmm2, [ckMz]
    mov  ecx, 1
    mov  edx, 2
    call cp_make_mob
    lea  rdx, [mobYaw]
    mov  eax, [ckMyaw]
    mov  [rdx + 4], eax
    lea  rdx, [mobTimer]
    mov  eax, [ckMtimer]
    mov  [rdx + 4], eax
    lea  rdx, [mobMoving]
    mov  eax, [ckMoving]
    mov  [rdx + 4], eax
    lea  rdx, [mobLegPhase]
    mov  eax, [ckLeg]
    mov  [rdx + 4], eax
    lea  rdx, [mobHp]
    mov  eax, [ckMhp]
    mov  [rdx + 4], eax
    lea  rdx, [mobFlee]
    mov  eax, [ckFlee]
    mov  [rdx + 4], eax
    lea  rdx, [mobFuse]
    mov  eax, [ckFuse]
    mov  [rdx + 4], eax
    lea  rdx, [mobShootCd]
    mov  eax, [ckShoot]
    mov  [rdx + 4], eax
    lea  rdx, [mobDetour]
    mov  eax, [ckDetour]
    mov  [rdx + 4], eax
    lea  rdx, [mobDetourSide]
    mov  eax, [ckSide]
    mov  [rdx + 4], eax
    lea  rdx, [mobSpiderCd]
    mov  eax, [ckSpCd]
    mov  [rdx + 4], eax
    lea  rdx, [mobSpiderLeap]
    mov  eax, [ckSpLeap]
    mov  [rdx + 4], eax
    lea  rdx, [mobSpiderBiteCd]
    mov  eax, [ckSpBite]
    mov  [rdx + 4], eax
    ; clear the item pool so any drop would be visible
    cld
    xor  eax, eax
    mov  ecx, 16
    lea  rdi, [itemT]
    rep  stosd
    mov  eax, [itemSpawned]
    mov  [rsp+CDP_L0], eax
    mov  eax, [mobKilled]
    mov  [rsp+CDP_L1], eax
    mov  eax, [sfxPlays]
    mov  [rsp+CDP_L2], eax
    mov  ecx, 7
    call mob_drop_item
    CP_EQ eax, 0
    xor  ecx, ecx
    call mob_damage
    CP_EQ eax, 1
    CP_EQ [mobCount], 1
    mov  eax, [mobKilled]
    mov  ecx, [rsp+CDP_L1]
    inc  ecx
    CP_EQ eax, ecx
    CP_EQM itemSpawned, rsp+CDP_L0
    mov  eax, [sfxPlays]
    mov  ecx, [rsp+CDP_L2]
    inc  ecx
    CP_EQ eax, ecx
    mov  eax, [mobHits]
    mov  ecx, [rsp+CDP_L6]
    inc  ecx
    CP_EQ eax, ecx
    ; ---- all 16 item slots still empty
    xor  eax, eax
    xor  ecx, ecx
    lea  rdx, [itemT]
.cp_item_scan:
    cmp  ecx, 16
    jge  .cp_item_done
    or   eax, [rdx + rcx*4]
    inc  ecx
    jmp  .cp_item_scan
.cp_item_done:
    CP_EQ eax, 0
    ; ---- marker fields copied into slot 0
    lea  rdx, [mobType]
    CP_EQ [rdx], 2
    lea  rdx, [mobX]
    CP_EQ [rdx], [ckMx]
    lea  rdx, [mobY]
    CP_EQ [rdx], [ckMy]
    lea  rdx, [mobZ]
    CP_EQ [rdx], [ckMz]
    lea  rdx, [mobYaw]
    CP_EQ [rdx], [ckMyaw]
    lea  rdx, [mobTimer]
    CP_EQ [rdx], [ckMtimer]
    lea  rdx, [mobMoving]
    CP_EQ [rdx], [ckMoving]
    lea  rdx, [mobLegPhase]
    CP_EQ [rdx], [ckLeg]
    lea  rdx, [mobHp]
    CP_EQ [rdx], [ckMhp]
    lea  rdx, [mobFlee]
    CP_EQ [rdx], [ckFlee]
    lea  rdx, [mobFuse]
    CP_EQ [rdx], [ckFuse]
    lea  rdx, [mobShootCd]
    CP_EQ [rdx], [ckShoot]
    lea  rdx, [mobDetour]
    CP_EQ [rdx], [ckDetour]
    lea  rdx, [mobDetourSide]
    CP_EQ [rdx], [ckSide]
    lea  rdx, [mobSpiderCd]
    CP_EQ [rdx], [ckSpCd]
    lea  rdx, [mobSpiderLeap]
    CP_EQ [rdx], [ckSpLeap]
    lea  rdx, [mobSpiderBiteCd]
    CP_EQ [rdx], [ckSpBite]

    ; ================= E) daylight does not burn a chicken ================
    mov  dword [mobCount], 1
    mov  dword [curMobIdx], 0
    movss xmm0, [spiderFlatX]
    movss xmm1, [spiderFlatY]
    movss xmm2, [spiderFlatZ]
    xor  ecx, ecx
    mov  edx, 7
    call cp_make_mob
    mov  eax, [mobKilled]
    mov  [rsp+CDP_L0], eax
    mov  eax, [ckDayHot]
    mov  [dayFactor], eax
    mov  eax, [ckBurnStart]
    mov  [burnT], eax
    movss xmm0, [ckBurnDt]
    call zombie_burn_tick
    CP_EQ [mobCount], 1
    lea  rdx, [mobHp]
    CP_EQ [rdx], 3
    CP_EQM mobKilled, rsp+CDP_L0
    call mob_count_zombies
    CP_EQ eax, 0

    ; ================= single restore tail =================================
.cp_restore:
    lea  rsi, [rsp+CDP_MOB_BASE]
    call summon_mobs_restore
    lea  rsi, [rsp+CDP_NEW_BASE]
    call spider_new_restore
    lea  rsi, [rsp+CDP_ARROW_BASE]
    call skeleton_arrows_restore
    lea  rsi, [rsp+CDP_ITEM_BASE]
    call summon_items_restore
    ; ---- inventory / selection
    lea  rsi, [rsp+CDP_INV_BASE]
    lea  rdi, [hotbar]
    mov  ecx, 6
    rep  movsd
    lea  rdi, [hotbarCount]
    mov  ecx, 6
    rep  movsd
    lea  rdi, [hotbarDur]
    mov  ecx, 6
    rep  movsd
    mov  eax, [rsi]
    mov  [selSlot], eax
    mov  eax, [rsi+4]
    mov  [selBlock], eax
    ; ---- chat
    lea  rsi, [rsp+CDP_CHATLINES]
    lea  rdi, [chatLines]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [rsp+CDP_CHATBUF]
    lea  rdi, [chatBuf]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [rsp+CDP_CMDTOK]
    lea  rdi, [cmdTok]
    mov  ecx, 24
    rep  movsb
    mov  eax, [rsp+CDP_CHATCOUNT]
    mov  [chatCount], eax
    mov  eax, [rsp+CDP_CHATHOLD]
    mov  [chatHold], eax
    mov  eax, [rsp+CDP_CHATLEN]
    mov  [chatLen], eax
    mov  eax, [rsp+CDP_CHATOPEN]
    mov  [chatOpen], eax
    mov  eax, [rsp+CDP_CHATPREV]
    mov  [chatPrev], eax
    ; ---- particles
    lea  rsi, [rsp+CDP_PART_BASE]
    lea  rdi, [rel pArr]
    mov  ecx, 48*44
    rep  movsb
    mov  eax, [rsp+CDP_PARTNEXT]
    mov  [partNext], eax
    mov  eax, [rsp+CDP_PSPD]
    mov  [pSpd], eax
    ; ---- mob count / scalar pig state
    mov  eax, [rsp+CDP_MOBCOUNT]
    mov  [mobCount], eax
    mov  eax, [rsp+CDP_CURMOBIDX]
    mov  [curMobIdx], eax
    mov  eax, [rsp+CDP_PIG_BASE+0]
    mov  [pigX], eax
    mov  eax, [rsp+CDP_PIG_BASE+4]
    mov  [pigY], eax
    mov  eax, [rsp+CDP_PIG_BASE+8]
    mov  [pigZ], eax
    mov  eax, [rsp+CDP_PIG_BASE+12]
    mov  [pigYaw], eax
    mov  eax, [rsp+CDP_PIG_BASE+16]
    mov  [pigTimer], eax
    mov  eax, [rsp+CDP_PIG_BASE+20]
    mov  [pigMoving], eax
    mov  eax, [rsp+CDP_PIG_BASE+24]
    mov  [pigLegPhase], eax
    mov  eax, [rsp+CDP_PIG_BASE+28]
    mov  [pigType], eax
    mov  eax, [rsp+CDP_PIG_BASE+32]
    mov  [pigHp], eax
    mov  eax, [rsp+CDP_PIG_BASE+36]
    mov  [pigFlee], eax
    mov  eax, [rsp+CDP_PIG_BASE+40]
    mov  [pigFuse], eax
    mov  eax, [rsp+CDP_PIG_BASE+44]
    mov  [pigShootCd], eax
    mov  eax, [rsp+CDP_PIG_BASE+48]
    mov  [pigSpeedNow], eax
    mov  eax, [rsp+CDP_PIG_BASE+52]
    mov  [pigSpiderCd], eax
    mov  eax, [rsp+CDP_PIG_BASE+56]
    mov  [pigSpiderLeap], eax
    mov  eax, [rsp+CDP_PIG_BASE+60]
    mov  [pigSpiderBiteCd], eax
    ; ---- counters / timers / RNG / weather
    mov  eax, [rsp+CDP_MOBHITS]
    mov  [mobHits], eax
    mov  eax, [rsp+CDP_MOBKILLED]
    mov  [mobKilled], eax
    mov  eax, [rsp+CDP_MOBHURT]
    mov  [mobHurt], eax
    mov  eax, [rsp+CDP_SFXPLAYS]
    mov  [sfxPlays], eax
    mov  eax, [rsp+CDP_MOBSTEPUPS]
    mov  [mobStepUps], eax
    mov  eax, [rsp+CDP_MOBDETOURS]
    mov  [mobDetours], eax
    mov  eax, [rsp+CDP_MOBGROANS]
    mov  [mobGroans], eax
    mov  eax, [rsp+CDP_ZOMBIETICKS]
    mov  [zombieTicks], eax
    mov  eax, [rsp+CDP_RANDSEED]
    mov  [randSeed], eax
    mov  eax, [rsp+CDP_SHEEPRAND]
    mov  [sheepRandSeed], eax
    mov  eax, [rsp+CDP_SAVEDRAND]
    mov  [savedRand], eax
    mov  eax, [rsp+CDP_CHICKENRAND]
    mov  [chickenRandSeed], eax
    mov  eax, [rsp+CDP_NIGHTRNG]
    mov  [nightRng], eax
    mov  eax, [rsp+CDP_NIGHTT]
    mov  [nightT], eax
    mov  eax, [rsp+CDP_DAYFACTOR]
    mov  [dayFactor], eax
    mov  eax, [rsp+CDP_SPAWNSEQ]
    mov  [creeperSpawnSeq], eax
    mov  eax, [rsp+CDP_BURNT]
    mov  [burnT], eax
    mov  eax, [rsp+CDP_ITEMPICKED]
    mov  [itemPicked], eax
    mov  eax, [rsp+CDP_ITEMSPAWNED]
    mov  [itemSpawned], eax
    mov  eax, [rsp+CDP_DAYTIME]
    mov  [dayTime], eax
    mov  eax, [rsp+CDP_WEATHERFORCE]
    mov  [weatherForce], eax
    mov  eax, [rsp+CDP_RAINON]
    mov  [rainOn], eax
    mov  eax, [rsp+CDP_RAINT]
    mov  [rainT], eax
    mov  eax, [rsp+CDP_RAINFADE]
    mov  [rainFade], eax
    mov  eax, [rsp+CDP_LIGHTNING]
    mov  [lightning], eax
    mov  eax, [rsp+CDP_RAINFREEZE]
    mov  [rainFreeze], eax
    mov  eax, [rsp+CDP_SNOWON]
    mov  [snowOn], eax
    mov  eax, [rsp+CDP_SNOWT]
    mov  [snowT], eax
    mov  eax, [rsp+CDP_SNOWFADE]
    mov  [snowFade], eax
    mov  eax, [rsp+CDP_BITECD]
    mov  [biteCd], eax
    mov  eax, [rsp+CDP_GROANCD]
    mov  [groanCd], eax
    mov  eax, [rsp+CDP_HERDMOVED]
    mov  [herdMoved], eax
    mov  eax, [rsp+CDP_PIGMOVED]
    mov  [pigMoved], eax
    mov  eax, [rsp+CDP_SCRIPTMODE]
    mov  [scriptMode], eax
    mov  eax, [rsp+CDP_MUTED]
    mov  [muted], eax
    mov  eax, [rsp+CDP_APPLERNG]
    mov  [appleRng], eax
    ; ---- player state
    mov  eax, [rsp+CDP_PX]
    mov  [pX], eax
    mov  eax, [rsp+CDP_PY]
    mov  [pY], eax
    mov  eax, [rsp+CDP_PZ]
    mov  [pZ], eax
    mov  eax, [rsp+CDP_PYAW]
    mov  [pYaw], eax
    mov  eax, [rsp+CDP_PPITCH]
    mov  [pPitch], eax
    mov  eax, [rsp+CDP_PVX]
    mov  [pVX], eax
    mov  eax, [rsp+CDP_PVY]
    mov  [pVY], eax
    mov  eax, [rsp+CDP_PVZ]
    mov  [pVZ], eax
    mov  eax, [rsp+CDP_PEYEX]
    mov  [pEyeX], eax
    mov  eax, [rsp+CDP_PEYEY]
    mov  [pEyeY], eax
    mov  eax, [rsp+CDP_PEYEZ]
    mov  [pEyeZ], eax
    mov  eax, [rsp+CDP_PONGROUND]
    mov  [pOnGround], eax
    mov  eax, [rsp+CDP_PHEALTH]
    mov  [pHealth], eax
    mov  eax, [rsp+CDP_PDEATHS]
    mov  [pDeaths], eax
    mov  eax, [rsp+CDP_PFALLSTART]
    mov  [pFallStart], eax
    mov  eax, [rsp+CDP_INWATER]
    mov  [inWater], eax
    mov  eax, [rsp+CDP_DELTAT]
    mov  [deltaT], eax
    mov  eax, [rsp+CDP_GRAVITYDT]
    mov  [gravityDt], eax
    mov  eax, [rsp+CDP_ARMORHP]
    mov  [armorHp], eax
    mov  eax, [rsp+CDP_HURTFLASH]
    mov  [hurtFlash], eax
    mov  eax, [rsp+CDP_REGENT]
    mov  [regenT], eax
    mov  eax, [rsp+CDP_TOASTT]
    mov  [toastT], eax
    mov  rax, [rsp+CDP_TOASTSTR]
    mov  [toastStr], rax
    ; ---- verify the restored state matches the entry snapshot
    lea  rsi, [rsp+CDP_MOB_BASE]
    call summon_mobs_equal
    and  ebx, eax
    lea  rsi, [rsp+CDP_NEW_BASE]
    call spider_new_equal
    and  ebx, eax
    lea  rsi, [rsp+CDP_ITEM_BASE]
    call summon_items_equal
    and  ebx, eax
    ; arrows: the eight runtime arrays are contiguous (512 bytes)
    lea  rsi, [rsp+CDP_ARROW_BASE]
    lea  rdi, [arrowX]
    mov  ecx, 512
    repe cmpsb
    sete al
    movzx eax, al
    and  ebx, eax
    CP_EQM mobCount, rsp+CDP_MOBCOUNT
    CP_EQM curMobIdx, rsp+CDP_CURMOBIDX
    CP_EQM pHealth, rsp+CDP_PHEALTH
    CP_EQM armorHp, rsp+CDP_ARMORHP
    CP_EQM hurtFlash, rsp+CDP_HURTFLASH
    CP_EQM regenT, rsp+CDP_REGENT
    CP_EQM toastT, rsp+CDP_TOASTT
    CP_EQM mobHits, rsp+CDP_MOBHITS
    CP_EQM mobKilled, rsp+CDP_MOBKILLED
    CP_EQM mobHurt, rsp+CDP_MOBHURT
    CP_EQM sfxPlays, rsp+CDP_SFXPLAYS
    CP_EQM mobGroans, rsp+CDP_MOBGROANS
    CP_EQM zombieTicks, rsp+CDP_ZOMBIETICKS
    CP_EQM randSeed, rsp+CDP_RANDSEED
    CP_EQM sheepRandSeed, rsp+CDP_SHEEPRAND
    CP_EQM chickenRandSeed, rsp+CDP_CHICKENRAND
    CP_EQM savedRand, rsp+CDP_SAVEDRAND
    CP_EQM nightRng, rsp+CDP_NIGHTRNG
    CP_EQM nightT, rsp+CDP_NIGHTT
    CP_EQM dayFactor, rsp+CDP_DAYFACTOR
    CP_EQM creeperSpawnSeq, rsp+CDP_SPAWNSEQ
    CP_EQM burnT, rsp+CDP_BURNT
    CP_EQM dayTime, rsp+CDP_DAYTIME
    CP_EQM weatherForce, rsp+CDP_WEATHERFORCE
    CP_EQM rainOn, rsp+CDP_RAINON
    CP_EQM rainT, rsp+CDP_RAINT
    CP_EQM snowOn, rsp+CDP_SNOWON
    CP_EQM snowT, rsp+CDP_SNOWT
    CP_EQM biteCd, rsp+CDP_BITECD
    CP_EQM groanCd, rsp+CDP_GROANCD
    CP_EQM herdMoved, rsp+CDP_HERDMOVED
    CP_EQM pigMoved, rsp+CDP_PIGMOVED
    CP_EQM partNext, rsp+CDP_PARTNEXT
    CP_EQM pSpd, rsp+CDP_PSPD
    CP_EQM pigSpiderCd, rsp+CDP_PIG_BASE+52
    CP_EQM pigSpiderLeap, rsp+CDP_PIG_BASE+56
    CP_EQM pigSpiderBiteCd, rsp+CDP_PIG_BASE+60
    mov  rax, [toastStr]
    cmp  rax, [rsp+CDP_TOASTSTR]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  [chickenProof], ebx
    add  rsp, CDP_FRAME
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ============================================================================
; M137 natchick_probe - isolated closure probe for daytime natural Chicken
;   spawn (playtest frame 20, right after chicken_probe).  Real calls into
;   natural_spawn_tick: A) daylight below threshold accumulates, no spawn;
;   B) crossing 12 s appends one clean type-7 chicken on real solid ground
;   with two air cells above, inside world bounds, timer reset, independent
;   seed advanced, old RNG streams unchanged; C) fill to four, the fifth
;   attempt is refused, timer clears (never overflows), seed not drawn;
;   D) mobCount at mobMax-1 and mobMax both refuse; E) outside the daylight
;   window (0.8 / 0.1) refuses and clears the timer; F) independent seed
;   advances while randSeed/sheepRandSeed/chickenRandSeed/nightRng stay.
;   Single .ncp_restore tail restores the entry snapshot field by field and
;   verifies it before writing [natChickProof].  No world block is modified.
; ============================================================================
%define NP_PX 32
%define NP_PY 36
%define NP_PZ 40
%define NP_PYAW 44
%define NP_PPITCH 48
%define NP_PVX 52
%define NP_PVY 56
%define NP_PVZ 60
%define NP_PEYEX 64
%define NP_PEYEY 68
%define NP_PEYEZ 72
%define NP_PONGROUND 76
%define NP_PHEALTH 80
%define NP_PDEATHS 84
%define NP_PFALLSTART 88
%define NP_INWATER 92
%define NP_DELTAT 96
%define NP_GRAVITYDT 100
%define NP_ARMORHP 104
%define NP_HURTFLASH 108
%define NP_REGENT 112
%define NP_TOASTT 116
%define NP_TOASTSTR 120
%define NP_MOBCOUNT 128
%define NP_CURMOBIDX 132
%define NP_CHATCOUNT 136
%define NP_CHATHOLD 140
%define NP_CHATLEN 144
%define NP_CHATOPEN 148
%define NP_CHATPREV 152
%define NP_SELSLOT 156
%define NP_SELBLOCK 160
%define NP_TMP0 164
%define NP_TMP1 168
%define NP_TMP2 172
%define NP_TMP3 176
%define NP_TMP4 180
%define NP_TMP5 184
%define NP_TMP6 188
%define NP_MOBHITS 192
%define NP_MOBKILLED 196
%define NP_MOBHURT 200
%define NP_SFXPLAYS 204
%define NP_MOBSTEPUPS 208
%define NP_MOBDETOURS 212
%define NP_MOBGROANS 216
%define NP_ZOMBIETICKS 220
%define NP_RANDSEED 224
%define NP_SHEEPRAND 228
%define NP_SAVEDRAND 232
%define NP_CHICKENRAND 236
%define NP_NIGHTRNG 240
%define NP_NIGHTT 244
%define NP_DAYFACTOR 248
%define NP_SPAWNSEQ 252
%define NP_BURNT 256
%define NP_ITEMPICKED 260
%define NP_ITEMSPAWNED 264
%define NP_DAYTIME 268
%define NP_WEATHERFORCE 272
%define NP_RAINON 276
%define NP_RAINT 280
%define NP_RAINFADE 284
%define NP_LIGHTNING 288
%define NP_RAINFREEZE 292
%define NP_SNOWON 296
%define NP_SNOWT 300
%define NP_SNOWFADE 304
%define NP_BITECD 308
%define NP_GROANCD 312
%define NP_HERDMOVED 316
%define NP_PIGMOVED 320
%define NP_SCRIPTMODE 324
%define NP_MUTED 328
%define NP_APPLERNG 332
%define NP_CHICKSPAWNT 336
%define NP_CHICKSPAWNSEED 340
%define NP_L0 344
%define NP_L1 348
%define NP_L2 352
%define NP_L3 356
%define NP_L4 360
%define NP_L5 364
%define NP_L6 368
%define NP_L7 372
%define NP_PIG_BASE 376
%define NP_MOB_BASE 440
%define NP_NEW_BASE 1336
%define NP_ARROW_BASE 1528
%define NP_ITEM_BASE 2040
%define NP_INV_BASE 2552
%define NP_CHATLINES 2632
%define NP_CHATBUF 2920
%define NP_CMDTOK 2992
%define NP_PART_BASE 3016
%define NP_PARTNEXT 5128
%define NP_PSPD 5132
%define NP_FRAME 5144

%macro NP_EQ 2
    mov  eax, %1
    cmp  eax, %2
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro
%macro NP_EQM 2
    mov  eax, [%1]
    cmp  eax, [%2]
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro
%macro NP_GE 2
    mov  eax, %1
    cmp  eax, %2
    setge al
    movzx eax, al
    and  ebx, eax
%endmacro
%macro NP_LE 2
    mov  eax, %1
    cmp  eax, %2
    setle al
    movzx eax, al
    and  ebx, eax
%endmacro
%macro NP_MEQ 3
    lea  rsi, [rsp + %2]
    lea  rdi, [%1]
    mov  ecx, %3
    repe cmpsb
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro

natchick_probe:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, NP_FRAME
    cld
    mov  dword [natChickProof], 0
    mov  ebx, 1
    ; ---- player snapshot
    mov  eax, [pX]
    mov  [rsp+NP_PX], eax
    mov  eax, [pY]
    mov  [rsp+NP_PY], eax
    mov  eax, [pZ]
    mov  [rsp+NP_PZ], eax
    mov  eax, [pYaw]
    mov  [rsp+NP_PYAW], eax
    mov  eax, [pPitch]
    mov  [rsp+NP_PPITCH], eax
    mov  eax, [pVX]
    mov  [rsp+NP_PVX], eax
    mov  eax, [pVY]
    mov  [rsp+NP_PVY], eax
    mov  eax, [pVZ]
    mov  [rsp+NP_PVZ], eax
    mov  eax, [pEyeX]
    mov  [rsp+NP_PEYEX], eax
    mov  eax, [pEyeY]
    mov  [rsp+NP_PEYEY], eax
    mov  eax, [pEyeZ]
    mov  [rsp+NP_PEYEZ], eax
    mov  eax, [pOnGround]
    mov  [rsp+NP_PONGROUND], eax
    mov  eax, [pHealth]
    mov  [rsp+NP_PHEALTH], eax
    mov  eax, [pDeaths]
    mov  [rsp+NP_PDEATHS], eax
    mov  eax, [pFallStart]
    mov  [rsp+NP_PFALLSTART], eax
    mov  eax, [inWater]
    mov  [rsp+NP_INWATER], eax
    mov  eax, [deltaT]
    mov  [rsp+NP_DELTAT], eax
    mov  eax, [gravityDt]
    mov  [rsp+NP_GRAVITYDT], eax
    mov  eax, [armorHp]
    mov  [rsp+NP_ARMORHP], eax
    mov  eax, [hurtFlash]
    mov  [rsp+NP_HURTFLASH], eax
    mov  eax, [regenT]
    mov  [rsp+NP_REGENT], eax
    mov  eax, [toastT]
    mov  [rsp+NP_TOASTT], eax
    mov  rax, [toastStr]
    mov  [rsp+NP_TOASTSTR], rax
    ; ---- misc / chat / selection
    mov  eax, [mobCount]
    mov  [rsp+NP_MOBCOUNT], eax
    mov  eax, [curMobIdx]
    mov  [rsp+NP_CURMOBIDX], eax
    mov  eax, [chatCount]
    mov  [rsp+NP_CHATCOUNT], eax
    mov  eax, [chatHold]
    mov  [rsp+NP_CHATHOLD], eax
    mov  eax, [chatLen]
    mov  [rsp+NP_CHATLEN], eax
    mov  eax, [chatOpen]
    mov  [rsp+NP_CHATOPEN], eax
    mov  eax, [chatPrev]
    mov  [rsp+NP_CHATPREV], eax
    mov  eax, [selSlot]
    mov  [rsp+NP_SELSLOT], eax
    mov  eax, [selBlock]
    mov  [rsp+NP_SELBLOCK], eax
    ; ---- counters, ticks, RNG, weather, timers
    mov  eax, [mobHits]
    mov  [rsp+NP_MOBHITS], eax
    mov  eax, [mobKilled]
    mov  [rsp+NP_MOBKILLED], eax
    mov  eax, [mobHurt]
    mov  [rsp+NP_MOBHURT], eax
    mov  eax, [sfxPlays]
    mov  [rsp+NP_SFXPLAYS], eax
    mov  eax, [mobStepUps]
    mov  [rsp+NP_MOBSTEPUPS], eax
    mov  eax, [mobDetours]
    mov  [rsp+NP_MOBDETOURS], eax
    mov  eax, [mobGroans]
    mov  [rsp+NP_MOBGROANS], eax
    mov  eax, [zombieTicks]
    mov  [rsp+NP_ZOMBIETICKS], eax
    mov  eax, [randSeed]
    mov  [rsp+NP_RANDSEED], eax
    mov  eax, [sheepRandSeed]
    mov  [rsp+NP_SHEEPRAND], eax
    mov  eax, [savedRand]
    mov  [rsp+NP_SAVEDRAND], eax
    mov  eax, [chickenRandSeed]
    mov  [rsp+NP_CHICKENRAND], eax
    mov  eax, [nightRng]
    mov  [rsp+NP_NIGHTRNG], eax
    mov  eax, [nightT]
    mov  [rsp+NP_NIGHTT], eax
    mov  eax, [dayFactor]
    mov  [rsp+NP_DAYFACTOR], eax
    mov  eax, [creeperSpawnSeq]
    mov  [rsp+NP_SPAWNSEQ], eax
    mov  eax, [burnT]
    mov  [rsp+NP_BURNT], eax
    mov  eax, [itemPicked]
    mov  [rsp+NP_ITEMPICKED], eax
    mov  eax, [itemSpawned]
    mov  [rsp+NP_ITEMSPAWNED], eax
    mov  eax, [dayTime]
    mov  [rsp+NP_DAYTIME], eax
    mov  eax, [weatherForce]
    mov  [rsp+NP_WEATHERFORCE], eax
    mov  eax, [rainOn]
    mov  [rsp+NP_RAINON], eax
    mov  eax, [rainT]
    mov  [rsp+NP_RAINT], eax
    mov  eax, [rainFade]
    mov  [rsp+NP_RAINFADE], eax
    mov  eax, [lightning]
    mov  [rsp+NP_LIGHTNING], eax
    mov  eax, [rainFreeze]
    mov  [rsp+NP_RAINFREEZE], eax
    mov  eax, [snowOn]
    mov  [rsp+NP_SNOWON], eax
    mov  eax, [snowT]
    mov  [rsp+NP_SNOWT], eax
    mov  eax, [snowFade]
    mov  [rsp+NP_SNOWFADE], eax
    mov  eax, [biteCd]
    mov  [rsp+NP_BITECD], eax
    mov  eax, [groanCd]
    mov  [rsp+NP_GROANCD], eax
    mov  eax, [herdMoved]
    mov  [rsp+NP_HERDMOVED], eax
    mov  eax, [pigMoved]
    mov  [rsp+NP_PIGMOVED], eax
    mov  eax, [scriptMode]
    mov  [rsp+NP_SCRIPTMODE], eax
    mov  eax, [muted]
    mov  [rsp+NP_MUTED], eax
    mov  eax, [appleRng]
    mov  [rsp+NP_APPLERNG], eax
    mov  eax, [chickenSpawnT]
    mov  [rsp+NP_CHICKSPAWNT], eax
    mov  eax, [chickenSpawnSeed]
    mov  [rsp+NP_CHICKSPAWNSEED], eax
    ; ---- pig scalars
    mov  eax, [pigX]
    mov  [rsp+NP_PIG_BASE+0], eax
    mov  eax, [pigY]
    mov  [rsp+NP_PIG_BASE+4], eax
    mov  eax, [pigZ]
    mov  [rsp+NP_PIG_BASE+8], eax
    mov  eax, [pigYaw]
    mov  [rsp+NP_PIG_BASE+12], eax
    mov  eax, [pigTimer]
    mov  [rsp+NP_PIG_BASE+16], eax
    mov  eax, [pigMoving]
    mov  [rsp+NP_PIG_BASE+20], eax
    mov  eax, [pigLegPhase]
    mov  [rsp+NP_PIG_BASE+24], eax
    mov  eax, [pigType]
    mov  [rsp+NP_PIG_BASE+28], eax
    mov  eax, [pigHp]
    mov  [rsp+NP_PIG_BASE+32], eax
    mov  eax, [pigFlee]
    mov  [rsp+NP_PIG_BASE+36], eax
    mov  eax, [pigFuse]
    mov  [rsp+NP_PIG_BASE+40], eax
    mov  eax, [pigShootCd]
    mov  [rsp+NP_PIG_BASE+44], eax
    mov  eax, [pigSpeedNow]
    mov  [rsp+NP_PIG_BASE+48], eax
    mov  eax, [pigSpiderCd]
    mov  [rsp+NP_PIG_BASE+52], eax
    mov  eax, [pigSpiderLeap]
    mov  [rsp+NP_PIG_BASE+56], eax
    mov  eax, [pigSpiderBiteCd]
    mov  [rsp+NP_PIG_BASE+60], eax
    ; ---- mob arrays (14 + 3 spider arrays), arrows, items, inventory, chat, particles
    lea  rdi, [rsp+NP_MOB_BASE]
    call summon_mobs_save
    lea  rdi, [rsp+NP_NEW_BASE]
    call spider_new_save
    lea  rdi, [rsp+NP_ARROW_BASE]
    call skeleton_arrows_save
    lea  rdi, [rsp+NP_ITEM_BASE]
    call summon_items_save
    lea  rdi, [rsp+NP_INV_BASE]
    lea  rsi, [hotbar]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [hotbarCount]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [hotbarDur]
    mov  ecx, 6
    rep  movsd
    mov  eax, [selSlot]
    mov  [rdi], eax
    add  rdi, 4
    mov  eax, [selBlock]
    mov  [rdi], eax
    lea  rsi, [chatLines]
    lea  rdi, [rsp+NP_CHATLINES]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [chatBuf]
    lea  rdi, [rsp+NP_CHATBUF]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [cmdTok]
    lea  rdi, [rsp+NP_CMDTOK]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rel pArr]
    lea  rdi, [rsp+NP_PART_BASE]
    mov  ecx, 48*44
    rep  movsb
    mov  eax, [partNext]
    mov  [rsp+NP_PARTNEXT], eax
    mov  eax, [pSpd]
    mov  [rsp+NP_PSPD], eax

    ; ================= A) daylight before the 12 s threshold ================
    call spider_find_flat
    and  ebx, eax
    test eax, eax
    jz   .ncp_restore
    movss xmm0, [spiderFlatX]
    movss [pX], xmm0
    movss xmm0, [spiderFlatY]
    movss [pY], xmm0
    movss xmm0, [spiderFlatZ]
    movss [pZ], xmm0
    mov  dword [pYaw], 0
    mov  dword [mobCount], 0
    mov  dword [curMobIdx], 0
    mov  dword [dayTime], 0x3F000000       ; 0.5f: noon
    mov  dword [chickenSpawnT], 0
    mov  dword [chickenSpawnSeed], 0x5A17C0DE
    mov  eax, [randSeed]
    mov  [rsp+NP_L0], eax
    mov  eax, [sheepRandSeed]
    mov  [rsp+NP_L1], eax
    mov  eax, [chickenRandSeed]
    mov  [rsp+NP_L2], eax
    mov  eax, [nightRng]
    mov  [rsp+NP_L3], eax
    mov  eax, [nightT]
    mov  [rsp+NP_L4], eax
    movss xmm0, [ncpFiveHalf]              ; +5.5 s
    call natural_spawn_tick
    NP_EQ [chickenSpawnT], 0x40B00000      ; 5.5f exact
    NP_EQ [mobCount], 0
    movss xmm0, [ncpFiveHalf]              ; +5.5 s = 11.0 < 12.0
    call natural_spawn_tick
    NP_EQ [chickenSpawnT], 0x41300000      ; 11.0f exact
    NP_EQ [mobCount], 0

    ; ================= B) crossing 12 s spawns one type-7 chicken ============
    mov  eax, [chickenSpawnSeed]
    mov  [rsp+NP_L5], eax
    movss xmm0, [one]                      ; 11.0 + 1.0 crosses 12.0
    call natural_spawn_tick
    NP_EQ [mobCount], 1
    NP_EQ [chickenSpawnT], 0
    NP_EQ [mobType], 7
    NP_EQ [mobHp], 3
    NP_EQ [mobTimer], 0x3F000000           ; 0.5f
    NP_EQ [mobMoving], 0
    NP_EQ [mobLegPhase], 0
    NP_EQ [mobYaw], 0
    NP_EQ [mobFlee], 0
    NP_EQ [mobFuse], 0
    NP_EQ [mobShootCd], 0
    NP_EQ [mobSpiderCd], 0
    NP_EQ [mobSpiderLeap], 0
    NP_EQ [mobSpiderBiteCd], 0
    NP_EQ [mobDetour], 0
    NP_EQ [mobDetourSide], 0
    ; ---- independent seed advanced, old RNG streams untouched
    mov  eax, [chickenSpawnSeed]
    cmp  eax, [rsp+NP_L5]
    setne al
    movzx eax, al
    and  ebx, eax
    NP_EQM randSeed, rsp+NP_L0
    NP_EQM sheepRandSeed, rsp+NP_L1
    NP_EQM chickenRandSeed, rsp+NP_L2
    NP_EQM nightRng, rsp+NP_L3
    NP_EQM nightT, rsp+NP_L4
    ; ---- position: cell inside world, y in 1..SY-3, solid ground, air above
    cvttss2si eax, [mobX]
    mov  [rsp+NP_TMP0], eax                ; xi
    cvttss2si eax, [mobY]
    mov  [rsp+NP_TMP1], eax                ; yi
    cvttss2si eax, [mobZ]
    mov  [rsp+NP_TMP2], eax                ; zi
    mov  edx, [wxDim]
    sub  edx, 2
    NP_GE [rsp+NP_TMP0], 1
    NP_LE [rsp+NP_TMP0], edx
    mov  edx, [wzDim]
    sub  edx, 2
    NP_GE [rsp+NP_TMP2], 1
    NP_LE [rsp+NP_TMP2], edx
    mov  edx, [syDim]
    sub  edx, 3
    NP_GE [rsp+NP_TMP1], 1
    NP_LE [rsp+NP_TMP1], edx
    ; ---- x/y/z stored are exactly xi+0.5, yi, zi+0.5
    cvtsi2ss xmm0, dword [rsp+NP_TMP0]
    addss xmm0, [half]
    movd eax, xmm0
    mov  [rsp+NP_TMP3], eax
    NP_EQM mobX, rsp+NP_TMP3
    cvtsi2ss xmm0, dword [rsp+NP_TMP1]
    movd eax, xmm0
    mov  [rsp+NP_TMP3], eax
    NP_EQM mobY, rsp+NP_TMP3
    cvtsi2ss xmm0, dword [rsp+NP_TMP2]
    addss xmm0, [half]
    movd eax, xmm0
    mov  [rsp+NP_TMP3], eax
    NP_EQM mobZ, rsp+NP_TMP3
    ; ---- ground block (xi, yi-1, zi) is solid standable
    mov  ecx, [rsp+NP_TMP0]
    mov  edx, [rsp+NP_TMP1]
    dec  edx
    mov  r8d, [rsp+NP_TMP2]
    call summon_solid_at
    NP_EQ eax, 1
    ; ---- both cells above the ground are air id 0 (no water/solid)
    mov  ecx, [rsp+NP_TMP0]
    mov  edx, [rsp+NP_TMP1]
    mov  r8d, [rsp+NP_TMP2]
    call world_get_block
    NP_EQ eax, 0
    mov  ecx, [rsp+NP_TMP0]
    mov  edx, [rsp+NP_TMP1]
    inc  edx
    mov  r8d, [rsp+NP_TMP2]
    call world_get_block
    NP_EQ eax, 0

    ; ================= C) four cap, fifth refused, timer clears ==============
    mov  r12d, 1
.ncp_c_loop:
    cmp  r12d, 4
    jge  .ncp_c_full
    mov  dword [chickenSpawnT], 0x41300000 ; 11.0f
    movss xmm0, [one]
    call natural_spawn_tick
    mov  edx, [mobCount]
    lea  ecx, [r12d + 1]
    cmp  edx, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [mobType]
    NP_EQ [rdx + r12*4], 7
    lea  rdx, [mobHp]
    NP_EQ [rdx + r12*4], 3
    lea  rdx, [mobTimer]
    NP_EQ [rdx + r12*4], 0x3F000000
    NP_EQ [chickenSpawnT], 0
    inc  r12d
    jmp  .ncp_c_loop
.ncp_c_full:
    NP_EQ [mobCount], 4
    xor  ecx, ecx
    xor  edx, edx
    lea  r8, [mobType]
.ncp_c_count:
    cmp  ecx, [mobCount]
    jge  .ncp_c_counted
    cmp  dword [r8 + rcx*4], 7
    jne  .ncp_c_next
    inc  edx
.ncp_c_next:
    inc  ecx
    jmp  .ncp_c_count
.ncp_c_counted:
    cmp  edx, 4
    sete al
    movzx eax, al
    and  ebx, eax
    ; ---- fifth attempt with dt=20: refused, timer 0 not 31/overflow, no draw
    mov  eax, [chickenSpawnSeed]
    mov  [rsp+NP_L5], eax
    mov  dword [chickenSpawnT], 0x41300000
    movss xmm0, [ncpDtBig]                 ; 20.0f
    call natural_spawn_tick
    NP_EQ [mobCount], 4
    NP_EQ [chickenSpawnT], 0
    NP_EQM chickenSpawnSeed, rsp+NP_L5

    ; ================= D) mobCount at mobMax-1 and mobMax refused ===========
    xor  r12d, r12d
    lea  rdx, [mobType]
.ncp_d_clear:
    mov  dword [rdx + r12*4], 0            ; no type-7 -> caps below must reject
    inc  r12d
    cmp  r12d, 16
    jl   .ncp_d_clear
    mov  dword [mobCount], 15              ; mobMax-1
    mov  dword [chickenSpawnT], 0x41300000
    mov  eax, [chickenSpawnSeed]
    mov  [rsp+NP_L5], eax
    movss xmm0, [one]
    call natural_spawn_tick
    NP_EQ [mobCount], 15
    NP_EQ [chickenSpawnT], 0
    NP_EQM chickenSpawnSeed, rsp+NP_L5
    mov  dword [mobCount], 16              ; mobMax
    mov  dword [chickenSpawnT], 0x41300000
    mov  eax, [chickenSpawnSeed]
    mov  [rsp+NP_L5], eax
    movss xmm0, [one]
    call natural_spawn_tick
    NP_EQ [mobCount], 16
    NP_EQ [chickenSpawnT], 0
    NP_EQM chickenSpawnSeed, rsp+NP_L5

    ; ================= E) night windows refuse and clear the timer ===========
    mov  dword [mobCount], 0
    mov  dword [chickenSpawnT], 0x41300000
    mov  dword [dayTime], 0x3F4CCCCD        ; 0.8f
    mov  eax, [chickenSpawnSeed]
    mov  [rsp+NP_L5], eax
    movss xmm0, [ncpDtBig]
    call natural_spawn_tick
    NP_EQ [mobCount], 0
    NP_EQ [chickenSpawnT], 0
    NP_EQM chickenSpawnSeed, rsp+NP_L5
    mov  dword [chickenSpawnT], 0x41300000
    mov  dword [dayTime], 0x3DCCCCCD        ; 0.1f
    movss xmm0, [ncpDtBig]
    call natural_spawn_tick
    NP_EQ [mobCount], 0
    NP_EQ [chickenSpawnT], 0
    NP_EQM chickenSpawnSeed, rsp+NP_L5

    ; ================= F) independent seed advances, old streams stay =======
    mov  dword [dayTime], 0x3F000000
    mov  dword [mobCount], 0
    mov  dword [chickenSpawnSeed], 0x13572468
    mov  eax, [chickenSpawnSeed]
    mov  [rsp+NP_L5], eax
    mov  dword [chickenSpawnT], 0x41300000
    movss xmm0, [one]
    call natural_spawn_tick
    NP_EQ [mobCount], 1
    NP_EQ [chickenSpawnT], 0
    NP_EQ [mobType], 7
    mov  eax, [chickenSpawnSeed]
    cmp  eax, [rsp+NP_L5]
    setne al
    movzx eax, al
    and  ebx, eax
    NP_EQM randSeed, rsp+NP_L0
    NP_EQM sheepRandSeed, rsp+NP_L1
    NP_EQM chickenRandSeed, rsp+NP_L2
    NP_EQM nightRng, rsp+NP_L3
    NP_EQM nightT, rsp+NP_L4
    NP_EQM savedRand, rsp+NP_SAVEDRAND
    NP_EQM creeperSpawnSeq, rsp+NP_SPAWNSEQ

    ; ================= single unified restore tail ==========================
.ncp_restore:
    lea  rsi, [rsp+NP_MOB_BASE]
    call summon_mobs_restore
    lea  rsi, [rsp+NP_NEW_BASE]
    call spider_new_restore
    lea  rsi, [rsp+NP_ARROW_BASE]
    call skeleton_arrows_restore
    lea  rsi, [rsp+NP_ITEM_BASE]
    call summon_items_restore
    lea  rsi, [rsp+NP_INV_BASE]
    lea  rdi, [hotbar]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [rsp+NP_INV_BASE+24]
    lea  rdi, [hotbarCount]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [rsp+NP_INV_BASE+48]
    lea  rdi, [hotbarDur]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [rsp+NP_CHATLINES]
    lea  rdi, [chatLines]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [rsp+NP_CHATBUF]
    lea  rdi, [chatBuf]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [rsp+NP_CMDTOK]
    lea  rdi, [cmdTok]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rsp+NP_PART_BASE]
    lea  rdi, [rel pArr]
    mov  ecx, 48*44
    rep  movsb
    mov  eax, [rsp+NP_PARTNEXT]
    mov  [partNext], eax
    mov  eax, [rsp+NP_PSPD]
    mov  [pSpd], eax
    ; ---- misc / chat / selection
    mov  eax, [rsp+NP_MOBCOUNT]
    mov  [mobCount], eax
    mov  eax, [rsp+NP_CURMOBIDX]
    mov  [curMobIdx], eax
    mov  eax, [rsp+NP_CHATCOUNT]
    mov  [chatCount], eax
    mov  eax, [rsp+NP_CHATHOLD]
    mov  [chatHold], eax
    mov  eax, [rsp+NP_CHATLEN]
    mov  [chatLen], eax
    mov  eax, [rsp+NP_CHATOPEN]
    mov  [chatOpen], eax
    mov  eax, [rsp+NP_CHATPREV]
    mov  [chatPrev], eax
    mov  eax, [rsp+NP_SELSLOT]
    mov  [selSlot], eax
    mov  eax, [rsp+NP_SELBLOCK]
    mov  [selBlock], eax
    ; ---- counters / timers / RNG / weather / new state
    mov  eax, [rsp+NP_MOBHITS]
    mov  [mobHits], eax
    mov  eax, [rsp+NP_MOBKILLED]
    mov  [mobKilled], eax
    mov  eax, [rsp+NP_MOBHURT]
    mov  [mobHurt], eax
    mov  eax, [rsp+NP_SFXPLAYS]
    mov  [sfxPlays], eax
    mov  eax, [rsp+NP_MOBSTEPUPS]
    mov  [mobStepUps], eax
    mov  eax, [rsp+NP_MOBDETOURS]
    mov  [mobDetours], eax
    mov  eax, [rsp+NP_MOBGROANS]
    mov  [mobGroans], eax
    mov  eax, [rsp+NP_ZOMBIETICKS]
    mov  [zombieTicks], eax
    mov  eax, [rsp+NP_RANDSEED]
    mov  [randSeed], eax
    mov  eax, [rsp+NP_SHEEPRAND]
    mov  [sheepRandSeed], eax
    mov  eax, [rsp+NP_SAVEDRAND]
    mov  [savedRand], eax
    mov  eax, [rsp+NP_CHICKENRAND]
    mov  [chickenRandSeed], eax
    mov  eax, [rsp+NP_NIGHTRNG]
    mov  [nightRng], eax
    mov  eax, [rsp+NP_NIGHTT]
    mov  [nightT], eax
    mov  eax, [rsp+NP_DAYFACTOR]
    mov  [dayFactor], eax
    mov  eax, [rsp+NP_SPAWNSEQ]
    mov  [creeperSpawnSeq], eax
    mov  eax, [rsp+NP_BURNT]
    mov  [burnT], eax
    mov  eax, [rsp+NP_ITEMPICKED]
    mov  [itemPicked], eax
    mov  eax, [rsp+NP_ITEMSPAWNED]
    mov  [itemSpawned], eax
    mov  eax, [rsp+NP_DAYTIME]
    mov  [dayTime], eax
    mov  eax, [rsp+NP_WEATHERFORCE]
    mov  [weatherForce], eax
    mov  eax, [rsp+NP_RAINON]
    mov  [rainOn], eax
    mov  eax, [rsp+NP_RAINT]
    mov  [rainT], eax
    mov  eax, [rsp+NP_RAINFADE]
    mov  [rainFade], eax
    mov  eax, [rsp+NP_LIGHTNING]
    mov  [lightning], eax
    mov  eax, [rsp+NP_RAINFREEZE]
    mov  [rainFreeze], eax
    mov  eax, [rsp+NP_SNOWON]
    mov  [snowOn], eax
    mov  eax, [rsp+NP_SNOWT]
    mov  [snowT], eax
    mov  eax, [rsp+NP_SNOWFADE]
    mov  [snowFade], eax
    mov  eax, [rsp+NP_BITECD]
    mov  [biteCd], eax
    mov  eax, [rsp+NP_GROANCD]
    mov  [groanCd], eax
    mov  eax, [rsp+NP_HERDMOVED]
    mov  [herdMoved], eax
    mov  eax, [rsp+NP_PIGMOVED]
    mov  [pigMoved], eax
    mov  eax, [rsp+NP_SCRIPTMODE]
    mov  [scriptMode], eax
    mov  eax, [rsp+NP_MUTED]
    mov  [muted], eax
    mov  eax, [rsp+NP_APPLERNG]
    mov  [appleRng], eax
    mov  eax, [rsp+NP_CHICKSPAWNT]
    mov  [chickenSpawnT], eax
    mov  eax, [rsp+NP_CHICKSPAWNSEED]
    mov  [chickenSpawnSeed], eax
    ; ---- pig scalars
    mov  eax, [rsp+NP_PIG_BASE+0]
    mov  [pigX], eax
    mov  eax, [rsp+NP_PIG_BASE+4]
    mov  [pigY], eax
    mov  eax, [rsp+NP_PIG_BASE+8]
    mov  [pigZ], eax
    mov  eax, [rsp+NP_PIG_BASE+12]
    mov  [pigYaw], eax
    mov  eax, [rsp+NP_PIG_BASE+16]
    mov  [pigTimer], eax
    mov  eax, [rsp+NP_PIG_BASE+20]
    mov  [pigMoving], eax
    mov  eax, [rsp+NP_PIG_BASE+24]
    mov  [pigLegPhase], eax
    mov  eax, [rsp+NP_PIG_BASE+28]
    mov  [pigType], eax
    mov  eax, [rsp+NP_PIG_BASE+32]
    mov  [pigHp], eax
    mov  eax, [rsp+NP_PIG_BASE+36]
    mov  [pigFlee], eax
    mov  eax, [rsp+NP_PIG_BASE+40]
    mov  [pigFuse], eax
    mov  eax, [rsp+NP_PIG_BASE+44]
    mov  [pigShootCd], eax
    mov  eax, [rsp+NP_PIG_BASE+48]
    mov  [pigSpeedNow], eax
    mov  eax, [rsp+NP_PIG_BASE+52]
    mov  [pigSpiderCd], eax
    mov  eax, [rsp+NP_PIG_BASE+56]
    mov  [pigSpiderLeap], eax
    mov  eax, [rsp+NP_PIG_BASE+60]
    mov  [pigSpiderBiteCd], eax
    ; ---- player state
    mov  eax, [rsp+NP_PX]
    mov  [pX], eax
    mov  eax, [rsp+NP_PY]
    mov  [pY], eax
    mov  eax, [rsp+NP_PZ]
    mov  [pZ], eax
    mov  eax, [rsp+NP_PYAW]
    mov  [pYaw], eax
    mov  eax, [rsp+NP_PPITCH]
    mov  [pPitch], eax
    mov  eax, [rsp+NP_PVX]
    mov  [pVX], eax
    mov  eax, [rsp+NP_PVY]
    mov  [pVY], eax
    mov  eax, [rsp+NP_PVZ]
    mov  [pVZ], eax
    mov  eax, [rsp+NP_PEYEX]
    mov  [pEyeX], eax
    mov  eax, [rsp+NP_PEYEY]
    mov  [pEyeY], eax
    mov  eax, [rsp+NP_PEYEZ]
    mov  [pEyeZ], eax
    mov  eax, [rsp+NP_PONGROUND]
    mov  [pOnGround], eax
    mov  eax, [rsp+NP_PHEALTH]
    mov  [pHealth], eax
    mov  eax, [rsp+NP_PDEATHS]
    mov  [pDeaths], eax
    mov  eax, [rsp+NP_PFALLSTART]
    mov  [pFallStart], eax
    mov  eax, [rsp+NP_INWATER]
    mov  [inWater], eax
    mov  eax, [rsp+NP_DELTAT]
    mov  [deltaT], eax
    mov  eax, [rsp+NP_GRAVITYDT]
    mov  [gravityDt], eax
    mov  eax, [rsp+NP_ARMORHP]
    mov  [armorHp], eax
    mov  eax, [rsp+NP_HURTFLASH]
    mov  [hurtFlash], eax
    mov  eax, [rsp+NP_REGENT]
    mov  [regenT], eax
    mov  eax, [rsp+NP_TOASTT]
    mov  [toastT], eax
    mov  rax, [rsp+NP_TOASTSTR]
    mov  [toastStr], rax
    ; ---- verify the restored state matches the entry snapshot
    cld
    lea  rsi, [rsp+NP_MOB_BASE]
    call summon_mobs_equal
    and  ebx, eax
    lea  rsi, [rsp+NP_NEW_BASE]
    call spider_new_equal
    and  ebx, eax
    lea  rsi, [rsp+NP_ITEM_BASE]
    call summon_items_equal
    and  ebx, eax
    lea  rsi, [rsp+NP_ARROW_BASE]
    lea  rdi, [arrowX]
    mov  ecx, 512
    repe cmpsb
    sete al
    movzx eax, al
    and  ebx, eax
    NP_MEQ hotbar, NP_INV_BASE, 24
    NP_MEQ hotbarCount, NP_INV_BASE+24, 24
    NP_MEQ hotbarDur, NP_INV_BASE+48, 24
    NP_MEQ chatLines, NP_CHATLINES, CHATMAX*CHATLEN
    NP_MEQ chatBuf, NP_CHATBUF, CHATLEN
    NP_MEQ cmdTok, NP_CMDTOK, 24
    NP_MEQ pArr, NP_PART_BASE, 48*44
    NP_EQM partNext, rsp+NP_PARTNEXT
    NP_EQM pSpd, rsp+NP_PSPD
    NP_EQM mobCount, rsp+NP_MOBCOUNT
    NP_EQM curMobIdx, rsp+NP_CURMOBIDX
    NP_EQM chatCount, rsp+NP_CHATCOUNT
    NP_EQM chatHold, rsp+NP_CHATHOLD
    NP_EQM chatLen, rsp+NP_CHATLEN
    NP_EQM chatOpen, rsp+NP_CHATOPEN
    NP_EQM chatPrev, rsp+NP_CHATPREV
    NP_EQM selSlot, rsp+NP_SELSLOT
    NP_EQM selBlock, rsp+NP_SELBLOCK
    NP_EQM mobHits, rsp+NP_MOBHITS
    NP_EQM mobKilled, rsp+NP_MOBKILLED
    NP_EQM mobHurt, rsp+NP_MOBHURT
    NP_EQM sfxPlays, rsp+NP_SFXPLAYS
    NP_EQM mobStepUps, rsp+NP_MOBSTEPUPS
    NP_EQM mobDetours, rsp+NP_MOBDETOURS
    NP_EQM mobGroans, rsp+NP_MOBGROANS
    NP_EQM zombieTicks, rsp+NP_ZOMBIETICKS
    NP_EQM randSeed, rsp+NP_RANDSEED
    NP_EQM sheepRandSeed, rsp+NP_SHEEPRAND
    NP_EQM savedRand, rsp+NP_SAVEDRAND
    NP_EQM chickenRandSeed, rsp+NP_CHICKENRAND
    NP_EQM nightRng, rsp+NP_NIGHTRNG
    NP_EQM nightT, rsp+NP_NIGHTT
    NP_EQM dayFactor, rsp+NP_DAYFACTOR
    NP_EQM creeperSpawnSeq, rsp+NP_SPAWNSEQ
    NP_EQM burnT, rsp+NP_BURNT
    NP_EQM itemPicked, rsp+NP_ITEMPICKED
    NP_EQM itemSpawned, rsp+NP_ITEMSPAWNED
    NP_EQM dayTime, rsp+NP_DAYTIME
    NP_EQM weatherForce, rsp+NP_WEATHERFORCE
    NP_EQM rainOn, rsp+NP_RAINON
    NP_EQM rainT, rsp+NP_RAINT
    NP_EQM rainFade, rsp+NP_RAINFADE
    NP_EQM lightning, rsp+NP_LIGHTNING
    NP_EQM rainFreeze, rsp+NP_RAINFREEZE
    NP_EQM snowOn, rsp+NP_SNOWON
    NP_EQM snowT, rsp+NP_SNOWT
    NP_EQM snowFade, rsp+NP_SNOWFADE
    NP_EQM biteCd, rsp+NP_BITECD
    NP_EQM groanCd, rsp+NP_GROANCD
    NP_EQM herdMoved, rsp+NP_HERDMOVED
    NP_EQM pigMoved, rsp+NP_PIGMOVED
    NP_EQM scriptMode, rsp+NP_SCRIPTMODE
    NP_EQM muted, rsp+NP_MUTED
    NP_EQM appleRng, rsp+NP_APPLERNG
    NP_EQM chickenSpawnT, rsp+NP_CHICKSPAWNT
    NP_EQM chickenSpawnSeed, rsp+NP_CHICKSPAWNSEED
    NP_EQM pigSpiderCd, rsp+NP_PIG_BASE+52
    NP_EQM pigSpiderLeap, rsp+NP_PIG_BASE+56
    NP_EQM pigSpiderBiteCd, rsp+NP_PIG_BASE+60
    NP_EQM pX, rsp+NP_PX
    NP_EQM pY, rsp+NP_PY
    NP_EQM pZ, rsp+NP_PZ
    NP_EQM pYaw, rsp+NP_PYAW
    NP_EQM pPitch, rsp+NP_PPITCH
    NP_EQM pVX, rsp+NP_PVX
    NP_EQM pVY, rsp+NP_PVY
    NP_EQM pVZ, rsp+NP_PVZ
    NP_EQM pEyeX, rsp+NP_PEYEX
    NP_EQM pEyeY, rsp+NP_PEYEY
    NP_EQM pEyeZ, rsp+NP_PEYEZ
    NP_EQM pOnGround, rsp+NP_PONGROUND
    NP_EQM pHealth, rsp+NP_PHEALTH
    NP_EQM pDeaths, rsp+NP_PDEATHS
    NP_EQM pFallStart, rsp+NP_PFALLSTART
    NP_EQM inWater, rsp+NP_INWATER
    NP_EQM deltaT, rsp+NP_DELTAT
    NP_EQM gravityDt, rsp+NP_GRAVITYDT
    NP_EQM armorHp, rsp+NP_ARMORHP
    NP_EQM hurtFlash, rsp+NP_HURTFLASH
    NP_EQM regenT, rsp+NP_REGENT
    NP_EQM toastT, rsp+NP_TOASTT
    mov  rax, [toastStr]
    cmp  rax, [rsp+NP_TOASTSTR]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  [natChickProof], ebx
    add  rsp, NP_FRAME
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; hotkeys_probe - M138: number keys 1..6 select hotbar slots 0..5.
;   Playtest frame 20 only. Isolated: only selection and bag arrays are
;   touched; selection + hotbar/hotbarCount/hotbarDur[6] are snapshotted at
;   entry and restored unconditionally at the single exit. hotkeysProof is
;   0 at entry and becomes 1 only when every assertion below passes.
;     A. direct select_hotbar_slot(i) for i=0..5 with a sentinel selection
;        first: EAX=1, selSlot=i, selBlock=hotbar[i] (six distinct ids 1..6).
;     B. real key mapping hotbar_key_down(VK 0x31+i): EAX=1, selSlot=i,
;        selBlock=id; invalid keys 0x30/0x37 return 0 and change nothing.
;     C. emptied slot 2 (id/count/dur cleared): helper and key '3' still
;        select slot 2 with EAX=1, selSlot=2 and selBlock=0 (refresh).
;     D. illegal slots -1/6/7: EAX=0, selSlot/selBlock unchanged.
;     E. repeating key '2' is idempotent; bag ids/counts/dur still match the
;        controlled layout.
;   Frame 136 B (entry rsp%16==8 -> aligned before calls); [rsp..31] stays
;   free as Win64 home space; only volatile registers are used.
; ---------------------------------------------------------------------------
hotkeys_probe:
    sub  rsp, 136
    mov  dword [hotkeysProof], 0
    ; ---- snapshot selection (32..39) and bag ids/counts/dur (40..111)
    mov  eax, [selSlot]
    mov  [rsp+32], eax
    mov  eax, [selBlock]
    mov  [rsp+36], eax
    lea  r8, [hotbar]
    lea  r9, [hotbarCount]
    lea  r10, [hotbarDur]
    xor  ecx, ecx
.hkp_snap:
    mov  eax, [r8 + rcx*4]
    mov  [rsp + 40 + rcx*4], eax
    mov  eax, [r9 + rcx*4]
    mov  [rsp + 64 + rcx*4], eax
    mov  eax, [r10 + rcx*4]
    mov  [rsp + 88 + rcx*4], eax
    inc  ecx
    cmp  ecx, 6
    jl   .hkp_snap
    ; ---- controlled layout: six distinct ids 1..6, counts 10..15, dur 0
    xor  ecx, ecx
.hkp_layout:
    lea  eax, [rcx + 1]
    mov  [r8 + rcx*4], eax
    lea  edx, [rcx + 10]
    mov  [r9 + rcx*4], edx
    mov  dword [r10 + rcx*4], 0
    inc  ecx
    cmp  ecx, 6
    jl   .hkp_layout

    ; ---- A: direct helper, every slot 0..5. The sentinel selSlot is never
    ;         equal to i, so slot 0 cannot pass by accident; selBlock starts
    ;         at 0 while every expected id is 1..6.
    mov  dword [rsp+112], 0
.hkp_direct:
    mov  ecx, [rsp+112]
    lea  eax, [rcx + 1]
    cmp  eax, 6
    jb   .hkp_direct_s
    xor  eax, eax
.hkp_direct_s:
    mov  [selSlot], eax
    mov  dword [selBlock], 0
    mov  ecx, [rsp+112]
    call select_hotbar_slot
    cmp  eax, 1
    jne  .hkp_done
    mov  ecx, [rsp+112]
    cmp  [selSlot], ecx
    jne  .hkp_done
    lea  eax, [rcx + 1]
    cmp  [selBlock], eax
    jne  .hkp_done
    inc  dword [rsp+112]
    cmp  dword [rsp+112], 6
    jl   .hkp_direct

    ; ---- B: key mapping path the real GetAsyncKeyState loop calls:
    ;         VK 0x31..0x36 ('1'..'6') -> slot 0..5.
    mov  dword [rsp+112], 0
.hkp_keys:
    mov  ecx, [rsp+112]
    lea  eax, [rcx + 1]
    cmp  eax, 6
    jb   .hkp_keys_s
    xor  eax, eax
.hkp_keys_s:
    mov  [selSlot], eax
    mov  dword [selBlock], 0
    mov  ecx, [rsp+112]
    add  ecx, 0x31
    call hotbar_key_down
    cmp  eax, 1
    jne  .hkp_done
    mov  ecx, [rsp+112]
    cmp  [selSlot], ecx
    jne  .hkp_done
    lea  eax, [rcx + 1]
    cmp  [selBlock], eax
    jne  .hkp_done
    inc  dword [rsp+112]
    cmp  dword [rsp+112], 6
    jl   .hkp_keys
    ; ---- non-hotbar keys are ignored: fix a sentinel selection first
    mov  dword [selSlot], 4
    mov  dword [selBlock], 5
    mov  ecx, 0x30                  ; '0'
    call hotbar_key_down
    test eax, eax
    jnz  .hkp_done
    cmp  dword [selSlot], 4
    jne  .hkp_done
    cmp  dword [selBlock], 5
    jne  .hkp_done
    mov  ecx, 0x37                  ; '7'
    call hotbar_key_down
    test eax, eax
    jnz  .hkp_done
    cmp  dword [selSlot], 4
    jne  .hkp_done
    cmp  dword [selBlock], 5
    jne  .hkp_done

    ; ---- C: emptied slot 2 (id/count/dur zero) is still selectable and
    ;         refresh_selection clears a previously non-zero selBlock.
    mov  dword [hotbar + 8], 0
    mov  dword [hotbarCount + 8], 0
    mov  dword [hotbarDur + 8], 0
    mov  dword [selSlot], 0
    mov  dword [selBlock], 1
    mov  ecx, 2
    call select_hotbar_slot
    cmp  eax, 1
    jne  .hkp_done
    cmp  dword [selSlot], 2
    jne  .hkp_done
    cmp  dword [selBlock], 0
    jne  .hkp_done
    ; ---- same empty slot through key '3' (VK 0x33)
    mov  dword [selSlot], 0
    mov  dword [selBlock], 1
    mov  ecx, 0x33
    call hotbar_key_down
    cmp  eax, 1
    jne  .hkp_done
    cmp  dword [selSlot], 2
    jne  .hkp_done
    cmp  dword [selBlock], 0
    jne  .hkp_done

    ; ---- D: illegal slot numbers return 0 and change nothing
    mov  dword [selSlot], 4
    mov  dword [selBlock], 5
    mov  ecx, -1
    call select_hotbar_slot
    test eax, eax
    jnz  .hkp_done
    cmp  dword [selSlot], 4
    jne  .hkp_done
    cmp  dword [selBlock], 5
    jne  .hkp_done
    mov  ecx, 6
    call select_hotbar_slot
    test eax, eax
    jnz  .hkp_done
    cmp  dword [selSlot], 4
    jne  .hkp_done
    cmp  dword [selBlock], 5
    jne  .hkp_done
    mov  ecx, 7
    call select_hotbar_slot
    test eax, eax
    jnz  .hkp_done
    cmp  dword [selSlot], 4
    jne  .hkp_done
    cmp  dword [selBlock], 5
    jne  .hkp_done

    ; ---- E: repeating the same key is idempotent (held key)
    mov  ecx, 0x32                  ; '2' -> slot 1, id 2
    call hotbar_key_down
    cmp  eax, 1
    jne  .hkp_done
    cmp  dword [selSlot], 1
    jne  .hkp_done
    cmp  dword [selBlock], 2
    jne  .hkp_done
    mov  ecx, 0x32
    call hotbar_key_down
    cmp  eax, 1
    jne  .hkp_done
    cmp  dword [selSlot], 1
    jne  .hkp_done
    cmp  dword [selBlock], 2
    jne  .hkp_done

    ; ---- helpers only moved the selection: controlled bag still intact
    ;      (slot 2 intentionally empty, every other slot id/count/dur same)
    lea  r8, [hotbar]
    lea  r9, [hotbarCount]
    lea  r10, [hotbarDur]
    xor  ecx, ecx
.hkp_bagchk:
    xor  eax, eax
    cmp  ecx, 2
    je   .hkp_bag_id
    lea  eax, [rcx + 1]
.hkp_bag_id:
    cmp  [r8 + rcx*4], eax
    jne  .hkp_done
    xor  eax, eax
    cmp  ecx, 2
    je   .hkp_bag_cnt
    lea  eax, [rcx + 10]
.hkp_bag_cnt:
    cmp  [r9 + rcx*4], eax
    jne  .hkp_done
    cmp  dword [r10 + rcx*4], 0
    jne  .hkp_done
    inc  ecx
    cmp  ecx, 6
    jl   .hkp_bagchk
    ; ---- every assertion passed
    mov  dword [hotkeysProof], 1
.hkp_done:
    ; ---- single unified restore tail: selection + bag ids/counts/dur
    mov  eax, [rsp+32]
    mov  [selSlot], eax
    mov  eax, [rsp+36]
    mov  [selBlock], eax
    lea  r8, [hotbar]
    lea  r9, [hotbarCount]
    lea  r10, [hotbarDur]
    xor  ecx, ecx
.hkp_restore:
    mov  eax, [rsp + 40 + rcx*4]
    mov  [r8 + rcx*4], eax
    mov  eax, [rsp + 64 + rcx*4]
    mov  [r9 + rcx*4], eax
    mov  eax, [rsp + 88 + rcx*4]
    mov  [r10 + rcx*4], eax
    inc  ecx
    cmp  ecx, 6
    jl   .hkp_restore
    add  rsp, 136
    ret

; ---------------------------------------------------------------------------
; dropstack_probe - M139: Shift+Q whole-stack drop through drop_stack_selected.
;   Playtest frame 20 only, right after hotkeys_probe. Isolated: snapshots
;   selection, bag (ids/counts/dur x6), all 8 item-pool arrays x16, item
;   counters, RNG, player pose/health, invHit, particle pool and HUD/sfx/chat
;   counters at entry; one unified restore tail puts every snapshot back
;   unconditionally. dropStackProof stays 0 unless every assertion below
;   passes (fail-fast AND into r15d).
;     A. pool cleared, selSlot=0 id=10 count=3: drop_stack_selected -> EAX=3,
;        itemSpawned=3, slots 0..2 are type-10 drops with delay 40, exact
;        forward drop position, itemVY/Rot/Life defaults; bag cleared and
;        refresh_selection left selBlock=0.
;     B. pool has only slots 7 and 12 free (other 14 hold id 3), selSlot=1
;        id=10 count=5 dur=3: EAX=2, only those two slots become id-10 drops
;        with delay 40 (other 14 untouched), itemSpawned=2, stock left 3,
;        hotbar[1]=10/dur=3, selSlot=1 and selBlock=10; then clearing the pool
;        and calling again yields EAX=3, empties the slot, selBlock=0.
;     C. empty pool + no drops for invalid selections: empty slot (id 0),
;        valid id with count 0, id 0 with count 2, invalid selSlot=6, invalid
;        id 23+1 -> EAX=0, no pool/itemSpawned change, bag/selection untouched.
;     D. ordinary drop_selected still drops exactly one item (count 3 -> 2,
;        one drop).
;     E. q_drop_dispatch (the real Shift branch, raw VK_SHIFT result):
;        ECX=1 (low bit only) -> single drop, ECX=0x8000 -> whole stack.
;        Strict AND into dropStackProof at the tail.
;   Frame 2832 B (entry rsp%16==8, five pushes -> aligned; 2832 % 16 == 0);
;   [rsp..31] stays free as Win64 home space. Callee-saved rbx/r12..r15 are
;   saved; only volatile registers are passed across the real calls.
; ---------------------------------------------------------------------------
%define DROP_DELAY_TICKS 40
%define DSP_SELSLOT    32
%define DSP_SELBLOCK   36
%define DSP_HOTBAR     40
%define DSP_HOTCOUNT   64
%define DSP_HOTDUR     88
%define DSP_ITEMPICK   112
%define DSP_ITEMSPAWN  116
%define DSP_RANDSEED   120
%define DSP_INVHIT     124
%define DSP_PX         128
%define DSP_PY         132
%define DSP_PZ         136
%define DSP_PYAW       140
%define DSP_PPITCH     144
%define DSP_PHEALTH    148
%define DSP_SFX        152
%define DSP_TOASTT     156
%define DSP_TOASTSTR   160
%define DSP_CHATCOUNT  168
%define DSP_PARTNEXT   172
%define DSP_PSPD       176
%define DSP_ITEMS      180
%define DSP_PARR       692
%define DSP_EX         2804
%define DSP_EY         2808
%define DSP_EZ         2812
%define DSP_FRAME      2832

dropstack_probe:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub  rsp, DSP_FRAME
    mov  dword [dropStackProof], 0
    mov  r15d, 1
    ; ---- snapshot selection + bag + counters + player/RNG/HUD/particles
    mov  eax, [selSlot]
    mov  [rsp+DSP_SELSLOT], eax
    mov  eax, [selBlock]
    mov  [rsp+DSP_SELBLOCK], eax
    lea  r8, [hotbar]
    lea  r9, [hotbarCount]
    lea  r10, [hotbarDur]
    xor  ecx, ecx
.dsp_snap_bag:
    mov  eax, [r8 + rcx*4]
    mov  [rsp + DSP_HOTBAR + rcx*4], eax
    mov  eax, [r9 + rcx*4]
    mov  [rsp + DSP_HOTCOUNT + rcx*4], eax
    mov  eax, [r10 + rcx*4]
    mov  [rsp + DSP_HOTDUR + rcx*4], eax
    inc  ecx
    cmp  ecx, 6
    jl   .dsp_snap_bag
    mov  eax, [itemPicked]
    mov  [rsp+DSP_ITEMPICK], eax
    mov  eax, [itemSpawned]
    mov  [rsp+DSP_ITEMSPAWN], eax
    mov  eax, [randSeed]
    mov  [rsp+DSP_RANDSEED], eax
    mov  eax, [invHit]
    mov  [rsp+DSP_INVHIT], eax
    mov  eax, [pX]
    mov  [rsp+DSP_PX], eax
    mov  eax, [pY]
    mov  [rsp+DSP_PY], eax
    mov  eax, [pZ]
    mov  [rsp+DSP_PZ], eax
    mov  eax, [pYaw]
    mov  [rsp+DSP_PYAW], eax
    mov  eax, [pPitch]
    mov  [rsp+DSP_PPITCH], eax
    mov  eax, [pHealth]
    mov  [rsp+DSP_PHEALTH], eax
    mov  eax, [sfxPlays]
    mov  [rsp+DSP_SFX], eax
    mov  eax, [toastT]
    mov  [rsp+DSP_TOASTT], eax
    mov  rax, [toastStr]
    mov  [rsp+DSP_TOASTSTR], rax
    mov  eax, [chatCount]
    mov  [rsp+DSP_CHATCOUNT], eax
    mov  eax, [partNext]
    mov  [rsp+DSP_PARTNEXT], eax
    mov  eax, [pSpd]
    mov  [rsp+DSP_PSPD], eax
    ; ---- snapshot all 8 item arrays x16
    lea  r8,  [itemT]
    lea  r9,  [itemX]
    lea  r10, [itemY]
    lea  r11, [itemZ]
    lea  rsi, [itemVY]
    lea  rdi, [itemRot]
    lea  rbx, [itemLife]
    lea  rdx, [itemDelay]
    xor  r12d, r12d
.dsp_snap_items:
    mov  eax, [r8 + r12*4]
    mov  [rsp + DSP_ITEMS + 0 + r12*4], eax
    mov  eax, [r9 + r12*4]
    mov  [rsp + DSP_ITEMS + 64 + r12*4], eax
    mov  eax, [r10 + r12*4]
    mov  [rsp + DSP_ITEMS + 128 + r12*4], eax
    mov  eax, [r11 + r12*4]
    mov  [rsp + DSP_ITEMS + 192 + r12*4], eax
    mov  eax, [rsi + r12*4]
    mov  [rsp + DSP_ITEMS + 256 + r12*4], eax
    mov  eax, [rdi + r12*4]
    mov  [rsp + DSP_ITEMS + 320 + r12*4], eax
    mov  eax, [rbx + r12*4]
    mov  [rsp + DSP_ITEMS + 384 + r12*4], eax
    mov  eax, [rdx + r12*4]
    mov  [rsp + DSP_ITEMS + 448 + r12*4], eax
    inc  r12d
    cmp  r12d, 16
    jl   .dsp_snap_items
    ; ---- snapshot the particle pool (48 * 44 B)
    lea  rsi, [pArr]
    lea  rdi, [rsp + DSP_PARR]
    mov  ecx, 2112
    rep  movsb
    ; ---- expected drop point, the exact forward/clamp arithmetic of drop_selected
    movss xmm0, [pYaw]
    call sinf
    xorps xmm1, xmm1
    subss xmm1, xmm0
    mulss xmm1, [dropFwd]
    addss xmm1, [pX]
    maxss xmm1, [half]
    minss xmm1, [dropMaxX]
    movss [rsp+DSP_EX], xmm1
    movss xmm0, [pYaw]
    call cosf
    xorps xmm1, xmm1
    subss xmm1, xmm0
    mulss xmm1, [dropFwd]
    addss xmm1, [pZ]
    maxss xmm1, [half]
    minss xmm1, [dropMaxZ]
    movss [rsp+DSP_EZ], xmm1
    movss xmm0, [rsp+DSP_EX]
    movss xmm1, [pY]
    addss xmm1, [dropUp]
    maxss xmm1, [half]
    minss xmm1, [dropMaxY]
    movss [rsp+DSP_EY], xmm1

    ; ================= A: empty pool, slot 0 id10 count3 -> 3 drops ========
    lea  r8, [hotbar]
    lea  r9, [hotbarCount]
    lea  r10, [hotbarDur]
    xor  r12d, r12d
.dsp_a_bag:
    mov  dword [r8 + r12*4], 0
    mov  dword [r9 + r12*4], 0
    mov  dword [r10 + r12*4], 0
    inc  r12d
    cmp  r12d, 6
    jl   .dsp_a_bag
    mov  dword [hotbar+0], 10
    mov  dword [hotbarCount+0], 3
    mov  dword [hotbarDur+0], 0
    mov  dword [selSlot], 0
    mov  dword [selBlock], 10
    mov  dword [itemPicked], 0
    mov  dword [itemSpawned], 0
    lea  r8,  [itemT]
    lea  r9,  [itemX]
    lea  r10, [itemY]
    lea  r11, [itemZ]
    lea  rsi, [itemVY]
    lea  rdi, [itemRot]
    lea  rbx, [itemLife]
    lea  rdx, [itemDelay]
    xor  r12d, r12d
.dsp_a_clear:
    mov  dword [r8 + r12*4], 0
    mov  dword [r9 + r12*4], 0
    mov  dword [r10 + r12*4], 0
    mov  dword [r11 + r12*4], 0
    mov  dword [rsi + r12*4], 0
    mov  dword [rdi + r12*4], 0
    mov  dword [rbx + r12*4], 0
    mov  dword [rdx + r12*4], 0
    inc  r12d
    cmp  r12d, 16
    jl   .dsp_a_clear
    call drop_stack_selected
    cmp  eax, 3
    jne  .dsp_fail
    cmp  dword [hotbar+0], 0
    jne  .dsp_fail
    cmp  dword [hotbarCount+0], 0
    jne  .dsp_fail
    cmp  dword [hotbarDur+0], 0
    jne  .dsp_fail
    cmp  dword [selSlot], 0
    jne  .dsp_fail
    cmp  dword [selBlock], 0
    jne  .dsp_fail
    cmp  dword [itemSpawned], 3
    jne  .dsp_fail
    cmp  dword [itemPicked], 0
    jne  .dsp_fail
    xor  r12d, r12d
.dsp_a_chk:
    lea  rax, [itemT]
    cmp  dword [rax + r12*4], 10
    jne  .dsp_fail
    lea  rax, [itemDelay]
    cmp  dword [rax + r12*4], DROP_DELAY_TICKS
    jne  .dsp_fail
    lea  rax, [itemX]
    mov  eax, [rax + r12*4]
    cmp  eax, [rsp+DSP_EX]
    jne  .dsp_fail
    lea  rax, [itemY]
    mov  eax, [rax + r12*4]
    cmp  eax, [rsp+DSP_EY]
    jne  .dsp_fail
    lea  rax, [itemZ]
    mov  eax, [rax + r12*4]
    cmp  eax, [rsp+DSP_EZ]
    jne  .dsp_fail
    lea  rax, [itemVY]
    cmp  dword [rax + r12*4], 0x40000000
    jne  .dsp_fail
    lea  rax, [itemRot]
    cmp  dword [rax + r12*4], 0
    jne  .dsp_fail
    lea  rax, [itemLife]
    cmp  dword [rax + r12*4], 0x437A0000
    jne  .dsp_fail
    inc  r12d
    cmp  r12d, 3
    jl   .dsp_a_chk
    mov  r12d, 3
.dsp_a_empty:
    lea  rax, [itemT]
    cmp  dword [rax + r12*4], 0
    jne  .dsp_fail
    inc  r12d
    cmp  r12d, 16
    jl   .dsp_a_empty

    ; ================= B: only pool slots 7 and 12 free, slot 1 count5 ====
    lea  r8, [hotbar]
    lea  r9, [hotbarCount]
    lea  r10, [hotbarDur]
    xor  r12d, r12d
.dsp_b_bag:
    mov  dword [r8 + r12*4], 0
    mov  dword [r9 + r12*4], 0
    mov  dword [r10 + r12*4], 0
    inc  r12d
    cmp  r12d, 6
    jl   .dsp_b_bag
    mov  dword [hotbar+4], 10
    mov  dword [hotbarCount+4], 5
    mov  dword [hotbarDur+4], 3
    mov  dword [selSlot], 1
    mov  dword [selBlock], 10
    mov  dword [itemPicked], 0
    mov  dword [itemSpawned], 0
    lea  rax, [itemT]
    lea  rdx, [itemDelay]
    xor  r12d, r12d
.dsp_b_pool:
    mov  dword [rax + r12*4], 3
    mov  dword [rdx + r12*4], 0x11223344
    inc  r12d
    cmp  r12d, 16
    jl   .dsp_b_pool
    mov  dword [itemT+7*4], 0
    mov  dword [itemT+12*4], 0
    call drop_stack_selected
    cmp  eax, 2
    jne  .dsp_fail
    cmp  dword [hotbar+4], 10
    jne  .dsp_fail
    cmp  dword [hotbarCount+4], 3
    jne  .dsp_fail
    cmp  dword [hotbarDur+4], 3
    jne  .dsp_fail
    cmp  dword [selSlot], 1
    jne  .dsp_fail
    cmp  dword [selBlock], 10
    jne  .dsp_fail
    cmp  dword [itemSpawned], 2
    jne  .dsp_fail
    cmp  dword [itemPicked], 0
    jne  .dsp_fail
    lea  rax, [itemT]
    lea  rdx, [itemDelay]
    xor  r12d, r12d
.dsp_b_chk:
    mov  ebx, 3
    cmp  r12d, 7
    je   .dsp_b_alloc
    cmp  r12d, 12
    jne  .dsp_b_cmp
.dsp_b_alloc:
    mov  ebx, 10
.dsp_b_cmp:
    cmp  dword [rax + r12*4], ebx
    jne  .dsp_fail
    cmp  r12d, 7
    je   .dsp_b_newdel
    cmp  r12d, 12
    jne  .dsp_b_olddel
.dsp_b_newdel:
    cmp  dword [rdx + r12*4], DROP_DELAY_TICKS
    jne  .dsp_fail
    jmp  .dsp_b_next
.dsp_b_olddel:
    cmp  dword [rdx + r12*4], 0x11223344
    jne  .dsp_fail
.dsp_b_next:
    inc  r12d
    cmp  r12d, 16
    jl   .dsp_b_chk
    ; both partial drops sit at the expected forward point
    mov  r13d, 7
    call .dsp_chk_pos
    test eax, eax
    jz   .dsp_fail
    mov  r13d, 12
    call .dsp_chk_pos
    test eax, eax
    jz   .dsp_fail
    ; ---- clear the pool again: the remaining 3 can now all be dropped
    lea  rax, [itemT]
    lea  rdx, [itemDelay]
    xor  r12d, r12d
.dsp_b_clear:
    mov  dword [rax + r12*4], 0
    mov  dword [rdx + r12*4], 0
    inc  r12d
    cmp  r12d, 16
    jl   .dsp_b_clear
    mov  dword [itemPicked], 0
    mov  dword [itemSpawned], 0
    mov  dword [selSlot], 1
    mov  dword [selBlock], 10
    call drop_stack_selected
    cmp  eax, 3
    jne  .dsp_fail
    cmp  dword [hotbar+4], 0
    jne  .dsp_fail
    cmp  dword [hotbarCount+4], 0
    jne  .dsp_fail
    cmp  dword [hotbarDur+4], 0
    jne  .dsp_fail
    cmp  dword [selSlot], 1
    jne  .dsp_fail
    cmp  dword [selBlock], 0
    jne  .dsp_fail
    cmp  dword [itemSpawned], 3
    jne  .dsp_fail
    xor  r12d, r12d
.dsp_b_cont:
    lea  rax, [itemT]
    cmp  dword [rax + r12*4], 10
    jne  .dsp_fail
    lea  rax, [itemDelay]
    cmp  dword [rax + r12*4], DROP_DELAY_TICKS
    jne  .dsp_fail
    inc  r12d
    cmp  r12d, 3
    jl   .dsp_b_cont
    mov  r12d, 3
.dsp_b_cont_empty:
    lea  rax, [itemT]
    cmp  dword [rax + r12*4], 0
    jne  .dsp_fail
    inc  r12d
    cmp  r12d, 16
    jl   .dsp_b_cont_empty

    ; ================= C: invalid/empty selections -> 0, no change =========
    ; C1: slot 2 is empty (id 0, count 0)
    call .dsp_clear_bag
    mov  dword [selSlot], 2
    mov  dword [selBlock], 0
    call .dsp_clear_pool
    mov  dword [itemPicked], 0
    mov  dword [itemSpawned], 0
    call drop_stack_selected
    test eax, eax
    jnz  .dsp_fail
    cmp  dword [itemSpawned], 0
    jne  .dsp_fail
    cmp  dword [itemPicked], 0
    jne  .dsp_fail
    cmp  dword [selSlot], 2
    jne  .dsp_fail
    cmp  dword [selBlock], 0
    jne  .dsp_fail
    call .dsp_pool_empty
    cmp  eax, 1
    jne  .dsp_fail
    call .dsp_bag_is_zero
    cmp  eax, 1
    jne  .dsp_fail
    ; C2: valid id 10 but count 0 (dur sentinel 5)
    call .dsp_clear_bag
    mov  dword [hotbar+8], 10
    mov  dword [hotbarCount+8], 0
    mov  dword [hotbarDur+8], 5
    mov  dword [selSlot], 2
    mov  dword [selBlock], 10
    call .dsp_clear_pool
    mov  dword [itemPicked], 0
    mov  dword [itemSpawned], 0
    call drop_stack_selected
    test eax, eax
    jnz  .dsp_fail
    cmp  dword [itemSpawned], 0
    jne  .dsp_fail
    cmp  dword [itemPicked], 0
    jne  .dsp_fail
    cmp  dword [selSlot], 2
    jne  .dsp_fail
    cmp  dword [selBlock], 10
    jne  .dsp_fail
    cmp  dword [hotbar+8], 10
    jne  .dsp_fail
    cmp  dword [hotbarCount+8], 0
    jne  .dsp_fail
    cmp  dword [hotbarDur+8], 5
    jne  .dsp_fail
    call .dsp_pool_empty
    cmp  eax, 1
    jne  .dsp_fail
    ; C3: id 0 with count 2
    call .dsp_clear_bag
    mov  dword [hotbar+12], 0
    mov  dword [hotbarCount+12], 2
    mov  dword [hotbarDur+12], 1
    mov  dword [selSlot], 3
    mov  dword [selBlock], 0
    call .dsp_clear_pool
    mov  dword [itemSpawned], 0
    call drop_stack_selected
    test eax, eax
    jnz  .dsp_fail
    cmp  dword [itemSpawned], 0
    jne  .dsp_fail
    cmp  dword [selSlot], 3
    jne  .dsp_fail
    cmp  dword [selBlock], 0
    jne  .dsp_fail
    cmp  dword [hotbar+12], 0
    jne  .dsp_fail
    cmp  dword [hotbarCount+12], 2
    jne  .dsp_fail
    cmp  dword [hotbarDur+12], 1
    jne  .dsp_fail
    call .dsp_pool_empty
    cmp  eax, 1
    jne  .dsp_fail
    ; C4: invalid selSlot=6 with a stocked slot 0
    call .dsp_clear_bag
    mov  dword [hotbar+0], 10
    mov  dword [hotbarCount+0], 4
    mov  dword [hotbarDur+0], 1
    mov  dword [selSlot], 6
    mov  dword [selBlock], 10
    call .dsp_clear_pool
    mov  dword [itemSpawned], 0
    call drop_stack_selected
    test eax, eax
    jnz  .dsp_fail
    cmp  dword [itemSpawned], 0
    jne  .dsp_fail
    cmp  dword [selSlot], 6
    jne  .dsp_fail
    cmp  dword [selBlock], 10
    jne  .dsp_fail
    cmp  dword [hotbar+0], 10
    jne  .dsp_fail
    cmp  dword [hotbarCount+0], 4
    jne  .dsp_fail
    cmp  dword [hotbarDur+0], 1
    jne  .dsp_fail
    call .dsp_pool_empty
    cmp  eax, 1
    jne  .dsp_fail
    ; C5: invalid item id 24 in slot 3 with count 2
    call .dsp_clear_bag
    mov  dword [hotbar+12], 24
    mov  dword [hotbarCount+12], 2
    mov  dword [hotbarDur+12], 1
    mov  dword [selSlot], 3
    mov  dword [selBlock], 24
    call .dsp_clear_pool
    mov  dword [itemSpawned], 0
    call drop_stack_selected
    test eax, eax
    jnz  .dsp_fail
    cmp  dword [itemSpawned], 0
    jne  .dsp_fail
    cmp  dword [selSlot], 3
    jne  .dsp_fail
    cmp  dword [selBlock], 24
    jne  .dsp_fail
    cmp  dword [hotbar+12], 24
    jne  .dsp_fail
    cmp  dword [hotbarCount+12], 2
    jne  .dsp_fail
    cmp  dword [hotbarDur+12], 1
    jne  .dsp_fail
    call .dsp_pool_empty
    cmp  eax, 1
    jne  .dsp_fail

    ; ================= D: ordinary drop_selected still drops exactly one ====
    call .dsp_clear_bag
    mov  dword [hotbar+0], 10
    mov  dword [hotbarCount+0], 3
    mov  dword [hotbarDur+0], 2
    mov  dword [selSlot], 0
    mov  dword [selBlock], 10
    call .dsp_clear_pool
    mov  dword [itemPicked], 0
    mov  dword [itemSpawned], 0
    call drop_selected
    cmp  eax, 1
    jne  .dsp_fail
    cmp  dword [hotbar+0], 10
    jne  .dsp_fail
    cmp  dword [hotbarCount+0], 2
    jne  .dsp_fail
    cmp  dword [hotbarDur+0], 2
    jne  .dsp_fail
    cmp  dword [selSlot], 0
    jne  .dsp_fail
    cmp  dword [selBlock], 10
    jne  .dsp_fail
    cmp  dword [itemSpawned], 1
    jne  .dsp_fail
    cmp  dword [itemPicked], 0
    jne  .dsp_fail
    cmp  dword [itemT+0], 10
    jne  .dsp_fail
    cmp  dword [itemT+4], 0
    jne  .dsp_fail
    cmp  dword [itemDelay+0], DROP_DELAY_TICKS
    jne  .dsp_fail
    mov  r13d, 0
    call .dsp_chk_pos
    test eax, eax
    jz   .dsp_fail

    ; ================= E: q_drop_dispatch Shift branch =====================
    ; E1: Shift up -> single item
    call .dsp_clear_bag
    mov  dword [hotbar+0], 10
    mov  dword [hotbarCount+0], 3
    mov  dword [hotbarDur+0], 2
    mov  dword [selSlot], 0
    mov  dword [selBlock], 10
    call .dsp_clear_pool
    mov  dword [itemPicked], 0
    mov  dword [itemSpawned], 0
    mov  ecx, 1                     ; low bit only, high 0x8000 bit clear
    call q_drop_dispatch
    cmp  eax, 1
    jne  .dsp_fail
    cmp  dword [hotbarCount+0], 2
    jne  .dsp_fail
    cmp  dword [hotbar+0], 10
    jne  .dsp_fail
    cmp  dword [selBlock], 10
    jne  .dsp_fail
    cmp  dword [itemSpawned], 1
    jne  .dsp_fail
    cmp  dword [itemT+0], 10
    jne  .dsp_fail
    cmp  dword [itemT+4], 0
    jne  .dsp_fail
    ; E2: Shift held -> whole stack
    call .dsp_clear_bag
    mov  dword [hotbar+0], 10
    mov  dword [hotbarCount+0], 3
    mov  dword [hotbarDur+0], 2
    mov  dword [selSlot], 0
    mov  dword [selBlock], 10
    call .dsp_clear_pool
    mov  dword [itemPicked], 0
    mov  dword [itemSpawned], 0
    mov  ecx, 0x8000
    call q_drop_dispatch
    cmp  eax, 3
    jne  .dsp_fail
    cmp  dword [hotbar+0], 0
    jne  .dsp_fail
    cmp  dword [hotbarCount+0], 0
    jne  .dsp_fail
    cmp  dword [hotbarDur+0], 0
    jne  .dsp_fail
    cmp  dword [selSlot], 0
    jne  .dsp_fail
    cmp  dword [selBlock], 0
    jne  .dsp_fail
    cmp  dword [itemSpawned], 3
    jne  .dsp_fail
    xor  r12d, r12d
.dsp_e2_chk:
    lea  rax, [itemT]
    cmp  dword [rax + r12*4], 10
    jne  .dsp_fail
    lea  rax, [itemDelay]
    cmp  dword [rax + r12*4], DROP_DELAY_TICKS
    jne  .dsp_fail
    inc  r12d
    cmp  r12d, 3
    jl   .dsp_e2_chk
    cmp  dword [itemT+12], 0
    jne  .dsp_fail
    jmp  .dsp_done

.dsp_fail:
    xor  r15d, r15d
.dsp_done:
    ; ---- single unified restore tail: every snapshot goes back unconditionally
    mov  eax, [rsp+DSP_SELSLOT]
    mov  [selSlot], eax
    mov  eax, [rsp+DSP_SELBLOCK]
    mov  [selBlock], eax
    lea  r8, [hotbar]
    lea  r9, [hotbarCount]
    lea  r10, [hotbarDur]
    xor  ecx, ecx
.dsp_rest_bag:
    mov  eax, [rsp + DSP_HOTBAR + rcx*4]
    mov  [r8 + rcx*4], eax
    mov  eax, [rsp + DSP_HOTCOUNT + rcx*4]
    mov  [r9 + rcx*4], eax
    mov  eax, [rsp + DSP_HOTDUR + rcx*4]
    mov  [r10 + rcx*4], eax
    inc  ecx
    cmp  ecx, 6
    jl   .dsp_rest_bag
    mov  eax, [rsp+DSP_ITEMPICK]
    mov  [itemPicked], eax
    mov  eax, [rsp+DSP_ITEMSPAWN]
    mov  [itemSpawned], eax
    mov  eax, [rsp+DSP_RANDSEED]
    mov  [randSeed], eax
    mov  eax, [rsp+DSP_INVHIT]
    mov  [invHit], eax
    mov  eax, [rsp+DSP_PX]
    mov  [pX], eax
    mov  eax, [rsp+DSP_PY]
    mov  [pY], eax
    mov  eax, [rsp+DSP_PZ]
    mov  [pZ], eax
    mov  eax, [rsp+DSP_PYAW]
    mov  [pYaw], eax
    mov  eax, [rsp+DSP_PPITCH]
    mov  [pPitch], eax
    mov  eax, [rsp+DSP_PHEALTH]
    mov  [pHealth], eax
    mov  eax, [rsp+DSP_SFX]
    mov  [sfxPlays], eax
    mov  eax, [rsp+DSP_TOASTT]
    mov  [toastT], eax
    mov  rax, [rsp+DSP_TOASTSTR]
    mov  [toastStr], rax
    mov  eax, [rsp+DSP_CHATCOUNT]
    mov  [chatCount], eax
    mov  eax, [rsp+DSP_PARTNEXT]
    mov  [partNext], eax
    mov  eax, [rsp+DSP_PSPD]
    mov  [pSpd], eax
    ; ---- restore all 8 item arrays x16
    lea  r8,  [itemT]
    lea  r9,  [itemX]
    lea  r10, [itemY]
    lea  r11, [itemZ]
    lea  rsi, [itemVY]
    lea  rdi, [itemRot]
    lea  rbx, [itemLife]
    lea  rdx, [itemDelay]
    xor  r12d, r12d
.dsp_rest_items:
    mov  eax, [rsp + DSP_ITEMS + 0 + r12*4]
    mov  [r8 + r12*4], eax
    mov  eax, [rsp + DSP_ITEMS + 64 + r12*4]
    mov  [r9 + r12*4], eax
    mov  eax, [rsp + DSP_ITEMS + 128 + r12*4]
    mov  [r10 + r12*4], eax
    mov  eax, [rsp + DSP_ITEMS + 192 + r12*4]
    mov  [r11 + r12*4], eax
    mov  eax, [rsp + DSP_ITEMS + 256 + r12*4]
    mov  [rsi + r12*4], eax
    mov  eax, [rsp + DSP_ITEMS + 320 + r12*4]
    mov  [rdi + r12*4], eax
    mov  eax, [rsp + DSP_ITEMS + 384 + r12*4]
    mov  [rbx + r12*4], eax
    mov  eax, [rsp + DSP_ITEMS + 448 + r12*4]
    mov  [rdx + r12*4], eax
    inc  r12d
    cmp  r12d, 16
    jl   .dsp_rest_items
    ; ---- restore the particle pool
    lea  rsi, [rsp + DSP_PARR]
    lea  rdi, [pArr]
    mov  ecx, 2112
    rep  movsb
    mov  [dropStackProof], r15d
    add  rsp, DSP_FRAME
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---- local probe helpers (called only from dropstack_probe; no external calls)
.dsp_clear_bag:
    lea  r8, [hotbar]
    lea  r9, [hotbarCount]
    lea  r10, [hotbarDur]
    xor  r12d, r12d
.dsp_cb_loop:
    mov  dword [r8 + r12*4], 0
    mov  dword [r9 + r12*4], 0
    mov  dword [r10 + r12*4], 0
    inc  r12d
    cmp  r12d, 6
    jl   .dsp_cb_loop
    ret

.dsp_clear_pool:
    lea  r8,  [itemT]
    lea  r9,  [itemX]
    lea  r10, [itemY]
    lea  r11, [itemZ]
    lea  rsi, [itemVY]
    lea  rdi, [itemRot]
    lea  rbx, [itemLife]
    lea  rdx, [itemDelay]
    xor  r12d, r12d
.dsp_cp_loop:
    mov  dword [r8 + r12*4], 0
    mov  dword [r9 + r12*4], 0
    mov  dword [r10 + r12*4], 0
    mov  dword [r11 + r12*4], 0
    mov  dword [rsi + r12*4], 0
    mov  dword [rdi + r12*4], 0
    mov  dword [rbx + r12*4], 0
    mov  dword [rdx + r12*4], 0
    inc  r12d
    cmp  r12d, 16
    jl   .dsp_cp_loop
    ret

.dsp_pool_empty:
    lea  rax, [itemT]
    xor  r12d, r12d
.dsp_pe_loop:
    cmp  dword [rax + r12*4], 0
    jne  .dsp_pe_no
    inc  r12d
    cmp  r12d, 16
    jl   .dsp_pe_loop
    mov  eax, 1
    ret
.dsp_pe_no:
    xor  eax, eax
    ret

.dsp_bag_is_zero:
    lea  r8, [hotbar]
    lea  r9, [hotbarCount]
    lea  r10, [hotbarDur]
    xor  r12d, r12d
.dsp_bz_loop:
    cmp  dword [r8 + r12*4], 0
    jne  .dsp_bz_no
    cmp  dword [r9 + r12*4], 0
    jne  .dsp_bz_no
    cmp  dword [r10 + r12*4], 0
    jne  .dsp_bz_no
    inc  r12d
    cmp  r12d, 6
    jl   .dsp_bz_loop
    mov  eax, 1
    ret
.dsp_bz_no:
    xor  eax, eax
    ret

; R13D = item slot: EAX=1 when its X/Y/Z equal the expected forward point.
.dsp_chk_pos:
    lea  rax, [itemX]
    mov  eax, [rax + r13*4]
    cmp  eax, [rsp + 8 + DSP_EX]
    jne  .dsp_pos_no
    lea  rax, [itemY]
    mov  eax, [rax + r13*4]
    cmp  eax, [rsp + 8 + DSP_EY]
    jne  .dsp_pos_no
    lea  rax, [itemZ]
    mov  eax, [rax + r13*4]
    cmp  eax, [rsp + 8 + DSP_EZ]
    jne  .dsp_pos_no
    mov  eax, 1
    ret
.dsp_pos_no:
    xor  eax, eax
    ret

; ===========================================================================
; M140 timename_probe - isolated closure probe for /time named aliases.
;   Playtest frame 20, right after dropstack_probe.  Every case calls the real
;   chat_exec with the dayRate/weatherForce/dayTime sentinels preloaded.
;     A. All aliases (mixed case, trailing/leading spaces): day/noon -> 25,
;        dusk -> 50, night/midnight -> 75, dawn -> 0.  dayTime must equal the
;        exact float bits 0.25/0.50/0.75/0.00, reply TIME SET, return 1,
;        chatCount+1, chatHold=600; dayRate/weatherForce stay at sentinels.
;     B. Legacy numeric /time 0/25/50/75/100, "/time50", padded 25/100 keep
;        the old value * 0.001 bits (0.025/0.05/0.075/0.1), reply TIME SET.
;     C. Bad numeric (101, -1, 25x, overflow, empty, hex, +5, float) and bad
;        aliases (prefix DAYX/dayx, multi-token, trailing junk, >8 chars,
;        truncated/unknown) all return 1, reply the old help error line,
;        chatCount+1, and leave dayTime/dayRate/weatherForce bit-identical.
;     D. /help still returns 1, adds two lines (szChatHelp then szChatHelp2),
;        and leaves the time sentinels untouched.
;   Entry snapshot: 40 dwords via tnSnapAddrs (time/weather, chat scalars,
;   RNG, runtime counters, player/selection/particle scalars), toastStr,
;   chatBuf 72 B, cmdTok 24 B, chatLines 288 B.  One unified restore tail
;   writes every snapshot back unconditionally, then re-reads and compares
;   everything (dwords, toastStr, three byte buffers).  timeNameProof is 0 at
;   entry and only written from the strict AND accumulator r15d at the tail.
;   Frame 608 B after five pushes (5*8+608 keeps rsp 0 mod 16 at calls);
;   [rsp..31] stays free Win64 home space, locals start at +32.
; ===========================================================================
%define TNP_TOASTSTR   32
%define TNP_DWORDS     48
%define TNP_CHATBUF    208
%define TNP_CMDTOK     280
%define TNP_CHATLINES  304
%define TNP_FRAME      608
%define TNP_DWORDS_N   40
%define TNP_SENTDAY    0x3E4CCCCD   ; 0.2f sentinel; bad cases must keep it
%define TNP_SENTRATE   0x3C23D70A   ; 0.01f sentinel for dayRate
%define TNP_SENTWX     2            ; weatherForce sentinel
%define TNP_OK_N       23
%define TNP_BAD_N      33

timename_probe:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub  rsp, TNP_FRAME
    cld
    mov  dword [timeNameProof], 0
    mov  r15d, 1
    ; ---- entry snapshot: 40 dwords via address table
    lea  r10, [tnSnapAddrs]
    xor  ecx, ecx
.tnp_snap_dw:
    mov  rdx, [r10 + rcx*8]
    mov  eax, [rdx]
    mov  [rsp + TNP_DWORDS + rcx*4], eax
    inc  ecx
    cmp  ecx, TNP_DWORDS_N
    jb   .tnp_snap_dw
    mov  rax, [toastStr]
    mov  [rsp+TNP_TOASTSTR], rax
    lea  rsi, [chatBuf]
    lea  rdi, [rsp+TNP_CHATBUF]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [cmdTok]
    lea  rdi, [rsp+TNP_CMDTOK]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [chatLines]
    lea  rdi, [rsp+TNP_CHATLINES]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    ; ---- sentinels: dayRate/weatherForce must survive every command
    mov  dword [dayTime], TNP_SENTDAY
    mov  dword [dayRate], TNP_SENTRATE
    mov  dword [weatherForce], TNP_SENTWX
    mov  r13d, [chatCount]          ; expected chatCount before the next case
    ; ================= A+B) alias and numeric success cases ================
    lea  r14, [tnOkCases]
    xor  r12d, r12d
.tnp_ok_loop:
    cmp  r12d, TNP_OK_N
    jae  .tnp_ok_done
    mov  dword [dayTime], TNP_SENTDAY   ; success must overwrite this
    mov  rcx, [r14]
    call chat_exec
    cmp  eax, 1
    jne  .tnp_fail
    mov  eax, [chatCount]
    mov  ecx, r13d
    inc  ecx
    cmp  eax, ecx
    jne  .tnp_fail
    mov  r13d, ecx
    cmp  dword [chatHold], 600
    jne  .tnp_fail
    mov  eax, [r14+8]
    cmp  dword [dayTime], eax
    jne  .tnp_fail
    cmp  dword [dayRate], TNP_SENTRATE
    jne  .tnp_fail
    cmp  dword [weatherForce], TNP_SENTWX
    jne  .tnp_fail
    lea  rdx, [szChatTime]
    call ga_line_eq
    test eax, eax
    jz   .tnp_fail
    add  r14, 16
    inc  r12d
    jmp  .tnp_ok_loop
.tnp_ok_done:
    ; ================= C) rejected numeric/alias forms ====================
    lea  r14, [tnBadCases]
    xor  r12d, r12d
.tnp_bad_loop:
    cmp  r12d, TNP_BAD_N
    jae  .tnp_bad_done
    mov  dword [dayTime], TNP_SENTDAY
    mov  rcx, [r14]
    call chat_exec
    cmp  eax, 1
    jne  .tnp_fail
    mov  eax, [chatCount]
    mov  ecx, r13d
    inc  ecx
    cmp  eax, ecx
    jne  .tnp_fail
    mov  r13d, ecx
    cmp  dword [chatHold], 600
    jne  .tnp_fail
    cmp  dword [dayTime], TNP_SENTDAY
    jne  .tnp_fail
    cmp  dword [dayRate], TNP_SENTRATE
    jne  .tnp_fail
    cmp  dword [weatherForce], TNP_SENTWX
    jne  .tnp_fail
    lea  rdx, [szChatHelp]
    call ga_line_eq
    test eax, eax
    jz   .tnp_fail
    add  r14, 8
    inc  r12d
    jmp  .tnp_bad_loop
.tnp_bad_done:
    ; ================= D) /help two-line compatibility ====================
    mov  dword [dayTime], TNP_SENTDAY
    lea  rcx, [tnCmdHelp]
    call chat_exec
    cmp  eax, 1
    jne  .tnp_fail
    mov  eax, [chatCount]
    mov  ecx, r13d
    add  ecx, 2
    cmp  eax, ecx
    jne  .tnp_fail
    mov  r13d, ecx
    cmp  dword [chatHold], 600
    jne  .tnp_fail
    cmp  dword [dayTime], TNP_SENTDAY
    jne  .tnp_fail
    cmp  dword [dayRate], TNP_SENTRATE
    jne  .tnp_fail
    cmp  dword [weatherForce], TNP_SENTWX
    jne  .tnp_fail
    lea  rdx, [szChatHelp2]
    call ga_line_eq
    test eax, eax
    jz   .tnp_fail
    ; previous ring line (chatCount-2) must equal szChatHelp byte for byte
    mov  eax, [chatCount]
    sub  eax, 2
    xor  edx, edx
    mov  ecx, CHATMAX
    div  ecx
    mov  eax, edx
    imul eax, eax, CHATLEN
    lea  rcx, [chatLines]
    add  rcx, rax
    lea  rdx, [szChatHelp]
.tnp_help_cmp:
    mov  al, [rcx]
    cmp  al, [rdx]
    jne  .tnp_fail
    test al, al
    jz   .tnp_done
    inc  rcx
    inc  rdx
    jmp  .tnp_help_cmp
.tnp_fail:
    xor  r15d, r15d
.tnp_done:
    ; ---- single unified restore tail: every snapshot goes back unconditionally
    lea  r10, [tnSnapAddrs]
    xor  ecx, ecx
.tnp_rest_dw:
    mov  rdx, [r10 + rcx*8]
    mov  eax, [rsp + TNP_DWORDS + rcx*4]
    mov  [rdx], eax
    inc  ecx
    cmp  ecx, TNP_DWORDS_N
    jb   .tnp_rest_dw
    mov  rax, [rsp+TNP_TOASTSTR]
    mov  [toastStr], rax
    lea  rsi, [rsp+TNP_CHATBUF]
    lea  rdi, [chatBuf]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [rsp+TNP_CMDTOK]
    lea  rdi, [cmdTok]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rsp+TNP_CHATLINES]
    lea  rdi, [chatLines]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    ; ---- verify the restored state is byte-identical to the entry snapshot
    lea  r10, [tnSnapAddrs]
    xor  ecx, ecx
.tnp_chk_dw:
    mov  rdx, [r10 + rcx*8]
    mov  eax, [rdx]
    cmp  eax, [rsp + TNP_DWORDS + rcx*4]
    jne  .tnp_fail_after
    inc  ecx
    cmp  ecx, TNP_DWORDS_N
    jb   .tnp_chk_dw
    mov  rax, [toastStr]
    cmp  rax, [rsp+TNP_TOASTSTR]
    jne  .tnp_fail_after
    lea  rcx, [chatBuf]
    lea  rdx, [rsp+TNP_CHATBUF]
    mov  r8d, CHATLEN
    call qp_memeq
    and  r15d, eax
    lea  rcx, [cmdTok]
    lea  rdx, [rsp+TNP_CMDTOK]
    mov  r8d, 24
    call qp_memeq
    and  r15d, eax
    lea  rcx, [chatLines]
    lea  rdx, [rsp+TNP_CHATLINES]
    mov  r8d, CHATMAX*CHATLEN
    call qp_memeq
    and  r15d, eax
    jmp  .tnp_store
.tnp_fail_after:
    xor  r15d, r15d
.tnp_store:
    mov  [timeNameProof], r15d
    add  rsp, TNP_FRAME
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ===========================================================================
; M141 pick_block_probe - isolated closure probe for middle-click pick block.
;   Playtest frame 20, right after timename_probe.  A drives the real
;   pick_block_from_hit helper directly; B drives the real pick_block_action
;   (ray_hit -> world_get_block -> pick_block_from_hit) against a temporary
;   stone block placed in an air cell at x=40,z=40 with the eye aligned on it.
;     A1 invalid ids (0,16,17,22,24,25,255,-1): EAX=0, selection/bag untouched
;     A2 dirty count=0 slots skipped; id 10 at slot 3, id 23 at slot 1 win
;        over stocked copies later; counts/durs unchanged
;     A3 boundaries: id 15 -> slot 5, id 1 -> slot 2
;     A4 empty bag: id 10 returns 0, selection/bag untouched
;     A5 other stocked ids present, id 10 absent: EAX=0, untouched
;     A6 valid id 23 with only count=0 slots: EAX=0, untouched
;     B1 aimed block id 10 hit: hit=(40,y,40), rayOk=1, world block 10,
;        action returns 1, selSlot=4/selBlock=10, bag unchanged
;     B2 hit block not carried: action 0, selection unchanged, rayOk=1
;     B3 id 10 carried only in count=0 slots: action 0, selection unchanged
;     B4 eye above the world aiming at air: action 0, selection unchanged,
;        rayOk=0, world block still 10
;   Entry snapshot: selSlot/selBlock, 18 player dwords, rayOk/hitXYZ (24
;   dwords via pbpSnapAddrs), hotbar/hotbarCount/hotbarDur 3x24 B, rayScratch
;   40 B, and the temporary world cell (original id).  One unified restore
;   tail writes everything back unconditionally, restores the world cell when
;   it was touched, re-reads and compares all of it, then stores the strict
;   AND accumulator rbx into pickBlockProof.  5 pushes (40 B) + frame 400 B:
;   rsp stays 0 mod 16 at calls, [rsp..31] home space stays free.
; ===========================================================================
%define PBP_BAG       32
%define PBP_SNAP      104
%define PBP_DWORDS_N  24
%define PBP_RAY       200
%define PBP_WORLDBLK  240
%define PBP_WFLAG     244
%define PBP_WX        248
%define PBP_WY        252
%define PBP_WZ        256
%define PBP_EXPBAG    260
%define PBP_FRAME     400
%define PBP_BAD_N     8

%macro PBP_EAX_IS 1
    cmp  eax, %1
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro

%macro PBP_CHK 2
    mov  eax, %1
    cmp  eax, %2
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro

%macro PBP_CHK_MEM 2
    mov  eax, %1
    cmp  eax, %2
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro

%macro PBP_CHK_SEL 2
    mov  eax, [selSlot]
    cmp  eax, %1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [selBlock]
    cmp  eax, %2
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro

%macro PBP_SAVE_EXPECTED_BAG 0
    lea  rsi, [hotbar]
    lea  rdi, [rsp+PBP_EXPBAG]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [hotbarCount]
    lea  rdi, [rsp+PBP_EXPBAG+24]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [hotbarDur]
    lea  rdi, [rsp+PBP_EXPBAG+48]
    mov  ecx, 24
    rep  movsb
%endmacro

%macro PBP_BAG_EQ_EXPECTED 0
    lea  rcx, [hotbar]
    lea  rdx, [rsp+PBP_EXPBAG]
    mov  r8d, 24
    call rp_memeq
    and  ebx, eax
    lea  rcx, [hotbarCount]
    lea  rdx, [rsp+PBP_EXPBAG+24]
    mov  r8d, 24
    call rp_memeq
    and  ebx, eax
    lea  rcx, [hotbarDur]
    lea  rdx, [rsp+PBP_EXPBAG+48]
    mov  r8d, 24
    call rp_memeq
    and  ebx, eax
%endmacro

pick_block_probe:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub  rsp, PBP_FRAME
    cld
    mov  dword [pickBlockProof], 0
    mov  ebx, 1
    mov  dword [rsp+PBP_WFLAG], 0
    mov  dword [rsp+PBP_WORLDBLK], 0
    ; ---- entry snapshot: bag, ray scratch, and 24 scalar dwords
    lea  rsi, [hotbar]
    lea  rdi, [rsp+PBP_BAG]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [hotbarCount]
    lea  rdi, [rsp+PBP_BAG+24]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [hotbarDur]
    lea  rdi, [rsp+PBP_BAG+48]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rayScratch]
    lea  rdi, [rsp+PBP_RAY]
    mov  ecx, 40
    rep  movsb
    lea  r10, [pbpSnapAddrs]
    xor  ecx, ecx
.pbp_snap_dw:
    mov  rdx, [r10 + rcx*8]
    mov  eax, [rdx]
    mov  [rsp + PBP_SNAP + rcx*4], eax
    inc  ecx
    cmp  ecx, PBP_DWORDS_N
    jb   .pbp_snap_dw

    ; ================= A1) invalid ids: return 0, nothing changes ==========
    call rp_zero_bag
    mov  dword [hotbar], 10
    mov  dword [hotbar+4], 23
    mov  dword [hotbar+8], 10
    mov  dword [hotbar+12], 10
    mov  dword [hotbar+16], 5
    mov  dword [hotbar+20], 23
    mov  dword [hotbarCount], 1
    mov  dword [hotbarCount+4], 2
    mov  dword [hotbarCount+8], 0
    mov  dword [hotbarCount+12], 3
    mov  dword [hotbarCount+16], 4
    mov  dword [hotbarCount+20], 0
    mov  dword [hotbarDur], 7
    mov  dword [hotbarDur+4], 8
    mov  dword [hotbarDur+8], 9
    mov  dword [hotbarDur+12], 10
    mov  dword [hotbarDur+16], 11
    mov  dword [hotbarDur+20], 12
    mov  dword [selSlot], 4
    mov  dword [selBlock], 5
    PBP_SAVE_EXPECTED_BAG
    lea  r12, [pbpBadIds]
    mov  r13d, PBP_BAD_N
.pbp_bad_loop:
    mov  ecx, [r12]
    call pick_block_from_hit
    PBP_EAX_IS 0
    PBP_CHK_SEL 4, 5
    PBP_BAG_EQ_EXPECTED
    add  r12, 4
    dec  r13d
    jnz  .pbp_bad_loop

    ; ================= A2) dirty zero-count slots skipped; first stocked ====
    call rp_zero_bag
    mov  dword [hotbar], 10
    mov  dword [hotbar+4], 23
    mov  dword [hotbar+8], 10
    mov  dword [hotbar+12], 10
    mov  dword [hotbar+16], 10
    mov  dword [hotbar+20], 23
    mov  dword [hotbarCount], 0
    mov  dword [hotbarCount+4], 4
    mov  dword [hotbarCount+8], 0
    mov  dword [hotbarCount+12], 2
    mov  dword [hotbarCount+16], 5
    mov  dword [hotbarCount+20], 1
    mov  dword [hotbarDur], 5
    mov  dword [hotbarDur+4], 6
    mov  dword [hotbarDur+8], 7
    mov  dword [hotbarDur+12], 8
    mov  dword [hotbarDur+16], 9
    mov  dword [hotbarDur+20], 10
    mov  dword [selSlot], 1
    mov  dword [selBlock], 23
    PBP_SAVE_EXPECTED_BAG
    mov  ecx, 10
    call pick_block_from_hit
    PBP_EAX_IS 1
    PBP_CHK_SEL 3, 10
    PBP_BAG_EQ_EXPECTED
    mov  ecx, 23
    call pick_block_from_hit
    PBP_EAX_IS 1
    PBP_CHK_SEL 1, 23
    PBP_BAG_EQ_EXPECTED

    ; ================= A3) id range boundaries 15 and 1 ====================
    call rp_zero_bag
    mov  dword [hotbar+8], 1
    mov  dword [hotbarCount+8], 1
    mov  dword [hotbarDur+8], 3
    mov  dword [hotbar+20], 15
    mov  dword [hotbarCount+20], 2
    mov  dword [hotbarDur+20], 6
    mov  dword [selSlot], 4
    mov  dword [selBlock], 5
    PBP_SAVE_EXPECTED_BAG
    mov  ecx, 15
    call pick_block_from_hit
    PBP_EAX_IS 1
    PBP_CHK_SEL 5, 15
    PBP_BAG_EQ_EXPECTED
    mov  ecx, 1
    call pick_block_from_hit
    PBP_EAX_IS 1
    PBP_CHK_SEL 2, 1
    PBP_BAG_EQ_EXPECTED

    ; ================= A4) empty bag: no match, selection stays ============
    call rp_zero_bag
    mov  dword [selSlot], 2
    mov  dword [selBlock], 7
    PBP_SAVE_EXPECTED_BAG
    mov  ecx, 10
    call pick_block_from_hit
    PBP_EAX_IS 0
    PBP_CHK_SEL 2, 7
    PBP_BAG_EQ_EXPECTED

    ; ================= A5) other ids stocked, target id absent =============
    call rp_zero_bag
    mov  dword [hotbar], 23
    mov  dword [hotbarCount], 5
    mov  dword [hotbarDur], 3
    mov  dword [hotbar+4], 5
    mov  dword [hotbarCount+4], 1
    mov  dword [hotbarDur+4], 4
    mov  dword [hotbar+8], 23
    mov  dword [hotbarCount+8], 0
    mov  dword [hotbarDur+8], 5
    mov  dword [selSlot], 5
    mov  dword [selBlock], 0
    PBP_SAVE_EXPECTED_BAG
    mov  ecx, 10
    call pick_block_from_hit
    PBP_EAX_IS 0
    PBP_CHK_SEL 5, 0
    PBP_BAG_EQ_EXPECTED

    ; ================= A6) matching id 23 but only count=0 =================
    call rp_zero_bag
    mov  dword [hotbar], 10
    mov  dword [hotbarCount], 5
    mov  dword [hotbarDur], 1
    mov  dword [hotbar+4], 23
    mov  dword [hotbarCount+4], 0
    mov  dword [hotbarDur+4], 2
    mov  dword [hotbar+8], 0
    mov  dword [hotbarCount+8], 9
    mov  dword [hotbarDur+8], 3
    mov  dword [selSlot], 1
    mov  dword [selBlock], 23
    PBP_SAVE_EXPECTED_BAG
    mov  ecx, 23
    call pick_block_from_hit
    PBP_EAX_IS 0
    PBP_CHK_SEL 1, 23
    PBP_BAG_EQ_EXPECTED

    ; ================= B setup: air cell at x=40,z=40 with clear +z path ====
    mov  r12d, 63
.pbp_find_y:
    cmp  r12d, 1
    jl   .pbp_setup_fail
    mov  ecx, 40
    mov  edx, r12d
    mov  r8d, 40
    call world_get_block
    test eax, eax
    jnz  .pbp_find_next
    mov  ecx, 40
    mov  edx, r12d
    mov  r8d, 41
    call world_get_block
    test eax, eax
    jnz  .pbp_find_next
    mov  ecx, 40
    mov  edx, r12d
    mov  r8d, 42
    call world_get_block
    test eax, eax
    jnz  .pbp_find_next
    jmp  .pbp_found_y
.pbp_find_next:
    dec  r12d
    jmp  .pbp_find_y
.pbp_setup_fail:
    xor  ebx, ebx
    jmp  .pbp_restore
.pbp_found_y:
    mov  dword [rsp+PBP_WORLDBLK], 0
    mov  dword [rsp+PBP_WX], 40
    mov  dword [rsp+PBP_WY], r12d
    mov  dword [rsp+PBP_WZ], 40
    mov  dword [rsp+PBP_WFLAG], 1
    mov  ecx, 40
    mov  edx, [rsp+PBP_WY]
    mov  r8d, 40
    mov  r9d, 10
    call world_set_block
    mov  ecx, 40
    mov  edx, [rsp+PBP_WY]
    mov  r8d, 40
    call world_get_block
    PBP_EAX_IS 10
    ; ---- align the player's eye and yaw/pitch on the temporary block
    mov  dword [pX], 0x42220000
    mov  dword [pZ], 0x422A0000
    mov  eax, [rsp+PBP_WY]
    cvtsi2ss xmm0, eax
    movss xmm1, xmm0
    addss xmm0, [half]
    movss [pEyeY], xmm0
    subss xmm1, [pbpFeetOff]
    movss [pY], xmm1
    mov  dword [pVX], 0
    mov  dword [pVY], 0
    mov  dword [pVZ], 0
    mov  dword [pYaw], 0
    mov  dword [pPitch], 0
    mov  dword [pEyeX], 0x42220000
    mov  dword [pEyeZ], 0x422A0000
    mov  dword [pOnGround], 1

    ; ================= B1) aimed at stone 10, slot 4 holds it ==============
    call rp_zero_bag
    mov  dword [hotbar], 10
    mov  dword [hotbar+16], 10
    mov  dword [hotbarCount+16], 2
    mov  dword [hotbarDur+16], 7
    mov  dword [hotbar+4], 23
    mov  dword [hotbarCount+4], 1
    mov  dword [hotbarDur+4], 3
    mov  dword [selSlot], 1
    mov  dword [selBlock], 23
    PBP_SAVE_EXPECTED_BAG
    call pick_block_action
    PBP_EAX_IS 1
    PBP_CHK_SEL 4, 10
    PBP_CHK [rayOk], 1
    PBP_CHK [hitX], 40
    PBP_CHK_MEM [hitY], [rsp+PBP_WY]
    PBP_CHK [hitZ], 40
    PBP_BAG_EQ_EXPECTED
    mov  ecx, [hitX]
    mov  edx, [hitY]
    mov  r8d, [hitZ]
    call world_get_block
    PBP_EAX_IS 10

    ; ================= B2) hit block not carried: action 0 =================
    call rp_zero_bag
    mov  dword [hotbar], 5
    mov  dword [hotbarCount], 3
    mov  dword [hotbarDur], 1
    mov  dword [hotbar+4], 23
    mov  dword [hotbarCount+4], 1
    mov  dword [hotbarDur+4], 2
    mov  dword [selSlot], 1
    mov  dword [selBlock], 23
    PBP_SAVE_EXPECTED_BAG
    call pick_block_action
    PBP_EAX_IS 0
    PBP_CHK_SEL 1, 23
    PBP_CHK [rayOk], 1
    PBP_CHK [hitX], 40
    PBP_CHK_MEM [hitY], [rsp+PBP_WY]
    PBP_CHK [hitZ], 40
    PBP_BAG_EQ_EXPECTED

    ; ================= B3) matched id but count=0 on every copy ============
    call rp_zero_bag
    mov  dword [hotbar], 10
    mov  dword [hotbarCount], 0
    mov  dword [hotbarDur], 5
    mov  dword [hotbar+8], 10
    mov  dword [hotbarCount+8], 0
    mov  dword [hotbarDur+8], 6
    mov  dword [hotbar+12], 23
    mov  dword [hotbarCount+12], 2
    mov  dword [hotbarDur+12], 4
    mov  dword [selSlot], 3
    mov  dword [selBlock], 23
    PBP_SAVE_EXPECTED_BAG
    call pick_block_action
    PBP_EAX_IS 0
    PBP_CHK_SEL 3, 23
    PBP_CHK [rayOk], 1
    PBP_CHK [hitX], 40
    PBP_CHK_MEM [hitY], [rsp+PBP_WY]
    PBP_CHK [hitZ], 40
    PBP_BAG_EQ_EXPECTED

    ; ================= B4) eye above the world aims at air =================
    mov  dword [pEyeX], 0x42220000
    mov  dword [pEyeY], 0x42C80000     ; 100.0, above SY (64)
    mov  dword [pEyeZ], 0x422A0000
    mov  dword [pYaw], 0
    mov  dword [pPitch], 0
    call rp_zero_bag
    mov  dword [hotbar+16], 10
    mov  dword [hotbarCount+16], 2
    mov  dword [hotbarDur+16], 7
    mov  dword [selSlot], 1
    mov  dword [selBlock], 23
    PBP_SAVE_EXPECTED_BAG
    call pick_block_action
    PBP_EAX_IS 0
    PBP_CHK_SEL 1, 23
    PBP_CHK [rayOk], 0
    PBP_BAG_EQ_EXPECTED
    mov  ecx, 40
    mov  edx, [rsp+PBP_WY]
    mov  r8d, 40
    call world_get_block
    PBP_EAX_IS 10

    ; ================= single unified restore tail =========================
.pbp_restore:
    cld
    lea  rsi, [rsp+PBP_BAG]
    lea  rdi, [hotbar]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rsp+PBP_BAG+24]
    lea  rdi, [hotbarCount]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rsp+PBP_BAG+48]
    lea  rdi, [hotbarDur]
    mov  ecx, 24
    rep  movsb
    lea  r10, [pbpSnapAddrs]
    xor  ecx, ecx
.pbp_rest_dw:
    mov  rdx, [r10 + rcx*8]
    mov  eax, [rsp + PBP_SNAP + rcx*4]
    mov  [rdx], eax
    inc  ecx
    cmp  ecx, PBP_DWORDS_N
    jb   .pbp_rest_dw
    lea  rsi, [rsp+PBP_RAY]
    lea  rdi, [rayScratch]
    mov  ecx, 40
    rep  movsb
    cmp  dword [rsp+PBP_WFLAG], 0
    je   .pbp_verify
    mov  ecx, [rsp+PBP_WX]
    mov  edx, [rsp+PBP_WY]
    mov  r8d, [rsp+PBP_WZ]
    mov  r9d, [rsp+PBP_WORLDBLK]
    call world_set_block
    ; ---- verify the restored state matches the entry snapshot
.pbp_verify:
    lea  rcx, [hotbar]
    lea  rdx, [rsp+PBP_BAG]
    mov  r8d, 24
    call rp_memeq
    and  ebx, eax
    lea  rcx, [hotbarCount]
    lea  rdx, [rsp+PBP_BAG+24]
    mov  r8d, 24
    call rp_memeq
    and  ebx, eax
    lea  rcx, [hotbarDur]
    lea  rdx, [rsp+PBP_BAG+48]
    mov  r8d, 24
    call rp_memeq
    and  ebx, eax
    lea  rcx, [rayScratch]
    lea  rdx, [rsp+PBP_RAY]
    mov  r8d, 40
    call rp_memeq
    and  ebx, eax
    lea  r10, [pbpSnapAddrs]
    xor  ecx, ecx
.pbp_chk_dw:
    mov  rdx, [r10 + rcx*8]
    mov  eax, [rdx]
    cmp  eax, [rsp + PBP_SNAP + rcx*4]
    jne  .pbp_fail_after
    inc  ecx
    cmp  ecx, PBP_DWORDS_N
    jb   .pbp_chk_dw
    cmp  dword [rsp+PBP_WFLAG], 0
    je   .pbp_store
    mov  ecx, [rsp+PBP_WX]
    mov  edx, [rsp+PBP_WY]
    mov  r8d, [rsp+PBP_WZ]
    call world_get_block
    cmp  eax, [rsp+PBP_WORLDBLK]
    sete al
    movzx eax, al
    and  ebx, eax
    jmp  .pbp_store
.pbp_fail_after:
    xor  ebx, ebx
.pbp_store:
    mov  [pickBlockProof], ebx
    add  rsp, PBP_FRAME
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ===========================================================================
; M142 chat_history_probe - isolated closure probe for Up/Down chat history.
;   Playtest frame 20, right after pick_block_probe.  Real chat_submit and
;   real history helpers are driven; every changed byte/dword is snapshotted
;   at entry and restored unconditionally at the single tail.
;     A) empty history: Up and Down return 0, chatBuf/chatLen/pos/draft kept
;     B) real chat_submit "HELLO ONE" (plain) then "/help" (command):
;        total 1 then 2, slots 0/1 exact, pos=0, draftLen=0, input closed
;        (chatOpen=0/chatLen=0/chatBuf empty), last line/chatCount follow
;     C) 10 adds over the 8-slot ring: slots h8,h9,h2..h7; Up recalls
;        h9..h2, 9th Up clamps at h2; Down recalls h3..h9 then DRAFT-C
;     D) custom "MY DRAFT" (chatLen 8) survives Up h2/h1 and Down back;
;        Down at pos 0 is a no-op that keeps the draft
;     E) empty chat_submit adds no history, closes input, resets pos=0
;     F) submit while browsing h2: appends h2, pos=0, draftLen=0, input closed
;     G) chat_history_key: 0x26=Up, 0x28=Down, 0x41/0x0D return 0 no change
;   Entry snapshot: 44 dwords (M140 table + chatSwallow + history scalars),
;   toastStr, chatBuf 72 B, cmdTok 24 B, chatLines 288 B, chatHistBuf 576 B,
;   chatHistDraft 72 B.  Strict AND in ebx; only then chatHistProof=ebx.
;   5 pushes (40 B) + 1536 B frame: rsp aligned at calls, [rsp..31] free.
; ===========================================================================
%define CHP_SNAP       32
%define CHP_DWORDS_N   44
%define CHP_TOASTSTR   208
%define CHP_CHATBUF    216
%define CHP_CMDTOK     288
%define CHP_CHATLINES  312
%define CHP_HISTBUF    600
%define CHP_HISTDRAFT  1176
%define CHP_TMP0       1248
%define CHP_FRAME      1536

%macro CHP_EAX_IS 1
    cmp  eax, %1
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro

%macro CHP_CHK 2
    mov  eax, %1
    cmp  eax, %2
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro

%macro CHP_BUF_EQ 1
    lea  rcx, [chatBuf]
    lea  rdx, [%1]
    call rp_streq
    and  ebx, eax
%endmacro

%macro CHP_DRAFT_EQ 1
    lea  rcx, [chatHistDraft]
    lea  rdx, [%1]
    call rp_streq
    and  ebx, eax
%endmacro

%macro CHP_SLOT_EQ 2
    mov  eax, %1
    imul eax, eax, CHATLEN
    lea  rcx, [chatHistBuf]
    add  rcx, rax
    lea  rdx, [%2]
    call rp_streq
    and  ebx, eax
%endmacro

%macro CHP_LASTLINE_EQ 1
    lea  rdx, [%1]
    call ga_line_eq
    and  ebx, eax
%endmacro

; chp_zero_hist - zero both history buffers and the three history scalars.
chp_zero_hist:
    cld
    xor  eax, eax
    lea  rdi, [chatHistBuf]
    mov  ecx, (CHATHIST_N*CHATLEN)/8
    rep  stosq
    lea  rdi, [chatHistDraft]
    mov  ecx, CHATLEN/8
    rep  stosq
    mov  [chatHistTotal], eax
    mov  [chatHistPos], eax
    mov  [chatHistDraftLen], eax
    ret

chat_history_probe:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub  rsp, CHP_FRAME
    cld
    mov  dword [chatHistProof], 0
    mov  ebx, 1
    ; ---- entry snapshot: scalar dwords, toastStr and the byte buffers
    lea  r10, [chpSnapAddrs]
    xor  ecx, ecx
.chp_snap_dw:
    mov  rdx, [r10 + rcx*8]
    mov  eax, [rdx]
    mov  [rsp + CHP_SNAP + rcx*4], eax
    inc  ecx
    cmp  ecx, CHP_DWORDS_N
    jb   .chp_snap_dw
    mov  rax, [toastStr]
    mov  [rsp+CHP_TOASTSTR], rax
    lea  rsi, [chatBuf]
    lea  rdi, [rsp+CHP_CHATBUF]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [cmdTok]
    lea  rdi, [rsp+CHP_CMDTOK]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [chatLines]
    lea  rdi, [rsp+CHP_CHATLINES]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [chatHistBuf]
    lea  rdi, [rsp+CHP_HISTBUF]
    mov  ecx, CHATHIST_N*CHATLEN
    rep  movsb
    lea  rsi, [chatHistDraft]
    lea  rdi, [rsp+CHP_HISTDRAFT]
    mov  ecx, CHATLEN
    rep  movsb

    ; ================= A) empty history: no-op Up/Down =====================
    call chp_zero_hist
    lea  rdi, [chatHistDraft]
    mov  al, 'Z'
    mov  ecx, CHATLEN
    rep  stosb
    lea  rcx, [chpOrig]
    call chat_set_input
    call chat_history_up
    CHP_EAX_IS 0
    CHP_CHK [chatHistTotal], 0
    CHP_CHK [chatHistPos], 0
    CHP_CHK [chatHistDraftLen], 0
    CHP_CHK [chatLen], 4
    CHP_BUF_EQ chpOrig
    CHP_CHK [chatHistDraft], 0x5A5A5A5A
    CHP_CHK [chatHistDraft+68], 0x5A5A5A5A
    call chat_history_down
    CHP_EAX_IS 0
    CHP_CHK [chatHistTotal], 0
    CHP_CHK [chatHistPos], 0
    CHP_CHK [chatHistDraftLen], 0
    CHP_CHK [chatLen], 4
    CHP_BUF_EQ chpOrig
    CHP_CHK [chatHistDraft], 0x5A5A5A5A
    CHP_CHK [chatHistDraft+68], 0x5A5A5A5A
    lea  rcx, [chpEmpty]             ; direct empty add is also a no-op
    call chat_history_add
    CHP_EAX_IS 0
    CHP_CHK [chatHistTotal], 0
    CHP_CHK [chatHistPos], 0
    CHP_CHK [chatHistDraftLen], 0
    CHP_CHK [chatLen], 4
    CHP_BUF_EQ chpOrig
    CHP_CHK [chatHistDraft], 0x5A5A5A5A

    ; ================= B) real chat_submit: message then command ============
    call chp_zero_hist
    lea  rcx, [chpMsg1]
    call chat_set_input
    mov  dword [chatOpen], 1
    mov  eax, [chatCount]
    mov  [rsp+CHP_TMP0], eax
    lea  rcx, [chatBuf]
    call chat_submit
    CHP_CHK [chatHistTotal], 1
    CHP_CHK [chatHistPos], 0
    CHP_CHK [chatHistDraftLen], 0
    CHP_CHK [chatOpen], 0
    CHP_CHK [chatLen], 0
    CHP_BUF_EQ chpEmpty
    CHP_SLOT_EQ 0, chpMsg1
    mov  eax, [chatCount]
    mov  ecx, [rsp+CHP_TMP0]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    CHP_LASTLINE_EQ chpMsg1
    lea  rcx, [chpCmdHelp]
    call chat_set_input
    mov  dword [chatOpen], 1
    mov  eax, [chatCount]
    mov  [rsp+CHP_TMP0], eax
    lea  rcx, [chatBuf]
    call chat_submit
    CHP_CHK [chatHistTotal], 2
    CHP_CHK [chatHistPos], 0
    CHP_CHK [chatHistDraftLen], 0
    CHP_CHK [chatOpen], 0
    CHP_CHK [chatLen], 0
    CHP_BUF_EQ chpEmpty
    CHP_SLOT_EQ 0, chpMsg1
    CHP_SLOT_EQ 1, chpCmdHelp
    mov  eax, [chatCount]
    mov  ecx, [rsp+CHP_TMP0]
    add  ecx, 2
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    CHP_LASTLINE_EQ szChatHelp2

    ; ================= C) 10 entries over 8-slot ring =======================
    call chp_zero_hist
    lea  r12, [chpHistStrs]
    mov  r13d, 10
.chp_add10:
    mov  rcx, [r12]
    call chat_history_add
    CHP_EAX_IS 1
    add  r12, 8
    dec  r13d
    jnz  .chp_add10
    CHP_CHK [chatHistTotal], 10
    CHP_CHK [chatHistPos], 0
    CHP_CHK [chatHistDraftLen], 0
    CHP_SLOT_EQ 0, chpH8
    CHP_SLOT_EQ 1, chpH9
    CHP_SLOT_EQ 2, chpH2
    CHP_SLOT_EQ 3, chpH3
    CHP_SLOT_EQ 4, chpH4
    CHP_SLOT_EQ 5, chpH5
    CHP_SLOT_EQ 6, chpH6
    CHP_SLOT_EQ 7, chpH7
    lea  rcx, [chpDraftC]
    call chat_set_input
    call chat_history_up
    CHP_EAX_IS 1
    CHP_CHK [chatHistPos], 1
    CHP_BUF_EQ chpH9
    CHP_CHK [chatLen], 7
    CHP_DRAFT_EQ chpDraftC
    CHP_CHK [chatHistDraftLen], 7
    lea  r12, [chpUpRest]
    mov  r13d, 7
.chp_c_up_loop:
    call chat_history_up
    CHP_EAX_IS 1
    lea  rcx, [chatBuf]
    mov  rdx, [r12]
    call rp_streq
    and  ebx, eax
    CHP_CHK [chatLen], 7
    add  r12, 8
    dec  r13d
    jnz  .chp_c_up_loop
    CHP_CHK [chatHistPos], 8
    CHP_BUF_EQ chpH2
    call chat_history_up
    CHP_EAX_IS 1
    CHP_CHK [chatHistPos], 8
    CHP_BUF_EQ chpH2
    CHP_DRAFT_EQ chpDraftC
    CHP_CHK [chatHistDraftLen], 7
    lea  r12, [chpDownRest]
    mov  r13d, 7
.chp_c_down_loop:
    call chat_history_down
    CHP_EAX_IS 1
    lea  rcx, [chatBuf]
    mov  rdx, [r12]
    call rp_streq
    and  ebx, eax
    CHP_CHK [chatLen], 7
    add  r12, 8
    dec  r13d
    jnz  .chp_c_down_loop
    CHP_CHK [chatHistPos], 1
    CHP_BUF_EQ chpH9
    call chat_history_down
    CHP_EAX_IS 1
    CHP_CHK [chatHistPos], 0
    CHP_BUF_EQ chpDraftC
    CHP_CHK [chatLen], 7
    CHP_DRAFT_EQ chpDraftC
    CHP_CHK [chatHistDraftLen], 7

    ; ================= D) draft preserve with MY DRAFT ======================
    call chp_zero_hist
    mov  rcx, [chpHistStrs]
    call chat_history_add
    mov  rcx, [chpHistStrs+8]
    call chat_history_add
    mov  rcx, [chpHistStrs+16]
    call chat_history_add
    CHP_CHK [chatHistTotal], 3
    lea  rcx, [chpMyDraft]
    call chat_set_input
    CHP_CHK [chatLen], 8
    CHP_BUF_EQ chpMyDraft
    call chat_history_up
    CHP_EAX_IS 1
    CHP_CHK [chatHistPos], 1
    CHP_BUF_EQ chpH2
    CHP_DRAFT_EQ chpMyDraft
    CHP_CHK [chatHistDraftLen], 8
    call chat_history_up
    CHP_EAX_IS 1
    CHP_CHK [chatHistPos], 2
    CHP_BUF_EQ chpH1
    CHP_DRAFT_EQ chpMyDraft
    CHP_CHK [chatHistDraftLen], 8
    call chat_history_down
    CHP_EAX_IS 1
    CHP_CHK [chatHistPos], 1
    CHP_BUF_EQ chpH2
    CHP_DRAFT_EQ chpMyDraft
    CHP_CHK [chatHistDraftLen], 8
    call chat_history_down
    CHP_EAX_IS 1
    CHP_CHK [chatHistPos], 0
    CHP_BUF_EQ chpMyDraft
    CHP_CHK [chatLen], 8
    CHP_DRAFT_EQ chpMyDraft
    CHP_CHK [chatHistDraftLen], 8
    call chat_history_down
    CHP_EAX_IS 0
    CHP_CHK [chatHistPos], 0
    CHP_BUF_EQ chpMyDraft
    CHP_CHK [chatLen], 8
    CHP_DRAFT_EQ chpMyDraft
    CHP_CHK [chatHistDraftLen], 8

    ; ================= E) empty submit adds nothing, closes input ===========
    call chp_zero_hist
    mov  rcx, [chpHistStrs]
    call chat_history_add
    mov  rcx, [chpHistStrs+8]
    call chat_history_add
    CHP_CHK [chatHistTotal], 2
    mov  dword [chatHistPos], 2
    mov  dword [chatHistDraftLen], 0
    mov  dword [chatOpen], 1
    mov  dword [chatLen], 0
    lea  rax, [chatBuf]
    mov  byte [rax], 0
    mov  eax, [chatCount]
    mov  [rsp+CHP_TMP0], eax
    lea  rcx, [chatBuf]
    call chat_submit
    CHP_CHK [chatHistTotal], 2
    CHP_CHK [chatHistPos], 0
    CHP_CHK [chatHistDraftLen], 0
    CHP_CHK [chatOpen], 0
    CHP_CHK [chatLen], 0
    CHP_BUF_EQ chpEmpty
    CHP_SLOT_EQ 0, chpH0
    CHP_SLOT_EQ 1, chpH1
    mov  eax, [chatCount]
    mov  ecx, [rsp+CHP_TMP0]
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax

    ; ================= F) submit while browsing records current entry =======
    call chp_zero_hist
    mov  rcx, [chpHistStrs]
    call chat_history_add
    mov  rcx, [chpHistStrs+8]
    call chat_history_add
    mov  rcx, [chpHistStrs+16]
    call chat_history_add
    lea  rcx, [chpMyDraft]
    call chat_set_input
    mov  dword [chatOpen], 1
    call chat_history_up
    CHP_EAX_IS 1
    CHP_CHK [chatHistPos], 1
    CHP_BUF_EQ chpH2
    mov  eax, [chatCount]
    mov  [rsp+CHP_TMP0], eax
    lea  rcx, [chatBuf]
    call chat_submit
    CHP_CHK [chatHistTotal], 4
    CHP_CHK [chatHistPos], 0
    CHP_CHK [chatHistDraftLen], 0
    CHP_CHK [chatOpen], 0
    CHP_CHK [chatLen], 0
    CHP_BUF_EQ chpEmpty
    CHP_SLOT_EQ 0, chpH0
    CHP_SLOT_EQ 1, chpH1
    CHP_SLOT_EQ 2, chpH2
    CHP_SLOT_EQ 3, chpH2
    mov  eax, [chatCount]
    mov  ecx, [rsp+CHP_TMP0]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    CHP_LASTLINE_EQ chpH2

    ; ================= G) chat_history_key mapping ===========================
    call chp_zero_hist
    lea  rcx, [chpKeyEntry]
    call chat_history_add
    lea  rcx, [chpOrig]
    call chat_set_input
    mov  dword [chatOpen], 1
    mov  ecx, 0x26
    call chat_history_key
    CHP_EAX_IS 1
    CHP_CHK [chatHistPos], 1
    CHP_BUF_EQ chpKeyEntry
    CHP_CHK [chatLen], 9
    CHP_DRAFT_EQ chpOrig
    CHP_CHK [chatHistDraftLen], 4
    mov  ecx, 0x41
    call chat_history_key
    CHP_EAX_IS 0
    CHP_CHK [chatHistTotal], 1
    CHP_CHK [chatHistPos], 1
    CHP_BUF_EQ chpKeyEntry
    CHP_CHK [chatLen], 9
    CHP_DRAFT_EQ chpOrig
    CHP_CHK [chatHistDraftLen], 4
    mov  ecx, 0x0D
    call chat_history_key
    CHP_EAX_IS 0
    CHP_CHK [chatHistTotal], 1
    CHP_CHK [chatHistPos], 1
    CHP_BUF_EQ chpKeyEntry
    CHP_CHK [chatLen], 9
    CHP_DRAFT_EQ chpOrig
    CHP_CHK [chatHistDraftLen], 4
    mov  ecx, 0x28
    call chat_history_key
    CHP_EAX_IS 1
    CHP_CHK [chatHistPos], 0
    CHP_BUF_EQ chpOrig
    CHP_CHK [chatLen], 4
    CHP_DRAFT_EQ chpOrig

    ; ================= single unified restore tail ==========================
.chp_restore:
    cld
    lea  rsi, [rsp+CHP_CHATBUF]
    lea  rdi, [chatBuf]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [rsp+CHP_CMDTOK]
    lea  rdi, [cmdTok]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rsp+CHP_CHATLINES]
    lea  rdi, [chatLines]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [rsp+CHP_HISTBUF]
    lea  rdi, [chatHistBuf]
    mov  ecx, CHATHIST_N*CHATLEN
    rep  movsb
    lea  rsi, [rsp+CHP_HISTDRAFT]
    lea  rdi, [chatHistDraft]
    mov  ecx, CHATLEN
    rep  movsb
    lea  r10, [chpSnapAddrs]
    xor  ecx, ecx
.chp_rest_dw:
    mov  rdx, [r10 + rcx*8]
    mov  eax, [rsp + CHP_SNAP + rcx*4]
    mov  [rdx], eax
    inc  ecx
    cmp  ecx, CHP_DWORDS_N
    jb   .chp_rest_dw
    mov  rax, [rsp+CHP_TOASTSTR]
    mov  [toastStr], rax
    ; ---- verify byte buffers are restored
    lea  rcx, [chatBuf]
    lea  rdx, [rsp+CHP_CHATBUF]
    mov  r8d, CHATLEN
    call rp_memeq
    and  ebx, eax
    lea  rcx, [cmdTok]
    lea  rdx, [rsp+CHP_CMDTOK]
    mov  r8d, 24
    call rp_memeq
    and  ebx, eax
    lea  rcx, [chatLines]
    lea  rdx, [rsp+CHP_CHATLINES]
    mov  r8d, CHATMAX*CHATLEN
    call rp_memeq
    and  ebx, eax
    lea  rcx, [chatHistBuf]
    lea  rdx, [rsp+CHP_HISTBUF]
    mov  r8d, CHATHIST_N*CHATLEN
    call rp_memeq
    and  ebx, eax
    lea  rcx, [chatHistDraft]
    lea  rdx, [rsp+CHP_HISTDRAFT]
    mov  r8d, CHATLEN
    call rp_memeq
    and  ebx, eax
    ; ---- verify all scalar dwords and toastStr
    lea  r10, [chpSnapAddrs]
    xor  ecx, ecx
.chp_chk_dw:
    mov  rdx, [r10 + rcx*8]
    mov  eax, [rdx]
    cmp  eax, [rsp + CHP_SNAP + rcx*4]
    jne  .chp_fail_after
    inc  ecx
    cmp  ecx, CHP_DWORDS_N
    jb   .chp_chk_dw
    mov  rax, [toastStr]
    cmp  rax, [rsp+CHP_TOASTSTR]
    sete al
    movzx eax, al
    and  ebx, eax
    jmp  .chp_store
.chp_fail_after:
    xor  ebx, ebx
.chp_store:
    mov  [chatHistProof], ebx
    add  rsp, CHP_FRAME
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ===========================================================================
; M143 tprel_probe - isolated closure probe for relative /tp coordinates.
;   Playtest frame 20, right after chat_history_probe.  Drives the real
;   chat_exec -> .ce_tp -> chat_add_line path with a fixed baseline pose
;   (pX=40.75, pY=26.0, pZ=40.25; velocity/yaw/pitch fall sentinels) and
;   snapshots every touched/neighbouring field.
;     A) legacy absolute "/tp 30 26 30", "/tp30 26 30", old out-of-range
;        clamp, overflow saturation, old bad forms -> TP NEEDS X Y Z
;     B) fractional base: "/tp ~ ~ ~" -> cells (40,26,40) i.e. 40.5,26,40.5
;     C) "+2 +1 -3", "10 ~ ~2", lower/upper clamps, padded/trailing spaces,
;        "/tp30 ~ ~1", "/tp~2 ~1 ~-3", "~0 ~0 ~0"
;     D) enormous relative offsets (~999... up / ~-999... down) clamp with
;        no wrap or crash
;     E) every malformed form (Up-only bad table + old bad table) returns
;        TP NEEDS X Y Z, +1 chatCount, chatHold=600, pose/eyes/vel/yaw/fall
;        fields bit-identical
;   Entry snapshot: 59 dwords (M140/M142 table + extra player fields),
;   toastStr, chatBuf 72 B, cmdTok 24 B, chatLines 288 B, chatHistBuf 576 B,
;   chatHistDraft 72 B.  Unified restore tail writes all back, verifies byte
;   arrays/dwords/toastStr, then stores strict AND ebx into tprelProof.
;   5 pushes (40 B) + 1536 B frame: rsp aligned at calls, [rsp..31] free.
; ===========================================================================
%define TPR_SNAP       32
%define TPR_DWORDS_N   59
%define TPR_TOASTSTR   272
%define TPR_CHATBUF    280
%define TPR_CMDTOK     352
%define TPR_CHATLINES  376
%define TPR_HISTBUF    664
%define TPR_HISTDRAFT  1240
%define TPR_TMP0       1312
%define TPR_FRAME      1536
%define TPR_BAD_N      30

%macro TPR_EAX_IS 1
    cmp  eax, %1
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro

%macro TPR_CHK 2
    mov  eax, %1
    cmp  eax, %2
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro

%macro TPR_SET_BASE_POSE 0
    mov  dword [pX], 0x42230000       ; 40.75
    mov  dword [pY], 0x41D00000       ; 26.0
    mov  dword [pZ], 0x42210000       ; 40.25
    mov  dword [pEyeX], 0x42230000
    mov  dword [pEyeY], 0x41DCF5C3    ; 26.0 + 1.62
    mov  dword [pEyeZ], 0x42210000
    mov  dword [pVX], 0x3FC00000      ; 1.5
    mov  dword [pVY], 0xC0100000      ; -2.25
    mov  dword [pVZ], 0x40700000      ; 3.75
    mov  dword [pYaw], 0x3F000000     ; 0.5
    mov  dword [pPitch], 0xBE800000   ; -0.25
    mov  dword [pOnGround], 1
    mov  dword [pFallStart], 0x40000000 ; 2.0 sentinel
%endmacro

%macro TPR_CHK_STATIC 0
    TPR_CHK [pVX], 0x3FC00000
    TPR_CHK [pVY], 0xC0100000
    TPR_CHK [pVZ], 0x40700000
    TPR_CHK [pYaw], 0x3F000000
    TPR_CHK [pPitch], 0xBE800000
    TPR_CHK [pOnGround], 1
    TPR_CHK [pFallStart], 0x40000000
%endmacro

%macro TPR_CHK_BASE_POSE 0
    TPR_CHK [pX], 0x42230000
    TPR_CHK [pY], 0x41D00000
    TPR_CHK [pZ], 0x42210000
    TPR_CHK [pEyeX], 0x42230000
    TPR_CHK [pEyeY], 0x41DCF5C3
    TPR_CHK [pEyeZ], 0x42210000
    TPR_CHK_STATIC
%endmacro

%macro TPR_CHK_POS 3
    mov  eax, %1
    cvtsi2ss xmm0, eax
    addss xmm0, [half]
    movd eax, xmm0
    cmp  eax, [pX]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, %2
    cvtsi2ss xmm0, eax
    movd eax, xmm0
    cmp  eax, [pY]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, %3
    cvtsi2ss xmm0, eax
    addss xmm0, [half]
    movd eax, xmm0
    cmp  eax, [pZ]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [pX]
    cmp  eax, [pEyeX]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [pZ]
    cmp  eax, [pEyeZ]
    sete al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [pY]
    addss xmm0, [one62]
    movd eax, xmm0
    cmp  eax, [pEyeY]
    sete al
    movzx eax, al
    and  ebx, eax
%endmacro

%macro TPR_CALL_TP_OK 4
    TPR_SET_BASE_POSE
    mov  eax, [chatCount]
    mov  [rsp+TPR_TMP0], eax
    lea  rcx, [%1]
    call chat_exec
    TPR_EAX_IS 1
    mov  eax, [chatCount]
    mov  ecx, [rsp+TPR_TMP0]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    TPR_CHK [chatHold], 600
    lea  rdx, [szChatTp]
    call ga_line_eq
    and  ebx, eax
    TPR_CHK_POS %2, %3, %4
    TPR_CHK_STATIC
%endmacro

%macro TPR_RUN_BAD_TABLE 2
    lea  r12, [%1]
    mov  r13d, %2
%%loop:
    TPR_SET_BASE_POSE
    mov  eax, [chatCount]
    mov  [rsp+TPR_TMP0], eax
    mov  rcx, [r12]
    call chat_exec
    TPR_EAX_IS 1
    mov  eax, [chatCount]
    mov  ecx, [rsp+TPR_TMP0]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    TPR_CHK [chatHold], 600
    lea  rdx, [szChatBadTp]
    call ga_line_eq
    and  ebx, eax
    TPR_CHK_BASE_POSE
    add  r12, 8
    dec  r13d
    jnz  %%loop
%endmacro

tprel_probe:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub  rsp, TPR_FRAME
    cld
    mov  dword [tprelProof], 0
    mov  ebx, 1
    ; ---- entry snapshot: 59 scalar dwords, toastStr and five byte arrays
    lea  r10, [tprSnapAddrs]
    xor  ecx, ecx
.tpr_snap_dw:
    mov  rdx, [r10 + rcx*8]
    mov  eax, [rdx]
    mov  [rsp + TPR_SNAP + rcx*4], eax
    inc  ecx
    cmp  ecx, TPR_DWORDS_N
    jb   .tpr_snap_dw
    mov  rax, [toastStr]
    mov  [rsp+TPR_TOASTSTR], rax
    lea  rsi, [chatBuf]
    lea  rdi, [rsp+TPR_CHATBUF]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [cmdTok]
    lea  rdi, [rsp+TPR_CMDTOK]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [chatLines]
    lea  rdi, [rsp+TPR_CHATLINES]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [chatHistBuf]
    lea  rdi, [rsp+TPR_HISTBUF]
    mov  ecx, CHATHIST_N*CHATLEN
    rep  movsb
    lea  rsi, [chatHistDraft]
    lea  rdi, [rsp+TPR_HISTDRAFT]
    mov  ecx, CHATLEN
    rep  movsb

    ; ================= A) legacy absolute /tp ===============================
    TPR_SET_BASE_POSE
    lea  rcx, [tprCmdAbs]
    call chat_exec
    TPR_CALL_TP_OK tprCmdAbs, 30, 26, 30
    TPR_CALL_TP_OK tprCmdAbsNoSpace, 30, 26, 30
    TPR_CALL_TP_OK tprCmdAbsFar, 79, 63, 79
    TPR_CALL_TP_OK tprCmdAbsHuge, 79, 63, 79
    TPR_RUN_BAD_TABLE tprOldBadCmds, 5

    ; ================= B) fractional base, bare tildes =====================
    TPR_CALL_TP_OK tprCmdRel0, 40, 26, 40

    ; ================= C) mixed offsets, clamps, spacing, prefixes ==========
    TPR_CALL_TP_OK tprCmdMix, 42, 27, 37
    TPR_CALL_TP_OK tprCmdMixAbs, 10, 26, 42
    TPR_CALL_TP_OK tprCmdRelDown, 0, 0, 0
    TPR_CALL_TP_OK tprCmdRelUp, 79, 63, 79
    TPR_CALL_TP_OK tprCmdRelSpaced, 42, 27, 37
    TPR_CALL_TP_OK tprCmdMixPrefix, 30, 26, 41
    TPR_CALL_TP_OK tprCmdRelPrefix, 42, 27, 37
    TPR_CALL_TP_OK tprCmdRelZero, 40, 26, 40

    ; ================= D) enormous relative offsets =========================
    TPR_CALL_TP_OK tprCmdHugePos, 79, 63, 79
    TPR_CALL_TP_OK tprCmdHugeNeg, 0, 0, 0

    ; ================= E) all malformed forms ===============================
    TPR_RUN_BAD_TABLE tprBadCmds, TPR_BAD_N

    ; ================= single unified restore tail ==========================
.tpr_restore:
    cld
    lea  rsi, [rsp+TPR_CHATBUF]
    lea  rdi, [chatBuf]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [rsp+TPR_CMDTOK]
    lea  rdi, [cmdTok]
    mov  ecx, 24
    rep  movsb
    lea  rsi, [rsp+TPR_CHATLINES]
    lea  rdi, [chatLines]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [rsp+TPR_HISTBUF]
    lea  rdi, [chatHistBuf]
    mov  ecx, CHATHIST_N*CHATLEN
    rep  movsb
    lea  rsi, [rsp+TPR_HISTDRAFT]
    lea  rdi, [chatHistDraft]
    mov  ecx, CHATLEN
    rep  movsb
    lea  r10, [tprSnapAddrs]
    xor  ecx, ecx
.tpr_rest_dw:
    mov  rdx, [r10 + rcx*8]
    mov  eax, [rsp + TPR_SNAP + rcx*4]
    mov  [rdx], eax
    inc  ecx
    cmp  ecx, TPR_DWORDS_N
    jb   .tpr_rest_dw
    mov  rax, [rsp+TPR_TOASTSTR]
    mov  [toastStr], rax
    ; ---- verify every restored byte array
    lea  rcx, [chatBuf]
    lea  rdx, [rsp+TPR_CHATBUF]
    mov  r8d, CHATLEN
    call rp_memeq
    and  ebx, eax
    lea  rcx, [cmdTok]
    lea  rdx, [rsp+TPR_CMDTOK]
    mov  r8d, 24
    call rp_memeq
    and  ebx, eax
    lea  rcx, [chatLines]
    lea  rdx, [rsp+TPR_CHATLINES]
    mov  r8d, CHATMAX*CHATLEN
    call rp_memeq
    and  ebx, eax
    lea  rcx, [chatHistBuf]
    lea  rdx, [rsp+TPR_HISTBUF]
    mov  r8d, CHATHIST_N*CHATLEN
    call rp_memeq
    and  ebx, eax
    lea  rcx, [chatHistDraft]
    lea  rdx, [rsp+TPR_HISTDRAFT]
    mov  r8d, CHATLEN
    call rp_memeq
    and  ebx, eax
    ; ---- verify every scalar dword and toastStr
    lea  r10, [tprSnapAddrs]
    xor  ecx, ecx
.tpr_chk_dw:
    mov  rdx, [r10 + rcx*8]
    mov  eax, [rdx]
    cmp  eax, [rsp + TPR_SNAP + rcx*4]
    jne  .tpr_fail_after
    inc  ecx
    cmp  ecx, TPR_DWORDS_N
    jb   .tpr_chk_dw
    mov  rax, [toastStr]
    cmp  rax, [rsp+TPR_TOASTSTR]
    sete al
    movzx eax, al
    and  ebx, eax
    jmp  .tpr_store
.tpr_fail_after:
    xor  ebx, ebx
.tpr_store:
    mov  [tprelProof], ebx
    add  rsp, TPR_FRAME
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

append_str:
    ; ---- never walk past the log buffer: the whole run's evidence is written in
    ;      one go at the end, so an overflow used to crash silently and leave the
    ;      previous run's file in place, which reads as "the new probe is missing"
    lea  rax, [logbuf + LOGBUF - 2]
    cmp  rdi, rax
    jae  .done
    mov  al, [rsi]
    test al, al
    jz   .done
    mov  [rdi], al
    inc  rsi
    inc  rdi
    jmp  append_str
.done:
    ret

append_u64:
    lea  rsi, [ntmp+31]
    mov  byte [rsi], 0
    mov  rcx, 10
.loop:
    dec  rsi
    xor  edx, edx
    div  rcx
    add  dl, '0'
    mov  [rsi], dl
    test rax, rax
    jnz  .loop
.copy:
    lea  rdx, [logbuf + LOGBUF - 2]
    cmp  rdi, rdx
    jae  .end
    mov  al, [rsi]
    test al, al
    jz   .end
    mov  [rdi], al
    inc  rsi
    inc  rdi
    jmp  .copy
.end:
    ret

; ---------------------------------------------------------------------------
; pick_block_from_hit - M141: ECX = block id. Picks the first hotbar slot
;   (0..5) whose id matches and whose count is > 0: writes selSlot=slot,
;   selBlock=id, returns EAX=1. Only real block ids 1..15 and 23 are
;   accepted; invalid ids, no match or zero stock return EAX=0 and leave
;   selSlot/selBlock/hotbar/hotbarCount/hotbarDur untouched. Does not call
;   refresh_selection. Volatile registers only; leaf helper.
; ---------------------------------------------------------------------------
global pick_block_from_hit
pick_block_from_hit:
    mov  eax, ecx
    test eax, eax
    jz   .pfh_fail
    cmp  eax, 15
    jbe  .pfh_scan
    cmp  eax, 23
    jne  .pfh_fail
.pfh_scan:
    lea  r9, [hotbar]
    lea  r10, [hotbarCount]
    xor  edx, edx
.pfh_loop:
    cmp  dword [r9 + rdx*4], ecx
    jne  .pfh_next
    cmp  dword [r10 + rdx*4], 0
    jle  .pfh_next
    mov  [selSlot], edx
    mov  [selBlock], ecx
    mov  eax, 1
    ret
.pfh_next:
    inc  edx
    cmp  edx, 6
    jb   .pfh_loop
.pfh_fail:
    xor  eax, eax
    ret

; ---------------------------------------------------------------------------
; pick_block_action - M141: middle-click pick. Calls the real ray_hit; on a
;   miss returns EAX=0. Reads hitX/hitY/hitZ through world_get_block (0 also
;   returns 0), then hands the block id to pick_block_from_hit and returns
;   its result. Volatile registers only; 40 B stack keeps rsp 16-aligned.
; ---------------------------------------------------------------------------
global pick_block_action
pick_block_action:
    sub  rsp, 40
    call ray_hit
    test eax, eax
    jz   .pba_fail
    mov  ecx, [hitX]
    mov  edx, [hitY]
    mov  r8d, [hitZ]
    call world_get_block
    test eax, eax
    jz   .pba_fail
    mov  ecx, eax
    call pick_block_from_hit
    add  rsp, 40
    ret
.pba_fail:
    xor  eax, eax
    add  rsp, 40
    ret

; ---------------------------------------------------------------------------
; handle_hotbar - digits 1..6 pick the block to place, left click digs,
;                 right click places the selected block next to the hit one
; ---------------------------------------------------------------------------
; ---------------------------------------------------------------------------
; mine_seconds - ECX = block id, XMM0 = seconds to break it with the item in
;   hand. A wood pick (17) halves stone/cobble/bricks, a stone pick (18)
;   quarters them. (M43; tier split M51)
; ---------------------------------------------------------------------------
mine_seconds:
    ; ---- M105: real blocks 0..15 and wool 23 index mineTable
    cmp  ecx, 15
    jbe  .ms_ok
    cmp  ecx, B_WOOL
    je   .ms_ok
    xor  ecx, ecx
.ms_ok:
    lea  rax, [mineTable]
    mov  edx, ecx
    shl  edx, 2
    movss xmm0, [rax + rdx]
    mov  eax, [selBlock]
    cmp  eax, 17                    ; M49: wood pick
    jb   .ms_done
    cmp  ecx, 1
    je   .ms_half
    cmp  ecx, 9
    je   .ms_half
    cmp  ecx, 12                    ; M49: stone bricks
    je   .ms_half
    cmp  ecx, 14                    ; M57: mossy cobblestone
    jne  .ms_done
.ms_half:
    cmp  eax, 18                    ; M51: stone pick is faster than wood
    jb   .ms_wood
    mulss xmm0, [mineQuarter]
    jmp  .ms_done
.ms_wood:
    mulss xmm0, [half]
.ms_done:
    ret

; ---------------------------------------------------------------------------
; mine_step - XMM0 = dt, ECX = block id under the crosshair. EAX = 1 once the
;   hold has lasted the block's break time. A different target resets progress.
; ---------------------------------------------------------------------------
mine_step:
    sub  rsp, 40
    movss [mineDt], xmm0            ; M48 review: not in the caller shadow space
    mov  eax, [hitX]
    cmp  eax, [mineTX]
    jne  .mt_new
    mov  eax, [hitY]
    cmp  eax, [mineTY]
    jne  .mt_new
    mov  eax, [hitZ]
    cmp  eax, [mineTZ]
    je   .mt_same
.mt_new:
    mov  eax, [hitX]
    mov  [mineTX], eax
    mov  eax, [hitY]
    mov  [mineTY], eax
    mov  eax, [hitZ]
    mov  [mineTZ], eax
    xorps xmm0, xmm0
    movss [mineProg], xmm0
    mov  dword [mineMsgShown], 0    ; new target: the "needs a pick" line may show again
.mt_same:
    call can_mine
    test eax, eax
    jz   .mt_nomine
    call mine_seconds
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jbe  .mt_nomine
    movss xmm1, [mineDt]
    divss xmm1, xmm0
    movss xmm0, [mineProg]
    addss xmm0, xmm1
    comiss xmm0, [one]
    jb   .mt_store
    xorps xmm0, xmm0
    movss [mineProg], xmm0
    mov  eax, 1
    jmp  .mt_out
.mt_store:
    movss [mineProg], xmm0
    xor  eax, eax
    jmp  .mt_out
.mt_nomine:
    xorps xmm0, xmm0
    movss [mineProg], xmm0
    mov  eax, 2                     ; M48 review: "denied" so the caller can tell the player
.mt_out:
    add  rsp, 40
    ret


; ---------------------------------------------------------------------------
; select_hotbar_slot - M138: ECX = hotbar slot 0..5. Makes that slot the
;   selected one: writes selSlot=ECX and calls refresh_selection so
;   selBlock = hotbar[ECX] (0 when the slot is empty). Returns EAX=1.
;   ECX < 0 or ECX > 5 (unsigned compare against 6 rejects both) returns
;   EAX=0 and leaves selSlot/selBlock untouched. Volatile registers only;
;   rsp stays 16-byte aligned with 32 B home space for the call.
; ---------------------------------------------------------------------------
global select_hotbar_slot
select_hotbar_slot:
    cmp  ecx, 6
    jae  .shs_bad
    mov  [selSlot], ecx
    sub  rsp, 40
    call refresh_selection          ; selBlock = hotbar[selSlot] (empty -> 0)
    add  rsp, 40
    mov  eax, 1
    ret
.shs_bad:
    xor  eax, eax
    ret

; ---------------------------------------------------------------------------
; hotbar_key_down - M138: ECX = virtual-key code from the real input loop.
;   '1'..'6' (VK 0x31..0x36) map to hotbar slots 0..5 (slot = VK - 0x31) and
;   go straight through select_hotbar_slot; any other key returns EAX=0 and
;   leaves the selection untouched. Volatile registers only (tail call, no
;   extra stack frame needed).
; ---------------------------------------------------------------------------
global hotbar_key_down
hotbar_key_down:
    mov  eax, ecx
    sub  eax, 0x31
    cmp  eax, 5
    ja   .hkd_bad                   ; also rejects VK < 0x31 (wraps huge)
    mov  ecx, eax
    jmp  select_hotbar_slot
.hkd_bad:
    xor  eax, eax
    ret


handle_hotbar:
    push rbx
    push r12
    push r13
    sub  rsp, 48                     ; keep rsp 16-aligned for the GL path inside dig/place

    ; ---- M115: Q drops one item from the selected hotbar slot. Edge
    ;      detected against dropPrev so holding Q drops only once per press.
    ;      M117: scripted runs (selftest/playtest/shot/grab) never read the
    ;      real Q key, so a foreground selftest with Q held cannot drop stock.
    cmp  dword [scriptMode], 0
    jne  .hb_no_drop
    mov  ecx, 0x51                  ; VK_Q
    WINAPI GetAsyncKeyState
    xor  edx, edx
    test ax, 0x8000
    setnz dl
    mov  eax, [dropPrev]
    mov  [dropPrev], edx
    not  eax
    and  eax, edx
    test eax, eax
    jz   .hb_no_drop
    mov  ecx, 0x10                  ; M139: VK_SHIFT decides whole stack vs one
    WINAPI GetAsyncKeyState
    mov  ecx, eax                   ; raw result: high bit 0x8000 = Shift held
    call q_drop_dispatch
.hb_no_drop:

    xor  r13d, r13d
.hb_dig:
    ; ---- M138: '1'..'6' (VK 0x31..0x36) directly select hotbar slots 0..5,
    ;      empty or not: hotbar_key_down maps the VK and calls
    ;      select_hotbar_slot, whose refresh_selection turns an empty slot
    ;      into selBlock=0. Re-pressing a held key is idempotent; the first
    ;      held key (lowest slot) wins, same as the old polling loop.
    mov  ecx, r13d
    add  ecx, 0x31
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .hb_next
    mov  ecx, r13d
    add  ecx, 0x31
    call hotbar_key_down
    jmp  .hb_mouse
.hb_next:
    inc  r13d
    cmp  r13d, 6
    jl   .hb_dig
.hb_mouse:
    xor  ebx, ebx
    mov  ecx, 0x01
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .hb_m2
    or   ebx, 1
.hb_m2:
    mov  ecx, 0x02
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .hb_m3
    or   ebx, 2
.hb_m3:
    mov  ecx, 0x04                  ; M141: middle button picks the aimed block
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .hb_m4
    or   ebx, 16
.hb_m4:
    mov  eax, [mousePrev]
    mov  [mousePrev], ebx
    mov  r12d, ebx                  ; M43: current (held) button state
    not  eax
    and  ebx, eax                   ; freshly pressed bits
    test ebx, 16                    ; M141: only a fresh middle press picks
    jz   .hb_no_pick
    call pick_block_action
.hb_no_pick:
    ; ---- M43: hold-to-mine on the left button. Progress builds while the
    ;      crosshair stays on the same block; releasing or looking elsewhere
    ;      drops it. Right click (place) is still edge-triggered.
    test r12d, 1
    jnz  .hb_holding
    mov  dword [mineTX], -999
    mov  dword [mineMsgShown], 0
    xorps xmm0, xmm0
    movss [mineProg], xmm0
    jmp  .hb_right
.hb_holding:
    call ray_hit
    test eax, eax
    jz   .hb_reset_mine
    mov  ecx, [hitX]
    mov  edx, [hitY]
    mov  r8d, [hitZ]
    call world_get_block
    test eax, eax
    jz   .hb_reset_mine
    mov  ecx, eax
    movss xmm0, [entDt]
    call mine_step
    cmp  eax, 2
    je   .hb_denied
    test eax, eax
    jz   .hb_right
    call dig_selected
    jmp  .hb_right
.hb_denied:
    ; ---- M48 review: a denied hold used to be silent; say it once per target
    cmp  dword [mineMsgShown], 0
    jne  .hb_right
    mov  dword [mineMsgShown], 1
    lea  rcx, [szNeedPick]
    call chat_add_line
    jmp  .hb_right
.hb_reset_mine:
    mov  dword [mineTX], -999
    xorps xmm0, xmm0
    movss [mineProg], xmm0
.hb_right:
    test ebx, 2
    jz   .hb_out
    call use_selected               ; M134: right-click dispatch (wear/repair/eat/place)
.hb_out:
    add  rsp, 48
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; use_selected - M134: the real right-click action for the selected item.
;   tunic (22) -> equip_armor + TUNIC EQUIPPED on success
;   leather (20) -> repair_armor + TUNIC REPAIRED on success; when it cannot
;                   repair, fall through to the old place_selected path (which
;                   rejects non-placeable ids, so leather still does nothing)
;   apple (19) / porkchop (21) -> eat_selected
;   anything else -> place_selected
;   EAX = 1 when a tunic was worn or leather repaired, 0 otherwise.
;   Volatile registers only; stack keeps the Win64 call alignment.
; ---------------------------------------------------------------------------
use_selected:
    sub  rsp, 40
    mov  eax, [selBlock]
    cmp  eax, 22
    je   .us_equip
    cmp  eax, 20
    je   .us_repair
    cmp  eax, 19
    je   .us_eat
    cmp  eax, 21
    je   .us_eat
    jmp  .us_place
.us_equip:
    call equip_armor
    test eax, eax
    jz   .us_done
    lea  rcx, [szToastEquip]
    call toast_show
    mov  eax, 1
    jmp  .us_done
.us_repair:
    call repair_armor
    test eax, eax
    jz   .us_place
    lea  rcx, [szToastRepair]
    call toast_show
    mov  eax, 1
    jmp  .us_done
.us_eat:
    call eat_selected
    xor  eax, eax
    jmp  .us_done
.us_place:
    call place_selected
    xor  eax, eax
.us_done:
    add  rsp, 40
    ret

; ---------------------------------------------------------------------------
; set_sel_block - ECX = block type. Sets selBlock and moves selSlot onto the
;                 matching hotbar slot (or back to 0 when the block is not in
;                 the hotbar). Everything that changes the selected block goes
;                 through here, otherwise the hotbar highlight lies about what
;                 will be placed.
; ---------------------------------------------------------------------------
set_sel_block:
    xor  edx, edx
.ssb_loop:
    cmp  edx, 6
    jge  .ssb_missing
    lea  rax, [hotbar]
    mov  eax, [rax + rdx*4]
    cmp  eax, ecx
    je   .ssb_found
    inc  edx
    jmp  .ssb_loop
.ssb_missing:
    ; ---- not carried: this used to conjure 64 of it into a free slot, which
    ;      is what made the whole bag creative mode. Now it is a no-op and the
    ;      current selection stays put.
    ret
.ssb_found:
    mov  [selBlock], ecx
    mov  [selSlot], edx
    ret

; ---------------------------------------------------------------------------
; hotbar_cycle - M112/M114: ECX = signed step (wheel sends +1 / -1).
;   The step is first reduced as a signed remainder modulo 6 (cdq/idiv 6):
;   r = ECX % 6 in -5..5, so even INT_MIN or +2000000000 costs O(1) setup.
;   If r == 0 (ECX multiple of 6, including ECX=0 / +-6) there is no movement:
;   leave selBlock/selSlot alone and return EAX=0.
;   Otherwise walk at most 6 times, each time idx = (idx + r) mod 6 (negative
;   normalized into 0..5), starting from selSlot. The first stocked slot
;   (hotbar[idx] != 0 and hotbarCount[idx] > 0) becomes the selection:
;   selBlock = hotbar[idx], selSlot = idx, EAX = 1. If every visited slot is
;   empty nothing changes and EAX = 0. For r not coprime with 6 (+-2, +-3,
;   +-4) only the slots on that step's cycle are visited (e.g. +2 from slot 0
;   visits 2,4,0,... up to 6 probes), never an unbounded loop. Inventory
;   counts/ids are never touched. Leaf helper, volatile registers only.
; ---------------------------------------------------------------------------
hotbar_cycle:
    mov  eax, ecx
    cdq                             ; EDX:EAX = sign-extended signed step
    mov  ecx, 6
    idiv ecx                        ; EDX = signed remainder in -5..5
    test edx, edx
    jnz  .hc_nonzero
    xor  eax, eax                   ; step is a multiple of 6: no displacement
    ret
.hc_nonzero:
    mov  r11d, edx
    mov  r10d, [selSlot]
    mov  r9d, 6
.hc_next:
    add  r10d, r11d
.hc_norm_hi:
    cmp  r10d, 6
    jl   .hc_norm_lo
    sub  r10d, 6
    jmp  .hc_norm_hi
.hc_norm_lo:
    cmp  r10d, 0
    jge  .hc_test
    add  r10d, 6
    jmp  .hc_norm_lo
.hc_test:
    lea  rax, [hotbar]
    mov  edx, [rax + r10*4]
    test edx, edx
    jz   .hc_skip
    lea  rax, [hotbarCount]
    cmp  dword [rax + r10*4], 0
    jle  .hc_skip
    mov  [selBlock], edx
    mov  [selSlot], r10d
    mov  eax, 1
    ret
.hc_skip:
    dec  r9d
    jnz  .hc_next
    xor  eax, eax
    ret

; ---------------------------------------------------------------------------
; drop_selected - M115: Q drops one item from the selected hotbar slot.
;   Requires selSlot 0..5, hotbar[slot] a valid item id 1..23, and
;   hotbarCount[slot] > 0; otherwise returns EAX=0 and changes nothing.
;   M117: the drop is spawned FIRST (item_spawn_delay returns EAX=1/0). Only
;   when a slot was really allocated is the stock decremented; an empty pool
;   (or rejected coordinates) returns EAX=0 and leaves hotbar/selSlot/
;   selBlock/dur/count untouched. On success the count is decremented and,
;   when it hits zero, id/count/dur are cleared and refresh_selection runs.
;   Spawn point is 0.8 blocks forward (-sin yaw, -cos yaw) and 1.0 above the
;   feet, clamped to x,z in [0.5, WX-0.5/WZ-0.5] (79.5) and y in [0.5, 63.5]
;   so a drop at the world edge stays inside the 80x64x80 world. It carries
;   a DROP_DELAY_TICKS pickup delay. EAX=1 when a drop was spawned.
; ---------------------------------------------------------------------------
global drop_selected
drop_selected:
    push rbx
    push r12
    push r13
    sub  rsp, 48
    mov  eax, [selSlot]
    cmp  eax, 5
    ja   .ds_fail
    mov  r12d, eax
    lea  rdx, [hotbar]
    mov  eax, [rdx + r12*4]
    test eax, eax
    jz   .ds_fail
    cmp  eax, 23
    ja   .ds_fail
    mov  r13d, eax
    lea  rdx, [hotbarCount]
    mov  ecx, [rdx + r12*4]
    test ecx, ecx
    jle  .ds_fail
    ; ---- forward is (-sin(yaw), -cos(yaw)), matching player_tick; M117 clamps
    ;      every axis into the world so a drop at the edge cannot fall outside
    movss xmm0, [pYaw]
    call sinf
    xorps xmm1, xmm1
    subss xmm1, xmm0
    mulss xmm1, [dropFwd]
    addss xmm1, [pX]
    maxss xmm1, [half]              ; x >= 0.5
    minss xmm1, [dropMaxX]          ; x <= 79.5 (WX - 0.5)
    movss [rsp+32], xmm1
    movss xmm0, [pYaw]
    call cosf
    xorps xmm1, xmm1
    subss xmm1, xmm0
    mulss xmm1, [dropFwd]
    addss xmm1, [pZ]
    maxss xmm1, [half]              ; z >= 0.5
    minss xmm1, [dropMaxZ]          ; z <= 79.5 (WZ - 0.5)
    movss [rsp+36], xmm1
    movss xmm0, [rsp+32]
    movss xmm1, [pY]
    addss xmm1, [dropUp]
    maxss xmm1, [half]              ; y >= 0.5
    minss xmm1, [dropMaxY]          ; y <= 63.5 (SY - 0.5)
    movss xmm2, [rsp+36]
    mov  eax, r13d
    mov  edx, DROP_DELAY_TICKS
    call item_spawn_delay
    test eax, eax
    jz   .ds_fail                   ; M117: pool full -> no stock is consumed
    ; ---- M117: only a real spawn consumes stock
    lea  rdx, [hotbarCount]
    mov  ecx, [rdx + r12*4]
    dec  ecx
    mov  [rdx + r12*4], ecx
    test ecx, ecx
    jnz  .ds_ok
    lea  rdx, [hotbar]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [hotbarDur]
    mov  dword [rdx + r12*4], 0
    call refresh_selection
.ds_ok:
    mov  eax, 1
    jmp  .ds_out
.ds_fail:
    xor  eax, eax
.ds_out:
    add  rsp, 48
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; drop_stack_selected - M139: Shift+Q drops the whole selected stack.
;   Repeatedly calls the real drop_selected until the selected slot is empty
;   (drop_selected clears the slot and refreshes selection so selBlock=0) or
;   drop_selected returns 0 (invalid/empty slot or a full item pool). Each
;   success spawns exactly one real drop and removes exactly one item from the
;   stack; when the pool fills part way the remaining stock and selBlock stay
;   untouched. Returns EAX = number of drops really spawned (0 when nothing
;   was dropped or the selection is invalid). Volatile registers only;
;   stack stays 16-byte aligned with 32 B home space for the calls.
; ---------------------------------------------------------------------------
global drop_stack_selected
drop_stack_selected:
    push rbx
    push r12
    push r13
    sub  rsp, 48
    xor  r12d, r12d
.dss_loop:
    call drop_selected
    test eax, eax
    jz   .dss_done
    inc  r12d
    jmp  .dss_loop
.dss_done:
    mov  eax, r12d
    add  rsp, 48
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; q_drop_dispatch - M139: ECX = raw GetAsyncKeyState(VK_SHIFT) result at the
;   Q rising edge. High bit 0x8000 set (Shift held) -> drop_stack_selected
;   (whole stack); clear (Shift up, even with low bits set) -> drop_selected
;   (the unchanged single-item drop). Tail calls, so the ABI alignment is the
;   caller's. Returns the callee's EAX.
; ---------------------------------------------------------------------------
global q_drop_dispatch
q_drop_dispatch:
    test ecx, 0x8000
    jz   .qdd_single
    jmp  drop_stack_selected
.qdd_single:
    jmp  drop_selected

do_save:
    sub  rsp, 40
    ; ---- photo modes never own the world: `grab ...` runs the interactive
    ;      path with the real save loaded, so a window close during the shot
    ;      must not write the real save back (M30)
    cmp  dword [grabMode], 0
    jne  .ds_skip
    mov  eax, [selBlock]
    mov  [saveSelBlock], eax
    call world_save
    add  rsp, 40
    ret
.ds_skip:
    xor  eax, eax
    add  rsp, 40
    ret

; ---------------------------------------------------------------------------
; settle_world - let gravity blocks fall (repeatedly, a full column needs more
;                than one pass), then rebuild the chunk lists once
; ---------------------------------------------------------------------------
; ---------------------------------------------------------------------------
; hotbar_count_of - ECX = block type, returns EAX = how many are carried
;                   (0 when the block is not in the bag). ECX is preserved.
; ---------------------------------------------------------------------------
global hotbar_count_of
global play_sfx
global tool_punch_power
global regenT
hotbar_count_of:
    xor  edx, edx
.hc_loop:
    cmp  edx, 6
    jge  .hc_no
    lea  rax, [hotbar]
    mov  eax, [rax + rdx*4]
    cmp  eax, ecx
    jne  .hc_next
    lea  rax, [hotbarCount]
    mov  eax, [rax + rdx*4]
    ret
.hc_next:
    inc  edx
    jmp  .hc_loop
.hc_no:
    xor  eax, eax
    ret

; ---------------------------------------------------------------------------
; hotbar_slot_of - ECX = block type, returns EAX = slot index or -1.
; ---------------------------------------------------------------------------
hotbar_slot_of:
    xor  edx, edx
.hs_loop:
    cmp  edx, 6
    jge  .hs_no
    lea  rax, [hotbar]
    mov  eax, [rax + rdx*4]
    cmp  eax, ecx
    je   .hs_yes
    inc  edx
    jmp  .hs_loop
.hs_yes:
    mov  eax, edx
    ret
.hs_no:
    mov  eax, -1
    ret

; ---------------------------------------------------------------------------
; hotbar_take_one - ECX = block type. Removes one from its slot and empties
;                   the slot at zero. Returns EAX = 1 when something went,
;                   0 when the bag had none. ECX is preserved.
; ---------------------------------------------------------------------------
hotbar_take_one:
    sub  rsp, 40                    ; M42 review: align before calling the helper
    call hotbar_slot_of
    cmp  eax, -1
    je   .ht_no
    lea  rdx, [hotbarCount]
    mov  edx, [rdx + rax*4]
    test edx, edx
    jz   .ht_no
    dec  edx
    lea  r10, [hotbarCount]
    mov  [r10 + rax*4], edx
    test edx, edx
    jnz  .ht_yes
    lea  r10, [hotbar]
    mov  dword [r10 + rax*4], 0     ; the slot is free again
.ht_yes:
    mov  eax, 1
    add  rsp, 40
    ret
.ht_no:
    xor  eax, eax
    add  rsp, 40
    ret

; ---------------------------------------------------------------------------
; tool_punch_power - EAX = damage one swing does. A wooden pick hits for two,
;                    so a zombie dies in two swings; fists and blocks hit for 1.
; ---------------------------------------------------------------------------
tool_punch_power:
    mov  eax, 1
    cmp  dword [selBlock], 17       ; M49: wood pick
    jne  .tpp_stone
    mov  eax, 2
    ret
.tpp_stone:
    cmp  dword [selBlock], 18       ; M49: stone pick
    jne  .tpp_out
    mov  eax, 3
.tpp_out:
    ret

; ---------------------------------------------------------------------------
; workbench_near - EAX = 1 when block 11 sits within 4 cells horizontally and
;                  2 vertically of the player. /craft needs it for the stone
;                  pick, so "find a table" is an actual step now.
; ---------------------------------------------------------------------------
workbench_near:
    push rbx
    push r12
    push r13
    sub  rsp, 32
    movss xmm0, [pX]
    cvttss2si eax, xmm0
    mov  [rsp+12], eax              ; centre x
    movss xmm0, [pY]
    cvttss2si eax, xmm0
    mov  [rsp+16], eax              ; centre y
    movss xmm0, [pZ]
    cvttss2si eax, xmm0
    mov  [rsp+20], eax              ; centre z
    mov  dword [rsp+0], -4          ; dx
.wn_x:
    cmp  dword [rsp+0], 4
    jg   .wn_no
    mov  dword [rsp+4], -4          ; dz
.wn_z:
    cmp  dword [rsp+4], 4
    jg   .wn_next_x
    mov  dword [rsp+8], -2          ; dy
.wn_y:
    cmp  dword [rsp+8], 2
    jg   .wn_next_z
    mov  ecx, [rsp+12]
    add  ecx, [rsp+0]
    mov  edx, [rsp+16]
    add  edx, [rsp+8]
    mov  r8d, [rsp+20]
    add  r8d, [rsp+4]
    call world_get_block
    cmp  eax, 11
    je   .wn_yes
    inc  dword [rsp+8]
    jmp  .wn_y
.wn_next_z:
    inc  dword [rsp+4]
    jmp  .wn_z
.wn_next_x:
    inc  dword [rsp+0]
    jmp  .wn_x
.wn_yes:
    mov  eax, 1
    jmp  .wn_out
.wn_no:
    xor  eax, eax
.wn_out:
    add  rsp, 32
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; probe_wb_place / probe_wb_clear - the selftest needs a workbench next to the
;   player to prove the stone-pick gate, without leaving it in the world.
; ---------------------------------------------------------------------------
probe_wb_place:
    push rbx
    sub  rsp, 48
    movss xmm0, [pX]
    cvttss2si ecx, xmm0
    add  ecx, 2
    movss xmm0, [pY]
    cvttss2si edx, xmm0
    add  edx, 1
    movss xmm0, [pZ]
    cvttss2si r8d, xmm0
    mov  [wbX], ecx
    mov  [wbY], edx
    mov  [wbZ], r8d
    call world_get_block
    mov  [wbPrev], eax
    mov  ecx, [wbX]
    mov  edx, [wbY]
    mov  r8d, [wbZ]
    mov  r9d, 11
    call world_set_block
    call world_rebuild
    add  rsp, 48
    pop  rbx
    ret
probe_wb_clear:
    sub  rsp, 40
    mov  ecx, [wbX]
    mov  edx, [wbY]
    mov  r8d, [wbZ]
    mov  r9d, [wbPrev]
    call world_set_block
    call world_rebuild
    add  rsp, 40
    ret

; ---------------------------------------------------------------------------
; recipe_take - ECX = recipe index: consume one input, add one output and
;               select it. Returns EAX = 1 when it happened.
;               The panel button and the selftest probe both come through here,
;               so "crafting free blocks" cannot come back through one of them.
; ---------------------------------------------------------------------------
global recipe_take
recipe_take:
    push rbx
    push r12
    push r13
    sub  rsp, 32                    ; 24 + 32 = 56 -> rsp == 0 (mod 16)
    mov  ebx, ecx
    ; ---- M39: some recipes need a workbench within reach (stone pick)
    lea  rdx, [recipeNeedWb]
    cmp  dword [rdx + rbx*4], 0
    je   .rt_gate_ok
    call workbench_near
    test eax, eax
    jz   .rt_no
.rt_gate_ok:
    ; ---- M37: check both inputs (with counts) before consuming anything, so
    ;      a failed craft cannot eat half of the recipe
    lea  rdx, [recipeIn]
    mov  ecx, [rdx + rbx*4]
    call hotbar_count_of            ; ECX is preserved
    lea  rdx, [recipeInN]
    cmp  eax, [rdx + rbx*4]
    jb   .rt_no
    lea  rdx, [recipeIn2]
    mov  r12d, [rdx + rbx*4]        ; second input id, 0 = none
    test r12d, r12d
    jz   .rt_take_first
    mov  ecx, r12d
    call hotbar_count_of
    lea  rdx, [recipeIn2N]
    cmp  eax, [rdx + rbx*4]
    jb   .rt_no
.rt_take_first:
    ; ---- M48 review: snapshot the bag, consume the inputs, then add the
    ;      output. If the output cannot be stored (full bag), restore the
    ;      snapshot: a valid craft whose inputs free a slot still succeeds, and
    ;      a failed one never eats materials.
    xor  ecx, ecx
.rt_snap:
    cmp  ecx, 6
    jge  .rt_snap_done
    lea  rdx, [hotbar]
    mov  eax, [rdx + rcx*4]
    lea  rdx, [recipeSnapIds]
    mov  [rdx + rcx*4], eax
    lea  rdx, [hotbarCount]
    mov  eax, [rdx + rcx*4]
    lea  rdx, [recipeSnapCnt]
    mov  [rdx + rcx*4], eax
    lea  rdx, [hotbarDur]
    mov  eax, [rdx + rcx*4]
    lea  rdx, [recipeSnapDur]
    mov  [rdx + rcx*4], eax
    inc  ecx
    jmp  .rt_snap
.rt_snap_done:
    lea  rdx, [recipeInN]
    mov  r13d, [rdx + rbx*4]
.rt_c1:
    test r13d, r13d
    jz   .rt_take_second
    lea  rdx, [recipeIn]
    mov  ecx, [rdx + rbx*4]
    call hotbar_take_one
    dec  r13d
    jmp  .rt_c1
.rt_take_second:
    test r12d, r12d
    jz   .rt_give
    lea  rdx, [recipeIn2N]
    mov  r13d, [rdx + rbx*4]
.rt_c2:
    test r13d, r13d
    jz   .rt_give
    mov  ecx, r12d
    call hotbar_take_one
    dec  r13d
    jmp  .rt_c2
.rt_give:
    lea  rdx, [recipeOut]
    mov  ecx, [rdx + rbx*4]
    lea  rdx, [recipeOutN]
    mov  edx, [rdx + rbx*4]
    call add_n
    test eax, eax
    jnz  .rt_ok
    ; ---- output did not fit: put the whole bag back and report failure
    xor  ecx, ecx
.rt_undo:
    cmp  ecx, 6
    jge  .rt_no
    lea  rdx, [recipeSnapIds]
    mov  eax, [rdx + rcx*4]
    lea  rdx, [hotbar]
    mov  [rdx + rcx*4], eax
    lea  rdx, [recipeSnapCnt]
    mov  eax, [rdx + rcx*4]
    lea  rdx, [hotbarCount]
    mov  [rdx + rcx*4], eax
    lea  rdx, [recipeSnapDur]
    mov  eax, [rdx + rcx*4]
    lea  rdx, [hotbarDur]
    mov  [rdx + rcx*4], eax
    inc  ecx
    jmp  .rt_undo
.rt_ok:
    lea  rdx, [recipeOut]
    mov  ecx, [rdx + rbx*4]
    call set_sel_block
    ; ---- M76: "CRAFTED <NAME>" toast for the output item (the panel button,
    ;      the selftest probe and the craft photo arg all come through here)
    lea  rdx, [recipeOut]
    mov  ecx, [rdx + rbx*4]
    call toast_show_crafted
    mov  eax, 1
    jmp  .rt_out
.rt_no:
    xor  eax, eax
.rt_out:
    add  rsp, 32
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; add_to_hotbar - ECX = block type. Stacks onto the matching slot, otherwise
;                 takes a free one. This is what makes digging mean something:
;                 the six hotbar slots are the inventory for now.
; ---------------------------------------------------------------------------
; ---------------------------------------------------------------------------
; add_n - ECX = block/item type, EDX = how many. Used by the `stock` photo booth
;   and /give.  M95/M96: callers rely on it being all-or-nothing - a matching
;   stack takes all N; otherwise each add_to_hotbar either opens a free slot or
;   stacks into the one just opened. M129: non-stacking picks (17/18) used to
;   leave the slots opened by earlier iterations behind when a later
;   add_to_hotbar failed (e.g. /give 17 7 on an empty bag left six wood picks).
;   The entry snapshot below (hotbar[6]+hotbarCount[6]+hotbarDur[6], 72 B in this
;   frame) is copied back before returning 0, so failure is byte-identical to
;   before the call. Returns 1 on success. /give distinguishes "GAVE ITEMS" from
;   "GIVE FAILED - BAG FULL".
; ---------------------------------------------------------------------------
%define AN_SNAP_IDS 32
%define AN_SNAP_CNT 56
%define AN_SNAP_DUR 80
add_n:
    push rbx
    push r12
    sub  rsp, 120                   ; 16 pushed + 120 = 136 -> rsp 0 mod 16;
                                    ; [rsp..31] home free, snapshot 32..103
    mov  ebx, edx
    mov  r12d, ecx
    ; ---- M129 all-or-nothing entry snapshot (volatile regs only)
    xor  r10d, r10d
.an_snap:
    lea  r8, [hotbar]
    mov  eax, [r8 + r10*4]
    mov  [rsp + r10*4 + AN_SNAP_IDS], eax
    lea  r8, [hotbarCount]
    mov  eax, [r8 + r10*4]
    mov  [rsp + r10*4 + AN_SNAP_CNT], eax
    lea  r8, [hotbarDur]
    mov  eax, [r8 + r10*4]
    mov  [rsp + r10*4 + AN_SNAP_DUR], eax
    inc  r10d
    cmp  r10d, 6
    jb   .an_snap
.an_loop:
    test ebx, ebx
    jz   .an_ok
    mov  ecx, r12d
    call add_to_hotbar
    test eax, eax
    jz   .an_fail
    dec  ebx
    jmp  .an_loop
.an_ok:
    mov  eax, 1
    jmp  .an_out
.an_fail:
    ; ---- M129 rollback every slot's id/count/dur before reporting failure.
    xor  r10d, r10d
.an_restore:
    mov  eax, [rsp + r10*4 + AN_SNAP_IDS]
    lea  r8, [hotbar]
    mov  [r8 + r10*4], eax
    mov  eax, [rsp + r10*4 + AN_SNAP_CNT]
    lea  r8, [hotbarCount]
    mov  [r8 + r10*4], eax
    mov  eax, [rsp + r10*4 + AN_SNAP_DUR]
    lea  r8, [hotbarDur]
    mov  [r8 + r10*4], eax
    inc  r10d
    cmp  r10d, 6
    jb   .an_restore
    xor  eax, eax
.an_out:
    add  rsp, 120
    pop  r12
    pop  rbx
    ret

global add_to_hotbar
add_to_hotbar:
    ; ---- M40: picks never stack: their durability lives in the slot.
    ;      M49: only 17/18; stick (16) and apple (19) stack.
    cmp  ecx, 17
    jb   .at_stack
    cmp  ecx, 18
    jbe  .at_free_start
.at_stack:
    xor  edx, edx
.at_find:
    cmp  edx, 6
    jge  .at_free_start
    lea  rax, [hotbar]
    mov  eax, [rax + rdx*4]
    cmp  eax, ecx
    jne  .at_next
    lea  rax, [hotbarCount]
    inc  dword [rax + rdx*4]
    mov  eax, 1
    ret
.at_next:
    inc  edx
    jmp  .at_find
.at_free_start:
    xor  edx, edx
.at_free:
    cmp  edx, 6
    jge  .at_full
    lea  rax, [hotbar]
    cmp  dword [rax + rdx*4], 0
    jne  .at_free_next
    mov  [rax + rdx*4], ecx
    lea  rax, [hotbarCount]
    mov  dword [rax + rdx*4], 1
    ; ---- M40: picks get uses (wood 32, stone 64); everything else 0
    lea  rax, [hotbarDur]
    mov  dword [rax + rdx*4], 0
    cmp  ecx, 17                    ; M49: wood pick
    jne  .at_dur14
    mov  dword [rax + rdx*4], 32
    jmp  .at_dur_ok
.at_dur14:
    cmp  ecx, 18                    ; M49: stone pick
    jne  .at_dur_ok
    mov  dword [rax + rdx*4], 64
.at_dur_ok:
    mov  eax, 1
    ret
.at_free_next:
    inc  edx
    jmp  .at_free
.at_full:
    xor  eax, eax                   ; nothing could be stored: caller keeps the drop
    ret

global settle_world
settle_world:
    ; ECX/EDX = chunk of the edited block. If gravity moved nothing, only that
    ; chunk needs recompiling; a full rebuild is 25 chunks and used to run for
    ; every single dig.
    push rbx
    push rbp
    push r12
    push r13
    sub  rsp, 40                    ; 32 pushed + 40 = 72 -> rsp == 0 (mod 16)
    mov  r12d, ecx
    mov  r13d, edx
    mov  ebx, 16
    xor  ebp, ebp                   ; blocks that moved
.sw_loop:
    call world_update_sand
    test eax, eax
    jz   .sw_done
    add  ebp, eax
    dec  ebx
    jnz  .sw_loop
.sw_done:
    test ebp, ebp
    jnz  .sw_full
    mov  ecx, r12d
    mov  edx, r13d
    call world_rebuild_chunk
    jmp  .sw_out
.sw_full:
    call world_rebuild              ; something fell: it can cross chunks
.sw_out:
    add  rsp, 40
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; regen_step - XMM0 = dt seconds. The player heals one point every 1.5 s while
;   alive and below 20 health. player_hurt resets regenT, so a bite or a fall
;   always restarts the timer. (M41)
; ---------------------------------------------------------------------------
regen_step:
    cmp  dword [pHealth], 0
    jle  .rs_full
    cmp  dword [pHealth], 20
    jge  .rs_full
    movss xmm1, [regenT]
    addss xmm1, xmm0
    comiss xmm1, [regenEvery]
    jb   .rs_store
    subss xmm1, [regenEvery]
    inc  dword [pHealth]
    cmp  dword [pHealth], 20
    jle  .rs_store
    mov  dword [pHealth], 20
.rs_store:
    movss [regenT], xmm1
    ret
.rs_full:
    xorps xmm1, xmm1
    movss [regenT], xmm1
    ret

; ---------------------------------------------------------------------------
; can_mine - ECX = block id, EAX = 1 when the held item can break it.
;   Stone (1) and cobblestone (9) need a pickaxe (13/14); everything else is
;   hand-diggable. Added in M40 so "survive" has one more real step.
; ---------------------------------------------------------------------------
can_mine:
    cmp  ecx, 1
    je   .cm_pick
    cmp  ecx, 9
    je   .cm_pick
    cmp  ecx, 12                    ; M49: stone bricks need a pick too
    je   .cm_pick
    cmp  ecx, 14                    ; M57: mossy cobblestone needs a pick too
    je   .cm_pick
    mov  eax, 1
    ret
.cm_pick:
    cmp  dword [selBlock], 17       ; M49: wood pick
    je   .cm_yes
    cmp  dword [selBlock], 18       ; M49: stone pick
    jne  .cm_no
.cm_yes:
    mov  eax, 1
    ret
.cm_no:
    xor  eax, eax
    ret

; ---------------------------------------------------------------------------
; dig_drop - EAX = block id being broken, returns the item that pops out.
;   Stone turns into cobblestone, so a wooden pick can mine the cobble that
;   the stone pick needs.
; ---------------------------------------------------------------------------
dig_drop:
    cmp  eax, 1
    jne  .dd_leaf
    mov  eax, 9
    ret
.dd_leaf:
    ; ---- M45: one leaf block in four hides an apple (deterministic LCG, so
    ;      the selftest can count the drops)
    cmp  eax, 6
    jne  .dd_out
    imul eax, [appleRng], 1103515245
    add  eax, 12345
    mov  [appleRng], eax
    shr  eax, 16
    and  eax, 3
    test eax, eax
    jnz  .dd_leaf_same
    mov  eax, 19                    ; M49: apple
    ret
.dd_leaf_same:
    mov  eax, 6
    ret
.dd_out:
    ret

; ---------------------------------------------------------------------------
; tool_use - wear the selected pick by one. At zero the slot is emptied and
;   the selection falls back to air. Durability is runtime-only (a new pick
;   from the recipe gets a fresh 32/64).
; ---------------------------------------------------------------------------
tool_use:
    push rbx
    sub  rsp, 32
    mov  eax, [selSlot]
    lea  rdx, [hotbar]
    mov  ecx, [rdx + rax*4]
    cmp  ecx, 17                    ; M49: wood pick
    jb   .tu_out
    cmp  ecx, 18                    ; M49: stone pick (apple 19 is not a tool)
    ja   .tu_out
    lea  rdx, [hotbarDur]
    dec  dword [rdx + rax*4]
    cmp  dword [rdx + rax*4], 0
    jg   .tu_out
    lea  rdx, [hotbar]
    mov  dword [rdx + rax*4], 0
    lea  rdx, [hotbarCount]
    mov  dword [rdx + rax*4], 0
    lea  rdx, [hotbarDur]
    mov  dword [rdx + rax*4], 0
    mov  dword [selBlock], 0
.tu_out:
    add  rsp, 32
    pop  rbx
    ret


dig_selected:
    push rbx
    sub  rsp, 48
    ; ---- M28: a swing hits the nearest mob in front before it ever reaches a
    ;      block. Without this order a zombie standing on the block you are
    ;      aiming at could never be hit.
    call mob_hit_scan
    test eax, eax
    jz   .dg_block
    mov  ecx, 0
    call play_sfx
    ; ---- M40: a pick wears on a landed swing (only 17/18, M49)
    mov  ecx, [selBlock]
    cmp  ecx, 17
    jb   .dg_out
    cmp  ecx, 18
    ja   .dg_out
    call tool_use
    jmp  .dg_out
.dg_block:
    call ray_hit
    test eax, eax
    jz   .dg_out
    ; ---- what are we about to break? (needed before it becomes air).
    ;      Kept on the stack, not in rbx: settle_world runs between here and the
    ;      spawn and is free to clobber rbx.
    mov  ecx, [hitX]
    mov  edx, [hitY]
    mov  r8d, [hitZ]
    call world_get_block
    mov  [rsp+32], eax
    ; ---- M40: stone and cobble need a pickaxe
    mov  ecx, eax
    call can_mine
    test eax, eax
    jnz  .dg_allowed
    lea  rcx, [szNeedPick]
    call chat_add_line
    jmp  .dg_out
.dg_allowed:
    mov  ecx, [hitX]
    mov  edx, [hitY]
    mov  r8d, [hitZ]
    xor  r9d, r9d
    call world_set_block
    ; ---- M90: block-break debris (10 deterministic little cubes)
    mov  ecx, [hitX]
    mov  edx, [hitY]
    mov  r8d, [hitZ]
    mov  r9d, [rsp+32]
    call particles_burst
    mov  ecx, [hitX]
    sar  ecx, 4
    mov  edx, [hitZ]
    sar  edx, 4
    call settle_world
    ; ---- tell the peer about the hole we just made
    cmp  dword [netStarted], 0
    je   .dg_nonet
    mov  ecx, [hitX]
    mov  edx, [hitY]
    mov  r8d, [hitZ]
    xor  r9d, r9d
    call net_send_block
.dg_nonet:
    ; ---- the block pops out as a dropped item; walking over it collects it
    mov  eax, [rsp+32]
    call dig_drop
    mov  ecx, [hitX]
    cvtsi2ss xmm0, ecx
    addss xmm0, [half]
    mov  ecx, [hitY]
    cvtsi2ss xmm1, ecx
    addss xmm1, [half]
    mov  ecx, [hitZ]
    cvtsi2ss xmm2, ecx
    addss xmm2, [half]
    call item_spawn
    mov  ecx, 0
    call play_sfx
    ; ---- M40: picks wear on mining too (only 17/18, M49)
    mov  ecx, [selBlock]
    cmp  ecx, 17
    jb   .dg_out
    cmp  ecx, 18
    ja   .dg_out
    call tool_use
.dg_out:
    add  rsp, 48
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; mob_path_probe - M32: drive one zombie over a synthetic course instead of
;   waiting for a real chase. A platform floats at y=54 in empty air, a
;   1-block wall sits in the zombie's path: 90 ticks later it must be past the
;   wall (it stepped up). Raise the wall to 2 blocks, reset it: the step-up
;   must fail and a detour must start. Every block is put back and the player
;   position restored, so the later probes see the same world.
;   Playtest only.
; ---------------------------------------------------------------------------
mob_path_probe:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 88                    ; 48 + 88 = 136 -> rsp == 0 (mod 16)
    ; ---- park the player far enough away that no bite can land during the
    ;      synthetic ticks, but inside the 14-block chase range
    movss xmm0, [pX]
    movss [rsp+64], xmm0
    movss xmm0, [pY]
    movss [rsp+68], xmm0
    movss xmm0, [pZ]
    movss [rsp+72], xmm0
    mov  eax, [zombieTicks]
    mov  [rsp+76], eax
    mov  eax, [mobStepUps]
    mov  [rsp+80], eax
    mov  eax, [mobDetours]
    mov  [rsp+84], eax
    mov  dword [pX], 0x40D00000     ; 6.5
    mov  dword [pY], 0x425C0000     ; 55.0
    mov  dword [pZ], 0x40200000     ; 2.5
    ; ---- platform at y=54, x=0..5, z=2 (stone)
    xor  r12d, r12d
    mov  dword [rsp+56], 0          ; phase 0 = 1-block wall
.mp_build_floor:
    mov  ecx, r12d
    mov  edx, 54
    mov  r8d, 2
    mov  r9d, 1                     ; stone
    call world_set_block
    inc  r12d
    cmp  r12d, 6
    jl   .mp_build_floor
.mp_phase:
    ; ---- wall: one block for phase 0, two for phase 1
    mov  ecx, 1
    mov  edx, 55
    mov  r8d, 2
    mov  r9d, 1
    call world_set_block
    cmp  dword [rsp+56], 0
    je   .mp_wall_done
    ; phase 1: second block on top, making a wall the step-up cannot clear
    mov  ecx, 1
    mov  edx, 56
    mov  r8d, 2
    mov  r9d, 1
    call world_set_block
.mp_wall_done:
    ; ---- zombie 0 onto the start of the platform, facing +x
    mov  dword [curMobIdx], 0
    xor  ecx, ecx
    call mob_load
    mov  dword [pigX], 0x3F000000   ; 0.5
    mov  dword [pigY], 0x425C0000   ; 55.0
    mov  dword [pigZ], 0x40200000   ; 2.5
    mov  dword [pigYaw], 0
    mov  dword [pigType], 1
    mov  dword [pigMoving], 0
    mov  dword [pigTimer], 0
    mov  dword [pigHp], 3
    ; ---- N synthetic ticks
    mov  dword [rsp+32], 0
    cmp  dword [rsp+56], 0
    jne  .mp_ticks_tall
    mov  dword [rsp+36], 90
    jmp  .mp_ticks
.mp_ticks_tall:
    mov  dword [rsp+36], 120
.mp_ticks:
    movss xmm0, [entDt]
    call pig_tick_one
    inc  dword [rsp+32]
    mov  eax, [rsp+32]
    cmp  eax, [rsp+36]
    jl   .mp_ticks
    ; ---- results
    cmp  dword [rsp+56], 0
    jne  .mp_read_tall
    movss xmm0, [pigX]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    mov  [pathX100], eax
    mov  eax, [mobStepUps]
    sub  eax, [rsp+80]
    mov  [pathStepUps], eax
    mov  dword [rsp+56], 1
    jmp  .mp_phase
.mp_read_tall:
    mov  eax, [mobDetours]
    sub  eax, [rsp+84]
    mov  [pathDetours], eax
    ; ---- M101: flee phase on the same open platform.  A cow at x=0.5 with
    ;      the player at x=6.5 runs straight away (-x): 6 synthetic ticks at
    ;      3.2 b/s move it ~0.32 blocks (x -> ~0.18).  A calm cow can only
    ;      wander (<= 0.125 blocks, and only if its timer fires), so require
    ;      at least 0.20 blocks of gain.  The platform is still standing here.
    mov  dword [curMobIdx], 0
    mov  dword [pigX], 0x3F000000   ; 0.5
    mov  dword [pigY], 0x425C0000   ; 55.0
    mov  dword [pigZ], 0x40200000   ; 2.5
    mov  dword [pigYaw], 0
    mov  dword [pigType], 2         ; cow: flees like a pig
    mov  dword [pigMoving], 1
    mov  dword [pigTimer], 0
    mov  dword [pigHp], 3
    mov  dword [pigFlee], 0x40000000 ; 2.0 s
    mov  dword [rsp+40], 6
.fr_loop:
    movss xmm0, [entDt]
    call pig_tick_one
    dec  dword [rsp+40]
    jnz  .fr_loop
    movss xmm0, [pigX]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    mov  ecx, 50
    sub  ecx, eax                   ; gain in 1/100 blocks
    cmp  ecx, 20                    ; >= 0.20 blocks away from the player
    jl   .fr_fail
    mov  dword [mobFleeProof], 1
    jmp  .fr_done
.fr_fail:
    mov  dword [mobFleeProof], 0
.fr_done:
    ; ---- M103: diagonal flee on the same platform.  Cow at (4.5,55,2.25)
    ;      with the player at (3.75,55,1.25) flees away along (+0.75,+1.0):
    ;      both components non-zero and |dx|<=|dz| takes the z-big atan2
    ;      branch (u=0.75 -> yaw ~ +0.64).  8 ticks at 3.2 b/s cover ~0.427
    ;      blocks: +x ~0.25, +z ~0.34.  A calm cow can only wander
    ;      1.25*8/60 ~ 0.167 blocks in total.  Require >= 0.20 on EACH axis
    ;      with the positive sign.  The cow stays over floor (4,54,2), far
    ;      from the wall at x=1, and z stays below 3 (inside the platform).
    mov  dword [pX], 0x40700000     ; 3.75
    mov  dword [pZ], 0x3FA00000     ; 1.25
    mov  dword [pigX], 0x40900000   ; 4.5
    mov  dword [pigY], 0x425C0000   ; 55.0
    mov  dword [pigZ], 0x40100000   ; 2.25
    mov  dword [pigYaw], 0
    mov  dword [pigType], 2         ; cow: flees like a pig
    mov  dword [pigMoving], 1
    mov  dword [pigTimer], 0
    mov  dword [pigHp], 3
    mov  dword [pigFlee], 0x40000000 ; 2.0 s
    movss xmm0, [pigX]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    mov  [rsp+44], eax              ; x baseline, 1/100 blocks
    movss xmm0, [pigZ]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    mov  [rsp+48], eax              ; z baseline, 1/100 blocks
    mov  dword [rsp+40], 8
.fd_loop:
    movss xmm0, [entDt]
    call pig_tick_one
    dec  dword [rsp+40]
    jnz  .fd_loop
    movss xmm0, [pigX]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    sub  eax, [rsp+44]
    cmp  eax, 20
    jl   .fd_fail
    movss xmm0, [pigZ]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    sub  eax, [rsp+48]
    cmp  eax, 20
    jl   .fd_fail
    mov  dword [mobFleeDiagProof], 1
    jmp  .fd_done
.fd_fail:
    mov  dword [mobFleeDiagProof], 0
.fd_done:
    ; ---- undo the course: platform + both wall cells back to air
    xor  r12d, r12d
.mp_clear:
    cmp  r12d, 6
    jge  .mp_clear_wall
    mov  ecx, r12d
    mov  edx, 54
    mov  r8d, 2
    xor  r9d, r9d
    call world_set_block
    inc  r12d
    jmp  .mp_clear
.mp_clear_wall:
    mov  ecx, 1
    mov  edx, 55
    mov  r8d, 2
    xor  r9d, r9d
    call world_set_block
    mov  ecx, 1
    mov  edx, 56
    mov  r8d, 2
    xor  r9d, r9d
    call world_set_block
    ; ---- put the player back and reload mob 0, so the renderer and the next
    ;      tick see the real world again
    movss xmm0, [rsp+64]
    movss [pX], xmm0
    movss xmm0, [rsp+68]
    movss [pY], xmm0
    movss xmm0, [rsp+72]
    movss [pZ], xmm0
    mov  eax, [rsp+76]
    mov  [zombieTicks], eax
    mov  dword [curMobIdx], 0
    xor  ecx, ecx
    call mob_load
    mov  dword [curMobIdx], 0
    call world_rebuild
    add  rsp, 88
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; mouse_look_apply - M109: apply one relative mouse delta to the view.
;   in : ecx = dx pixels, edx = dy pixels (signed; already accumulated)
;   out: pYaw -= dx * mouseSens; pPitch -= dy * mouseSens, clamped to
;        [pitchMin, pitchMax]
;   Uses only volatile registers (rcx/rdx/xmm0/xmm1), no stack, and writes no
;   memory beyond pYaw/pPitch. The frame loop and mouse_probe call this same
;   helper.
; ---------------------------------------------------------------------------
mouse_look_apply:
    cvtsi2ss xmm0, ecx
    mulss xmm0, [mouseSens]
    movss xmm1, [pYaw]
    subss xmm1, xmm0
    movss [pYaw], xmm1
    cvtsi2ss xmm0, edx
    mulss xmm0, [mouseSens]
    movss xmm1, [pPitch]
    subss xmm1, xmm0
    maxss xmm1, [pitchMin]
    minss xmm1, [pitchMax]
    movss [pPitch], xmm1
    ret

; ---------------------------------------------------------------------------
; mouse_warp_pos - M111/M114: virtual-screen-edge aware re-centre test/target.
;   in : [pt] current cursor, [centerX]/[centerY] client centre,
;        [mouseWarp] edge margin (160)
;   screen = the whole virtual desktop:
;        SM_XVIRTUALSCREEN=76 (vx), SM_YVIRTUALSCREEN=77 (vy),
;        SM_CXVIRTUALSCREEN=78 (vw), SM_CYVIRTUALSCREEN=79 (vh)
;   valid area is [vx, vx+vw-1] x [vy, vy+vh-1] (vx/vy may be negative for a
;   monitor left of / above the primary one: every comparison is signed).
;   out: eax=1, ecx=warpX, edx=warpY -> cursor is in the edge band
;            x<vx+mx || x>vx+vw-1-mx || y<vy+my || y>vy+vh-1-my
;            warpX = clamp(centerX, vx+mx, vx+vw-1-mx), warpY likewise;
;            the clamp is into the virtual desktop, so a window on a negative
;            secondary monitor stays on that monitor instead of being pulled
;            back to the primary one.
;        eax=0 -> cursor still in the safe interior, or the virtual screen is
;            unusable (vw/vh < 4): leave the cursor alone.
;   mx = min(mouseWarp, vw/4), my = min(mouseWarp, vh/4): with vw,vh >= 4 the
;   clamp range [vx+mx, vx+vw-1-mx] is always non-empty.
;   Only volatile registers are touched; 56 B stack keeps rsp 16-byte aligned
;   for the four WINAPI calls. All bounds are computed in signed 32-bit.
; ---------------------------------------------------------------------------
mouse_warp_pos:
    sub  rsp, 56                    ; entry rsp%16==8 -> 0 (mod 16)
    mov  ecx, 76                    ; SM_XVIRTUALSCREEN
    WINAPI GetSystemMetrics
    mov  [rsp+0], eax               ; vx
    mov  ecx, 77                    ; SM_YVIRTUALSCREEN
    WINAPI GetSystemMetrics
    mov  [rsp+4], eax               ; vy
    mov  ecx, 78                    ; SM_CXVIRTUALSCREEN
    WINAPI GetSystemMetrics
    mov  [rsp+8], eax               ; vw
    mov  ecx, 79                    ; SM_CYVIRTUALSCREEN
    WINAPI GetSystemMetrics
    mov  [rsp+12], eax              ; vh
    mov  r8d, [rsp+8]               ; vw
    mov  r9d, [rsp+12]              ; vh
    cmp  r8d, 4
    jl   .mw_none
    cmp  r9d, 4
    jl   .mw_none
    ; marginX = min(mouseWarp, vw/4) -> r10d
    mov  r10d, [mouseWarp]
    mov  eax, r8d
    shr  eax, 2
    cmp  r10d, eax
    jle  .mw_mx_ok
    mov  r10d, eax
.mw_mx_ok:
    ; marginY = min(mouseWarp, vh/4) -> r11d
    mov  r11d, [mouseWarp]
    mov  eax, r9d
    shr  eax, 2
    cmp  r11d, eax
    jle  .mw_my_ok
    mov  r11d, eax
.mw_my_ok:
    ; ---- band/clamp bounds, signed 32-bit:
    ;      loX = vx+mx, hiX = vx+vw-1-mx, loY = vy+my, hiY = vy+vh-1-my
    mov  eax, r8d                   ; vw
    add  eax, [rsp+0]               ; vx+vw
    dec  eax
    sub  eax, r10d                  ; hiX
    mov  ecx, [rsp+0]               ; vx
    add  ecx, r10d                  ; loX
    mov  [rsp+16], ecx
    mov  [rsp+20], eax
    mov  eax, r9d                   ; vh
    add  eax, [rsp+4]               ; vy+vh
    dec  eax
    sub  eax, r11d                  ; hiY
    mov  ecx, [rsp+4]               ; vy
    add  ecx, r11d                  ; loY
    mov  [rsp+24], ecx
    mov  [rsp+28], eax
    ; edge band: x<loX || x>hiX || y<loY || y>hiY  (all signed compares)
    mov  eax, [pt]
    cmp  eax, [rsp+16]
    jl   .mw_need
    cmp  eax, [rsp+20]
    jg   .mw_need
    mov  eax, [pt+4]
    cmp  eax, [rsp+24]
    jl   .mw_need
    cmp  eax, [rsp+28]
    jg   .mw_need
.mw_none:
    xor  eax, eax
    add  rsp, 56
    ret
.mw_need:
    ; warpX = clamp(centerX, loX, hiX)
    mov  eax, [centerX]
    cmp  eax, [rsp+16]
    jge  .mw_hx
    mov  eax, [rsp+16]
.mw_hx:
    cmp  eax, [rsp+20]
    jle  .mw_xok
    mov  eax, [rsp+20]
.mw_xok:
    mov  ecx, eax                   ; warpX
    ; warpY = clamp(centerY, loY, hiY)
    mov  eax, [centerY]
    cmp  eax, [rsp+24]
    jge  .mw_hy
    mov  eax, [rsp+24]
.mw_hy:
    cmp  eax, [rsp+28]
    jle  .mw_yok
    mov  eax, [rsp+28]
.mw_yok:
    mov  edx, eax                   ; warpY
    mov  eax, 1
    add  rsp, 56
    ret

; ---------------------------------------------------------------------------
; mouse_probe - M109: synthetic deltas through mouse_look_apply (the same
;   helper the interactive loop uses), playtest frame 20 only.
;     A. slow move  dx=1, dy=0      -> yaw*1e6 in [-2530,-2470] (~ -0.0025)
;     B. fast flick dx=200, dy=-120 -> yaw*100 in [-51,-49] (~ -0.5),
;                                      pitch*100 in [28,32] (~ +0.3)
;     C. huge dy=+10000 -> pitch*100 == -150 (pitchMin);
;        huge dy=-10000 -> pitch*100 == +150 (pitchMax)
;   pYaw/pPitch are snapshotted at entry and restored unconditionally at the
;   single exit; mouseProof is cleared at entry and set to 1 only when A, B
;   and C all pass. 40 B stack frame: 32 B home space + two saved floats.
; ---------------------------------------------------------------------------
mouse_probe:
    sub  rsp, 40                    ; entry rsp%16==8; 8-40 = 0 (mod 16)
    mov  dword [mouseProof], 0
    mov  eax, [pYaw]
    mov  [rsp+32], eax
    mov  eax, [pPitch]
    mov  [rsp+36], eax
    ; ---- A: a 1 px slow horizontal move must still turn the view
    xorps xmm0, xmm0
    movss [pYaw], xmm0
    movss [pPitch], xmm0
    mov  ecx, 1
    xor  edx, edx
    call mouse_look_apply
    movss xmm0, [pYaw]
    mulss xmm0, [million]
    cvttss2si eax, xmm0
    cmp  eax, -2530
    jl   .mpr_done
    cmp  eax, -2470
    jg   .mpr_done
    ; ---- B: a fast flick must not be discarded as a junk jump
    xorps xmm0, xmm0
    movss [pYaw], xmm0
    movss [pPitch], xmm0
    mov  ecx, 200
    mov  edx, -120
    call mouse_look_apply
    movss xmm0, [pYaw]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    cmp  eax, -51
    jl   .mpr_done
    cmp  eax, -49
    jg   .mpr_done
    movss xmm0, [pPitch]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    cmp  eax, 28
    jl   .mpr_done
    cmp  eax, 32
    jg   .mpr_done
    ; ---- C: extreme vertical delta must clamp to pitchMin / pitchMax
    xorps xmm0, xmm0
    movss [pYaw], xmm0
    movss [pPitch], xmm0
    xor  ecx, ecx
    mov  edx, 10000
    call mouse_look_apply
    movss xmm0, [pPitch]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    cmp  eax, -150
    jne  .mpr_done
    xorps xmm0, xmm0
    movss [pPitch], xmm0
    xor  ecx, ecx
    mov  edx, -10000
    call mouse_look_apply
    movss xmm0, [pPitch]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    cmp  eax, 150
    jne  .mpr_done
    ; ---- A/B/C all passed
    mov  dword [mouseProof], 1
.mpr_done:
    mov  eax, [rsp+32]
    mov  [pYaw], eax
    mov  eax, [rsp+36]
    mov  [pPitch], eax
    add  rsp, 40
    ret

; ---------------------------------------------------------------------------
; wheel_probe - M112/M114: drive the real hotbar_cycle over a controlled 6-slot
;   layout (slot0 stone 1 x2, slot1 empty, slot2 dirt 2 x1, slot3 planks 10 x3,
;   slots 4/5 empty; selSlot=0, selBlock=1), playtest frame 20 only.
;     A. +1 from 0 skips empty slot1 -> slot2/dirt2
;     B. +1 -> slot3/planks10
;     C. +1 wraps past empty 4/5 -> slot0/stone1; stock counts/ids unchanged
;     D. -1 from 0 wraps backward past empty 5/4 -> slot3/planks10
;     F. +2 from slot0 -> slot2/dirt2
;     G. +2 from slot2 skips empty slot4, wraps to slot0/stone1 (even cycle)
;     H. +6 -> remainder 0, eax=0, selection unchanged (0/stone1)
;     I. -6 -> remainder 0, eax=0, selection unchanged (0/stone1)
;     J. +2000000000 (remainder +2) from slot0 -> slot2/dirt2
;     K. -2000000000 (remainder -2) from slot0 -> skips slot4 -> slot2/dirt2
;     E. all-empty layout, +1 -> eax=0, selSlot/selBlock unchanged
;   selSlot, selBlock, hotbar[0..5] and hotbarCount[0..5] are snapshotted at
;   entry and restored unconditionally at the single exit. wheelProof is
;   cleared at entry and set to 1 only when A..K all pass. 72 B stack frame
;   (entry rsp%16==8; 8-72 = 0 mod 16). Uses volatile registers only.
; ---------------------------------------------------------------------------
wheel_probe:
    sub  rsp, 72
    mov  dword [wheelProof], 0
    mov  eax, [selSlot]
    mov  [rsp+0], eax
    mov  eax, [selBlock]
    mov  [rsp+4], eax
    lea  rax, [hotbar]
    lea  rdx, [hotbarCount]
    xor  ecx, ecx
.wp_snap:
    mov  r8d, [rax + rcx*4]
    mov  [rsp + 8 + rcx*4], r8d
    mov  r8d, [rdx + rcx*4]
    mov  [rsp + 32 + rcx*4], r8d
    inc  ecx
    cmp  ecx, 6
    jl   .wp_snap
    ; ---- controlled layout
    lea  rax, [hotbar]
    lea  rdx, [hotbarCount]
    xor  ecx, ecx
.wp_clear:
    mov  dword [rax + rcx*4], 0
    mov  dword [rdx + rcx*4], 0
    inc  ecx
    cmp  ecx, 6
    jl   .wp_clear
    mov  dword [hotbar+0], 1
    mov  dword [hotbarCount+0], 2
    mov  dword [hotbar+8], 2
    mov  dword [hotbarCount+8], 1
    mov  dword [hotbar+12], 10
    mov  dword [hotbarCount+12], 3
    mov  dword [selSlot], 0
    mov  dword [selBlock], 1
    ; ---- A: +1, skip empty slot1 -> slot2 (dirt 2)
    mov  ecx, 1
    call hotbar_cycle
    cmp  eax, 1
    jne  .wp_done
    cmp  dword [selSlot], 2
    jne  .wp_done
    cmp  dword [selBlock], 2
    jne  .wp_done
    ; ---- B: +1 -> slot3 (planks 10)
    mov  ecx, 1
    call hotbar_cycle
    cmp  eax, 1
    jne  .wp_done
    cmp  dword [selSlot], 3
    jne  .wp_done
    cmp  dword [selBlock], 10
    jne  .wp_done
    ; ---- C: +1 wraps past empty 4/5 -> slot0 (stone 1)
    mov  ecx, 1
    call hotbar_cycle
    cmp  eax, 1
    jne  .wp_done
    cmp  dword [selSlot], 0
    jne  .wp_done
    cmp  dword [selBlock], 1
    jne  .wp_done
    ; ---- cycling must not change stock ids or counts
    cmp  dword [hotbar+0], 1
    jne  .wp_done
    cmp  dword [hotbar+8], 2
    jne  .wp_done
    cmp  dword [hotbar+12], 10
    jne  .wp_done
    cmp  dword [hotbarCount+0], 2
    jne  .wp_done
    cmp  dword [hotbarCount+8], 1
    jne  .wp_done
    cmp  dword [hotbarCount+12], 3
    jne  .wp_done
    ; ---- D: -1 wraps backward past empty 5/4 -> slot3 (planks 10)
    mov  ecx, -1
    call hotbar_cycle
    cmp  eax, 1
    jne  .wp_done
    cmp  dword [selSlot], 3
    jne  .wp_done
    cmp  dword [selBlock], 10
    jne  .wp_done
    ; ---- F: +2 from slot0 goes straight to the stocked slot2 (dirt 2)
    mov  dword [selSlot], 0
    mov  dword [selBlock], 1
    mov  ecx, 2
    call hotbar_cycle
    cmp  eax, 1
    jne  .wp_done
    cmp  dword [selSlot], 2
    jne  .wp_done
    cmp  dword [selBlock], 2
    jne  .wp_done
    ; ---- G: +2 from slot2 -> slot4 empty -> wraps forward to slot0 (stone 1);
    ;      r=+2 visits only the even slots 4,0,... and still terminates O(6)
    mov  ecx, 2
    call hotbar_cycle
    cmp  eax, 1
    jne  .wp_done
    cmp  dword [selSlot], 0
    jne  .wp_done
    cmp  dword [selBlock], 1
    jne  .wp_done
    ; ---- H: +6 is a multiple of 6 -> r=0: return 0, no selection change
    mov  ecx, 6
    call hotbar_cycle
    test eax, eax
    jnz  .wp_done
    cmp  dword [selSlot], 0
    jne  .wp_done
    cmp  dword [selBlock], 1
    jne  .wp_done
    ; ---- I: -6 likewise r=0: return 0, no selection change
    mov  ecx, -6
    call hotbar_cycle
    test eax, eax
    jnz  .wp_done
    cmp  dword [selSlot], 0
    jne  .wp_done
    cmp  dword [selBlock], 1
    jne  .wp_done
    ; ---- J: huge positive step 2000000000 % 6 = 2 -> slot2 (dirt 2), fast
    mov  ecx, 2000000000
    call hotbar_cycle
    cmp  eax, 1
    jne  .wp_done
    cmp  dword [selSlot], 2
    jne  .wp_done
    cmp  dword [selBlock], 2
    jne  .wp_done
    ; ---- K: huge negative step -2000000000 % 6 = -2: slot0 -> slot4 empty
    ;      -> slot2 stocked (dirt 2)
    mov  dword [selSlot], 0
    mov  dword [selBlock], 1
    mov  ecx, -2000000000
    call hotbar_cycle
    cmp  eax, 1
    jne  .wp_done
    cmp  dword [selSlot], 2
    jne  .wp_done
    cmp  dword [selBlock], 2
    jne  .wp_done
    ; ---- E: all-empty layout leaves state alone and reports 0
    lea  rax, [hotbar]
    lea  rdx, [hotbarCount]
    xor  ecx, ecx
.wp_empty:
    mov  dword [rax + rcx*4], 0
    mov  dword [rdx + rcx*4], 0
    inc  ecx
    cmp  ecx, 6
    jl   .wp_empty
    mov  dword [selSlot], 2
    mov  dword [selBlock], 7
    mov  ecx, 1
    call hotbar_cycle
    test eax, eax
    jnz  .wp_done
    cmp  dword [selSlot], 2
    jne  .wp_done
    cmp  dword [selBlock], 7
    jne  .wp_done
    ; ---- A..K all passed
    mov  dword [wheelProof], 1
.wp_done:
    mov  eax, [rsp+0]
    mov  [selSlot], eax
    mov  eax, [rsp+4]
    mov  [selBlock], eax
    lea  rax, [hotbar]
    lea  rdx, [hotbarCount]
    xor  ecx, ecx
.wp_restore:
    mov  r8d, [rsp + 8 + rcx*4]
    mov  [rax + rcx*4], r8d
    mov  r8d, [rsp + 32 + rcx*4]
    mov  [rdx + rcx*4], r8d
    inc  ecx
    cmp  ecx, 6
    jl   .wp_restore
    add  rsp, 72
    ret

; ---------------------------------------------------------------------------
; drop_probe - M115/M117: drive the real drop_selected / item_tick /
;   item_spawn_delay path over a controlled bag and item pool, playtest
;   frame 20 only.
;     A. hotbar[0]=dirt(2) x3, selSlot=0: drop_selected -> eax=1, count=2,
;        id stays 2, selBlock stays 2, exactly one type-2 drop appears with
;        itemDelay==DROP_DELAY_TICKS (40), itemSpawned increments.
;     B. two immediate item_tick calls (dt=entDt): the drop is still there,
;        delay==38, count==2, itemPicked==0 (not vacuumed back immediately).
;     C. 37 more ticks -> delay==1, still 2/count, itemPicked==0. Put the drop
;        on the player; one tick takes delay 1->0 and still skips pickup; the
;        next tick picks it up: itemT==0, count==3, itemPicked==1.
;     D. dropping the last one (count=1) -> eax=1, count=0, hotbar[0]=0,
;        selBlock=0, new type-2 drop with delay==40.
;     E. invalid calls (selSlot=6, selSlot=-1, empty slot, count==0) -> eax=0,
;        no drop spawned, inventory/selection unchanged.
;     F. M117 full pool: all 16 itemT slots occupied (type 1) -> direct
;        item_spawn_delay with id 24 or x=80 returns 0; drop_selected on
;        hotbar[0]=2 x3 returns eax=0, hotbar/count/dur/selSlot/selBlock and
;        itemSpawned/itemPicked unchanged, all 16 slots still type 1/delay 0.
;     G. M117 edge clamp (lower corner): player at (0.5, 30.5, 0.5), yaw=pi/4
;        (forward -x,-z) -> drop succeeds, itemX=0.5, itemZ=0.5, itemY=31.5,
;        count=2, delay=40; with its delay cleared and itemY at the feet, one
;        real item_tick picks it up from the clamped edge (itemT=0,
;        itemPicked=1, count=3).
;     G2. M117 edge clamp (upper corner): player at (79.5, 63.0, 79.5),
;        yaw=5*pi/4 (forward +x,+z) -> itemX=79.5, itemZ=79.5 and itemY is
;        clamped from 64.0 to 63.5; count=2, delay=40.
;   selSlot/selBlock, hotbar[0..5], hotbarCount[0..5], hotbarDur[0..5],
;   itemPicked/itemSpawned and all 8 item arrays x 16 slots are snapshotted at
;   entry (plus pX/pY/pZ/pYaw at 644..659) and restored unconditionally at the
;   single exit. dropProof is 0 at entry and becomes 1 only when every
;   assertion passes. 768 B stack frame (entry rsp%16==8; 5 pushes + 768
;   keeps rsp aligned).
; ---------------------------------------------------------------------------
drop_probe:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 768
    mov  dword [dropProof], 0
    mov  r15d, 1
    ; ---- snapshot selection + bag (32..111) and counters (112..119)
    mov  eax, [selSlot]
    mov  [rsp+32], eax
    mov  eax, [selBlock]
    mov  [rsp+36], eax
    lea  rax, [hotbar]
    lea  rdx, [hotbarCount]
    lea  rcx, [hotbarDur]
    xor  r12d, r12d
.dp_bag_snap:
    mov  ebx, [rax + r12*4]
    mov  [rsp + 40 + r12*4], ebx
    mov  ebx, [rdx + r12*4]
    mov  [rsp + 64 + r12*4], ebx
    mov  ebx, [rcx + r12*4]
    mov  [rsp + 88 + r12*4], ebx
    inc  r12d
    cmp  r12d, 6
    jl   .dp_bag_snap
    mov  eax, [itemPicked]
    mov  [rsp+112], eax
    mov  eax, [itemSpawned]
    mov  [rsp+116], eax
    ; ---- snapshot all 16 slots of the 8 item arrays (132..643)
    lea  r8,  [itemT]
    lea  r9,  [itemX]
    lea  r10, [itemY]
    lea  r11, [itemZ]
    lea  rsi, [itemVY]
    lea  rdi, [itemRot]
    lea  rbx, [itemLife]
    lea  rdx, [itemDelay]
    xor  r12d, r12d
.dp_item_snap:
    mov  eax, [r8 + r12*4]
    mov  [rsp + 132 + r12*4], eax
    mov  eax, [r9 + r12*4]
    mov  [rsp + 196 + r12*4], eax
    mov  eax, [r10 + r12*4]
    mov  [rsp + 260 + r12*4], eax
    mov  eax, [r11 + r12*4]
    mov  [rsp + 324 + r12*4], eax
    mov  eax, [rsi + r12*4]
    mov  [rsp + 388 + r12*4], eax
    mov  eax, [rdi + r12*4]
    mov  [rsp + 452 + r12*4], eax
    mov  eax, [rbx + r12*4]
    mov  [rsp + 516 + r12*4], eax
    mov  eax, [rdx + r12*4]
    mov  [rsp + 580 + r12*4], eax
    inc  r12d
    cmp  r12d, 16
    jl   .dp_item_snap
    ; ---- M117: snapshot the player pose used by the edge-clamp cases
    mov  eax, [pX]
    mov  [rsp+644], eax
    mov  eax, [pY]
    mov  [rsp+648], eax
    mov  eax, [pZ]
    mov  [rsp+652], eax
    mov  eax, [pYaw]
    mov  [rsp+656], eax

    ; ---- controlled bag: empty, then dirt(2) x3 in slot 0
    lea  rax, [hotbar]
    lea  rdx, [hotbarCount]
    lea  rcx, [hotbarDur]
    xor  r12d, r12d
.dp_bag_clear:
    mov  dword [rax + r12*4], 0
    mov  dword [rdx + r12*4], 0
    mov  dword [rcx + r12*4], 0
    inc  r12d
    cmp  r12d, 6
    jl   .dp_bag_clear
    mov  dword [hotbar+0], 2
    mov  dword [hotbarCount+0], 3
    mov  dword [selSlot], 0
    mov  dword [selBlock], 2
    mov  dword [itemPicked], 0
    mov  dword [itemSpawned], 0
    ; ---- clear the item pool
    xor  r12d, r12d
    lea  rax, [itemT]
    lea  rdx, [itemDelay]
.dp_pool1:
    mov  dword [rax + r12*4], 0
    mov  dword [rdx + r12*4], 0
    inc  r12d
    cmp  r12d, 16
    jl   .dp_pool1

    ; ---- A: drop one from dirt x3
    call drop_selected
    cmp  eax, 1
    jne  .dp_fail
    cmp  dword [hotbar+0], 2
    jne  .dp_fail
    cmp  dword [hotbarCount+0], 2
    jne  .dp_fail
    cmp  dword [selSlot], 0
    jne  .dp_fail
    cmp  dword [selBlock], 2
    jne  .dp_fail
    cmp  dword [itemSpawned], 1
    jne  .dp_fail
    ; exactly one type-2 drop in the pool
    mov  ebx, -1
    xor  r13d, r13d
    lea  rax, [itemT]
    xor  r12d, r12d
.dp_find1:
    cmp  dword [rax + r12*4], 2
    jne  .dp_find1_next
    mov  ebx, r12d
    inc  r13d
.dp_find1_next:
    inc  r12d
    cmp  r12d, 16
    jl   .dp_find1
    cmp  r13d, 1
    jne  .dp_fail
    test ebx, ebx
    js   .dp_fail
    mov  [rsp+120], ebx
    lea  rax, [itemDelay]
    cmp  dword [rax + rbx*4], DROP_DELAY_TICKS
    jne  .dp_fail

    ; ---- B: two ticks while the delay is positive: still on the ground
    movss xmm0, [entDt]
    call item_tick
    movss xmm0, [entDt]
    call item_tick
    mov  ebx, [rsp+120]
    lea  rax, [itemT]
    cmp  dword [rax + rbx*4], 2
    jne  .dp_fail
    lea  rax, [itemDelay]
    cmp  dword [rax + rbx*4], DROP_DELAY_TICKS-2
    jne  .dp_fail
    cmp  dword [hotbarCount+0], 2
    jne  .dp_fail
    cmp  dword [itemPicked], 0
    jne  .dp_fail

    ; ---- C: run down to delay==1, still skipped
    xor  r12d, r12d
.dp_wait:
    movss xmm0, [entDt]
    call item_tick
    inc  r12d
    cmp  r12d, 37
    jl   .dp_wait
    mov  ebx, [rsp+120]
    lea  rax, [itemT]
    cmp  dword [rax + rbx*4], 2
    jne  .dp_fail
    lea  rax, [itemDelay]
    cmp  dword [rax + rbx*4], 1
    jne  .dp_fail
    cmp  dword [hotbarCount+0], 2
    jne  .dp_fail
    cmp  dword [itemPicked], 0
    jne  .dp_fail
    ; put the drop on the player, take the 1->0 transition tick, then pick up
    mov  ebx, [rsp+120]
    lea  rax, [itemX]
    movss xmm0, [pX]
    movss [rax + rbx*4], xmm0
    lea  rax, [itemY]
    movss xmm0, [pY]
    movss [rax + rbx*4], xmm0
    lea  rax, [itemZ]
    movss xmm0, [pZ]
    movss [rax + rbx*4], xmm0
    movss xmm0, [entDt]
    call item_tick
    mov  ebx, [rsp+120]
    lea  rax, [itemT]
    cmp  dword [rax + rbx*4], 2
    jne  .dp_fail
    lea  rax, [itemDelay]
    cmp  dword [rax + rbx*4], 0
    jne  .dp_fail
    cmp  dword [hotbarCount+0], 2
    jne  .dp_fail
    cmp  dword [itemPicked], 0
    jne  .dp_fail
    movss xmm0, [entDt]
    call item_tick
    mov  ebx, [rsp+120]
    lea  rax, [itemT]
    cmp  dword [rax + rbx*4], 0
    jne  .dp_fail
    cmp  dword [hotbar+0], 2
    jne  .dp_fail
    cmp  dword [hotbarCount+0], 3
    jne  .dp_fail
    cmp  dword [itemPicked], 1
    jne  .dp_fail

    ; ---- D: dropping the last one empties the slot and clears selection
    xor  r12d, r12d
    lea  rax, [itemT]
    lea  rdx, [itemDelay]
.dp_pool2:
    mov  dword [rax + r12*4], 0
    mov  dword [rdx + r12*4], 0
    inc  r12d
    cmp  r12d, 16
    jl   .dp_pool2
    mov  dword [itemPicked], 0
    mov  dword [itemSpawned], 0
    mov  dword [hotbar+0], 2
    mov  dword [hotbarCount+0], 1
    mov  dword [selSlot], 0
    mov  dword [selBlock], 2
    call drop_selected
    cmp  eax, 1
    jne  .dp_fail
    cmp  dword [hotbarCount+0], 0
    jne  .dp_fail
    cmp  dword [hotbar+0], 0
    jne  .dp_fail
    cmp  dword [selBlock], 0
    jne  .dp_fail
    cmp  dword [itemSpawned], 1
    jne  .dp_fail
    mov  ebx, -1
    xor  r13d, r13d
    lea  rax, [itemT]
    xor  r12d, r12d
.dp_find2:
    cmp  dword [rax + r12*4], 2
    jne  .dp_find2_next
    mov  ebx, r12d
    inc  r13d
.dp_find2_next:
    inc  r12d
    cmp  r12d, 16
    jl   .dp_find2
    cmp  r13d, 1
    jne  .dp_fail
    test ebx, ebx
    js   .dp_fail
    lea  rax, [itemDelay]
    cmp  dword [rax + rbx*4], DROP_DELAY_TICKS
    jne  .dp_fail

    ; ---- E: invalid calls never spawn and leave stock/selection alone
    xor  r12d, r12d
    lea  rax, [itemT]
    lea  rdx, [itemDelay]
.dp_pool3:
    mov  dword [rax + r12*4], 0
    mov  dword [rdx + r12*4], 0
    inc  r12d
    cmp  r12d, 16
    jl   .dp_pool3
    mov  dword [itemPicked], 0
    mov  dword [itemSpawned], 0
    ; E1: selSlot out of range (6)
    mov  dword [hotbar+0], 2
    mov  dword [hotbarCount+0], 3
    mov  dword [selSlot], 6
    mov  dword [selBlock], 2
    call drop_selected
    test eax, eax
    jnz  .dp_fail
    cmp  dword [hotbar+0], 2
    jne  .dp_fail
    cmp  dword [hotbarCount+0], 3
    jne  .dp_fail
    cmp  dword [selBlock], 2
    jne  .dp_fail
    cmp  dword [itemSpawned], 0
    jne  .dp_fail
    ; E2: selSlot negative (-1)
    mov  dword [selSlot], -1
    call drop_selected
    test eax, eax
    jnz  .dp_fail
    cmp  dword [hotbar+0], 2
    jne  .dp_fail
    cmp  dword [hotbarCount+0], 3
    jne  .dp_fail
    cmp  dword [itemSpawned], 0
    jne  .dp_fail
    ; E3: empty slot
    mov  dword [hotbar+0], 0
    mov  dword [hotbarCount+0], 0
    mov  dword [selSlot], 0
    mov  dword [selBlock], 0
    call drop_selected
    test eax, eax
    jnz  .dp_fail
    cmp  dword [hotbar+0], 0
    jne  .dp_fail
    cmp  dword [hotbarCount+0], 0
    jne  .dp_fail
    cmp  dword [itemSpawned], 0
    jne  .dp_fail
    ; E4: stocked id but zero count
    mov  dword [hotbar+0], 2
    mov  dword [hotbarCount+0], 0
    mov  dword [selSlot], 0
    mov  dword [selBlock], 2
    call drop_selected
    test eax, eax
    jnz  .dp_fail
    cmp  dword [hotbar+0], 2
    jne  .dp_fail
    cmp  dword [hotbarCount+0], 0
    jne  .dp_fail
    cmp  dword [selBlock], 2
    jne  .dp_fail
    cmp  dword [itemSpawned], 0
    jne  .dp_fail

    ; ---- F (M117): full 16-slot pool -> item_spawn_delay returns 0 and
    ;      drop_selected fails without consuming stock or touching the pool
    lea  rax, [hotbar]
    lea  rdx, [hotbarCount]
    lea  rcx, [hotbarDur]
    xor  r12d, r12d
.dp_f_bag:
    mov  dword [rax + r12*4], 0
    mov  dword [rdx + r12*4], 0
    mov  dword [rcx + r12*4], 0
    inc  r12d
    cmp  r12d, 6
    jl   .dp_f_bag
    mov  dword [hotbar+0], 2
    mov  dword [hotbarCount+0], 3
    mov  dword [hotbarDur+0], 7
    mov  dword [selSlot], 0
    mov  dword [selBlock], 2
    mov  dword [itemPicked], 0
    mov  dword [itemSpawned], 0
    ; direct API failures on an EMPTY pool: id 0, id 24, x=80, y=64 and z=80
    ; must each return 0 without allocating a slot (M117)
    xor  eax, eax                           ; id 0
    mov  edx, DROP_DELAY_TICKS
    mov  ecx, 0x3F800000
    movd xmm0, ecx
    mov  ecx, 0x41200000
    movd xmm1, ecx
    mov  ecx, 0x3F800000
    movd xmm2, ecx
    call item_spawn_delay
    test eax, eax
    jnz  .dp_fail
    mov  eax, 24                            ; id outside 1..23
    mov  edx, DROP_DELAY_TICKS
    mov  ecx, 0x3F800000
    movd xmm0, ecx
    mov  ecx, 0x41200000
    movd xmm1, ecx
    mov  ecx, 0x3F800000
    movd xmm2, ecx
    call item_spawn_delay
    test eax, eax
    jnz  .dp_fail
    mov  eax, 2                             ; x=80.0 = WX: outside the world
    mov  edx, DROP_DELAY_TICKS
    mov  ecx, 0x42A00000
    movd xmm0, ecx
    mov  ecx, 0x41200000
    movd xmm1, ecx
    mov  ecx, 0x3F800000
    movd xmm2, ecx
    call item_spawn_delay
    test eax, eax
    jnz  .dp_fail
    mov  eax, 2                             ; y=64.0 = SY
    mov  edx, DROP_DELAY_TICKS
    mov  ecx, 0x3F800000
    movd xmm0, ecx
    mov  ecx, 0x42800000
    movd xmm1, ecx
    mov  ecx, 0x3F800000
    movd xmm2, ecx
    call item_spawn_delay
    test eax, eax
    jnz  .dp_fail
    mov  eax, 2                             ; z=80.0 = WZ
    mov  edx, DROP_DELAY_TICKS
    mov  ecx, 0x3F800000
    movd xmm0, ecx
    mov  ecx, 0x41200000
    movd xmm1, ecx
    mov  ecx, 0x42A00000
    movd xmm2, ecx
    call item_spawn_delay
    test eax, eax
    jnz  .dp_fail
    cmp  dword [itemSpawned], 0
    jne  .dp_fail
    lea  rax, [itemT]
    xor  r12d, r12d
.dp_f_empty:
    cmp  dword [rax + r12*4], 0
    jne  .dp_fail
    inc  r12d
    cmp  r12d, 16
    jl   .dp_f_empty
    ; occupy all 16 slots with reasonable state (type 1 stone)
    lea  r8,  [itemT]
    lea  r9,  [itemX]
    lea  r10, [itemY]
    lea  r11, [itemZ]
    lea  rsi, [itemVY]
    lea  rdi, [itemRot]
    lea  rbx, [itemLife]
    lea  rdx, [itemDelay]
    xor  r12d, r12d
.dp_f_fill:
    mov  dword [r8  + r12*4], 1
    mov  dword [r9  + r12*4], 0x3F800000    ; 1.0f
    mov  dword [r10 + r12*4], 0x41200000    ; 10.0f
    mov  dword [r11 + r12*4], 0x3F800000    ; 1.0f
    mov  dword [rsi + r12*4], 0
    mov  dword [rdi + r12*4], 0
    mov  dword [rbx + r12*4], 0x437A0000    ; 250.0f
    mov  dword [rdx + r12*4], 0
    inc  r12d
    cmp  r12d, 16
    jl   .dp_f_fill
    ; valid args on the full pool: item_spawn_delay itself reports EAX=0
    mov  eax, 2
    mov  edx, DROP_DELAY_TICKS
    mov  ecx, 0x3F800000
    movd xmm0, ecx
    mov  ecx, 0x41200000
    movd xmm1, ecx
    mov  ecx, 0x3F800000
    movd xmm2, ecx
    call item_spawn_delay
    test eax, eax
    jnz  .dp_fail
    cmp  dword [itemSpawned], 0
    jne  .dp_fail
    ; full-pool drop: EAX=0, bag/selection/counters/pool all unchanged
    call drop_selected
    test eax, eax
    jnz  .dp_fail
    cmp  dword [hotbar+0], 2
    jne  .dp_fail
    cmp  dword [hotbarCount+0], 3
    jne  .dp_fail
    cmp  dword [hotbarDur+0], 7
    jne  .dp_fail
    cmp  dword [selSlot], 0
    jne  .dp_fail
    cmp  dword [selBlock], 2
    jne  .dp_fail
    cmp  dword [itemSpawned], 0
    jne  .dp_fail
    cmp  dword [itemPicked], 0
    jne  .dp_fail
    lea  rax, [itemX]
    cmp  dword [rax], 0x3F800000
    jne  .dp_fail
    lea  rax, [itemY]
    cmp  dword [rax], 0x41200000
    jne  .dp_fail
    lea  rax, [itemZ]
    cmp  dword [rax], 0x3F800000
    jne  .dp_fail
    lea  rax, [itemVY]
    cmp  dword [rax], 0
    jne  .dp_fail
    lea  rax, [itemRot]
    cmp  dword [rax], 0
    jne  .dp_fail
    lea  rax, [itemLife]
    cmp  dword [rax], 0x437A0000
    jne  .dp_fail
    lea  r8,  [itemT]
    lea  r9,  [itemDelay]
    xor  r12d, r12d
    xor  r13d, r13d
.dp_f_check:
    cmp  dword [r8 + r12*4], 1
    jne  .dp_fail
    cmp  dword [r9 + r12*4], 0
    jne  .dp_fail
    inc  r13d
    inc  r12d
    cmp  r12d, 16
    jl   .dp_f_check
    cmp  r13d, 16
    jne  .dp_fail

    ; ---- G (M117): lower world corner facing out (-x,-z): spawn is clamped
    ;      into the world, and the drop is collectable from that edge
    lea  rax, [hotbar]
    lea  rdx, [hotbarCount]
    lea  rcx, [hotbarDur]
    xor  r12d, r12d
.dp_g_bag:
    mov  dword [rax + r12*4], 0
    mov  dword [rdx + r12*4], 0
    mov  dword [rcx + r12*4], 0
    inc  r12d
    cmp  r12d, 6
    jl   .dp_g_bag
    mov  dword [hotbar+0], 2
    mov  dword [hotbarCount+0], 3
    mov  dword [selSlot], 0
    mov  dword [selBlock], 2
    lea  rax, [itemT]
    lea  rdx, [itemDelay]
    xor  r12d, r12d
.dp_g_pool:
    mov  dword [rax + r12*4], 0
    mov  dword [rdx + r12*4], 0
    inc  r12d
    cmp  r12d, 16
    jl   .dp_g_pool
    mov  dword [itemPicked], 0
    mov  dword [itemSpawned], 0
    mov  dword [pX], 0x3F000000             ; 0.5
    mov  dword [pY], 0x41F40000             ; 30.5
    mov  dword [pZ], 0x3F000000             ; 0.5
    mov  dword [pYaw], 0x3F490FDB           ; pi/4: forward (-.707, -.707)
    call drop_selected
    cmp  eax, 1
    jne  .dp_fail
    cmp  dword [hotbar+0], 2
    jne  .dp_fail
    cmp  dword [hotbarCount+0], 2
    jne  .dp_fail
    cmp  dword [selSlot], 0
    jne  .dp_fail
    cmp  dword [selBlock], 2
    jne  .dp_fail
    cmp  dword [itemSpawned], 1
    jne  .dp_fail
    cmp  dword [itemT], 2
    jne  .dp_fail
    cmp  dword [itemDelay], DROP_DELAY_TICKS
    jne  .dp_fail
    lea  rax, [itemX]
    cmp  dword [rax], 0x3F000000            ; clamped to 0.5
    jne  .dp_fail
    lea  rax, [itemY]
    cmp  dword [rax], 0x41FC0000            ; 31.5 = pY + 1.0
    jne  .dp_fail
    lea  rax, [itemZ]
    cmp  dword [rax], 0x3F000000            ; clamped to 0.5
    jne  .dp_fail
    ; pickup at the clamped edge: clear delay and put the drop at foot height
    mov  dword [itemDelay], 0
    mov  eax, [pY]
    mov  [itemY], eax
    movss xmm0, [entDt]
    call item_tick
    cmp  dword [itemT], 0
    jne  .dp_fail
    cmp  dword [itemPicked], 1
    jne  .dp_fail
    cmp  dword [hotbar+0], 2
    jne  .dp_fail
    cmp  dword [hotbarCount+0], 3
    jne  .dp_fail
    cmp  dword [itemDelay], 0
    jne  .dp_fail

    ; ---- G2 (M117): upper corner facing out (+x,+z) with pY+1 above SY:
    ;      x,z clamp to 79.5 and y clamps from 64.0 to 63.5
    lea  rax, [hotbar]
    lea  rdx, [hotbarCount]
    lea  rcx, [hotbarDur]
    xor  r12d, r12d
.dp_g2_bag:
    mov  dword [rax + r12*4], 0
    mov  dword [rdx + r12*4], 0
    mov  dword [rcx + r12*4], 0
    inc  r12d
    cmp  r12d, 6
    jl   .dp_g2_bag
    mov  dword [hotbar+0], 2
    mov  dword [hotbarCount+0], 3
    mov  dword [selSlot], 0
    mov  dword [selBlock], 2
    lea  rax, [itemT]
    lea  rdx, [itemDelay]
    xor  r12d, r12d
.dp_g2_pool:
    mov  dword [rax + r12*4], 0
    mov  dword [rdx + r12*4], 0
    inc  r12d
    cmp  r12d, 16
    jl   .dp_g2_pool
    mov  dword [itemPicked], 0
    mov  dword [itemSpawned], 0
    mov  dword [pX], 0x429F0000             ; 79.5
    mov  dword [pY], 0x427C0000             ; 63.0 -> pY+1 = 64.0
    mov  dword [pZ], 0x429F0000             ; 79.5
    mov  dword [pYaw], 0x407B53D1           ; 5*pi/4: forward (+.707, +.707)
    call drop_selected
    cmp  eax, 1
    jne  .dp_fail
    cmp  dword [hotbar+0], 2
    jne  .dp_fail
    cmp  dword [hotbarCount+0], 2
    jne  .dp_fail
    cmp  dword [selSlot], 0
    jne  .dp_fail
    cmp  dword [selBlock], 2
    jne  .dp_fail
    cmp  dword [itemSpawned], 1
    jne  .dp_fail
    cmp  dword [itemT], 2
    jne  .dp_fail
    cmp  dword [itemDelay], DROP_DELAY_TICKS
    jne  .dp_fail
    lea  rax, [itemX]
    cmp  dword [rax], 0x429F0000            ; clamped to 79.5
    jne  .dp_fail
    lea  rax, [itemY]
    cmp  dword [rax], 0x427E0000            ; clamped to 63.5
    jne  .dp_fail
    lea  rax, [itemZ]
    cmp  dword [rax], 0x429F0000            ; clamped to 79.5
    jne  .dp_fail

    jmp  .dp_done
.dp_fail:
    xor  r15d, r15d
.dp_done:
    ; ---- restore selection + bag + counters
    mov  eax, [rsp+32]
    mov  [selSlot], eax
    mov  eax, [rsp+36]
    mov  [selBlock], eax
    lea  rax, [hotbar]
    lea  rdx, [hotbarCount]
    lea  rcx, [hotbarDur]
    xor  r12d, r12d
.dp_bag_rest:
    mov  ebx, [rsp + 40 + r12*4]
    mov  [rax + r12*4], ebx
    mov  ebx, [rsp + 64 + r12*4]
    mov  [rdx + r12*4], ebx
    mov  ebx, [rsp + 88 + r12*4]
    mov  [rcx + r12*4], ebx
    inc  r12d
    cmp  r12d, 6
    jl   .dp_bag_rest
    mov  eax, [rsp+112]
    mov  [itemPicked], eax
    mov  eax, [rsp+116]
    mov  [itemSpawned], eax
    ; ---- M117: restore the player pose touched by G/G2
    mov  eax, [rsp+644]
    mov  [pX], eax
    mov  eax, [rsp+648]
    mov  [pY], eax
    mov  eax, [rsp+652]
    mov  [pZ], eax
    mov  eax, [rsp+656]
    mov  [pYaw], eax
    ; ---- restore all 8 item arrays
    lea  r8,  [itemT]
    lea  r9,  [itemX]
    lea  r10, [itemY]
    lea  r11, [itemZ]
    lea  rsi, [itemVY]
    lea  rdi, [itemRot]
    lea  rbx, [itemLife]
    lea  rdx, [itemDelay]
    xor  r12d, r12d
.dp_item_rest:
    mov  eax, [rsp + 132 + r12*4]
    mov  [r8 + r12*4], eax
    mov  eax, [rsp + 196 + r12*4]
    mov  [r9 + r12*4], eax
    mov  eax, [rsp + 260 + r12*4]
    mov  [r10 + r12*4], eax
    mov  eax, [rsp + 324 + r12*4]
    mov  [r11 + r12*4], eax
    mov  eax, [rsp + 388 + r12*4]
    mov  [rsi + r12*4], eax
    mov  eax, [rsp + 452 + r12*4]
    mov  [rdi + r12*4], eax
    mov  eax, [rsp + 516 + r12*4]
    mov  [rbx + r12*4], eax
    mov  eax, [rsp + 580 + r12*4]
    mov  [rdx + r12*4], eax
    inc  r12d
    cmp  r12d, 16
    jl   .dp_item_rest
    mov  [dropProof], r15d
    add  rsp, 768
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; player_move_probe - M104: drive the real player_tick with synthetic keys on
;   a throwaway stone platform (x 6..10, z 0..10) at y=59..61 and measure the
;   forward displacement over 60 fixed 1/60 s ticks for: W, W+Ctrl, W+Shift,
;   W+Shift+Ctrl and Ctrl alone.  Requires sprint 1.25..1.35x walk, sneak
;   positive and <=0.35x walk, sneak+Ctrl ~= sneak and <=0.35x walk, Ctrl
;   alone not moving, Shift+Space unable to leave the ground while plain
;   Space still jumps.  Player state, dt and every touched block are
;   snapshotted and restored afterwards.  Playtest only.
; ---------------------------------------------------------------------------
player_move_probe:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 328                   ; 48 + 328 = 376 -> rsp == 0 (mod 16)
    mov  dword [sprintProof], 0
    mov  dword [sneakProof], 0
    mov  dword [sneakEdgeProof], 0
    ; ---- snapshot the real player state and timing
    mov  eax, [pX]
    mov  [rsp+0], eax
    mov  eax, [pY]
    mov  [rsp+4], eax
    mov  eax, [pZ]
    mov  [rsp+8], eax
    mov  eax, [pVX]
    mov  [rsp+12], eax
    mov  eax, [pVY]
    mov  [rsp+16], eax
    mov  eax, [pVZ]
    mov  [rsp+20], eax
    mov  eax, [pYaw]
    mov  [rsp+24], eax
    mov  eax, [pPitch]
    mov  [rsp+28], eax
    mov  eax, [pEyeX]
    mov  [rsp+32], eax
    mov  eax, [pEyeY]
    mov  [rsp+36], eax
    mov  eax, [pEyeZ]
    mov  [rsp+40], eax
    mov  eax, [pOnGround]
    mov  [rsp+44], eax
    mov  eax, [pHealth]
    mov  [rsp+48], eax
    mov  eax, [pDeaths]
    mov  [rsp+52], eax
    mov  eax, [pFallStart]
    mov  [rsp+56], eax
    mov  eax, [inWater]
    mov  [rsp+60], eax
    mov  eax, [deltaT]
    mov  [rsp+64], eax
    mov  eax, [gravityDt]
    mov  [rsp+68], eax
    ; ---- save the original blocks (x 6..10, z 0..10, y 59,60,61)
    xor  r15d, r15d
    xor  r14d, r14d
.mv_save_y:
    mov  r12d, 6
.mv_save_x:
    xor  r13d, r13d
.mv_save_z:
    mov  ecx, r12d
    lea  edx, [r14+59]
    mov  r8d, r13d
    call world_get_block
    mov  [rsp+r15+128], al
    inc  r15d
    inc  r13d
    cmp  r13d, 11
    jl   .mv_save_z
    inc  r12d
    cmp  r12d, 11
    jl   .mv_save_x
    inc  r14d
    cmp  r14d, 3
    jl   .mv_save_y
    ; ---- build the platform: stone floor at y=59, air at y=60/61
    xor  r15d, r15d
    xor  r14d, r14d
.mv_set_y:
    mov  r12d, 6
.mv_set_x:
    xor  r13d, r13d
.mv_set_z:
    mov  ecx, r12d
    lea  edx, [r14+59]
    mov  r8d, r13d
    xor  r9d, r9d
    test r14d, r14d
    jnz  .mv_set_go
    inc  r9d
.mv_set_go:
    call world_set_block
    inc  r15d
    inc  r13d
    cmp  r13d, 11
    jl   .mv_set_z
    inc  r12d
    cmp  r12d, 11
    jl   .mv_set_x
    inc  r14d
    cmp  r14d, 3
    jl   .mv_set_y
    ; ---- case 1: plain W (baseline)
    call .mv_reset_pose
    mov  ebp, 1
    call .mv_run60
    mov  [rsp+72], eax
    ; ---- case 2: W + sprint (Ctrl, bit6)
    call .mv_reset_pose
    mov  ebp, 1+64
    call .mv_run60
    mov  [rsp+76], eax
    ; ---- case 3: W + sneak (Shift, bit5)
    call .mv_reset_pose
    mov  ebp, 1+32
    call .mv_run60
    mov  [rsp+80], eax
    ; ---- case 4: W + sneak + sprint: sneak must win
    call .mv_reset_pose
    mov  ebp, 1+32+64
    call .mv_run60
    mov  [rsp+84], eax
    ; ---- case 5: sprint key alone, no forward input
    call .mv_reset_pose
    mov  ebp, 64
    call .mv_run60
    mov  [rsp+88], eax
    ; ---- case 6: plain Space still jumps (one tick)
    call .mv_reset_pose
    movss xmm0, [entDt]
    call player_set_dt
    mov  ecx, 16
    call player_tick
    mov  dword [rsp+96], 0
    movss xmm0, [pY]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    cmp  eax, 6005
    jl   .mv_jump_norm_done
    movss xmm0, [pVY]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jbe  .mv_jump_norm_done
    mov  dword [rsp+96], 1
.mv_jump_norm_done:
    ; ---- case 7: sneak + Space must stay on the ground (three ticks)
    call .mv_reset_pose
    movss xmm0, [entDt]
    call player_set_dt
    xor  ebx, ebx                   ; highest pY*100 seen
    mov  r12d, 3
.mv_jump_sneak_loop:
    mov  ecx, 16+32
    call player_tick
    movss xmm0, [pY]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    cmp  eax, ebx
    jle  .mv_js_not_higher
    mov  ebx, eax
.mv_js_not_higher:
    dec  r12d
    jnz  .mv_jump_sneak_loop
    mov  dword [rsp+100], 0
    cmp  ebx, 6001
    jg   .mv_jump_sneak_done
    movss xmm0, [pVY]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    ja   .mv_jump_sneak_done
    mov  dword [rsp+100], 1
.mv_jump_sneak_done:
    ; ---- M108 case A: sneak W from the z=0 edge, 60 ticks.  The support
    ;      guard must stop the AABB at the edge (z*100 around -28..-30) and
    ;      the player must stay grounded at y=60 on every tick.
    call .mv_reset_edge
    movss xmm0, [entDt]
    call player_set_dt
    mov  ebp, 1+32
    mov  r12d, 60
    mov  ebx, 0x7FFFFFFF
.mv_edge_a_loop:
    mov  ecx, ebp
    call player_tick
    movss xmm0, [pY]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    cmp  eax, ebx
    jge  .mv_edge_a_keep
    mov  ebx, eax
.mv_edge_a_keep:
    dec  r12d
    jnz  .mv_edge_a_loop
    mov  [rsp+104], ebx             ; min pY*100
    movss xmm0, [pY]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    mov  [rsp+108], eax             ; final pY*100
    movss xmm0, [pZ]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    mov  [rsp+112], eax             ; final pZ*100
    mov  eax, [pOnGround]
    mov  [rsp+116], eax
    ; ---- M108 case B (control): plain W from the same spot must walk off
    ;      the edge and fall.
    call .mv_reset_edge
    movss xmm0, [entDt]
    call player_set_dt
    mov  ebp, 1
    mov  r12d, 60
.mv_edge_b_loop:
    mov  ecx, ebp
    call player_tick
    dec  r12d
    jnz  .mv_edge_b_loop
    movss xmm0, [pY]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    mov  [rsp+120], eax             ; final pY*100
    movss xmm0, [pZ]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    mov  [rsp+124], eax             ; final pZ*100
    mov  eax, [pOnGround]
    mov  [rsp+296], eax
    ; ---- M108 case C: sneak right (D, bit3) along the edge still moves;
    ;      the guard only refuses moves that lose support under the AABB.
    call .mv_reset_edge
    movss xmm0, [entDt]
    call player_set_dt
    mov  ebp, 8+32
    mov  r12d, 60
.mv_edge_c_loop:
    mov  ecx, ebp
    call player_tick
    dec  r12d
    jnz  .mv_edge_c_loop
    movss xmm0, [pX]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    mov  [rsp+300], eax             ; final pX*100
    movss xmm0, [pY]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    mov  [rsp+304], eax             ; final pY*100
    mov  eax, [pOnGround]
    mov  [rsp+308], eax
    ; ---- assert sneak edge guard (all three cases must pass)
    cmp  dword [rsp+104], 6000      ; A never dipped below y=60
    jl   .mv_edge_done
    cmp  dword [rsp+108], 6000      ; A ends at y=60
    jl   .mv_edge_done
    cmp  dword [rsp+116], 0         ; A still grounded
    je   .mv_edge_done
    cmp  dword [rsp+112], -45       ; A never left the platform edge
    jl   .mv_edge_done
    cmp  dword [rsp+112], 0         ; A actually walked up to the edge
    jg   .mv_edge_done
    cmp  dword [rsp+120], 5900      ; B fell clearly below the platform
    jge  .mv_edge_done
    cmp  dword [rsp+124], -30       ; B walked off the edge
    jg   .mv_edge_done
    cmp  dword [rsp+300], 920       ; C slid ~1.28 blocks along the edge
    jl   .mv_edge_done
    cmp  dword [rsp+304], 6000      ; C stayed on the platform
    jl   .mv_edge_done
    cmp  dword [rsp+308], 0
    je   .mv_edge_done
    mov  dword [sneakEdgeProof], 1
.mv_edge_done:
    ; ---- assert sprint: 1.25x <= sprint/walk <= 1.35x, Ctrl alone stays put
    mov  eax, [rsp+72]              ; walk
    test eax, eax
    jle  .mv_assert_done
    mov  ecx, [rsp+76]              ; sprint
    imul ecx, ecx, 100
    mov  edx, eax
    imul edx, edx, 125
    cmp  ecx, edx
    jl   .mv_sprint_done
    mov  edx, eax
    imul edx, edx, 135
    cmp  ecx, edx
    jg   .mv_sprint_done
    cmp  dword [rsp+88], 2          ; Ctrl without W: no displacement
    jg   .mv_sprint_done
    mov  dword [sprintProof], 1
.mv_sprint_done:
    ; ---- assert sneak: positive, <= 0.35x walk, sneak+sprint ~= sneak and
    ;      <= 0.35x walk, sneaking Space cannot jump, plain Space still jumps
    mov  ecx, [rsp+80]              ; sneak
    test ecx, ecx
    jle  .mv_assert_done
    mov  edx, ecx
    imul edx, edx, 100
    mov  ebx, eax
    imul ebx, ebx, 35
    cmp  edx, ebx
    jg   .mv_assert_done
    mov  edx, [rsp+84]
    imul edx, edx, 100
    cmp  edx, ebx
    jg   .mv_assert_done
    mov  edx, [rsp+84]
    sub  edx, ecx
    jge  .mv_diff_ok
    neg  edx
.mv_diff_ok:
    cmp  edx, 3
    jg   .mv_assert_done
    cmp  dword [rsp+100], 1
    jne  .mv_assert_done
    cmp  dword [rsp+96], 1
    jne  .mv_assert_done
    mov  dword [sneakProof], 1
.mv_assert_done:
    ; ---- put every touched block back
    xor  r15d, r15d
    xor  r14d, r14d
.mv_rest_y:
    mov  r12d, 6
.mv_rest_x:
    xor  r13d, r13d
.mv_rest_z:
    movzx r9d, byte [rsp+r15+128]
    mov  ecx, r12d
    lea  edx, [r14+59]
    mov  r8d, r13d
    call world_set_block
    inc  r15d
    inc  r13d
    cmp  r13d, 11
    jl   .mv_rest_z
    inc  r12d
    cmp  r12d, 11
    jl   .mv_rest_x
    inc  r14d
    cmp  r14d, 3
    jl   .mv_rest_y
    ; ---- restore the player and timing state exactly
    mov  eax, [rsp+0]
    mov  [pX], eax
    mov  eax, [rsp+4]
    mov  [pY], eax
    mov  eax, [rsp+8]
    mov  [pZ], eax
    mov  eax, [rsp+12]
    mov  [pVX], eax
    mov  eax, [rsp+16]
    mov  [pVY], eax
    mov  eax, [rsp+20]
    mov  [pVZ], eax
    mov  eax, [rsp+24]
    mov  [pYaw], eax
    mov  eax, [rsp+28]
    mov  [pPitch], eax
    mov  eax, [rsp+32]
    mov  [pEyeX], eax
    mov  eax, [rsp+36]
    mov  [pEyeY], eax
    mov  eax, [rsp+40]
    mov  [pEyeZ], eax
    mov  eax, [rsp+44]
    mov  [pOnGround], eax
    mov  eax, [rsp+48]
    mov  [pHealth], eax
    mov  eax, [rsp+52]
    mov  [pDeaths], eax
    mov  eax, [rsp+56]
    mov  [pFallStart], eax
    mov  eax, [rsp+60]
    mov  [inWater], eax
    mov  eax, [rsp+64]
    mov  [deltaT], eax
    mov  eax, [rsp+68]
    mov  [gravityDt], eax
    call world_rebuild
    add  rsp, 328
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---- helper: put the probe player on the platform facing -z, at rest
.mv_reset_pose:
    mov  dword [pX], 0x41000000     ; 8.0
    mov  dword [pY], 0x42700000     ; 60.0
    mov  dword [pZ], 0x41180000     ; 9.5
    xorps xmm0, xmm0
    movss [pVX], xmm0
    movss [pVY], xmm0
    movss [pVZ], xmm0
    mov  dword [pYaw], 0
    mov  dword [pPitch], 0
    mov  dword [pOnGround], 1
    ret

; ---- helper: probe player at the z=0 platform edge, facing -z, at rest
.mv_reset_edge:
    mov  dword [pX], 0x41000000     ; 8.0
    mov  dword [pY], 0x42700000     ; 60.0
    mov  dword [pZ], 0x3F000000     ; 0.5
    xorps xmm0, xmm0
    movss [pVX], xmm0
    movss [pVY], xmm0
    movss [pVZ], xmm0
    mov  dword [pYaw], 0
    mov  dword [pPitch], 0
    mov  dword [pOnGround], 1
    ret

; ---- helper: 60 player_tick calls with EBP as the key mask; EAX = forward
;      displacement in 1/100 blocks
.mv_run60:
    sub  rsp, 8
    movss xmm0, [entDt]
    call player_set_dt
    mov  r12d, 60
.mv_run60_loop:
    mov  ecx, ebp
    call player_tick
    dec  r12d
    jnz  .mv_run60_loop
    movss xmm0, [probeZ0]
    subss xmm0, [pZ]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    add  rsp, 8
    ret

; ---------------------------------------------------------------------------
; wool_probe - M105: sheep/wool 23 closure probe. Runs on a throwaway stone
;   platform high in the air (x 6..10, z 0..10, y 59..61), appends synthetic
;   sheep to the herd (never touching real entries), and exercises the real
;   paths: mob_damage kill -> mob_drop_item(3)=23 -> item_spawn -> item_tick
;   pickup -> add_to_hotbar(23) -> place_selected (world_set_block 23,
;   blockDef, quad delta) -> dig_selected (bare hand, can_mine/dig_drop 23) ->
;   item pickup. Also checks the sparse block-id rejection and that the live
;   herd started with exactly two type-3 sheep. Every player, bag, item, mob,
;   counter and block touched is snapshotted and restored. Playtest only.
; ---------------------------------------------------------------------------
wool_probe:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 3032                  ; 48 + 3032 = 3080 -> rsp == 0 (mod 16)
    mov  dword [woolProof], 0

    ; ---- M107: snapshot the particle pool: pArr (48 * 44 B), partNext, pSpd
    ;      (the only globals written by particles_burst/_at -> p_spawn; pDt is
    ;      only written by particles_tick, which wool_probe never calls).
    lea  rsi, [rel pArr]
    lea  rdi, [rsp+872]
    mov  ecx, 48*44
    rep movsb
    mov  eax, [partNext]
    mov  [rsp+2984], eax
    mov  eax, [pSpd]
    mov  [rsp+2988], eax

    ; ---- snapshot player state (32..103)
    mov  eax, [pX]
    mov  [rsp+32], eax
    mov  eax, [pY]
    mov  [rsp+36], eax
    mov  eax, [pZ]
    mov  [rsp+40], eax
    mov  eax, [pVX]
    mov  [rsp+44], eax
    mov  eax, [pVY]
    mov  [rsp+48], eax
    mov  eax, [pVZ]
    mov  [rsp+52], eax
    mov  eax, [pYaw]
    mov  [rsp+56], eax
    mov  eax, [pPitch]
    mov  [rsp+60], eax
    mov  eax, [pEyeX]
    mov  [rsp+64], eax
    mov  eax, [pEyeY]
    mov  [rsp+68], eax
    mov  eax, [pEyeZ]
    mov  [rsp+72], eax
    mov  eax, [pOnGround]
    mov  [rsp+76], eax
    mov  eax, [pHealth]
    mov  [rsp+80], eax
    mov  eax, [pDeaths]
    mov  [rsp+84], eax
    mov  eax, [pFallStart]
    mov  [rsp+88], eax
    mov  eax, [inWater]
    mov  [rsp+92], eax
    mov  eax, [deltaT]
    mov  [rsp+96], eax
    mov  eax, [gravityDt]
    mov  [rsp+100], eax

    ; ---- snapshot misc + bag + counters + mobCount
    mov  eax, [selBlock]
    mov  [rsp+104], eax
    mov  eax, [selSlot]
    mov  [rsp+108], eax
    mov  eax, [hitX]
    mov  [rsp+112], eax
    mov  eax, [hitY]
    mov  [rsp+116], eax
    mov  eax, [hitZ]
    mov  [rsp+120], eax
    mov  eax, [rayOk]
    mov  [rsp+124], eax
    xor  r13d, r13d
.wp_bag_snap:
    cmp  r13d, 6
    jge  .wp_bag_snap_done
    lea  rax, [hotbar]
    mov  eax, [rax + r13*4]
    lea  rdx, [rsp+128]
    mov  [rdx + r13*4], eax
    lea  rax, [hotbarCount]
    mov  eax, [rax + r13*4]
    lea  rdx, [rsp+152]
    mov  [rdx + r13*4], eax
    lea  rax, [hotbarDur]
    mov  eax, [rax + r13*4]
    lea  rdx, [rsp+176]
    mov  [rdx + r13*4], eax
    inc  r13d
    jmp  .wp_bag_snap
.wp_bag_snap_done:
    mov  eax, [itemPicked]
    mov  [rsp+200], eax
    mov  eax, [itemSpawned]
    mov  [rsp+204], eax
    mov  eax, [mobHits]
    mov  [rsp+208], eax
    mov  eax, [mobKilled]
    mov  [rsp+212], eax
    mov  eax, [sfxPlays]
    mov  [rsp+216], eax
    mov  eax, [mobCount]
    mov  [rsp+220], eax

    ; ---- snapshot the 16 dropped-item slots (7 parallel arrays, 224..671)
    xor  r13d, r13d
.wp_item_snap:
    cmp  r13d, 16
    jge  .wp_item_snap_done
    lea  rax, [itemT]
    mov  eax, [rax + r13*4]
    lea  rdx, [rsp+224]
    mov  [rdx + r13*4], eax
    lea  rax, [itemX]
    mov  eax, [rax + r13*4]
    lea  rdx, [rsp+288]
    mov  [rdx + r13*4], eax
    lea  rax, [itemY]
    mov  eax, [rax + r13*4]
    lea  rdx, [rsp+352]
    mov  [rdx + r13*4], eax
    lea  rax, [itemZ]
    mov  eax, [rax + r13*4]
    lea  rdx, [rsp+416]
    mov  [rdx + r13*4], eax
    lea  rax, [itemVY]
    mov  eax, [rax + r13*4]
    lea  rdx, [rsp+480]
    mov  [rdx + r13*4], eax
    lea  rax, [itemRot]
    mov  eax, [rax + r13*4]
    lea  rdx, [rsp+544]
    mov  [rdx + r13*4], eax
    lea  rax, [itemLife]
    mov  eax, [rax + r13*4]
    lea  rdx, [rsp+608]
    mov  [rdx + r13*4], eax
    inc  r13d
    jmp  .wp_item_snap
.wp_item_snap_done:

    ; ---- snapshot the throwaway platform region (x 6..10, z 0..10, y 59..61)
    xor  r15d, r15d
    xor  r14d, r14d
.wp_save_y:
    mov  r12d, 6
.wp_save_x:
    xor  r13d, r13d
.wp_save_z:
    mov  ecx, r12d
    lea  edx, [r14+59]
    mov  r8d, r13d
    call world_get_block
    lea  rdx, [rsp+672]
    mov  [rdx + r15], al
    inc  r15d
    inc  r13d
    cmp  r13d, 11
    jl   .wp_save_z
    inc  r12d
    cmp  r12d, 11
    jl   .wp_save_x
    inc  r14d
    cmp  r14d, 3
    jl   .wp_save_y

    ; ---- 1) the live world starts with exactly two type-3 sheep
    xor  eax, eax
    xor  edx, edx
    lea  rcx, [mobType]
.wp_sheep_scan:
    cmp  edx, [mobCount]
    jge  .wp_sheep_scanned
    cmp  dword [rcx + rdx*4], 3
    jne  .wp_sheep_next
    inc  eax
.wp_sheep_next:
    inc  edx
    jmp  .wp_sheep_scan
.wp_sheep_scanned:
    cmp  eax, 2
    sete al
    movzx eax, al
    mov  [woolProof], eax

    ; ---- 2) synthetic sheep survives one hit and gets its flee timer (M101)
    mov  eax, [rsp+220]
    cmp  eax, [mobMax]
    jl   .wp_flee_try
    mov  dword [woolProof], 0       ; M107: no room to append -> assertion failed
    jmp  .wp_flee_skip
.wp_flee_try:
    mov  r12d, eax
    lea  rdx, [mobX]
    movss xmm0, [pX]
    movss [rdx + r12*4], xmm0
    lea  rdx, [mobY]
    movss xmm0, [pY]
    movss [rdx + r12*4], xmm0
    lea  rdx, [mobZ]
    movss xmm0, [pZ]
    movss [rdx + r12*4], xmm0
    lea  rdx, [mobYaw]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobType]
    mov  dword [rdx + r12*4], 3
    lea  rdx, [mobHp]
    mov  dword [rdx + r12*4], 3
    lea  rdx, [mobTimer]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobMoving]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobLegPhase]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobFlee]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobDetour]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobDetourSide]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobFuse]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobShootCd]
    mov  dword [rdx + r12*4], 0
    mov  dword [selBlock], 0
    inc  dword [mobCount]
    mov  ecx, r12d
    call mob_damage
    xor  eax, eax
    mov  ecx, [rsp+220]
    inc  ecx
    cmp  dword [mobCount], ecx
    jne  .wp_flee_flag_done
    mov  r12d, [rsp+220]
    lea  rdx, [mobFlee]
    movss xmm0, [rdx + r12*4]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    seta al
.wp_flee_flag_done:
    movzx eax, al
    and  [woolProof], eax
    mov  eax, [rsp+220]
    mov  [mobCount], eax
    mov  r12d, eax
    lea  rdx, [mobType]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobHp]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobFlee]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobFuse]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobShootCd]
    mov  dword [rdx + r12*4], 0
.wp_flee_skip:

    ; ---- clear the probe drop/bag state (snapshots restore it at the end)
    xor  r13d, r13d
.wp_clear_items:
    cmp  r13d, 16
    jge  .wp_clear_items_done
    lea  rax, [itemT]
    mov  dword [rax + r13*4], 0
    inc  r13d
    jmp  .wp_clear_items
.wp_clear_items_done:
    xor  r13d, r13d
.wp_clear_bag:
    cmp  r13d, 6
    jge  .wp_clear_bag_done
    lea  rax, [hotbar]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarCount]
    mov  dword [rax + r13*4], 0
    lea  rax, [hotbarDur]
    mov  dword [rax + r13*4], 0
    inc  r13d
    jmp  .wp_clear_bag
.wp_clear_bag_done:
    mov  dword [selBlock], 0
    mov  dword [selSlot], 0
    mov  dword [itemPicked], 0
    mov  dword [itemSpawned], 0
    mov  dword [mobHits], 0
    mov  dword [mobKilled], 0
    mov  dword [rsp+864], -1

    ; ---- 3) real mob_damage lethal path on a synthetic sheep -> item 23
    mov  eax, [rsp+220]
    cmp  eax, [mobMax]
    jl   .wp_kill_try
    mov  dword [woolProof], 0       ; M107: no room to append -> assertion failed
    jmp  .wp_kill_skip
.wp_kill_try:
    mov  r12d, eax
    lea  rdx, [mobX]
    movss xmm0, [pX]
    movss [rdx + r12*4], xmm0
    lea  rdx, [mobY]
    movss xmm0, [pY]
    movss [rdx + r12*4], xmm0
    lea  rdx, [mobZ]
    movss xmm0, [pZ]
    movss [rdx + r12*4], xmm0
    lea  rdx, [mobYaw]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobType]
    mov  dword [rdx + r12*4], 3
    lea  rdx, [mobHp]
    mov  dword [rdx + r12*4], 1
    lea  rdx, [mobTimer]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobMoving]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobLegPhase]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobFlee]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobDetour]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobDetourSide]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobFuse]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobShootCd]
    mov  dword [rdx + r12*4], 0
    inc  dword [mobCount]
    mov  ecx, r12d
    call mob_damage
    xor  eax, eax
    mov  ecx, [rsp+220]
    cmp  dword [mobCount], ecx     ; killed the appended last mob: count restored
    sete al
    movzx eax, al
    and  [woolProof], eax
    xor  r13d, r13d
.wp_drop_scan:
    cmp  r13d, 16
    jge  .wp_drop_scan_done
    lea  rax, [itemT]
    cmp  dword [rax + r13*4], B_WOOL
    jne  .wp_drop_next
    mov  [rsp+864], r13d
    jmp  .wp_drop_scan_done
.wp_drop_next:
    inc  r13d
    jmp  .wp_drop_scan
.wp_drop_scan_done:
    xor  eax, eax
    cmp  dword [rsp+864], 0
    setge al
    movzx eax, al
    and  [woolProof], eax
    ; ---- real item_tick pickup into the empty hotbar
    movss xmm0, [entDt]
    call item_tick
    cmp  dword [rsp+864], 0
    jge  .wp_pick_try
    mov  dword [woolProof], 0       ; M107: no dropped wool to pick up
    jmp  .wp_pick_skip
.wp_pick_try:
    mov  ebx, 1
    cmp  dword [itemPicked], 1
    jne  .wp_pick_fail
    mov  ecx, [rsp+864]
    lea  rdx, [itemT]
    cmp  dword [rdx + rcx*4], 0
    jne  .wp_pick_fail
    mov  ecx, B_WOOL
    call hotbar_count_of
    cmp  eax, 1
    jne  .wp_pick_fail
    jmp  .wp_pick_done
.wp_pick_fail:
    xor  ebx, ebx
.wp_pick_done:
    and  [woolProof], ebx
.wp_pick_skip:
    mov  r12d, [rsp+220]
    lea  rdx, [mobType]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobHp]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobFlee]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobFuse]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobShootCd]
    mov  dword [rdx + r12*4], 0
    mov  eax, [rsp+220]
    mov  [mobCount], eax
.wp_kill_skip:

    ; ---- 4) blockDef row 23, bare-hand can_mine / dig_drop
    lea  rdx, [blockDef]
    mov  ebx, 1
    movzx eax, byte [rdx+92]
    cmp  eax, 1
    jne  .wp_bd_fail
    movzx eax, byte [rdx+93]
    test eax, eax
    jnz  .wp_bd_fail
    movzx eax, byte [rdx+94]
    test eax, eax
    jnz  .wp_bd_fail
    movzx eax, byte [rdx+95]
    cmp  eax, 255
    jne  .wp_bd_fail
    jmp  .wp_bd_done
.wp_bd_fail:
    xor  ebx, ebx
.wp_bd_done:
    and  [woolProof], ebx
    mov  dword [selBlock], 0
    mov  ecx, B_WOOL
    call can_mine
    cmp  eax, 1
    sete al
    movzx eax, al
    and  [woolProof], eax
    mov  eax, B_WOOL
    call dig_drop
    cmp  eax, B_WOOL
    sete al
    movzx eax, al
    and  [woolProof], eax

    ; ---- build the throwaway platform: stone at y=59, air at y=60/61
    xor  r14d, r14d
.wp_build_y:
    mov  r12d, 6
.wp_build_x:
    xor  r13d, r13d
.wp_build_z:
    mov  ecx, r12d
    lea  edx, [r14+59]
    mov  r8d, r13d
    xor  r9d, r9d
    test r14d, r14d
    jnz  .wp_build_go
    inc  r9d
.wp_build_go:
    call world_set_block
    inc  r13d
    cmp  r13d, 11
    jl   .wp_build_z
    inc  r12d
    cmp  r12d, 11
    jl   .wp_build_x
    inc  r14d
    cmp  r14d, 3
    jl   .wp_build_y


    ; ---- 5) world_set_block rejects item ids 16..22 and 24, accepts 23
    lea  r14, [wpBadIds]
    mov  ebx, 1
.wp_bad_loop:
    movzx r9d, byte [r14]
    test r9d, r9d
    jz   .wp_bad_done
    mov  ecx, 8
    mov  edx, 61
    mov  r8d, 5
    call world_set_block
    mov  ecx, 8
    mov  edx, 61
    mov  r8d, 5
    call world_get_block
    test eax, eax
    jnz  .wp_bad_fail
    inc  r14
    jmp  .wp_bad_loop
.wp_bad_fail:
    xor  ebx, ebx
.wp_bad_done:
    and  [woolProof], ebx
    mov  ecx, 9
    mov  edx, 61
    mov  r8d, 5
    mov  r9d, B_WOOL
    call world_set_block
    mov  ecx, 9
    mov  edx, 61
    mov  r8d, 5
    call world_get_block
    cmp  eax, B_WOOL
    sete al
    movzx eax, al
    and  [woolProof], eax
    mov  ecx, 9
    mov  edx, 61
    mov  r8d, 5
    xor  r9d, r9d
    call world_set_block
    call world_rebuild
    mov  eax, [quadCount]
    mov  [rsp+840], eax             ; q0: platform without a wool block

    ; ---- 6) real place_selected path with the wool picked up above
    mov  ecx, B_WOOL
    call set_sel_block
    cmp  dword [selBlock], B_WOOL
    sete al
    movzx eax, al
    and  [woolProof], eax
    mov  dword [pX], 0x41080000     ; 8.5
    mov  dword [pY], 0x42700000     ; 60.0
    mov  dword [pZ], 0x41180000     ; 9.5
    xorps xmm0, xmm0
    movss [pVX], xmm0
    movss [pVY], xmm0
    movss [pVZ], xmm0
    mov  dword [pYaw], 0
    mov  eax, [posePitch]           ; -1.0: look down-forward
    mov  [pPitch], eax
    mov  dword [pOnGround], 1
    movss xmm0, [pX]
    movss [pEyeX], xmm0
    movss xmm0, [pY]
    addss xmm0, [one62]
    movss [pEyeY], xmm0
    movss xmm0, [pZ]
    movss [pEyeZ], xmm0
    mov  dword [rsp+868], 0
    xor  ebx, ebx                   ; M107: place-segment proof starts false
    call ray_hit
    test eax, eax
    jz   .wp_place_done
    mov  eax, [hitX]
    mov  [rsp+852], eax
    mov  eax, [hitY]
    inc  eax
    mov  [rsp+856], eax
    mov  eax, [hitZ]
    mov  [rsp+860], eax
    mov  ecx, [rsp+852]
    mov  edx, [rsp+856]
    mov  r8d, [rsp+860]
    call world_get_block
    test eax, eax
    jnz  .wp_place_done             ; target cell not air -> assertion failed
    call place_selected
    mov  ecx, [rsp+852]
    mov  edx, [rsp+856]
    mov  r8d, [rsp+860]
    call world_get_block
    cmp  eax, B_WOOL
    sete al
    movzx eax, al
    mov  [rsp+868], eax             ; did the block land?
    mov  ebx, eax
    call world_rebuild
    mov  eax, [quadCount]
    mov  [rsp+844], eax             ; q1: platform + wool
    xor  ecx, ecx
    cmp  eax, [rsp+840]
    seta cl
    movzx eax, cl
    and  ebx, eax
    mov  ecx, B_WOOL
    call hotbar_count_of
    test eax, eax
    sete al
    movzx eax, al
    and  ebx, eax
.wp_place_done:
    and  [woolProof], ebx

    ; ---- 7) real dig_selected breaks the wool (bare hands) -> drop 23 -> pickup
    xor  ebx, ebx                   ; M107: dig-segment proof starts false
    cmp  dword [rsp+868], 0
    je   .wp_dig_done
    call ray_hit
    test eax, eax
    jz   .wp_dig_done
    mov  eax, [hitX]
    cmp  eax, [rsp+852]
    jne  .wp_dig_done
    mov  eax, [hitY]
    cmp  eax, [rsp+856]
    jne  .wp_dig_done
    mov  eax, [hitZ]
    cmp  eax, [rsp+860]
    jne  .wp_dig_done
    call dig_selected
    mov  ecx, [rsp+852]
    mov  edx, [rsp+856]
    mov  r8d, [rsp+860]
    call world_get_block
    test eax, eax
    setz al
    movzx eax, al
    mov  ebx, eax
    mov  dword [rsp+864], -1
    xor  r13d, r13d
.wp_dig_scan:
    cmp  r13d, 16
    jge  .wp_dig_scan_done
    lea  rax, [itemT]
    cmp  dword [rax + r13*4], B_WOOL
    jne  .wp_dig_next
    mov  [rsp+864], r13d
    jmp  .wp_dig_scan_done
.wp_dig_next:
    inc  r13d
    jmp  .wp_dig_scan
.wp_dig_scan_done:
    xor  eax, eax
    cmp  dword [rsp+864], 0
    setge al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [entDt]
    call item_tick
    cmp  dword [rsp+864], 0
    jl   .wp_dig_fail
    mov  ecx, [rsp+864]
    lea  rdx, [itemT]
    cmp  dword [rdx + rcx*4], 0
    jne  .wp_dig_fail
    mov  ecx, B_WOOL
    call hotbar_count_of
    cmp  eax, 1
    jne  .wp_dig_fail
    jmp  .wp_dig_proof
.wp_dig_fail:
    xor  ebx, ebx
.wp_dig_proof:
    and  [woolProof], ebx
    call world_rebuild
    mov  eax, [quadCount]
    mov  [rsp+848], eax             ; q2: wool removed again
    mov  ebx, 1
    xor  ecx, ecx
    cmp  eax, [rsp+840]
    sete cl
    movzx eax, cl
    and  ebx, eax
    and  [woolProof], ebx
.wp_dig_done:
    and  [woolProof], ebx           ; M107: skipped dig (ebx=0) also fails proof

    ; ---- restore everything the probe borrowed
    mov  r12d, [rsp+220]
    lea  rdx, [mobType]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobHp]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobFlee]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobFuse]
    mov  dword [rdx + r12*4], 0
    lea  rdx, [mobShootCd]
    mov  dword [rdx + r12*4], 0
    mov  eax, [rsp+220]
    mov  [mobCount], eax
    xor  r13d, r13d
.wp_item_rest:
    cmp  r13d, 16
    jge  .wp_item_rest_done
    lea  rax, [rsp+224]
    mov  eax, [rax + r13*4]
    lea  rdx, [itemT]
    mov  [rdx + r13*4], eax
    lea  rax, [rsp+288]
    mov  eax, [rax + r13*4]
    lea  rdx, [itemX]
    mov  [rdx + r13*4], eax
    lea  rax, [rsp+352]
    mov  eax, [rax + r13*4]
    lea  rdx, [itemY]
    mov  [rdx + r13*4], eax
    lea  rax, [rsp+416]
    mov  eax, [rax + r13*4]
    lea  rdx, [itemZ]
    mov  [rdx + r13*4], eax
    lea  rax, [rsp+480]
    mov  eax, [rax + r13*4]
    lea  rdx, [itemVY]
    mov  [rdx + r13*4], eax
    lea  rax, [rsp+544]
    mov  eax, [rax + r13*4]
    lea  rdx, [itemRot]
    mov  [rdx + r13*4], eax
    lea  rax, [rsp+608]
    mov  eax, [rax + r13*4]
    lea  rdx, [itemLife]
    mov  [rdx + r13*4], eax
    inc  r13d
    jmp  .wp_item_rest
.wp_item_rest_done:
    mov  eax, [rsp+200]
    mov  [itemPicked], eax
    mov  eax, [rsp+204]
    mov  [itemSpawned], eax
    mov  eax, [rsp+208]
    mov  [mobHits], eax
    mov  eax, [rsp+212]
    mov  [mobKilled], eax
    mov  eax, [rsp+216]
    mov  [sfxPlays], eax
    xor  r13d, r13d
.wp_bag_rest:
    cmp  r13d, 6
    jge  .wp_bag_rest_done
    lea  rax, [rsp+128]
    mov  eax, [rax + r13*4]
    lea  rdx, [hotbar]
    mov  [rdx + r13*4], eax
    lea  rax, [rsp+152]
    mov  eax, [rax + r13*4]
    lea  rdx, [hotbarCount]
    mov  [rdx + r13*4], eax
    lea  rax, [rsp+176]
    mov  eax, [rax + r13*4]
    lea  rdx, [hotbarDur]
    mov  [rdx + r13*4], eax
    inc  r13d
    jmp  .wp_bag_rest
.wp_bag_rest_done:
    mov  eax, [rsp+104]
    mov  [selBlock], eax
    mov  eax, [rsp+108]
    mov  [selSlot], eax
    mov  eax, [rsp+112]
    mov  [hitX], eax
    mov  eax, [rsp+116]
    mov  [hitY], eax
    mov  eax, [rsp+120]
    mov  [hitZ], eax
    mov  eax, [rsp+124]
    mov  [rayOk], eax

    ; ---- restore the platform blocks and rebuild the real world
    xor  r15d, r15d
    xor  r14d, r14d
.wp_rest_y:
    mov  r12d, 6
.wp_rest_x:
    xor  r13d, r13d
.wp_rest_z:
    lea  rax, [rsp+672]
    movzx r9d, byte [rax + r15]
    mov  ecx, r12d
    lea  edx, [r14+59]
    mov  r8d, r13d
    call world_set_block
    inc  r15d
    inc  r13d
    cmp  r13d, 11
    jl   .wp_rest_z
    inc  r12d
    cmp  r12d, 11
    jl   .wp_rest_x
    inc  r14d
    cmp  r14d, 3
    jl   .wp_rest_y
    call world_rebuild

    ; ---- restore player and timing state
    mov  eax, [rsp+32]
    mov  [pX], eax
    mov  eax, [rsp+36]
    mov  [pY], eax
    mov  eax, [rsp+40]
    mov  [pZ], eax
    mov  eax, [rsp+44]
    mov  [pVX], eax
    mov  eax, [rsp+48]
    mov  [pVY], eax
    mov  eax, [rsp+52]
    mov  [pVZ], eax
    mov  eax, [rsp+56]
    mov  [pYaw], eax
    mov  eax, [rsp+60]
    mov  [pPitch], eax
    mov  eax, [rsp+64]
    mov  [pEyeX], eax
    mov  eax, [rsp+68]
    mov  [pEyeY], eax
    mov  eax, [rsp+72]
    mov  [pEyeZ], eax
    mov  eax, [rsp+76]
    mov  [pOnGround], eax
    mov  eax, [rsp+80]
    mov  [pHealth], eax
    mov  eax, [rsp+84]
    mov  [pDeaths], eax
    mov  eax, [rsp+88]
    mov  [pFallStart], eax
    mov  eax, [rsp+92]
    mov  [inWater], eax
    mov  eax, [rsp+96]
    mov  [deltaT], eax
    mov  eax, [rsp+100]
    mov  [gravityDt], eax

    ; ---- M107: restore particle pool state bit-for-bit (array + cursor + scratch)
    lea  rsi, [rsp+872]
    lea  rdi, [rel pArr]
    mov  ecx, 48*44
    rep movsb
    mov  eax, [rsp+2984]
    mov  [partNext], eax
    mov  eax, [rsp+2988]
    mov  [pSpd], eax
    add  rsp, 3032
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; creeper_probe_temp - M123 probe helper: overwrite one mob slot with a fresh
;   creeper. ECX = slot, XMM0/1/2 = x/y/z, EDX = hp, R8D = fuse float bits.
;   Leaf, volatile registers only.
; ---------------------------------------------------------------------------
creeper_probe_temp:
    movss xmm3, xmm0
    movss xmm4, xmm1
    movss xmm5, xmm2
    lea  rax, [mobX]
    movss [rax + rcx*4], xmm3
    lea  rax, [mobY]
    movss [rax + rcx*4], xmm4
    lea  rax, [mobZ]
    movss [rax + rcx*4], xmm5
    lea  rax, [mobYaw]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobType]
    mov  dword [rax + rcx*4], 4
    lea  rax, [mobHp]
    mov  [rax + rcx*4], edx
    lea  rax, [mobTimer]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobMoving]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobLegPhase]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobFlee]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobDetour]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobDetourSide]
    mov  dword [rax + rcx*4], 0
    lea  rax, [mobFuse]
    mov  [rax + rcx*4], r8d
    lea  rax, [mobShootCd]
    mov  dword [rax + rcx*4], 0
    ret

; creeper_probe stack layout (rsp base after sub rsp, 4360; 32 bytes home first)
%define CP_PX 32
%define CP_PY 36
%define CP_PZ 40
%define CP_PVX 44
%define CP_PVY 48
%define CP_PVZ 52
%define CP_PYAW 56
%define CP_PPITCH 60
%define CP_PEYEX 64
%define CP_PEYEY 68
%define CP_PEYEZ 72
%define CP_PONGROUND 76
%define CP_PHEALTH 80
%define CP_PDEATHS 84
%define CP_PFALLSTART 88
%define CP_INWATER 92
%define CP_DELTAT 96
%define CP_GRAVITYDT 100
%define CP_ARMORHP 104
%define CP_HURTFLASH 108
%define CP_REGENT 112
%define CP_TOASTT 116
%define CP_TOASTSTR 120
%define CP_MOBHITS 128
%define CP_MOBKILLED 132
%define CP_MOBHURT 136
%define CP_SFXPLAYS 140
%define CP_MOBSTEPUPS 144
%define CP_MOBDETOURS 148
%define CP_MOBGROANS 152
%define CP_ZOMBIETICKS 156
%define CP_RANDSEED 160
%define CP_SHEEPRAND 164
%define CP_SAVEDRAND 168
%define CP_NIGHTRNG 172
%define CP_NIGHTT 176
%define CP_DAYFACTOR 180
%define CP_SPAWNSEQ 184
%define CP_ITEMPICKED 188
%define CP_ITEMSPAWNED 192
%define CP_MOBCOUNT 196
%define CP_CURMOBIDX 200
%define CP_BURNT 204
%define CP_FUSE1 208
%define CP_FUSE2 212
%define CP_TICKS 216
%define CP_SLOT 220
%define CP_BASEKILLED 224
%define CP_BASESFX 228
%define CP_BASEMOB 232
%define CP_TMP0 236
%define CP_TMP1 240
%define CP_TMP2 244
%define CP_TMP3 248
%define CP_TMP4 252
%define CP_MOB_BASE 272
%define CP_PIG_BASE 1104
%define CP_ITEM_BASE 1168
%define CP_PART_BASE 1680
%define CP_PARTNEXT 3792
%define CP_PSPD 3796
%define CP_BLOCK_BASE 3808
%define CP_BITECD 4256
%define CP_GROANCD 4260
%define CP_HERDMOVED 4264
%define CP_RAND0 4268
%define CP_RAND1 4272
%define CP_KILL0 4276
%define CP_SHOOTCD 4280
%define CP_PIGSHOOT 4344

; ---------------------------------------------------------------------------
; creeper_probe - M123: deterministic isolated closure probe (playtest, frame
;   20). Builds a synthetic stone arena high in the air and uses the real
;   pig_tick_one/pig_tick_one AI path:
;     A) natural night_spawn_tick scheduling: 3 successful spawns = 1,1,4
;     B) far creeper chases (speed ~1.35) unlit; vertical gate blocks ignition;
;        near creeper lights 1.5 s fuse, stands still, fuse decreases, explodes
;        once: blocks cleared (water/far stone survive), 8 damage via
;        player_hurt, grey particles, sound, self removed with mobKilled+1
;     C) armour still applies through player_hurt: 8 -> 4, armor 5 -> 4
;     D) lit fuse keeps burning when the player leaves 4.0: no damage, blocks
;        still cleared, self removed once
;     F) daylight burn tick never touches type 4
;   Every player/mob/item/particle/counter/RNG/block touched is snapshotted and
;   restored bit-for-bit at the single .cp_restore exit. Playtest only.
; ---------------------------------------------------------------------------
creeper_probe:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 4360                  ; 48 + 4360 = 4408 -> rsp == 0 (mod 16)
    mov  dword [creeperProof], 1
    cld
    ; ---- particle pool snapshot (pArr 48*44 + partNext + pSpd)
    lea  rsi, [rel pArr]
    lea  rdi, [rsp + CP_PART_BASE]
    mov  ecx, 48*44
    rep  movsb
    mov  eax, [partNext]
    mov  [rsp + CP_PARTNEXT], eax
    mov  eax, [pSpd]
    mov  [rsp + CP_PSPD], eax
    ; ---- M125: pig_tick mutation of the shared zombie bite/groan timers and
    ;      the herd-moved accumulator (snapshotted so the real scheduler probe
    ;      leaves no side effect behind)
    mov  eax, [biteCd]
    mov  [rsp + CP_BITECD], eax
    mov  eax, [groanCd]
    mov  [rsp + CP_GROANCD], eax
    mov  eax, [herdMoved]
    mov  [rsp + CP_HERDMOVED], eax
    ; ---- player state snapshot
    mov  eax, [pX]
    mov  [rsp + CP_PX], eax
    mov  eax, [pY]
    mov  [rsp + CP_PY], eax
    mov  eax, [pZ]
    mov  [rsp + CP_PZ], eax
    mov  eax, [pVX]
    mov  [rsp + CP_PVX], eax
    mov  eax, [pVY]
    mov  [rsp + CP_PVY], eax
    mov  eax, [pVZ]
    mov  [rsp + CP_PVZ], eax
    mov  eax, [pYaw]
    mov  [rsp + CP_PYAW], eax
    mov  eax, [pPitch]
    mov  [rsp + CP_PPITCH], eax
    mov  eax, [pEyeX]
    mov  [rsp + CP_PEYEX], eax
    mov  eax, [pEyeY]
    mov  [rsp + CP_PEYEY], eax
    mov  eax, [pEyeZ]
    mov  [rsp + CP_PEYEZ], eax
    mov  eax, [pOnGround]
    mov  [rsp + CP_PONGROUND], eax
    mov  eax, [pHealth]
    mov  [rsp + CP_PHEALTH], eax
    mov  eax, [pDeaths]
    mov  [rsp + CP_PDEATHS], eax
    mov  eax, [pFallStart]
    mov  [rsp + CP_PFALLSTART], eax
    mov  eax, [inWater]
    mov  [rsp + CP_INWATER], eax
    mov  eax, [deltaT]
    mov  [rsp + CP_DELTAT], eax
    mov  eax, [gravityDt]
    mov  [rsp + CP_GRAVITYDT], eax
    mov  eax, [armorHp]
    mov  [rsp + CP_ARMORHP], eax
    mov  eax, [hurtFlash]
    mov  [rsp + CP_HURTFLASH], eax
    mov  eax, [regenT]
    mov  [rsp + CP_REGENT], eax
    mov  eax, [toastT]
    mov  [rsp + CP_TOASTT], eax
    mov  rax, [toastStr]
    mov  [rsp + CP_TOASTSTR], rax
    ; ---- counters, RNG, timers and counters touched by spawn/blast
    mov  eax, [mobHits]
    mov  [rsp + CP_MOBHITS], eax
    mov  eax, [mobKilled]
    mov  [rsp + CP_MOBKILLED], eax
    mov  eax, [mobHurt]
    mov  [rsp + CP_MOBHURT], eax
    mov  eax, [sfxPlays]
    mov  [rsp + CP_SFXPLAYS], eax
    mov  eax, [mobStepUps]
    mov  [rsp + CP_MOBSTEPUPS], eax
    mov  eax, [mobDetours]
    mov  [rsp + CP_MOBDETOURS], eax
    mov  eax, [mobGroans]
    mov  [rsp + CP_MOBGROANS], eax
    mov  eax, [zombieTicks]
    mov  [rsp + CP_ZOMBIETICKS], eax
    mov  eax, [randSeed]
    mov  [rsp + CP_RANDSEED], eax
    mov  eax, [sheepRandSeed]
    mov  [rsp + CP_SHEEPRAND], eax
    mov  eax, [savedRand]
    mov  [rsp + CP_SAVEDRAND], eax
    mov  eax, [nightRng]
    mov  [rsp + CP_NIGHTRNG], eax
    mov  eax, [nightT]
    mov  [rsp + CP_NIGHTT], eax
    mov  eax, [dayFactor]
    mov  [rsp + CP_DAYFACTOR], eax
    mov  eax, [creeperSpawnSeq]
    mov  [rsp + CP_SPAWNSEQ], eax
    mov  eax, [burnT]
    mov  [rsp + CP_BURNT], eax
    mov  eax, [itemPicked]
    mov  [rsp + CP_ITEMPICKED], eax
    mov  eax, [itemSpawned]
    mov  [rsp + CP_ITEMSPAWNED], eax
    mov  eax, [mobCount]
    mov  [rsp + CP_MOBCOUNT], eax
    mov  [rsp + CP_BASEMOB], eax
    mov  eax, [curMobIdx]
    mov  [rsp + CP_CURMOBIDX], eax
    mov  eax, [mobKilled]
    mov  [rsp + CP_BASEKILLED], eax
    mov  eax, [sfxPlays]
    mov  [rsp + CP_BASESFX], eax
    ; ---- mob arrays snapshot (13 x 16 dwords = 832 bytes)
    lea  rsi, [mobX]
    lea  rdi, [rsp + CP_MOB_BASE]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobY]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobZ]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobYaw]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobTimer]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobFlee]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobMoving]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobLegPhase]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobType]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobHp]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobDetour]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobDetourSide]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobFuse]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobShootCd]
    lea  rdi, [rsp + CP_SHOOTCD]
    mov  ecx, 64
    rep  movsb
    ; ---- pig scalars snapshot
    mov  eax, [pigX]
    mov  [rsp + CP_PIG_BASE + 0], eax
    mov  eax, [pigY]
    mov  [rsp + CP_PIG_BASE + 4], eax
    mov  eax, [pigZ]
    mov  [rsp + CP_PIG_BASE + 8], eax
    mov  eax, [pigYaw]
    mov  [rsp + CP_PIG_BASE + 12], eax
    mov  eax, [pigTimer]
    mov  [rsp + CP_PIG_BASE + 16], eax
    mov  eax, [pigMoving]
    mov  [rsp + CP_PIG_BASE + 20], eax
    mov  eax, [pigLegPhase]
    mov  [rsp + CP_PIG_BASE + 24], eax
    mov  eax, [pigType]
    mov  [rsp + CP_PIG_BASE + 28], eax
    mov  eax, [pigHp]
    mov  [rsp + CP_PIG_BASE + 32], eax
    mov  eax, [pigFlee]
    mov  [rsp + CP_PIG_BASE + 36], eax
    mov  eax, [pigFuse]
    mov  [rsp + CP_PIG_BASE + 40], eax
    mov  eax, [pigShootCd]
    mov  [rsp + CP_PIGSHOOT], eax
    mov  eax, [pigSpeedNow]
    mov  [rsp + CP_PIG_BASE + 44], eax
    mov  eax, [pigMoved]
    mov  [rsp + CP_PIG_BASE + 48], eax
    ; ---- item pool snapshot (8 x 16 dwords = 512 bytes)
    lea  rsi, [itemT]
    lea  rdi, [rsp + CP_ITEM_BASE]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [itemX]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [itemY]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [itemZ]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [itemVY]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [itemRot]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [itemLife]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [itemDelay]
    mov  ecx, 64
    rep  movsb
    ; ---- snapshot the arena region x 22..29, y 52..58, z 41..48 (448 bytes)
    xor  r15d, r15d
    xor  r14d, r14d
.cp_save_y:
    mov  r12d, 22
.cp_save_x:
    mov  r13d, 41
.cp_save_z:
    mov  ecx, r12d
    lea  edx, [r14 + 52]
    mov  r8d, r13d
    call world_get_block
    lea  rdx, [rsp + CP_BLOCK_BASE]
    mov  [rdx + r15], al
    inc  r15d
    inc  r13d
    cmp  r13d, 49
    jl   .cp_save_z
    inc  r12d
    cmp  r12d, 30
    jl   .cp_save_x
    inc  r14d
    cmp  r14d, 7
    jl   .cp_save_y

    ; ---- synthetic stone arena floor y=54 inside the snapshotted region
    ;      x 22..29, z 41..48 (so the restore puts every cell back)
    mov  r12d, 22
.cp_floor_x:
    mov  r13d, 41
.cp_floor_z:
    mov  ecx, r12d
    mov  edx, 54
    mov  r8d, r13d
    mov  r9d, 1
    call world_set_block
    inc  r13d
    cmp  r13d, 49
    jl   .cp_floor_z
    inc  r12d
    cmp  r12d, 30
    jl   .cp_floor_x
    call world_rebuild

    ; ================= A) natural night spawn schedule: 1,1,4 ============
    mov  dword [dayFactor], 0x3DCCCCCD   ; 0.1f dark
    mov  dword [nightT], 0
    mov  dword [rsp + CP_TICKS], 0       ; attempts
    mov  dword [rsp + CP_TMP0], 0        ; successful spawns seen
    mov  dword [rsp + CP_TMP1], 1        ; sequence ok flag
.cp_ns_loop:
    cmp  dword [rsp + CP_TMP0], 3
    jge  .cp_ns_done
    cmp  dword [rsp + CP_TICKS], 48
    jge  .cp_ns_done
    mov  eax, [mobCount]
    mov  [rsp + CP_TMP2], eax
    movss xmm0, [nightEvery]
    call night_spawn_tick
    mov  eax, [mobCount]
    cmp  eax, [rsp + CP_TMP2]
    je   .cp_ns_next
    mov  ecx, [rsp + CP_BASEMOB]
    add  ecx, [rsp + CP_TMP0]
    lea  rdx, [mobType]
    mov  eax, [rdx + rcx*4]
    cmp  dword [rsp + CP_TMP0], 2
    je   .cp_ns_expect4
    cmp  eax, 1
    jne  .cp_ns_bad
    jmp  .cp_ns_good
.cp_ns_expect4:
    cmp  eax, 4
    jne  .cp_ns_bad
.cp_ns_good:
    inc  dword [rsp + CP_TMP0]
    jmp  .cp_ns_next
.cp_ns_bad:
    mov  dword [rsp + CP_TMP1], 0
    inc  dword [rsp + CP_TMP0]
.cp_ns_next:
    inc  dword [rsp + CP_TICKS]
    jmp  .cp_ns_loop
.cp_ns_done:
    mov  eax, [rsp + CP_TMP1]
    cmp  dword [rsp + CP_TMP0], 3
    je   .cp_ns_ok
    xor  eax, eax
.cp_ns_ok:
    and  [creeperProof], eax
    mov  eax, [rsp + CP_BASEMOB]
    mov  [mobCount], eax

    ; ================= B) far approach + near fuse/explosion ============
    mov  r12d, [rsp + CP_BASEMOB]
    mov  [rsp + CP_SLOT], r12d
    cmp  r12d, [mobMax]
    jl   .cp_have_room
    mov  dword [creeperProof], 0
    jmp  .cp_restore
.cp_have_room:
    lea  eax, [r12d + 1]
    mov  [mobCount], eax
    mov  [curMobIdx], r12d
    mov  ecx, r12d
    movss xmm0, [cpX255]
    movss xmm1, [cpY55]
    movss xmm2, [cpZ425]
    mov  edx, 3
    xor  r8d, r8d
    call creeper_probe_temp
    ; ---- player 7.0 blocks away: still chasing, not lit
    mov  eax, [cpX255]
    mov  [pX], eax
    mov  eax, [cpY55]
    mov  [pY], eax
    mov  eax, [cpZ495]
    mov  [pZ], eax
    mov  ecx, [rsp + CP_SLOT]
    call mob_load
    mov  dword [rsp + CP_TICKS], 0
.cp_far_loop:
    movss xmm0, [entDt]
    call pig_tick_one
    inc  dword [rsp + CP_TICKS]
    cmp  dword [rsp + CP_TICKS], 30
    jl   .cp_far_loop
    mov  ebx, 1
    cmp  dword [pigFuse], 0
    sete al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [pigZ]
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
    sub  eax, 4250
    cmp  eax, 40                    ; moved >= 0.40 blocks toward the player
    setge al
    movzx eax, al
    and  ebx, eax
    cmp  dword [pigMoving], 1
    sete al
    movzx eax, al
    and  ebx, eax
    and  [creeperProof], ebx

    ; ---- vertical gate: dy=2.6 does not ignite, dy=2.4 does
    mov  r12d, [rsp + CP_SLOT]
    mov  ecx, r12d
    movss xmm0, [cpX255]
    movss xmm1, [cpY55]
    movss xmm2, [cpZ445]
    mov  edx, 3
    xor  r8d, r8d
    call creeper_probe_temp
    mov  eax, [cpX255]
    mov  [pX], eax
    mov  eax, [cpZ445]
    mov  [pZ], eax
    mov  eax, [cpY576]
    mov  [pY], eax
    mov  ecx, [rsp + CP_SLOT]
    call mob_load
    movss xmm0, [entDt]
    call pig_tick_one
    mov  ebx, 1
    cmp  dword [pigFuse], 0
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [cpY574]
    mov  [pY], eax
    movss xmm0, [entDt]
    call pig_tick_one
    mov  eax, [pigFuse]
    test eax, eax
    setnz al
    movzx eax, al
    and  ebx, eax
    and  [creeperProof], ebx

    ; ---- B1: unarmed player within 4.0, full explosion
    mov  r12d, [rsp + CP_SLOT]
    lea  eax, [r12d + 1]
    mov  [mobCount], eax
    mov  [curMobIdx], r12d
    mov  ecx, r12d
    movss xmm0, [cpX255]
    movss xmm1, [cpY55]
    movss xmm2, [cpZ445]
    mov  edx, 3
    xor  r8d, r8d
    call creeper_probe_temp
    mov  ecx, 25                    ; floor cell under the creeper
    mov  edx, 54
    mov  r8d, 44
    mov  r9d, 1
    call world_set_block
    mov  ecx, 26                    ; near stone (inside 2.2): must vanish
    mov  edx, 55
    mov  r8d, 44
    mov  r9d, 1
    call world_set_block
    mov  ecx, 25                    ; water (inside): must survive
    mov  edx, 55
    mov  r8d, 44
    mov  r9d, 7
    call world_set_block
    mov  ecx, 28                    ; far stone (3.04 away): must survive
    mov  edx, 55
    mov  r8d, 44
    mov  r9d, 1
    call world_set_block
    mov  eax, [cpX255]
    mov  [pX], eax
    mov  eax, [cpY55]
    mov  [pY], eax
    mov  eax, [cpZ465]
    mov  [pZ], eax
    mov  dword [pHealth], 20
    mov  dword [armorHp], 0
    mov  dword [hurtFlash], 0
    mov  ecx, [rsp + CP_SLOT]
    call mob_load
    movss xmm0, [entDt]
    call pig_tick_one              ; ignition tick: fuse 1.5, stand still
    mov  eax, [pigFuse]
    mov  [rsp + CP_FUSE1], eax
    mov  ebx, 1
    test eax, eax
    setnz al
    movzx eax, al
    and  ebx, eax
    cmp  dword [pigMoving], 0
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [pigX]
    cmp  eax, [cpX255]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [pigY]
    cmp  eax, [cpY55]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [pigZ]
    cmp  eax, [cpZ445]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  dword [rsp + CP_TICKS], 0
.cp_b_30:
    movss xmm0, [entDt]
    call pig_tick_one
    inc  dword [rsp + CP_TICKS]
    cmp  dword [rsp + CP_TICKS], 30
    jl   .cp_b_30
    mov  eax, [pigFuse]
    test eax, eax
    setnz al
    movzx eax, al
    and  ebx, eax
    mov  eax, [pigFuse]
    cmp  eax, [rsp + CP_FUSE1]
    setb al                         ; positive floats: fewer bits = smaller
    movzx eax, al
    and  ebx, eax
    mov  eax, [pigX]
    cmp  eax, [cpX255]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [pigY]
    cmp  eax, [cpY55]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [pigZ]
    cmp  eax, [cpZ445]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [mobCount]
    mov  ecx, [rsp + CP_SLOT]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [mobKilled]
    cmp  eax, [rsp + CP_BASEKILLED]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  dword [rsp + CP_TICKS], 31
.cp_b_wait:
    mov  eax, [mobCount]
    cmp  eax, [rsp + CP_SLOT]
    jle  .cp_b_gone
    cmp  dword [rsp + CP_TICKS], 200
    jge  .cp_b_gone
    movss xmm0, [entDt]
    call pig_tick_one
    inc  dword [rsp + CP_TICKS]
    jmp  .cp_b_wait
.cp_b_gone:
    mov  eax, [rsp + CP_TICKS]
    mov  ecx, eax
    cmp  eax, 85
    setge al
    movzx eax, al
    and  ebx, eax
    cmp  ecx, 95
    setle al
    movzx eax, al
    and  ebx, eax
    mov  eax, [mobCount]
    cmp  eax, [rsp + CP_SLOT]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [mobKilled]
    mov  ecx, [rsp + CP_BASEKILLED]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [pHealth], 12
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [armorHp], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [hurtFlash], 0x3F800000
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [sfxPlays]
    cmp  eax, [rsp + CP_BASESFX]
    setg al
    movzx eax, al
    and  ebx, eax
    ; ---- no dropped item / no item-pool change (drop=0)
    cld
    lea  rsi, [itemT]
    lea  rdi, [rsp + CP_ITEM_BASE]
    mov  ecx, 512
    repe cmpsb
    sete al
    movzx eax, al
    and  ebx, eax
    ; ---- blocks: near gone, water stays, far stays
    mov  ecx, 26
    mov  edx, 55
    mov  r8d, 44
    call world_get_block
    test eax, eax
    setz al
    movzx eax, al
    and  ebx, eax
    mov  ecx, 25
    mov  edx, 55
    mov  r8d, 44
    call world_get_block
    cmp  eax, 7
    sete al
    movzx eax, al
    and  ebx, eax
    mov  ecx, 28
    mov  edx, 55
    mov  r8d, 44
    call world_get_block
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    and  [creeperProof], ebx

    ; ---- B2: armoured player within 4.0: 8 -> 4 damage, armor 5 -> 4
    mov  r12d, [rsp + CP_SLOT]
    lea  eax, [r12d + 1]
    mov  [mobCount], eax
    mov  [curMobIdx], r12d
    mov  ecx, r12d
    movss xmm0, [cpX255]
    movss xmm1, [cpY55]
    movss xmm2, [cpZ445]
    mov  edx, 3
    xor  r8d, r8d
    call creeper_probe_temp
    mov  ecx, 25
    mov  edx, 54
    mov  r8d, 44
    mov  r9d, 1
    call world_set_block
    mov  ecx, 26
    mov  edx, 55
    mov  r8d, 44
    mov  r9d, 1
    call world_set_block
    mov  ecx, 25
    mov  edx, 55
    mov  r8d, 44
    mov  r9d, 7
    call world_set_block
    mov  ecx, 28
    mov  edx, 55
    mov  r8d, 44
    mov  r9d, 1
    call world_set_block
    mov  eax, [cpX255]
    mov  [pX], eax
    mov  eax, [cpY55]
    mov  [pY], eax
    mov  eax, [cpZ465]
    mov  [pZ], eax
    mov  dword [pHealth], 20
    mov  dword [armorHp], 5
    mov  dword [hurtFlash], 0
    mov  ecx, [rsp + CP_SLOT]
    call mob_load
    mov  dword [rsp + CP_TICKS], 0
.cp_c_wait:
    mov  eax, [mobCount]
    cmp  eax, [rsp + CP_SLOT]
    jle  .cp_c_gone
    cmp  dword [rsp + CP_TICKS], 200
    jge  .cp_c_gone
    movss xmm0, [entDt]
    call pig_tick_one
    inc  dword [rsp + CP_TICKS]
    jmp  .cp_c_wait
.cp_c_gone:
    mov  ebx, 1
    mov  eax, [rsp + CP_TICKS]
    mov  ecx, eax
    cmp  eax, 85
    setge al
    movzx eax, al
    and  ebx, eax
    cmp  ecx, 95
    setle al
    movzx eax, al
    and  ebx, eax
    mov  eax, [mobCount]
    cmp  eax, [rsp + CP_SLOT]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [mobKilled]
    mov  ecx, [rsp + CP_BASEKILLED]
    add  ecx, 2
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [pHealth], 16
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [armorHp], 4
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [hurtFlash], 0x3F800000
    sete al
    movzx eax, al
    and  ebx, eax
    mov  ecx, 26
    mov  edx, 55
    mov  r8d, 44
    call world_get_block
    test eax, eax
    setz al
    movzx eax, al
    and  ebx, eax
    mov  ecx, 25
    mov  edx, 55
    mov  r8d, 44
    call world_get_block
    cmp  eax, 7
    sete al
    movzx eax, al
    and  ebx, eax
    mov  ecx, 28
    mov  edx, 55
    mov  r8d, 44
    call world_get_block
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    and  [creeperProof], ebx

    ; ---- B3: lit fuse keeps burning when the player leaves 4.0 (no damage,
    ;          blocks still cleared, self removed once)
    mov  r12d, [rsp + CP_SLOT]
    lea  eax, [r12d + 1]
    mov  [mobCount], eax
    mov  [curMobIdx], r12d
    mov  ecx, r12d
    movss xmm0, [cpX255]
    movss xmm1, [cpY55]
    movss xmm2, [cpZ445]
    mov  edx, 3
    xor  r8d, r8d
    call creeper_probe_temp
    mov  ecx, 25
    mov  edx, 54
    mov  r8d, 44
    mov  r9d, 1
    call world_set_block
    mov  ecx, 26
    mov  edx, 55
    mov  r8d, 44
    mov  r9d, 1
    call world_set_block
    mov  ecx, 25
    mov  edx, 55
    mov  r8d, 44
    mov  r9d, 7
    call world_set_block
    mov  ecx, 28
    mov  edx, 55
    mov  r8d, 44
    mov  r9d, 1
    call world_set_block
    mov  eax, [cpX255]
    mov  [pX], eax
    mov  eax, [cpY55]
    mov  [pY], eax
    mov  eax, [cpZ465]
    mov  [pZ], eax
    mov  dword [pHealth], 20
    mov  dword [armorHp], 0
    mov  dword [hurtFlash], 0
    mov  ecx, [rsp + CP_SLOT]
    call mob_load
    movss xmm0, [entDt]
    call pig_tick_one              ; lights the fuse
    mov  dword [rsp + CP_TICKS], 1
    ; ---- now move the player 6.0 blocks away (outside the 4.0 hurt radius)
    mov  eax, [cpX255]
    mov  [pX], eax
    mov  eax, [cpY55]
    mov  [pY], eax
    mov  eax, [cpZ505]
    mov  [pZ], eax
.cp_d_wait:
    mov  eax, [mobCount]
    cmp  eax, [rsp + CP_SLOT]
    jle  .cp_d_gone
    cmp  dword [rsp + CP_TICKS], 200
    jge  .cp_d_gone
    movss xmm0, [entDt]
    call pig_tick_one
    inc  dword [rsp + CP_TICKS]
    jmp  .cp_d_wait
.cp_d_gone:
    mov  ebx, 1
    mov  eax, [rsp + CP_TICKS]
    mov  ecx, eax
    cmp  eax, 85
    setge al
    movzx eax, al
    and  ebx, eax
    cmp  ecx, 95
    setle al
    movzx eax, al
    and  ebx, eax
    mov  eax, [mobCount]
    cmp  eax, [rsp + CP_SLOT]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [mobKilled]
    mov  ecx, [rsp + CP_BASEKILLED]
    add  ecx, 3
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [pHealth], 20
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [armorHp], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [hurtFlash], 0
    sete al
    movzx eax, al
    and  ebx, eax
    mov  ecx, 26
    mov  edx, 55
    mov  r8d, 44
    call world_get_block
    test eax, eax
    setz al
    movzx eax, al
    and  ebx, eax
    mov  ecx, 25
    mov  edx, 55
    mov  r8d, 44
    call world_get_block
    cmp  eax, 7
    sete al
    movzx eax, al
    and  ebx, eax
    mov  ecx, 28
    mov  edx, 55
    mov  r8d, 44
    call world_get_block
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    ; ---- item pool still untouched after all three blasts (drop=0)
    cld
    lea  rsi, [itemT]
    lea  rdi, [rsp + CP_ITEM_BASE]
    mov  ecx, 512
    repe cmpsb
    sete al
    movzx eax, al
    and  ebx, eax
    and  [creeperProof], ebx

    ; ================= F) daylight burn tick ignores type 4 ==============
    mov  eax, [mobKilled]
    mov  [rsp + CP_TMP3], eax
    mov  dword [mobCount], 1
    lea  rdx, [mobType]
    mov  dword [rdx], 4
    lea  rdx, [mobHp]
    mov  dword [rdx], 3
    mov  dword [dayFactor], 0x3F666666   ; 0.9f day
    mov  dword [burnT], 0x3FB33333       ; 1.4f
    movss xmm0, [burnDt]
    call zombie_burn_tick
    mov  ebx, 1
    cmp  dword [mobCount], 1
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [mobType]
    cmp  dword [rdx], 4
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [mobHp]
    cmp  dword [rdx], 3
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [mobKilled]
    cmp  eax, [rsp + CP_TMP3]
    sete al
    movzx eax, al
    and  ebx, eax
    and  [creeperProof], ebx

    ; ================= E) M125 real pig_tick scheduler: non-last creeper ======
    ;      explodes, the trailing sheep is compacted into its slot, and the
    ;      RNG streams must stay untouched on that call (entry species is not
    ;      the overwritten pigType); the next call advances only sheepRandSeed.
    mov  eax, [randSeed]
    mov  [rsp + CP_RAND0], eax
    mov  eax, [sheepRandSeed]
    mov  [rsp + CP_RAND1], eax
    mov  eax, [mobKilled]
    mov  [rsp + CP_KILL0], eax
    ; ---- slot 0: lit creeper whose 0.01f fuse reaches zero on this tick
    xor  ecx, ecx
    movss xmm0, [cpX255]
    movss xmm1, [cpY55]
    movss xmm2, [cpZ445]
    mov  edx, 3
    mov  r8d, 0x3C23D70A            ; 0.01f fuse bits
    call creeper_probe_temp
    ; ---- slot 1: sheep on the arena floor with a short hesitation timer, so
    ;      the same-call revisit just counts the timer down (no RNG draw yet)
    mov  ecx, 1
    movss xmm0, [cpX225]
    movss xmm1, [cpY55]
    movss xmm2, [cpZ425]
    mov  edx, 3
    xor  r8d, r8d
    call creeper_probe_temp
    lea  rdx, [mobType]
    mov  dword [rdx + 4], 3         ; type 3 = sheep
    lea  rdx, [mobTimer]
    mov  dword [rdx + 4], 0x3CF5C28F ; 0.03f (> one entDt, < two)
    ; ---- two-mob herd, player 2.0 blocks from the creeper, unarmoured
    mov  dword [mobCount], 2
    mov  eax, [cpX255]
    mov  [pX], eax
    mov  eax, [cpY55]
    mov  [pY], eax
    mov  eax, [cpZ465]
    mov  [pZ], eax
    mov  dword [pHealth], 20
    mov  dword [armorHp], 0
    mov  dword [hurtFlash], 0
    ; ---- first real herd tick: explosion + compaction + sheep timer tick
    movss xmm0, [entDt]
    call pig_tick
    mov  ebx, 1
    cmp  dword [mobCount], 1
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [mobType]
    cmp  dword [rdx], 3             ; trailing sheep compacted into slot 0
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [mobKilled]
    mov  ecx, [rsp + CP_KILL0]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [pHealth], 12        ; real blast: 20 - 8, no armour
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [armorHp], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [hurtFlash], 0x3F800000
    sete al
    movzx eax, al
    and  ebx, eax
    ; ---- no dropped item / item pool untouched
    cld
    lea  rsi, [itemT]
    lea  rdi, [rsp + CP_ITEM_BASE]
    mov  ecx, 512
    repe cmpsb
    sete al
    movzx eax, al
    and  ebx, eax
    ; ---- M125 core: neither stream may change on the creeper call
    mov  eax, [randSeed]
    cmp  eax, [rsp + CP_RAND0]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [sheepRandSeed]
    cmp  eax, [rsp + CP_RAND1]
    sete al
    movzx eax, al
    and  ebx, eax
    and  [creeperProof], ebx

    ; ---- second real herd tick: the sheep's timer expires, its wander draws
    ;      advance sheepRandSeed while the main randSeed is saved and restored
    movss xmm0, [entDt]
    call pig_tick
    mov  ebx, 1
    cmp  dword [mobCount], 1
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rdx, [mobType]
    cmp  dword [rdx], 3
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [randSeed]
    cmp  eax, [rsp + CP_RAND0]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [sheepRandSeed]
    cmp  eax, [rsp + CP_RAND1]
    setne al
    movzx eax, al
    and  ebx, eax
    and  [creeperProof], ebx

    ; ================= G) M125 armorHp=1: blast through player_hurt breaks ====
    ;      the tunic (0 -> damage 4, health 16) and raises the TUNIC BROKEN toast
    mov  r12d, [rsp + CP_SLOT]
    mov  eax, [mobKilled]
    mov  [rsp + CP_KILL0], eax
    lea  eax, [r12d + 1]
    mov  [mobCount], eax
    mov  [curMobIdx], r12d
    mov  ecx, r12d
    movss xmm0, [cpX255]
    movss xmm1, [cpY55]
    movss xmm2, [cpZ445]
    mov  edx, 3
    mov  r8d, 0x3C23D70A            ; lit fuse, detonates on this tick
    call creeper_probe_temp
    mov  ecx, 25                    ; floor cell under the creeper
    mov  edx, 54
    mov  r8d, 44
    mov  r9d, 1
    call world_set_block
    mov  ecx, 26                    ; near stone (inside 2.2): must vanish
    mov  edx, 55
    mov  r8d, 44
    mov  r9d, 1
    call world_set_block
    mov  eax, [cpX255]
    mov  [pX], eax
    mov  eax, [cpY55]
    mov  [pY], eax
    mov  eax, [cpZ465]
    mov  [pZ], eax
    mov  dword [pHealth], 20
    mov  dword [armorHp], 1
    mov  dword [hurtFlash], 0
    mov  dword [toastT], 0
    mov  qword [toastStr], 0
    mov  ecx, [rsp + CP_SLOT]
    call mob_load
    movss xmm0, [entDt]
    call pig_tick_one              ; real explosion -> creeper_explode -> player_hurt
    mov  ebx, 1
    mov  eax, [mobKilled]
    mov  ecx, [rsp + CP_KILL0]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [mobCount]
    cmp  eax, [rsp + CP_SLOT]
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [armorHp], 0         ; last armour point broke
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [pHealth], 16        ; (8 + 1) >> 1 = 4 damage, 20 - 4
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [hurtFlash], 0x3F800000
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [toastT], 0          ; positive float bits => toast is live
    setg al
    movzx eax, al
    and  ebx, eax
    mov  rax, [toastStr]
    lea  rdx, [szBrokenMsg]
    cmp  rax, rdx
    sete al
    movzx eax, al
    and  ebx, eax
    ; ---- and the bytes at toastStr really spell "TUNIC BROKEN"
    mov  rdx, [toastStr]
    test rdx, rdx
    jz   .cp_g_bad
    lea  rsi, [szBrokenMsg]
    mov  ecx, 13
.cp_g_cmp:
    mov  al, [rsi]
    cmp  al, [rdx]
    jne  .cp_g_bad
    inc  rsi
    inc  rdx
    dec  ecx
    jnz  .cp_g_cmp
    jmp  .cp_g_bytes_ok
.cp_g_bad:
    xor  ebx, ebx
.cp_g_bytes_ok:
    mov  ecx, 26                    ; near stone cleared by the real blast
    mov  edx, 55
    mov  r8d, 44
    call world_get_block
    test eax, eax
    setz al
    movzx eax, al
    and  ebx, eax
    and  [creeperProof], ebx

    ; ================= single restore tail ===============================
.cp_restore:
    cld
    ; ---- mob arrays (same 13-array order as the snapshot)
    lea  rsi, [rsp + CP_MOB_BASE + 0]
    lea  rdi, [mobX]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [rsp + CP_MOB_BASE + 64]
    lea  rdi, [mobY]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [rsp + CP_MOB_BASE + 128]
    lea  rdi, [mobZ]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [rsp + CP_MOB_BASE + 192]
    lea  rdi, [mobYaw]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [rsp + CP_MOB_BASE + 256]
    lea  rdi, [mobTimer]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [rsp + CP_MOB_BASE + 320]
    lea  rdi, [mobFlee]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [rsp + CP_MOB_BASE + 384]
    lea  rdi, [mobMoving]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [rsp + CP_MOB_BASE + 448]
    lea  rdi, [mobLegPhase]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [rsp + CP_MOB_BASE + 512]
    lea  rdi, [mobType]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [rsp + CP_MOB_BASE + 576]
    lea  rdi, [mobHp]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [rsp + CP_MOB_BASE + 640]
    lea  rdi, [mobDetour]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [rsp + CP_MOB_BASE + 704]
    lea  rdi, [mobDetourSide]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [rsp + CP_MOB_BASE + 768]
    lea  rdi, [mobFuse]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [rsp + CP_SHOOTCD]
    lea  rdi, [mobShootCd]
    mov  ecx, 64
    rep  movsb
    mov  eax, [rsp + CP_MOBCOUNT]
    mov  [mobCount], eax
    mov  eax, [rsp + CP_CURMOBIDX]
    mov  [curMobIdx], eax
    ; ---- pig scalars
    mov  eax, [rsp + CP_PIG_BASE + 0]
    mov  [pigX], eax
    mov  eax, [rsp + CP_PIG_BASE + 4]
    mov  [pigY], eax
    mov  eax, [rsp + CP_PIG_BASE + 8]
    mov  [pigZ], eax
    mov  eax, [rsp + CP_PIG_BASE + 12]
    mov  [pigYaw], eax
    mov  eax, [rsp + CP_PIG_BASE + 16]
    mov  [pigTimer], eax
    mov  eax, [rsp + CP_PIG_BASE + 20]
    mov  [pigMoving], eax
    mov  eax, [rsp + CP_PIG_BASE + 24]
    mov  [pigLegPhase], eax
    mov  eax, [rsp + CP_PIG_BASE + 28]
    mov  [pigType], eax
    mov  eax, [rsp + CP_PIG_BASE + 32]
    mov  [pigHp], eax
    mov  eax, [rsp + CP_PIG_BASE + 36]
    mov  [pigFlee], eax
    mov  eax, [rsp + CP_PIG_BASE + 40]
    mov  [pigFuse], eax
    mov  eax, [rsp + CP_PIGSHOOT]
    mov  [pigShootCd], eax
    mov  eax, [rsp + CP_PIG_BASE + 44]
    mov  [pigSpeedNow], eax
    mov  eax, [rsp + CP_PIG_BASE + 48]
    mov  [pigMoved], eax
    ; ---- item pool
    lea  rsi, [rsp + CP_ITEM_BASE]
    lea  rdi, [itemT]
    mov  ecx, 64
    rep  movsb
    mov  ecx, 64
    rep  movsb
    mov  ecx, 64
    rep  movsb
    mov  ecx, 64
    rep  movsb
    mov  ecx, 64
    rep  movsb
    mov  ecx, 64
    rep  movsb
    mov  ecx, 64
    rep  movsb
    mov  ecx, 64
    rep  movsb
    mov  eax, [rsp + CP_ITEMPICKED]
    mov  [itemPicked], eax
    mov  eax, [rsp + CP_ITEMSPAWNED]
    mov  [itemSpawned], eax
    ; ---- counters, timers, RNG
    mov  eax, [rsp + CP_MOBHITS]
    mov  [mobHits], eax
    mov  eax, [rsp + CP_MOBKILLED]
    mov  [mobKilled], eax
    mov  eax, [rsp + CP_MOBHURT]
    mov  [mobHurt], eax
    mov  eax, [rsp + CP_SFXPLAYS]
    mov  [sfxPlays], eax
    mov  eax, [rsp + CP_MOBSTEPUPS]
    mov  [mobStepUps], eax
    mov  eax, [rsp + CP_MOBDETOURS]
    mov  [mobDetours], eax
    mov  eax, [rsp + CP_MOBGROANS]
    mov  [mobGroans], eax
    mov  eax, [rsp + CP_ZOMBIETICKS]
    mov  [zombieTicks], eax
    mov  eax, [rsp + CP_RANDSEED]
    mov  [randSeed], eax
    mov  eax, [rsp + CP_SHEEPRAND]
    mov  [sheepRandSeed], eax
    mov  eax, [rsp + CP_SAVEDRAND]
    mov  [savedRand], eax
    mov  eax, [rsp + CP_NIGHTRNG]
    mov  [nightRng], eax
    mov  eax, [rsp + CP_NIGHTT]
    mov  [nightT], eax
    mov  eax, [rsp + CP_DAYFACTOR]
    mov  [dayFactor], eax
    mov  eax, [rsp + CP_SPAWNSEQ]
    mov  [creeperSpawnSeq], eax
    mov  eax, [rsp + CP_BURNT]
    mov  [burnT], eax
    mov  eax, [rsp + CP_BITECD]
    mov  [biteCd], eax
    mov  eax, [rsp + CP_GROANCD]
    mov  [groanCd], eax
    mov  eax, [rsp + CP_HERDMOVED]
    mov  [herdMoved], eax
    ; ---- particle pool
    lea  rsi, [rsp + CP_PART_BASE]
    lea  rdi, [rel pArr]
    mov  ecx, 48*44
    rep  movsb
    mov  eax, [rsp + CP_PARTNEXT]
    mov  [partNext], eax
    mov  eax, [rsp + CP_PSPD]
    mov  [pSpd], eax
    ; ---- arena blocks restored and chunks rebuilt
    xor  r15d, r15d
    xor  r14d, r14d
.cp_rest_y:
    mov  r12d, 22
.cp_rest_x:
    mov  r13d, 41
.cp_rest_z:
    lea  rax, [rsp + CP_BLOCK_BASE]
    movzx r9d, byte [rax + r15]
    mov  ecx, r12d
    lea  edx, [r14 + 52]
    mov  r8d, r13d
    call world_set_block
    inc  r15d
    inc  r13d
    cmp  r13d, 49
    jl   .cp_rest_z
    inc  r12d
    cmp  r12d, 30
    jl   .cp_rest_x
    inc  r14d
    cmp  r14d, 7
    jl   .cp_rest_y
    call world_rebuild
    ; ---- player / HUD loop state
    mov  eax, [rsp + CP_PX]
    mov  [pX], eax
    mov  eax, [rsp + CP_PY]
    mov  [pY], eax
    mov  eax, [rsp + CP_PZ]
    mov  [pZ], eax
    mov  eax, [rsp + CP_PVX]
    mov  [pVX], eax
    mov  eax, [rsp + CP_PVY]
    mov  [pVY], eax
    mov  eax, [rsp + CP_PVZ]
    mov  [pVZ], eax
    mov  eax, [rsp + CP_PYAW]
    mov  [pYaw], eax
    mov  eax, [rsp + CP_PPITCH]
    mov  [pPitch], eax
    mov  eax, [rsp + CP_PEYEX]
    mov  [pEyeX], eax
    mov  eax, [rsp + CP_PEYEY]
    mov  [pEyeY], eax
    mov  eax, [rsp + CP_PEYEZ]
    mov  [pEyeZ], eax
    mov  eax, [rsp + CP_PONGROUND]
    mov  [pOnGround], eax
    mov  eax, [rsp + CP_PHEALTH]
    mov  [pHealth], eax
    mov  eax, [rsp + CP_PDEATHS]
    mov  [pDeaths], eax
    mov  eax, [rsp + CP_PFALLSTART]
    mov  [pFallStart], eax
    mov  eax, [rsp + CP_INWATER]
    mov  [inWater], eax
    mov  eax, [rsp + CP_DELTAT]
    mov  [deltaT], eax
    mov  eax, [rsp + CP_GRAVITYDT]
    mov  [gravityDt], eax
    mov  eax, [rsp + CP_ARMORHP]
    mov  [armorHp], eax
    mov  eax, [rsp + CP_HURTFLASH]
    mov  [hurtFlash], eax
    mov  eax, [rsp + CP_REGENT]
    mov  [regenT], eax
    mov  eax, [rsp + CP_TOASTT]
    mov  [toastT], eax
    mov  rax, [rsp + CP_TOASTSTR]
    mov  [toastStr], rax
    add  rsp, 4360
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; M124 summon_probe - isolated /summon closure probe (playtest, frame 20).
;   Goes through real chat_exec:
;     A) six lowercase/padded commands built from the name table -> types 0..5,
;        full initialization, safe ground/position/yaw, SUMMONED <NAME> reply,
;        mobCount+1 each time;
;     B) eight malformed commands -> exact NEEDS reply, mob arrays/count and
;        curMobIdx unchanged;
;     C) full herd (mobCount==mobMax) -> MOB FULL reply, nothing changed;
;     D) /help output equals szChatHelp and contains SUMMON;
;     E) boundary poses clamp x/z to [0.5, dim-0.5], stay on safe ground.
;   Snapshots/restores every touched player/mob/item/inventory/chat/counter/RNG
;   field at the single .sp_restore tail.  No world block is written.
; ---------------------------------------------------------------------------
%define SP_PX 32
%define SP_PY 36
%define SP_PZ 40
%define SP_PYAW 44
%define SP_PPITCH 48
%define SP_PVX 52
%define SP_PVY 56
%define SP_PVZ 60
%define SP_PEYEX 64
%define SP_PEYEY 68
%define SP_PEYEZ 72
%define SP_PONGROUND 76
%define SP_PHEALTH 80
%define SP_PDEATHS 84
%define SP_PFALLSTART 88
%define SP_INWATER 92
%define SP_DELTAT 96
%define SP_GRAVITYDT 100
%define SP_ARMORHP 104
%define SP_HURTFLASH 108
%define SP_REGENT 112
%define SP_TOASTT 116
%define SP_TOASTSTR 120
%define SP_MOBCOUNT 128
%define SP_CURMOBIDX 132
%define SP_CHATCOUNT 136
%define SP_CHATHOLD 140
%define SP_CHATLEN 144
%define SP_CHATOPEN 148
%define SP_CHATPREV 152
%define SP_TMP0 156
%define SP_TMP1 160
%define SP_TMP2 164
%define SP_TMP3 168
%define SP_TMP4 172
%define SP_TMP5 176
%define SP_TMP6 180
%define SP_TMP7 184
%define SP_TMP8 188
%define SP_CHATLINES 192
%define SP_CHATBUF 480
%define SP_CMDTOK 552
%define SP_ITEM_BASE 576
%define SP_INV_BASE 1088
%define SP_CNT_BASE 1168
%define SP_MOB_BASE 1248
%define SP_CMD_BUF 2144
%define SP_EXP_BUF 2192

summon_last_line_ptr:
    mov  eax, [chatCount]
    dec  eax
    xor  edx, edx
    mov  ecx, CHATMAX
    div  ecx
    mov  eax, edx
    imul eax, eax, CHATLEN
    lea  rcx, [chatLines]
    add  rcx, rax
    mov  rax, rcx
    ret

; summon_prev_line_ptr - M132: RAX = pointer to the second-last chat line.
;   Leaf, volatile registers only; callers ensure chatCount >= 2.
summon_prev_line_ptr:
    mov  eax, [chatCount]
    sub  eax, 2
    xor  edx, edx
    mov  ecx, CHATMAX
    div  ecx
    mov  eax, edx
    imul eax, eax, CHATLEN
    lea  rcx, [chatLines]
    add  rcx, rax
    mov  rax, rcx
    ret

summon_probe:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 2280                  ; 48 + 2280 = 2328 -> rsp 0 mod 16
    cld
    mov  dword [summonProof], 1
    ; ---- player snapshot
    mov  eax, [pX]
    mov  [rsp+SP_PX], eax
    mov  eax, [pY]
    mov  [rsp+SP_PY], eax
    mov  eax, [pZ]
    mov  [rsp+SP_PZ], eax
    mov  eax, [pYaw]
    mov  [rsp+SP_PYAW], eax
    mov  eax, [pPitch]
    mov  [rsp+SP_PPITCH], eax
    mov  eax, [pVX]
    mov  [rsp+SP_PVX], eax
    mov  eax, [pVY]
    mov  [rsp+SP_PVY], eax
    mov  eax, [pVZ]
    mov  [rsp+SP_PVZ], eax
    mov  eax, [pEyeX]
    mov  [rsp+SP_PEYEX], eax
    mov  eax, [pEyeY]
    mov  [rsp+SP_PEYEY], eax
    mov  eax, [pEyeZ]
    mov  [rsp+SP_PEYEZ], eax
    mov  eax, [pOnGround]
    mov  [rsp+SP_PONGROUND], eax
    mov  eax, [pHealth]
    mov  [rsp+SP_PHEALTH], eax
    mov  eax, [pDeaths]
    mov  [rsp+SP_PDEATHS], eax
    mov  eax, [pFallStart]
    mov  [rsp+SP_PFALLSTART], eax
    mov  eax, [inWater]
    mov  [rsp+SP_INWATER], eax
    mov  eax, [deltaT]
    mov  [rsp+SP_DELTAT], eax
    mov  eax, [gravityDt]
    mov  [rsp+SP_GRAVITYDT], eax
    mov  eax, [armorHp]
    mov  [rsp+SP_ARMORHP], eax
    mov  eax, [hurtFlash]
    mov  [rsp+SP_HURTFLASH], eax
    mov  eax, [regenT]
    mov  [rsp+SP_REGENT], eax
    mov  eax, [toastT]
    mov  [rsp+SP_TOASTT], eax
    mov  rax, [toastStr]
    mov  [rsp+SP_TOASTSTR], rax
    ; ---- mob arrays + counts
    lea  rdi, [rsp+SP_MOB_BASE]
    call summon_mobs_save
    mov  eax, [mobCount]
    mov  [rsp+SP_MOBCOUNT], eax
    mov  eax, [curMobIdx]
    mov  [rsp+SP_CURMOBIDX], eax
    ; ---- chat scrollback + input scratch
    lea  rsi, [chatLines]
    lea  rdi, [rsp+SP_CHATLINES]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [chatBuf]
    lea  rdi, [rsp+SP_CHATBUF]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [cmdTok]
    lea  rdi, [rsp+SP_CMDTOK]
    mov  ecx, 24
    rep  movsb
    mov  eax, [chatCount]
    mov  [rsp+SP_CHATCOUNT], eax
    mov  eax, [chatHold]
    mov  [rsp+SP_CHATHOLD], eax
    mov  eax, [chatLen]
    mov  [rsp+SP_CHATLEN], eax
    mov  eax, [chatOpen]
    mov  [rsp+SP_CHATOPEN], eax
    mov  eax, [chatPrev]
    mov  [rsp+SP_CHATPREV], eax
    ; ---- item pool + inventory/hotbar
    lea  rdi, [rsp+SP_ITEM_BASE]
    call summon_items_save
    lea  rdi, [rsp+SP_INV_BASE]
    lea  rsi, [hotbar]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [hotbarCount]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [hotbarDur]
    mov  ecx, 6
    rep  movsd
    mov  eax, [selSlot]
    mov  [rdi], eax
    add  rdi, 4
    mov  eax, [selBlock]
    mov  [rdi], eax
    ; ---- counters + RNG
    mov  eax, [mobHits]
    mov  [rsp+SP_CNT_BASE+0], eax
    mov  eax, [mobKilled]
    mov  [rsp+SP_CNT_BASE+4], eax
    mov  eax, [mobHurt]
    mov  [rsp+SP_CNT_BASE+8], eax
    mov  eax, [sfxPlays]
    mov  [rsp+SP_CNT_BASE+12], eax
    mov  eax, [mobStepUps]
    mov  [rsp+SP_CNT_BASE+16], eax
    mov  eax, [mobDetours]
    mov  [rsp+SP_CNT_BASE+20], eax
    mov  eax, [mobGroans]
    mov  [rsp+SP_CNT_BASE+24], eax
    mov  eax, [zombieTicks]
    mov  [rsp+SP_CNT_BASE+28], eax
    mov  eax, [randSeed]
    mov  [rsp+SP_CNT_BASE+32], eax
    mov  eax, [sheepRandSeed]
    mov  [rsp+SP_CNT_BASE+36], eax
    mov  eax, [savedRand]
    mov  [rsp+SP_CNT_BASE+40], eax
    mov  eax, [nightRng]
    mov  [rsp+SP_CNT_BASE+44], eax
    mov  eax, [nightT]
    mov  [rsp+SP_CNT_BASE+48], eax
    mov  eax, [dayFactor]
    mov  [rsp+SP_CNT_BASE+52], eax
    mov  eax, [creeperSpawnSeq]
    mov  [rsp+SP_CNT_BASE+56], eax
    mov  eax, [burnT]
    mov  [rsp+SP_CNT_BASE+60], eax
    mov  eax, [itemPicked]
    mov  [rsp+SP_CNT_BASE+64], eax
    mov  eax, [itemSpawned]
    mov  [rsp+SP_CNT_BASE+68], eax

    ; ================= A) eight successful summons =================
    mov  eax, [summonProbeX]
    mov  [pX], eax
    mov  eax, [summonProbeZ]
    mov  [pZ], eax
    mov  dword [pYaw], 0
    mov  dword [pPitch], 0
    mov  dword [mobCount], 0
    xor  r14d, r14d
.sp_ok_loop:
    cmp  r14d, 8
    jge  .sp_ok_done
    ; ---- build lowercase (type 3 padded) command from summonProbeNames
    lea  rdi, [rsp+SP_CMD_BUF]
    lea  rsi, [summonProbeCmdPrefix]
.sp_cmd_pfx:
    mov  al, [rsi]
    test al, al
    jz   .sp_cmd_after_pfx
    mov  [rdi], al
    inc  rdi
    inc  rsi
    jmp  .sp_cmd_pfx
.sp_cmd_after_pfx:
    cmp  r14d, 3
    jne  .sp_no_lead
    mov  byte [rdi], ' '
    inc  rdi
    mov  byte [rdi], ' '
    inc  rdi
    mov  byte [rdi], ' '
    inc  rdi
.sp_no_lead:
    lea  rax, [summonProbeNames]
    mov  rsi, [rax + r14*8]
.sp_cmd_name:
    mov  al, [rsi]
    test al, al
    jz   .sp_cmd_after_name
    cmp  al, 'A'
    jb   .sp_cmd_low_ok
    cmp  al, 'Z'
    ja   .sp_cmd_low_ok
    add  al, 32
.sp_cmd_low_ok:
    mov  [rdi], al
    inc  rdi
    inc  rsi
    jmp  .sp_cmd_name
.sp_cmd_after_name:
    cmp  r14d, 3
    jne  .sp_cmd_term
    mov  byte [rdi], ' '
    inc  rdi
    mov  byte [rdi], ' '
    inc  rdi
    mov  byte [rdi], ' '
    inc  rdi
.sp_cmd_term:
    mov  byte [rdi], 0
    ; ---- expected reply "SUMMONED <NAME>" from the same constants
    lea  rdi, [rsp+SP_EXP_BUF]
    lea  rsi, [szSummonedPrefix]
.sp_exp_pfx:
    mov  al, [rsi]
    test al, al
    jz   .sp_exp_name_start
    mov  [rdi], al
    inc  rdi
    inc  rsi
    jmp  .sp_exp_pfx
.sp_exp_name_start:
    lea  rax, [summonProbeNames]
    mov  rsi, [rax + r14*8]
.sp_exp_name:
    mov  al, [rsi]
    test al, al
    jz   .sp_exp_term
    mov  [rdi], al
    inc  rdi
    inc  rsi
    jmp  .sp_exp_name
.sp_exp_term:
    mov  byte [rdi], 0
    ; ---- call the real command path
    mov  eax, [chatCount]
    mov  [rsp+SP_TMP0], eax
    mov  eax, [mobCount]
    mov  [rsp+SP_TMP1], eax
    lea  rcx, [rsp+SP_CMD_BUF]
    call chat_exec
    mov  ebx, 1
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    ; before slot must equal the type index; after count +1
    mov  eax, [rsp+SP_TMP1]
    cmp  eax, r14d
    sete al
    movzx eax, al
    and  ebx, eax
    mov  r13d, [rsp+SP_TMP1]
    mov  eax, [mobCount]
    lea  ecx, [r14d + 1]
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    ; ---- field initialization
    lea  rax, [mobType]
    cmp  dword [rax + r13*4], r14d
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobHp]
    cmp  dword [rax + r13*4], 3
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobTimer]
    cmp  dword [rax + r13*4], 0x3F000000
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobMoving]
    cmp  dword [rax + r13*4], 0
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobLegPhase]
    cmp  dword [rax + r13*4], 0
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobFlee]
    cmp  dword [rax + r13*4], 0
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobFuse]
    cmp  dword [rax + r13*4], 0
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobDetour]
    cmp  dword [rax + r13*4], 0
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobDetourSide]
    cmp  dword [rax + r13*4], 0
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobShootCd]
    cmp  dword [rax + r13*4], 0
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobSpiderCd]
    cmp  dword [rax + r13*4], 0
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobSpiderLeap]
    cmp  dword [rax + r13*4], 0
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobSpiderBiteCd]
    cmp  dword [rax + r13*4], 0
    sete al
    movzx eax, al
    and  ebx, eax
    ; ---- expected position (pX 40.5, pYaw 0 -> 40.5, 38.5) and yaw ~0
    lea  rax, [mobX]
    movss xmm0, [rax + r13*4]
    subss xmm0, [summonProbeSpawnX]
    andps xmm0, [absMask]
    comiss xmm0, [summonEps]
    setbe al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobZ]
    movss xmm0, [rax + r13*4]
    subss xmm0, [summonProbeSpawnZ]
    andps xmm0, [absMask]
    comiss xmm0, [summonEps]
    setbe al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobYaw]
    movss xmm0, [rax + r13*4]
    andps xmm0, [absMask]
    comiss xmm0, [summonYawEps]
    setbe al
    movzx eax, al
    and  ebx, eax
    ; ---- bounds / safe ground / not buried / yaw range
    mov  ecx, r13d
    call summon_probe_slot_safe
    and  ebx, eax
    ; ---- one SUMMONED reply line
    mov  eax, [chatCount]
    mov  ecx, [rsp+SP_TMP0]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    call summon_last_line_ptr
    mov  rcx, rax
    lea  rdx, [rsp+SP_EXP_BUF]
    call summon_streq
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [curMobIdx]
    cmp  eax, [rsp+SP_CURMOBIDX]
    sete al
    movzx eax, al
    and  ebx, eax
    and  [summonProof], ebx
    inc  r14d
    jmp  .sp_ok_loop
.sp_ok_done:
    cmp  dword [mobCount], 8
    sete al
    movzx eax, al
    and  [summonProof], eax

    ; ================= B) malformed arguments =================
    lea  rsi, [rsp+SP_MOB_BASE]
    call summon_mobs_restore
    mov  eax, [rsp+SP_MOBCOUNT]
    mov  [mobCount], eax
    xor  r14d, r14d
.sp_bad_loop:
    cmp  r14d, summonBadCount
    jge  .sp_bad_done
    mov  eax, [chatCount]
    mov  [rsp+SP_TMP0], eax
    lea  rax, [summonBadTable]
    mov  rcx, [rax + r14*8]
    call chat_exec
    mov  ebx, 1
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, [rsp+SP_TMP0]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    call summon_last_line_ptr
    mov  rcx, rax
    lea  rdx, [szChatSummonNeeds]
    call summon_streq
    and  ebx, eax
    lea  rsi, [rsp+SP_MOB_BASE]
    call summon_mobs_equal
    and  ebx, eax
    mov  eax, [mobCount]
    cmp  eax, [rsp+SP_MOBCOUNT]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [curMobIdx]
    cmp  eax, [rsp+SP_CURMOBIDX]
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    and  [summonProof], ebx
    inc  r14d
    jmp  .sp_bad_loop
.sp_bad_done:

    ; ================= C) full herd =================
    mov  eax, [mobMax]
    mov  [mobCount], eax
    mov  eax, [chatCount]
    mov  [rsp+SP_TMP0], eax
    lea  rcx, [rsp+SP_CMD_BUF]      ; last built: "/summon skeleton"
    call chat_exec
    mov  ebx, 1
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, [rsp+SP_TMP0]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    call summon_last_line_ptr
    mov  rcx, rax
    lea  rdx, [szChatSummonFull]
    call summon_streq
    and  ebx, eax
    lea  rsi, [rsp+SP_MOB_BASE]
    call summon_mobs_equal
    and  ebx, eax
    mov  eax, [mobCount]
    cmp  eax, [mobMax]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [curMobIdx]
    cmp  eax, [rsp+SP_CURMOBIDX]
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    and  [summonProof], ebx

    ; ================= D) /help adds two lines and contains SUMMON ==========
    ; M132: first line (second-last in the ring) is szChatHelp and advertises
    ; SUMMON; last line is szChatHelp2; chatCount grows by 2, chatHold=600.
    mov  eax, [chatCount]
    mov  [rsp+SP_TMP0], eax
    lea  rcx, [summonProbeHelp]
    call chat_exec
    mov  ebx, 1
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, [rsp+SP_TMP0]
    add  ecx, 2
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    call summon_prev_line_ptr
    mov  r15, rax
    mov  rcx, r15
    lea  rdx, [szChatHelp]
    call summon_streq
    and  ebx, eax
    mov  rcx, r15
    lea  rdx, [summonProbeHelpNeedle]
    call summon_contains
    and  ebx, eax
    call summon_last_line_ptr
    mov  rcx, rax
    lea  rdx, [szChatHelp2]
    call summon_streq
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    and  [summonProof], ebx

    ; ================= E) boundary clamping =================
    mov  dword [mobCount], 0
    xor  r14d, r14d
.sp_bnd_loop:
    cmp  r14d, 3
    jge  .sp_bnd_done
    mov  eax, r14d
    imul eax, eax, 20
    lea  rdx, [summonBoundaryCases]
    add  rdx, rax
    mov  r15, rdx
    mov  eax, [r15]
    mov  [pX], eax
    mov  eax, [r15+4]
    mov  [pZ], eax
    mov  eax, [r15+8]
    mov  [pYaw], eax
    mov  eax, [chatCount]
    mov  [rsp+SP_TMP0], eax
    lea  rcx, [rsp+SP_CMD_BUF]
    call chat_exec
    mov  ebx, 1
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [mobCount]
    lea  ecx, [r14d + 1]
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, [rsp+SP_TMP0]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    call summon_last_line_ptr
    mov  rcx, rax
    lea  rdx, [rsp+SP_EXP_BUF]
    call summon_streq
    and  ebx, eax
    mov  ecx, r14d
    call summon_probe_slot_safe
    and  ebx, eax
    lea  rax, [mobX]
    movss xmm0, [rax + r14*4]
    subss xmm0, [r15+12]
    andps xmm0, [absMask]
    comiss xmm0, [summonEps]
    setbe al
    movzx eax, al
    and  ebx, eax
    lea  rax, [mobZ]
    movss xmm0, [rax + r14*4]
    subss xmm0, [r15+16]
    andps xmm0, [absMask]
    comiss xmm0, [summonEps]
    setbe al
    movzx eax, al
    and  ebx, eax
    and  [summonProof], ebx
    inc  r14d
    jmp  .sp_bnd_loop
.sp_bnd_done:

    ; ================= no inventory / drop / chat-input / RNG side effects ====
    lea  rsi, [rsp+SP_ITEM_BASE]
    call summon_items_equal
    and  [summonProof], eax
    mov  ebx, 1
    cld
    lea  rsi, [hotbar]
    lea  rdi, [rsp+SP_INV_BASE]
    mov  ecx, 6
    repe cmpsd
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rsi, [hotbarCount]
    lea  rdi, [rsp+SP_INV_BASE+24]
    mov  ecx, 6
    repe cmpsd
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rsi, [hotbarDur]
    lea  rdi, [rsp+SP_INV_BASE+48]
    mov  ecx, 6
    repe cmpsd
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [selSlot]
    cmp  eax, [rsp+SP_INV_BASE+72]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [selBlock]
    cmp  eax, [rsp+SP_INV_BASE+76]
    sete al
    movzx eax, al
    and  ebx, eax
    lea  rsi, [chatBuf]
    lea  rdi, [rsp+SP_CHATBUF]
    mov  ecx, CHATLEN
    repe cmpsb
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatLen]
    cmp  eax, [rsp+SP_CHATLEN]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatOpen]
    cmp  eax, [rsp+SP_CHATOPEN]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatPrev]
    cmp  eax, [rsp+SP_CHATPREV]
    sete al
    movzx eax, al
    and  ebx, eax
    ; RNG + main counters untouched
    mov  eax, [randSeed]
    cmp  eax, [rsp+SP_CNT_BASE+32]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [sheepRandSeed]
    cmp  eax, [rsp+SP_CNT_BASE+36]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [mobHits]
    cmp  eax, [rsp+SP_CNT_BASE+0]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [mobKilled]
    cmp  eax, [rsp+SP_CNT_BASE+4]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [mobHurt]
    cmp  eax, [rsp+SP_CNT_BASE+8]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [sfxPlays]
    cmp  eax, [rsp+SP_CNT_BASE+12]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [itemPicked]
    cmp  eax, [rsp+SP_CNT_BASE+64]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [itemSpawned]
    cmp  eax, [rsp+SP_CNT_BASE+68]
    sete al
    movzx eax, al
    and  ebx, eax
    and  [summonProof], ebx

    ; ================= single restore tail =================
.sp_restore:
    cld
    lea  rsi, [rsp+SP_MOB_BASE]
    call summon_mobs_restore
    mov  eax, [rsp+SP_MOBCOUNT]
    mov  [mobCount], eax
    mov  eax, [rsp+SP_CURMOBIDX]
    mov  [curMobIdx], eax
    lea  rsi, [rsp+SP_ITEM_BASE]
    call summon_items_restore
    lea  rsi, [rsp+SP_INV_BASE]
    lea  rdi, [hotbar]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [rsp+SP_INV_BASE+24]
    lea  rdi, [hotbarCount]
    mov  ecx, 6
    rep  movsd
    lea  rsi, [rsp+SP_INV_BASE+48]
    lea  rdi, [hotbarDur]
    mov  ecx, 6
    rep  movsd
    mov  eax, [rsp+SP_INV_BASE+72]
    mov  [selSlot], eax
    mov  eax, [rsp+SP_INV_BASE+76]
    mov  [selBlock], eax
    lea  rsi, [rsp+SP_CHATLINES]
    lea  rdi, [chatLines]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [rsp+SP_CHATBUF]
    lea  rdi, [chatBuf]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [rsp+SP_CMDTOK]
    lea  rdi, [cmdTok]
    mov  ecx, 24
    rep  movsb
    mov  eax, [rsp+SP_CHATCOUNT]
    mov  [chatCount], eax
    mov  eax, [rsp+SP_CHATHOLD]
    mov  [chatHold], eax
    mov  eax, [rsp+SP_CHATLEN]
    mov  [chatLen], eax
    mov  eax, [rsp+SP_CHATOPEN]
    mov  [chatOpen], eax
    mov  eax, [rsp+SP_CHATPREV]
    mov  [chatPrev], eax
    mov  eax, [rsp+SP_CNT_BASE+0]
    mov  [mobHits], eax
    mov  eax, [rsp+SP_CNT_BASE+4]
    mov  [mobKilled], eax
    mov  eax, [rsp+SP_CNT_BASE+8]
    mov  [mobHurt], eax
    mov  eax, [rsp+SP_CNT_BASE+12]
    mov  [sfxPlays], eax
    mov  eax, [rsp+SP_CNT_BASE+16]
    mov  [mobStepUps], eax
    mov  eax, [rsp+SP_CNT_BASE+20]
    mov  [mobDetours], eax
    mov  eax, [rsp+SP_CNT_BASE+24]
    mov  [mobGroans], eax
    mov  eax, [rsp+SP_CNT_BASE+28]
    mov  [zombieTicks], eax
    mov  eax, [rsp+SP_CNT_BASE+32]
    mov  [randSeed], eax
    mov  eax, [rsp+SP_CNT_BASE+36]
    mov  [sheepRandSeed], eax
    mov  eax, [rsp+SP_CNT_BASE+40]
    mov  [savedRand], eax
    mov  eax, [rsp+SP_CNT_BASE+44]
    mov  [nightRng], eax
    mov  eax, [rsp+SP_CNT_BASE+48]
    mov  [nightT], eax
    mov  eax, [rsp+SP_CNT_BASE+52]
    mov  [dayFactor], eax
    mov  eax, [rsp+SP_CNT_BASE+56]
    mov  [creeperSpawnSeq], eax
    mov  eax, [rsp+SP_CNT_BASE+60]
    mov  [burnT], eax
    mov  eax, [rsp+SP_CNT_BASE+64]
    mov  [itemPicked], eax
    mov  eax, [rsp+SP_CNT_BASE+68]
    mov  [itemSpawned], eax
    ; ---- player state
    mov  eax, [rsp+SP_PX]
    mov  [pX], eax
    mov  eax, [rsp+SP_PY]
    mov  [pY], eax
    mov  eax, [rsp+SP_PZ]
    mov  [pZ], eax
    mov  eax, [rsp+SP_PYAW]
    mov  [pYaw], eax
    mov  eax, [rsp+SP_PPITCH]
    mov  [pPitch], eax
    mov  eax, [rsp+SP_PVX]
    mov  [pVX], eax
    mov  eax, [rsp+SP_PVY]
    mov  [pVY], eax
    mov  eax, [rsp+SP_PVZ]
    mov  [pVZ], eax
    mov  eax, [rsp+SP_PEYEX]
    mov  [pEyeX], eax
    mov  eax, [rsp+SP_PEYEY]
    mov  [pEyeY], eax
    mov  eax, [rsp+SP_PEYEZ]
    mov  [pEyeZ], eax
    mov  eax, [rsp+SP_PONGROUND]
    mov  [pOnGround], eax
    mov  eax, [rsp+SP_PHEALTH]
    mov  [pHealth], eax
    mov  eax, [rsp+SP_PDEATHS]
    mov  [pDeaths], eax
    mov  eax, [rsp+SP_PFALLSTART]
    mov  [pFallStart], eax
    mov  eax, [rsp+SP_INWATER]
    mov  [inWater], eax
    mov  eax, [rsp+SP_DELTAT]
    mov  [deltaT], eax
    mov  eax, [rsp+SP_GRAVITYDT]
    mov  [gravityDt], eax
    mov  eax, [rsp+SP_ARMORHP]
    mov  [armorHp], eax
    mov  eax, [rsp+SP_HURTFLASH]
    mov  [hurtFlash], eax
    mov  eax, [rsp+SP_REGENT]
    mov  [regenT], eax
    mov  eax, [rsp+SP_TOASTT]
    mov  [toastT], eax
    mov  rax, [rsp+SP_TOASTSTR]
    mov  [toastStr], rax
    add  rsp, 2280
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; M126 weather_probe - isolated /weather forced-weather closure probe
;   (playtest, frame 20, right after summon_probe).  Every command goes
;   through real chat_exec; ticks are the real rain_tick/snow_tick:
;     A) "/weather rAiN   " -> force 2, reply WEATHER RAIN; at natural-dry
;        dayTime 0.30 forced rain is wet at fade 1 while snow is dry; the rain
;        clock advances/wraps, respects rainFreeze and keeps lightning/thunder
;        rising-edge semantics (scriptMode: sfxPlays increments, no sound).
;     B) "/weather SNOW   " -> force 3, reply WEATHER SNOW; at natural-rain
;        dayTime 0.16 rain is dry (no thunder) and snow is wet at fade 1; the
;        snow clock advances/wraps.
;     C) "/weather clear" -> force 1, reply WEATHER CLEAR; at dayTime 0.16
;        (rain window) and 0.47 (snow window) both ticks leave everything dry.
;     D) eight malformed commands -> NEEDS line, exactly one chat line, force
;        and every weather flag/clock unchanged (live state captured per case).
;     E) "/help" -> szChatHelp and contains WEATHER; force untouched.
;   Strict AND into weatherProof; all paths fall into the single .wp_restore.
;   Snapshot/restore: weatherForce, rainOn/rainT/rainFade/lightning/rainFreeze,
;   snowOn/snowT/snowFade, sfxPlays, dayTime, chat scrollback/chatBuf/chatLen/
;   chatCount/chatHold/chatOpen/chatPrev/cmdTok.  No player/mob/world/
;   inventory state is touched.  Only volatile registers cross calls; stack is
;   16-byte aligned at every call and six callee-saved registers are preserved.
; ---------------------------------------------------------------------------
; [rsp+0..31] stays free as the Win64 home space for every call below.
%define WP_FORCE       32
%define WP_RAINON      36
%define WP_RAINT       40
%define WP_RAINFADE    44
%define WP_LIGHTNING   48
%define WP_RAINFREEZE  52
%define WP_SNOWON      56
%define WP_SNOWT       60
%define WP_SNOWFADE    64
%define WP_SFX         68
%define WP_DAYTIME     72
%define WP_CHATCOUNT   76
%define WP_CHATHOLD    80
%define WP_CHATLEN     84
%define WP_CHATOPEN    88
%define WP_CHATPREV    92
%define WP_TMP0        96
%define WP_TMP1        100
%define WP_TMP2        104
%define WP_TMP3        108
%define WP_BADSTATE    112
%define WP_CHATBUF     176
%define WP_CMDTOK      248
%define WP_CHATLINES   272

weather_probe:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 568                  ; 6 pushes leave rsp 8 mod 16; 568 -> 0 mod 16;
                                   ; rsp+0..31 is home space, locals start at +32
    cld
    mov  dword [weatherProof], 1
    ; ---- snapshot weather globals + tick/test environment
    mov  eax, [weatherForce]
    mov  [rsp+WP_FORCE], eax
    mov  eax, [rainOn]
    mov  [rsp+WP_RAINON], eax
    mov  eax, [rainT]
    mov  [rsp+WP_RAINT], eax
    mov  eax, [rainFade]
    mov  [rsp+WP_RAINFADE], eax
    mov  eax, [lightning]
    mov  [rsp+WP_LIGHTNING], eax
    mov  eax, [rainFreeze]
    mov  [rsp+WP_RAINFREEZE], eax
    mov  eax, [snowOn]
    mov  [rsp+WP_SNOWON], eax
    mov  eax, [snowT]
    mov  [rsp+WP_SNOWT], eax
    mov  eax, [snowFade]
    mov  [rsp+WP_SNOWFADE], eax
    mov  eax, [sfxPlays]
    mov  [rsp+WP_SFX], eax
    mov  eax, [dayTime]
    mov  [rsp+WP_DAYTIME], eax
    ; ---- snapshot chat scrollback + input scratch + state
    lea  rsi, [chatLines]
    lea  rdi, [rsp+WP_CHATLINES]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [chatBuf]
    lea  rdi, [rsp+WP_CHATBUF]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [cmdTok]
    lea  rdi, [rsp+WP_CMDTOK]
    mov  ecx, 24
    rep  movsb
    mov  eax, [chatCount]
    mov  [rsp+WP_CHATCOUNT], eax
    mov  eax, [chatHold]
    mov  [rsp+WP_CHATHOLD], eax
    mov  eax, [chatLen]
    mov  [rsp+WP_CHATLEN], eax
    mov  eax, [chatOpen]
    mov  [rsp+WP_CHATOPEN], eax
    mov  eax, [chatPrev]
    mov  [rsp+WP_CHATPREV], eax

    ; ================= A) /weather rAiN   -> force=2, forced rain ==========
    mov  eax, [chatCount]
    mov  [rsp+WP_TMP0], eax
    lea  rcx, [szProbeWeatherRain]
    call chat_exec
    mov  ebx, 1
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [weatherForce], 2
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, [rsp+WP_TMP0]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    call summon_last_line_ptr
    mov  rcx, rax
    lea  rdx, [szWeatherRainReply]
    call summon_streq
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax

    ; ---- A1) natural dry zone (dayTime 0.30): forced rain wet/fade 1, forced
    ;          dry snow, rainT advances by dt, no lightning/thunder.
    mov  dword [dayTime], 0x3E99999A        ; 0.30f
    mov  dword [rainOn], 0
    mov  dword [rainT], 0
    mov  dword [rainFade], 0
    mov  dword [lightning], 0
    mov  dword [rainFreeze], 0
    mov  dword [snowOn], 1
    mov  dword [snowT], 0
    mov  dword [snowFade], 0x3F800000
    mov  eax, [sfxPlays]
    mov  [rsp+WP_TMP1], eax
    movss xmm0, [rainDt]
    call rain_tick
    movss xmm0, [snowDt]
    call snow_tick
    cmp  dword [weatherForce], 2
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [rainOn], 1
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [rainFade], 0x3F800000
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [lightning], 0
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [rainT]
    cmp  eax, [rainDt]
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [snowOn], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [snowFade], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [snowT], 0
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [sfxPlays]
    cmp  eax, [rsp+WP_TMP1]
    sete al
    movzx eax, al
    and  ebx, eax

    ; ---- A2) rainFreeze holds the forced rain clock and emits no thunder.
    mov  dword [dayTime], 0x3E99999A        ; 0.30f
    mov  dword [rainOn], 0
    mov  dword [rainT], 0x3F000000          ; 0.50f
    mov  dword [rainFade], 0
    mov  dword [lightning], 0
    mov  dword [rainFreeze], 1
    mov  eax, [sfxPlays]
    mov  [rsp+WP_TMP1], eax
    movss xmm0, [rainDt]
    call rain_tick
    cmp  dword [rainOn], 1
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [rainFade], 0x3F800000
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [rainT], 0x3F000000
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [lightning], 0
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [sfxPlays]
    cmp  eax, [rsp+WP_TMP1]
    sete al
    movzx eax, al
    and  ebx, eax

    ; ---- A3) forced rain lightning: crossing flash window A (1.30..1.42)
    ;          fires exactly one thunder on the rising edge; a second tick in
    ;          the window repeats nothing; leaving the window clears lightning.
    mov  dword [dayTime], 0x3E99999A        ; 0.30f
    mov  dword [rainOn], 0
    mov  dword [rainT], 0x3FACCCCD          ; 1.35f
    mov  dword [rainFade], 0
    mov  dword [lightning], 0
    mov  dword [rainFreeze], 0
    mov  eax, [sfxPlays]
    mov  [rsp+WP_TMP1], eax
    movss xmm0, [rainDt]
    call rain_tick
    cmp  dword [rainOn], 1
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [rainFade], 0x3F800000
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [lightning], 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [sfxPlays]
    mov  ecx, [rsp+WP_TMP1]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [rainDt]
    call rain_tick
    cmp  dword [rainOn], 1
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [rainFade], 0x3F800000
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [lightning], 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [sfxPlays]
    mov  ecx, [rsp+WP_TMP1]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    mov  dword [rainT], 0x3F000000          ; 0.50f: outside both flash windows
    movss xmm0, [rainDt]
    call rain_tick
    cmp  dword [rainOn], 1
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [rainFade], 0x3F800000
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [lightning], 0
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [sfxPlays]
    mov  ecx, [rsp+WP_TMP1]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax

    ; ---- A4) forced rain clock wraps at 8 s (7.999 + dt -> ~0.015).
    mov  eax, [wpNearWrap]
    mov  [rainT], eax
    mov  dword [lightning], 0
    movss xmm0, [rainDt]
    call rain_tick
    cmp  dword [rainOn], 1
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [rainFade], 0x3F800000
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [lightning], 0
    sete al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [rainT]
    comiss xmm0, [wpWrapLo]
    seta al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [rainT]
    comiss xmm0, [wpWrapHi]
    setb al
    movzx eax, al
    and  ebx, eax
    and  [weatherProof], ebx

    ; ================= B) /weather SNOW   -> force=3, forced snow ==========
    mov  eax, [chatCount]
    mov  [rsp+WP_TMP0], eax
    lea  rcx, [szProbeWeatherSnow]
    call chat_exec
    mov  ebx, 1
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [weatherForce], 3
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, [rsp+WP_TMP0]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    call summon_last_line_ptr
    mov  rcx, rax
    lea  rdx, [szWeatherSnowReply]
    call summon_streq
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax

    ; ---- B1) natural rain window (dayTime 0.16): force snow dries rain with
    ;          no thunder (rainT was in flash A and lightning was lit), forces
    ;          snowOn=1/snowFade=1 and advances snowT by exactly dt.
    mov  dword [dayTime], 0x3E23D70A        ; 0.16f
    mov  dword [rainOn], 1
    mov  dword [rainT], 0x3FACCCCD          ; 1.35f
    mov  dword [rainFade], 0x3F800000
    mov  dword [lightning], 1
    mov  dword [rainFreeze], 0
    mov  dword [snowOn], 0
    mov  dword [snowT], 0
    mov  dword [snowFade], 0
    mov  eax, [sfxPlays]
    mov  [rsp+WP_TMP1], eax
    movss xmm0, [rainDt]
    call rain_tick
    movss xmm0, [snowDt]
    call snow_tick
    cmp  dword [weatherForce], 3
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [rainOn], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [rainFade], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [lightning], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [rainT], 0x3FACCCCD
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [sfxPlays]
    cmp  eax, [rsp+WP_TMP1]
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [snowOn], 1
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [snowFade], 0x3F800000
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [snowT]
    cmp  eax, [snowDt]
    sete al
    movzx eax, al
    and  ebx, eax

    ; ---- B2) forced snow clock wraps at 8 s (7.999 + dt -> ~0.015), even at
    ;          a dayTime where natural snow is dry (0.30).
    mov  eax, [wpNearWrap]
    mov  [snowT], eax
    mov  dword [dayTime], 0x3E99999A        ; 0.30f
    movss xmm0, [snowDt]
    call snow_tick
    cmp  dword [weatherForce], 3
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [snowOn], 1
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [snowFade], 0x3F800000
    sete al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [snowT]
    comiss xmm0, [wpWrapLo]
    seta al
    movzx eax, al
    and  ebx, eax
    movss xmm0, [snowT]
    comiss xmm0, [wpWrapHi]
    setb al
    movzx eax, al
    and  ebx, eax
    and  [weatherProof], ebx

    ; ================= C) /weather clear -> force=1, dry in both windows ====
    mov  eax, [chatCount]
    mov  [rsp+WP_TMP0], eax
    lea  rcx, [szProbeWeatherClear]
    call chat_exec
    mov  ebx, 1
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [weatherForce], 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, [rsp+WP_TMP0]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    call summon_last_line_ptr
    mov  rcx, rax
    lea  rdx, [szWeatherClearReply]
    call summon_streq
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax

    ; ---- C1) dayTime 0.16 (rain window, both ticked): force clear leaves
    ;          rain and snow dry, clears lightning, stops both clocks, no thunder.
    mov  dword [dayTime], 0x3E23D70A        ; 0.16f
    mov  dword [rainOn], 1
    mov  dword [rainT], 0x3FACCCCD          ; 1.35f
    mov  dword [rainFade], 0x3F800000
    mov  dword [lightning], 1
    mov  dword [rainFreeze], 0
    mov  dword [snowOn], 1
    mov  dword [snowT], 0x40400000          ; 3.0f
    mov  dword [snowFade], 0x3F800000
    mov  eax, [sfxPlays]
    mov  [rsp+WP_TMP1], eax
    movss xmm0, [rainDt]
    call rain_tick
    movss xmm0, [snowDt]
    call snow_tick
    cmp  dword [weatherForce], 1
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [rainOn], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [rainFade], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [lightning], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [rainT], 0x3FACCCCD
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [snowOn], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [snowFade], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [snowT], 0x40400000
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [sfxPlays]
    cmp  eax, [rsp+WP_TMP1]
    sete al
    movzx eax, al
    and  ebx, eax

    ; ---- C2) dayTime 0.47 (snow window, both ticked): still dry both ways.
    mov  dword [dayTime], 0x3EF0A3D7        ; 0.47f
    mov  dword [rainOn], 1
    mov  dword [rainT], 0x3FACCCCD
    mov  dword [rainFade], 0x3F800000
    mov  dword [lightning], 1
    mov  dword [snowOn], 1
    mov  dword [snowT], 0x40400000
    mov  dword [snowFade], 0x3F800000
    mov  eax, [sfxPlays]
    mov  [rsp+WP_TMP1], eax
    movss xmm0, [rainDt]
    call rain_tick
    movss xmm0, [snowDt]
    call snow_tick
    cmp  dword [weatherForce], 1
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [rainOn], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [rainFade], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [lightning], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [rainT], 0x3FACCCCD
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [snowOn], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [snowFade], 0
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [snowT], 0x40400000
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [sfxPlays]
    cmp  eax, [rsp+WP_TMP1]
    sete al
    movzx eax, al
    and  ebx, eax
    and  [weatherProof], ebx

    ; ================= D) eight malformed commands are refused =============
    ; Put distinctive non-zero sentinels in every weather flag/clock: a refused
    ; command must leave weatherForce and all of them bit-for-bit unchanged.
    mov  dword [rainOn], 1
    mov  dword [rainT], 0x3F9D70A4          ; 1.23f
    mov  dword [rainFade], 0x3F000000
    mov  dword [lightning], 1
    mov  dword [rainFreeze], 1
    mov  dword [snowOn], 1
    mov  dword [snowT], 0x40200000          ; 2.5f
    mov  dword [snowFade], 0x3F000000
    xor  r14d, r14d
.wp_bad_loop:
    cmp  r14d, weatherBadCount
    jge  .wp_bad_done
    mov  eax, [weatherForce]
    mov  [rsp+WP_BADSTATE+0], eax
    mov  eax, [rainOn]
    mov  [rsp+WP_BADSTATE+4], eax
    mov  eax, [rainT]
    mov  [rsp+WP_BADSTATE+8], eax
    mov  eax, [rainFade]
    mov  [rsp+WP_BADSTATE+12], eax
    mov  eax, [lightning]
    mov  [rsp+WP_BADSTATE+16], eax
    mov  eax, [rainFreeze]
    mov  [rsp+WP_BADSTATE+20], eax
    mov  eax, [snowOn]
    mov  [rsp+WP_BADSTATE+24], eax
    mov  eax, [snowT]
    mov  [rsp+WP_BADSTATE+28], eax
    mov  eax, [snowFade]
    mov  [rsp+WP_BADSTATE+32], eax
    mov  eax, [chatCount]
    mov  [rsp+WP_TMP0], eax
    lea  rax, [weatherBadTable]
    mov  rcx, [rax + r14*8]
    call chat_exec
    mov  ebx, 1
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, [rsp+WP_TMP0]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    call summon_last_line_ptr
    mov  rcx, rax
    lea  rdx, [szChatWeatherNeeds]
    call summon_streq
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [weatherForce]
    cmp  eax, [rsp+WP_BADSTATE+0]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [rainOn]
    cmp  eax, [rsp+WP_BADSTATE+4]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [rainT]
    cmp  eax, [rsp+WP_BADSTATE+8]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [rainFade]
    cmp  eax, [rsp+WP_BADSTATE+12]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [lightning]
    cmp  eax, [rsp+WP_BADSTATE+16]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [rainFreeze]
    cmp  eax, [rsp+WP_BADSTATE+20]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [snowOn]
    cmp  eax, [rsp+WP_BADSTATE+24]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [snowT]
    cmp  eax, [rsp+WP_BADSTATE+28]
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [snowFade]
    cmp  eax, [rsp+WP_BADSTATE+32]
    sete al
    movzx eax, al
    and  ebx, eax
    and  [weatherProof], ebx
    inc  r14d
    jmp  .wp_bad_loop
.wp_bad_done:

    ; ================= E) /help adds two lines, first contains WEATHER =====
    ; M132: second-last line == szChatHelp (contains WEATHER), last line ==
    ; szChatHelp2; chatCount grows by 2, chatHold=600, force untouched.
    mov  eax, [chatCount]
    mov  [rsp+WP_TMP0], eax
    lea  rcx, [weatherProbeHelp]
    call chat_exec
    mov  ebx, 1
    cmp  eax, 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [chatCount]
    mov  ecx, [rsp+WP_TMP0]
    add  ecx, 2
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    call summon_prev_line_ptr
    mov  r15, rax
    mov  rcx, r15
    lea  rdx, [szChatHelp]
    call summon_streq
    and  ebx, eax
    mov  rcx, r15
    lea  rdx, [weatherProbeHelpNeedle]
    call summon_contains
    and  ebx, eax
    call summon_last_line_ptr
    mov  rcx, rax
    lea  rdx, [szChatHelp2]
    call summon_streq
    and  ebx, eax
    cmp  dword [chatHold], 600
    sete al
    movzx eax, al
    and  ebx, eax
    cmp  dword [weatherForce], 1     ; /help must not change the force
    sete al
    movzx eax, al
    and  ebx, eax
    and  [weatherProof], ebx

    ; ================= F) M127: scripted + muted still counts one attempt ===
    ; play_sfx checks scriptMode before muted: a scripted run that also sets
    ; muted must skip PlaySoundA but keep sfxPlays exact.  Snapshot/restore
    ; muted here; sfxPlays is restored by the shared tail below.
    mov  eax, [muted]
    mov  [rsp+WP_BADSTATE], eax
    mov  eax, [sfxPlays]
    mov  [rsp+WP_TMP0], eax
    mov  dword [muted], 1
    xor  ecx, ecx
    call play_sfx
    mov  ebx, 1
    cmp  dword [muted], 1
    sete al
    movzx eax, al
    and  ebx, eax
    mov  eax, [sfxPlays]
    mov  ecx, [rsp+WP_TMP0]
    inc  ecx
    cmp  eax, ecx
    sete al
    movzx eax, al
    and  ebx, eax
    and  [weatherProof], ebx
    mov  eax, [rsp+WP_BADSTATE]
    mov  [muted], eax

    ; ================= single restore tail ==================================
.wp_restore:
    cld
    mov  eax, [rsp+WP_FORCE]
    mov  [weatherForce], eax
    mov  eax, [rsp+WP_RAINON]
    mov  [rainOn], eax
    mov  eax, [rsp+WP_RAINT]
    mov  [rainT], eax
    mov  eax, [rsp+WP_RAINFADE]
    mov  [rainFade], eax
    mov  eax, [rsp+WP_LIGHTNING]
    mov  [lightning], eax
    mov  eax, [rsp+WP_RAINFREEZE]
    mov  [rainFreeze], eax
    mov  eax, [rsp+WP_SNOWON]
    mov  [snowOn], eax
    mov  eax, [rsp+WP_SNOWT]
    mov  [snowT], eax
    mov  eax, [rsp+WP_SNOWFADE]
    mov  [snowFade], eax
    mov  eax, [rsp+WP_SFX]
    mov  [sfxPlays], eax
    mov  eax, [rsp+WP_DAYTIME]
    mov  [dayTime], eax
    mov  eax, [rsp+WP_CHATCOUNT]
    mov  [chatCount], eax
    mov  eax, [rsp+WP_CHATHOLD]
    mov  [chatHold], eax
    mov  eax, [rsp+WP_CHATLEN]
    mov  [chatLen], eax
    mov  eax, [rsp+WP_CHATOPEN]
    mov  [chatOpen], eax
    mov  eax, [rsp+WP_CHATPREV]
    mov  [chatPrev], eax
    lea  rsi, [rsp+WP_CHATLINES]
    lea  rdi, [chatLines]
    mov  ecx, CHATMAX*CHATLEN
    rep  movsb
    lea  rsi, [rsp+WP_CHATBUF]
    lea  rdi, [chatBuf]
    mov  ecx, CHATLEN
    rep  movsb
    lea  rsi, [rsp+WP_CMDTOK]
    lea  rdi, [cmdTok]
    mov  ecx, 24
    rep  movsb
    add  rsp, 568
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; zdist2 - EAX = (first zombie's distance to the player)^2 * 100, 0 when the
;          herd has shrunk past it. Playtest only.
; ---------------------------------------------------------------------------
zdist2:
    xor  eax, eax
    lea  rax, [mobX]
    movss xmm0, [rax + 20]
    subss xmm0, [pX]
    mulss xmm0, xmm0
    lea  rax, [mobZ]
    movss xmm1, [rax + 20]
    subss xmm1, [pZ]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    mulss xmm0, [hundred]
    cvttss2si eax, xmm0
.zd_out:
    ret

; ---------------------------------------------------------------------------
; play_sfx - fire one of the generated wave files asynchronously.
;            ECX = 0 dig, 1 place, 2 step
; ---------------------------------------------------------------------------
play_sfx:
    ; ---- M127: scripted/automated runs never call PlaySoundA, even when
    ;      muted, but keep the attempted-sound counter exact so sfx_n and
    ;      every probe baseline stay unchanged.  Checked before [muted] so a
    ;      scripted run that also reports muted still counts.
    cmp  dword [scriptMode], 0
    je   .sfx_script_done
    inc  dword [sfxPlays]
    ret
.sfx_script_done:
    cmp  dword [muted], 0
    jne  .sfx_silent
.sfx_play:
    ; rsp is 8 (mod 16) on entry; sub 40 makes it 0, which is what the called
    ; API needs. There used to be a "push rbx" here as well (8 + 8 + 40 = 56,
    ; rsp = 8 at the call) and winmm.dll took an access violation inside itself
    ; - 0xC0000005 at winmm+0x4f4f - the first time any sound fired. The push
    ; and its pop had to go together: dropping only the push made the ret jump
    ; to a bogus address, which looked like the very same crash.
    sub  rsp, 40
    cmp  ecx, 1
    je   .sfx_place
    cmp  ecx, 2
    je   .sfx_step
    cmp  ecx, 3
    je   .sfx_hurt
    cmp  ecx, 4
    je   .sfx_zombie
    cmp  ecx, 5
    je   .sfx_death
    cmp  ecx, 6
    je   .sfx_hit
    cmp  ecx, 7
    je   .sfx_thunder
    lea  rcx, [sfxDig]
    jmp  .sfx_go
.sfx_place:
    lea  rcx, [sfxPlace]
    jmp  .sfx_go
.sfx_step:
    lea  rcx, [sfxStep]
    jmp  .sfx_go
.sfx_hurt:
    lea  rcx, [sfxHurt]
    jmp  .sfx_go
.sfx_zombie:
    lea  rcx, [sfxZombie]
    jmp  .sfx_go
.sfx_death:
    lea  rcx, [sfxDeath]
    jmp  .sfx_go
.sfx_hit:
    lea  rcx, [sfxHit]
    jmp  .sfx_go
.sfx_thunder:
    lea  rcx, [sfxThunder]
.sfx_go:
    xor  edx, edx
    mov  r8d, 0x00020003            ; SND_FILENAME | SND_ASYNC | SND_NODEFAULT
    WINAPI PlaySoundA
    inc  dword [sfxPlays]
    add  rsp, 40
    ret
.sfx_silent:
    ret

; ---------------------------------------------------------------------------
; night_spawn_once - try up to four random spots 8..15 blocks from the player
;   and put one zombie on solid, non-leaf ground with air above it. EAX = 1
;   when it was added (mobCount grows by one, cap = mobMax). Deterministic LCG,
;   so the selftest can repeat it. (M47)
; ---------------------------------------------------------------------------
night_spawn_once:
    push rbx
    push r12
    push r13
    sub  rsp, 64
    xor  ebx, ebx
.ns_try:
    cmp  ebx, 4
    jge  .ns_fail
    ; ---- angle = rand * 2pi/1024
    imul eax, [nightRng], 1103515245
    add  eax, 12345
    mov  [nightRng], eax
    shr  eax, 8
    and  eax, 1023
    cvtsi2ss xmm0, eax
    mulss xmm0, [nightStep]
    movss [rsp+0], xmm0
    call sinf
    movss [rsp+4], xmm0
    movss xmm0, [rsp+0]
    call cosf
    movss [rsp+8], xmm0
    ; ---- radius = 8..15
    imul eax, [nightRng], 1103515245
    add  eax, 12345
    mov  [nightRng], eax
    shr  eax, 8
    and  eax, 7
    add  eax, 8
    cvtsi2ss xmm0, eax
    movss [rsp+12], xmm0
    ; ---- x = pX - sin*radius, clamped to 2..wxDim-3
    movss xmm1, [rsp+4]
    mulss xmm1, xmm0
    movss xmm2, [pX]
    subss xmm2, xmm1
    cvttss2si eax, xmm2
    mov  edx, [wxDim]
    sub  edx, 3
    cmp  eax, 2
    jge  .ns_xok
    mov  eax, 2
.ns_xok:
    cmp  eax, edx
    jle  .ns_xok2
    mov  eax, edx
.ns_xok2:
    mov  [rsp+16], eax
    ; ---- z = pZ - cos*radius, clamped to 2..wzDim-3
    movss xmm1, [rsp+8]
    mulss xmm1, [rsp+12]
    movss xmm2, [pZ]
    subss xmm2, xmm1
    cvttss2si eax, xmm2
    mov  edx, [wzDim]
    sub  edx, 3
    cmp  eax, 2
    jge  .ns_zok
    mov  eax, 2
.ns_zok:
    cmp  eax, edx
    jle  .ns_zok2
    mov  eax, edx
.ns_zok2:
    mov  [rsp+24], eax
    ; ---- scan down for solid non-leaf ground with air above
    mov  r12d, [syDim]
    sub  r12d, 5
.ns_y:
    cmp  r12d, 2
    jl   .ns_next
    mov  ecx, [rsp+16]
    mov  edx, r12d
    mov  r8d, [rsp+24]
    call world_get_block
    test eax, eax
    jz   .ns_y_dec
    cmp  eax, 7
    je   .ns_y_dec
    cmp  eax, 6
    je   .ns_y_dec                  ; no zombies on treetops
    mov  ecx, [rsp+16]
    mov  edx, r12d
    inc  edx
    mov  r8d, [rsp+24]
    call world_get_block
    test eax, eax
    jnz  .ns_y_dec
    inc  r12d                       ; stand on top of the block at r12
    jmp  .ns_found
.ns_y_dec:
    dec  r12d
    jmp  .ns_y
.ns_next:
    inc  ebx
    jmp  .ns_try
.ns_found:
    mov  eax, [mobCount]
    cmp  eax, [mobMax]
    jge  .ns_fail
    mov  r13d, eax
    ; ---- M52 review: a reused slot must not inherit the dead mob's M32 detour
    ;      timer/side, or the new zombie veers off-line for up to 0.8 s
    lea  rdx, [mobDetour]
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobDetourSide]
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobX]
    mov  ecx, [rsp+16]
    cvtsi2ss xmm0, ecx
    addss xmm0, [half]
    movss [rdx + r13*4], xmm0
    lea  rdx, [mobY]
    cvtsi2ss xmm0, r12d
    movss [rdx + r13*4], xmm0
    lea  rdx, [mobZ]
    mov  ecx, [rsp+24]
    cvtsi2ss xmm0, ecx
    addss xmm0, [half]
    movss [rdx + r13*4], xmm0
    lea  rdx, [mobYaw]
    mov  dword [rdx + r13*4], 0
    ; ---- M123/M128/M133: successful night-spawn sequence. Priority:
    ;      N%5==0 -> skeleton, else N%6==0 -> spider, else N%3==0 -> creeper,
    ;      else zombie.  N=1..5 stay 1,1,4,1,5 (old probes); N=6 spider;
    ;      N=15 skeleton (5 beats 6/3).  Counter is runtime-only.
    mov  eax, [creeperSpawnSeq]
    inc  eax
    mov  [creeperSpawnSeq], eax
    xor  edx, edx
    mov  ecx, 5
    div  ecx
    test edx, edx
    jz   .ns_type_skeleton
    mov  eax, [creeperSpawnSeq]
    xor  edx, edx
    mov  ecx, 6
    div  ecx
    test edx, edx
    jz   .ns_type_spider
    mov  eax, [creeperSpawnSeq]
    xor  edx, edx
    mov  ecx, 3
    div  ecx
    test edx, edx
    jnz  .ns_type_zombie
    mov  eax, 4
    jmp  .ns_type_ready
.ns_type_skeleton:
    mov  eax, 5
    jmp  .ns_type_ready
.ns_type_spider:
    mov  eax, 6
    jmp  .ns_type_ready
.ns_type_zombie:
    mov  eax, 1
.ns_type_ready:
    lea  rdx, [mobType]
    mov  dword [rdx + r13*4], eax
    lea  rdx, [mobHp]
    mov  dword [rdx + r13*4], 3
    lea  rdx, [mobTimer]
    mov  dword [rdx + r13*4], 0x3F000000
    lea  rdx, [mobMoving]
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobLegPhase]
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobFlee]             ; M101: calm at birth
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobFuse]             ; M123: unlit at birth
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobShootCd]          ; M128: shot cooldown starts ready
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobSpiderCd]         ; M133: spider timers start clear
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobSpiderLeap]
    mov  dword [rdx + r13*4], 0
    lea  rdx, [mobSpiderBiteCd]
    mov  dword [rdx + r13*4], 0
    inc  dword [mobCount]
    mov  eax, 1
    jmp  .ns_out
.ns_fail:
    xor  eax, eax
.ns_out:
    add  rsp, 64
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; night_spawn_tick - XMM0 = dt. While it is dark (dayFactor < 0.35) the timer
;   charges; every 8 seconds one zombie is added if the herd is below the cap.
;   Daylight resets the timer. (M47)
; ---------------------------------------------------------------------------
night_spawn_tick:
    sub  rsp, 40
    movss xmm1, [dayFactor]
    comiss xmm1, [nightDark]
    jae  .nst_day
    movss xmm1, [nightT]
    addss xmm1, xmm0
    comiss xmm1, [nightEvery]
    jb   .nst_store
    mov  eax, [mobCount]
    cmp  eax, [mobMax]
    jge  .nst_store                 ; full: keep the timer charged
    xorps xmm1, xmm1
    movss [nightT], xmm1
    call night_spawn_once           ; ignores failure; next try 8 s later
    add  rsp, 40
    ret
.nst_store:
    movss [nightT], xmm1
    add  rsp, 40
    ret
.nst_day:
    xorps xmm1, xmm1
    movss [nightT], xmm1
    add  rsp, 40
    ret

; ---------------------------------------------------------------------------
; natural_spawn_tick - M137: XMM0 = real dt seconds. During the safe daylight
;   window (0.25 < dayTime < 0.75) charge chickenSpawnT; crossing 12.0 s makes
;   one spawn attempt and always clears the timer to 0 (success or refusal, so
;   the next try is another 12 s of daylight). Outside that window the timer
;   resets to 0 and nothing spawns. Natural caps: fewer than 4 type-7 chickens
;   in mob[0..mobCount) AND mobCount < mobMax-1 (MAXMOBS=16 -> at most 15 mobs
;   after the append, leaving one slot of headroom). Uses only the independent
;   chickenSpawnSeed stream; randSeed/sheepRandSeed/nightRng are untouched.
; ---------------------------------------------------------------------------
natural_spawn_tick:
    movss xmm1, [dayTime]
    comiss xmm1, [natDayLo]
    jbe  .nct_reset
    comiss xmm1, [natDayHi]
    jae  .nct_reset
    movss xmm1, [chickenSpawnT]
    addss xmm1, xmm0
    comiss xmm1, [natEvery]
    jae  .nct_try
    movss [chickenSpawnT], xmm1
    ret
.nct_try:
    xorps xmm1, xmm1
    movss [chickenSpawnT], xmm1
    mov  eax, [mobCount]
    mov  edx, [mobMax]
    dec  edx
    cmp  eax, edx
    jge  .nct_fail
    xor  ecx, ecx
    xor  r9d, r9d
    lea  r8, [mobType]
.nct_count:
    cmp  ecx, eax
    jge  .nct_counted
    cmp  dword [r8 + rcx*4], 7
    jne  .nct_next
    inc  r9d
.nct_next:
    inc  ecx
    jmp  .nct_count
.nct_counted:
    cmp  r9d, 4
    jge  .nct_fail
    jmp  chicken_spawn_once
.nct_fail:
    xor  eax, eax
    ret
.nct_reset:
    xorps xmm1, xmm1
    movss [chickenSpawnT], xmm1
    xor  eax, eax
    ret

; ---------------------------------------------------------------------------
; chicken_spawn_once - M137: try up to 12 random spots 8..12 blocks around the
;   player using the independent chickenSpawnSeed LCG. Each candidate is
;   clamped to world cells x in [1,wxDim-2], z in [1,wzDim-2], then scanned
;   top-down for a feet y in [1,syDim-3] where (x,y,z) and (x,y+1,z) are air
;   (id 0, so no water or solid) and (x,y-1,z) is a solid standable block
;   (blockDef solid: grass/dirt/sand/stone...; leaves/water are not solid).
;   EAX=1 when a clean type-7 chicken was appended at mobCount (all per-mob
;   fields reset), EAX=0 when no candidate worked. Never touches other RNGs.
; ---------------------------------------------------------------------------
chicken_spawn_once:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 72
    xor  ebx, ebx
.cs_try:
    cmp  ebx, 12
    jge  .cs_fail
    ; ---- angle = (seed >> 8 & 1023) * 2pi/1024
    imul eax, [chickenSpawnSeed], 1103515245
    add  eax, 12345
    mov  [chickenSpawnSeed], eax
    shr  eax, 8
    and  eax, 1023
    cvtsi2ss xmm0, eax
    mulss xmm0, [nightStep]
    movss [rsp+40], xmm0
    call sinf
    movss [rsp+44], xmm0
    movss xmm0, [rsp+40]
    call cosf
    movss [rsp+48], xmm0
    ; ---- radius = 8 + (seed >> 8) % 5  (8..12 blocks)
    imul eax, [chickenSpawnSeed], 1103515245
    add  eax, 12345
    mov  [chickenSpawnSeed], eax
    shr  eax, 8
    mov  ecx, 5
    xor  edx, edx
    div  ecx
    add  edx, 8
    cvtsi2ss xmm0, edx
    movss [rsp+52], xmm0
    ; ---- x = pX + sin*radius, clamped cell 1..wxDim-2
    movss xmm1, [rsp+44]
    mulss xmm1, [rsp+52]
    addss xmm1, [pX]
    cvttss2si eax, xmm1
    mov  edx, [wxDim]
    sub  edx, 2
    cmp  eax, 1
    jge  .cs_xlo
    mov  eax, 1
.cs_xlo:
    cmp  eax, edx
    jle  .cs_xhi
    mov  eax, edx
.cs_xhi:
    mov  r12d, eax
    ; ---- z = pZ + cos*radius, clamped cell 1..wzDim-2
    movss xmm1, [rsp+48]
    mulss xmm1, [rsp+52]
    addss xmm1, [pZ]
    cvttss2si eax, xmm1
    mov  edx, [wzDim]
    sub  edx, 2
    cmp  eax, 1
    jge  .cs_zlo
    mov  eax, 1
.cs_zlo:
    cmp  eax, edx
    jle  .cs_zhi
    mov  eax, edx
.cs_zhi:
    mov  r13d, eax
    ; ---- top-down scan for two air cells above a solid standable block
    mov  r14d, [syDim]
    sub  r14d, 3
.cs_y:
    cmp  r14d, 1
    jl   .cs_next
    mov  ecx, r12d
    mov  edx, r14d
    mov  r8d, r13d
    call world_get_block
    test eax, eax
    jnz  .cs_ydec
    mov  ecx, r12d
    lea  edx, [r14d + 1]
    mov  r8d, r13d
    call world_get_block
    test eax, eax
    jnz  .cs_ydec
    mov  ecx, r12d
    lea  edx, [r14d - 1]
    mov  r8d, r13d
    call summon_solid_at
    test eax, eax
    jz   .cs_ydec
    jmp  .cs_found
.cs_ydec:
    dec  r14d
    jmp  .cs_y
.cs_next:
    inc  ebx
    jmp  .cs_try
.cs_found:
    mov  r15d, [mobCount]
    lea  rdx, [mobX]
    cvtsi2ss xmm0, r12d
    addss xmm0, [half]
    movss [rdx + r15*4], xmm0
    lea  rdx, [mobY]
    cvtsi2ss xmm0, r14d
    movss [rdx + r15*4], xmm0
    lea  rdx, [mobZ]
    cvtsi2ss xmm0, r13d
    addss xmm0, [half]
    movss [rdx + r15*4], xmm0
    lea  rdx, [mobYaw]
    mov  dword [rdx + r15*4], 0
    lea  rdx, [mobTimer]
    mov  dword [rdx + r15*4], 0x3F000000
    lea  rdx, [mobMoving]
    mov  dword [rdx + r15*4], 0
    lea  rdx, [mobLegPhase]
    mov  dword [rdx + r15*4], 0
    lea  rdx, [mobType]
    mov  dword [rdx + r15*4], 7
    lea  rdx, [mobHp]
    mov  dword [rdx + r15*4], 3
    lea  rdx, [mobDetour]
    mov  dword [rdx + r15*4], 0
    lea  rdx, [mobDetourSide]
    mov  dword [rdx + r15*4], 0
    lea  rdx, [mobFlee]
    mov  dword [rdx + r15*4], 0
    lea  rdx, [mobFuse]
    mov  dword [rdx + r15*4], 0
    lea  rdx, [mobShootCd]
    mov  dword [rdx + r15*4], 0
    lea  rdx, [mobSpiderCd]
    mov  dword [rdx + r15*4], 0
    lea  rdx, [mobSpiderLeap]
    mov  dword [rdx + r15*4], 0
    lea  rdx, [mobSpiderBiteCd]
    mov  dword [rdx + r15*4], 0
    inc  dword [mobCount]
    mov  eax, 1
    jmp  .cs_out
.cs_fail:
    xor  eax, eax
.cs_out:
    add  rsp, 72
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; eat_selected - right click with an apple (19): +4 health up to 20, one apple
;   eaten; porkchop (21): +6. Does nothing at full health or without the item.
;   M70: shows ATE APPLE / ATE PORKCHOP / HEALTH FULL as a toast.
; ---------------------------------------------------------------------------
eat_selected:
    sub  rsp, 40
    ; ---- M51: food table: apple (19) heals 4, porkchop (21) heals 6; anything
    ;      else (leather 20, blocks, tools) is not edible
    mov  eax, [selBlock]
    cmp  eax, 19
    je   .es_apple
    cmp  eax, 21
    je   .es_pork
    jmp  .es_out
.es_apple:
    mov  dword [rsp+32], 4
    jmp  .es_food
.es_pork:
    mov  dword [rsp+32], 6
.es_food:
    cmp  dword [pHealth], 20
    jge  .es_full
    mov  ecx, eax                   ; the food item to consume (ECX still selBlock)
    call hotbar_take_one
    test eax, eax
    jz   .es_out
    mov  eax, [rsp+32]
    add  [pHealth], eax
    cmp  dword [pHealth], 20
    jle  .es_sfx
    mov  dword [pHealth], 20
.es_sfx:
    mov  dword [regenT], 0          ; eating restarts the natural-heal timer
    mov  ecx, 0
    call play_sfx
    call refresh_selection          ; M58: eating the last one empties the slot
    ; ---- M70: eating feedback toast (heal amount 4 = apple, 6 = porkchop)
    cmp  dword [rsp+32], 4
    jne  .es_t_pork
    lea  rcx, [szToastApple]
    jmp  .es_t_show
.es_t_pork:
    lea  rcx, [szToastPork]
.es_t_show:
    call toast_show
    jmp  .es_out
.es_full:
    ; ---- M70: nothing is eaten at full health - say why instead of silence
    lea  rcx, [szToastFull]
    call toast_show
.es_out:
    add  rsp, 40
    ret


; ---------------------------------------------------------------------------
; toast_show - M65: show a short transient HUD message (RCX = string) above the
;   hotbar for toastDur seconds; draw_toast renders it.  Static strings only
;   (the pointer is kept, the text is not copied).  Used for the tunic
;   equip/break feedback; the frame loop fades toastT out.
; ---------------------------------------------------------------------------
toast_show:
    mov  [toastStr], rcx
    movss xmm0, [toastDur]
    movss [toastT], xmm0
    ret

; ---------------------------------------------------------------------------
; toast_show_crafted - M76: "CRAFTED <name>" for a crafted output item.
;   ECX = output id (0..23, indexed into blockNames); builds the string in
;   toastBuf ("CRAFTED " + name, NUL-terminated) and tail-calls toast_show.
;   Clobbers AL/RCX/RDX/R8/R9/R10/XMM0 only; RBX/R12-R15 preserved, so
;   recipe_take's saved registers and return value setup are untouched.
; ---------------------------------------------------------------------------
toast_show_crafted:
    lea  r8, [toastBuf]
    lea  r9, [szCrafted]
.tsc_pre:
    mov  al, [r9]
    test al, al
    jz   .tsc_name
    mov  [r8], al
    inc  r8
    inc  r9
    jmp  .tsc_pre
.tsc_name:
    cmp  ecx, 23                    ; M105: blockNames bound (ids 0..23, wool 23)
    ja   .tsc_done                  ; unknown id: just "CRAFTED "
    lea  rdx, [blockNames]
    mov  r10d, ecx                  ; zero-extend the id
    mov  r10, [rdx + r10*8]
.tsc_cp:
    mov  al, [r10]
    mov  [r8], al
    inc  r8
    inc  r10
    test al, al
    jnz  .tsc_cp
.tsc_done:
    mov  byte [r8], 0               ; terminate even on the unknown-id path
    lea  rcx, [toastBuf]
    jmp  toast_show                 ; tail call: returns to our caller

; ---------------------------------------------------------------------------
; refresh_selection - M58 review: make selBlock match whatever is now in the
;   selected slot (0 when that slot ran out). place_selected, eat_selected and
;   equip_armor all consume the selected item and must end with this, or a
;   stale item id sits in selBlock while its hotbar slot is empty.
; ---------------------------------------------------------------------------
refresh_selection:
    mov  eax, [selSlot]
    lea  rdx, [hotbar]
    mov  eax, [rdx + rax*4]
    mov  [selBlock], eax
    ret

; ---------------------------------------------------------------------------
; equip_armor - M56: wear one leather tunic from the bag. Consumes one tunic
;   (item 22) and sets armorHp = 12, replacing any tunic already worn.
;   EAX = 1 when a tunic was consumed.
; ---------------------------------------------------------------------------
equip_armor:
    sub  rsp, 40
    mov  ecx, 22
    call hotbar_take_one
    test eax, eax
    jz   .ea_out
    mov  dword [armorHp], 12
    mov  ecx, 1                     ; armour-up sound
    call play_sfx
    call refresh_selection          ; M58: the emptied slot leaves nothing selected
    mov  eax, 1
.ea_out:
    add  rsp, 40
    ret

; ---------------------------------------------------------------------------
; repair_armor - M134: right-click a piece of leather (item 20) while a worn
;   leather tunic is damaged. Requires selBlock == 20 and 1 <= armorHp < 12;
;   consumes exactly one leather, restores 4 armour points (capped at 12),
;   plays the consume sound (0, like eating), refreshes the selection so the
;   emptied last-leather slot leaves selBlock=0, and returns EAX=1.
;   No armour, full armour, no leather or another selected item: EAX=0 and
;   nothing (bag, armorHp, selection, toast, sfx) is touched.
; ---------------------------------------------------------------------------
repair_armor:
    sub  rsp, 40
    cmp  dword [selBlock], 20
    jne  .ra_fail
    mov  eax, [armorHp]
    test eax, eax
    jle  .ra_fail
    cmp  eax, 12
    jge  .ra_fail
    mov  ecx, 20
    call hotbar_count_of
    test eax, eax
    jle  .ra_fail
    mov  ecx, 20
    call hotbar_take_one
    test eax, eax
    jz   .ra_fail
    mov  eax, [armorHp]
    add  eax, 4
    cmp  eax, 12
    jle  .ra_store
    mov  eax, 12
.ra_store:
    mov  [armorHp], eax
    mov  ecx, 0                     ; consume sound: same path as eating
    call play_sfx
    call refresh_selection
    mov  eax, 1
    jmp  .ra_out
.ra_fail:
    xor  eax, eax
.ra_out:
    add  rsp, 40
    ret

place_selected:
    sub  rsp, 40
    call ray_hit
    test eax, eax
    jz   .pl_out

    movss xmm0, [pYaw]
    call sinf
    movss xmm4, xmm0
    movss xmm0, [pYaw]
    call cosf
    movss xmm5, xmm0
    movss xmm0, [pPitch]
    call cosf
    movss xmm6, xmm0
    movss xmm0, [pPitch]
    call sinf
    movss xmm7, xmm0

    xorps xmm1, xmm1
    subss xmm1, xmm4
    mulss xmm1, xmm6                ; dirX
    xorps xmm2, xmm2
    subss xmm2, xmm5
    mulss xmm2, xmm6                ; dirZ
    movss xmm3, xmm7                ; dirY

    movaps xmm8, xmm1
    movaps xmm9, xmm2
    movaps xmm10, xmm3
    andps  xmm8, [absMask]
    andps  xmm9, [absMask]
    andps  xmm10, [absMask]

    mov  ecx, [hitX]
    mov  edx, [hitY]
    mov  r8d, [hitZ]

    ; the new block goes on the side the ray came from
    comiss xmm8, xmm9
    jb   .pl_xz
    comiss xmm8, xmm10
    jb   .pl_y
    xorps xmm0, xmm0
    comiss xmm1, xmm0
    ja   .pl_xm
    inc  ecx
    jmp  .pl_set
.pl_xm:
    dec  ecx
    jmp  .pl_set
.pl_xz:
    comiss xmm9, xmm10
    jb   .pl_y
    xorps xmm0, xmm0
    comiss xmm2, xmm0
    ja   .pl_zm
    inc  r8d
    jmp  .pl_set
.pl_zm:
    dec  r8d
    jmp  .pl_set
.pl_y:
    xorps xmm0, xmm0
    comiss xmm3, xmm0
    ja   .pl_ym
    inc  edx
    jmp  .pl_set
.pl_ym:
    dec  edx
.pl_set:
    ; ---- never place a block inside the player: the AABB would end up sealed
    ;      in a solid cell on all three axes and there is no way out
    movss xmm0, [pX]
    cvttss2si eax, xmm0
    cmp  eax, ecx
    jne  .pl_ok
    movss xmm0, [pZ]
    cvttss2si eax, xmm0
    cmp  eax, r8d
    jne  .pl_ok
    movss xmm0, [pY]
    cvttss2si eax, xmm0
    cmp  edx, eax
    jl   .pl_ok
    inc  eax
    cmp  edx, eax
    jg   .pl_ok
    jmp  .pl_out
.pl_ok:
    ; ---- need stock in the selected slot: an empty slot places nothing.
    ;      r10, not rdx: rdx still holds the target z computed above
    cmp  dword [selBlock], 0
    je   .pl_out                    ; "air" is not a thing to place
    ; ---- M37: sticks and tools live in the same bag but are not blocks
    ; ---- M105: placeable blocks are 1..15 and wool 23; items 16..22 are not
    cmp  dword [selBlock], 15
    jbe  .pl_id_ok
    cmp  dword [selBlock], B_WOOL
    jne  .pl_out
.pl_id_ok:
    mov  eax, [selSlot]
    lea  r10, [hotbarCount]
    cmp  dword [r10 + rax*4], 0
    je   .pl_out
    mov  r9d, [selBlock]
    mov  [rsp+24], r9d
    call world_set_block
    mov  ecx, [hitX]
    sar  ecx, 4
    mov  edx, [hitZ]
    sar  edx, 4
    call settle_world
    ; ---- tell the peer where it went
    cmp  dword [netStarted], 0
    je   .pl_nonet
    mov  ecx, [hitX]
    mov  edx, [hitY]
    mov  r8d, [hitZ]
    mov  r9d, [rsp+24]
    call net_send_block
.pl_nonet:
    ; ---- consume one and drop the slot when it runs out
    mov  eax, [selSlot]
    lea  rdx, [hotbarCount]
    dec  dword [rdx + rax*4]
    cmp  dword [rdx + rax*4], 0
    jne  .pl_stocked
    lea  rdx, [hotbar]
    mov  dword [rdx + rax*4], 0
.pl_stocked:
    call refresh_selection          ; whatever is left in the slot is now selected
    mov  ecx, 1
    call play_sfx
.pl_out:
    add  rsp, 40
    ret
; ============================================================================
; HUD: ortho overlay in 0..1 space. Coordinates are thousandths of the screen.
; Solid-colour slots for now (textured icons are a later nicety); this uses the
; same draw path as the crosshair, which is known to work.
; Every routine aligns RSP explicitly: GL entry points are not tolerant of a
; misaligned stack frame.
; ============================================================================
hud_rect:
    ; EDI=x0 ESI=y0 EDX=x1 ECX=y1 RBX -> rgb triple
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 96
    mov  [rsp+0], edi
    mov  [rsp+4], esi
    mov  [rsp+8], edx
    mov  [rsp+12], ecx
    mov  [rsp+16], rbx

    cvtsi2ss xmm0, dword [rsp+0]
    mulss xmm0, [milli]
    movss [rsp+32], xmm0
    cvtsi2ss xmm0, dword [rsp+4]
    mulss xmm0, [milli]
    movss [rsp+36], xmm0
    cvtsi2ss xmm0, dword [rsp+8]
    mulss xmm0, [milli]
    movss [rsp+40], xmm0
    cvtsi2ss xmm0, dword [rsp+12]
    mulss xmm0, [milli]
    movss [rsp+44], xmm0

    mov  rbx, [rsp+16]
    movss xmm0, [rbx]
    movss xmm1, [rbx+4]
    movss xmm2, [rbx+8]
    movss xmm3, [white]
    WINAPI glColor4f

    mov  ecx, GL_QUADS
    WINAPI glBegin
    movss xmm0, [rsp+32]
    movss xmm1, [rsp+36]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+40]
    movss xmm1, [rsp+36]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+40]
    movss xmm1, [rsp+44]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+32]
    movss xmm1, [rsp+44]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    WINAPI glEnd

    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; draw_health - ten cells just above the hotbar, two health points each
; ---------------------------------------------------------------------------
; ---------------------------------------------------------------------------
; draw_mining_bar - a small bar under the crosshair showing the hold progress.
;   Draws nothing when no hold is in progress. (M43)
; ---------------------------------------------------------------------------
draw_mining_bar:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 64
    movss xmm0, [mineProg]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jbe  .dmb_out
    ; ---- fill width = barX0 + barW * progress (computed before any GL call)
    movss xmm2, [barW]
    mulss xmm2, xmm0
    addss xmm2, [barX0]
    movss [rsp+0], xmm2             ; xf

    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable
    mov  ecx, GL_BLEND
    WINAPI glEnable
    mov  ecx, GL_SRC_ALPHA
    mov  edx, GL_ONE_MINUS_SRC_ALPHA
    WINAPI glBlendFunc
    mov  ecx, GL_QUADS
    WINAPI glBegin
    ; ---- background
    xorps xmm0, xmm0
    xorps xmm1, xmm1
    xorps xmm2, xmm2
    movss xmm3, [barBgA]
    WINAPI glColor4f
    movss xmm0, [barX0]
    movss xmm1, [barY0]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [barX0]
    addss xmm0, [barW]
    movss xmm1, [barY0]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [barX0]
    addss xmm0, [barW]
    movss xmm1, [barY0]
    addss xmm1, [barH]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [barX0]
    movss xmm1, [barY0]
    addss xmm1, [barH]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    ; ---- fill
    movss xmm0, [one]
    movss xmm1, [one]
    movss xmm2, [one]
    movss xmm3, [barFgA]
    WINAPI glColor4f
    movss xmm0, [barX0]
    movss xmm1, [barY0]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+0]
    movss xmm1, [barY0]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+0]
    movss xmm1, [barY0]
    addss xmm1, [barH]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [barX0]
    movss xmm1, [barY0]
    addss xmm1, [barH]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    WINAPI glEnd
    mov  ecx, GL_BLEND
    WINAPI glDisable
.dmb_out:
    mov  rsp, rbp
    pop  rbp
    ret


draw_health:
    push r13                        ; M36 review: r13 is callee-saved
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 128

    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable
    mov  ecx, GL_QUADS
    WINAPI glBegin
    xor  r13d, r13d
.hp_loop:
    cmp  r13d, 10
    jge  .hp_done

    ; ---- cell rect in 0..1 HUD space
    mov  eax, r13d
    imul eax, 12
    add  eax, 440
    cvtsi2ss xmm0, eax
    mulss xmm0, [milli]
    movss [rsp+0], xmm0             ; x0
    addss xmm0, [hpCellW]
    movss [rsp+4], xmm0             ; x1

    ; ---- full when health covers this cell (two points each)
    mov  eax, r13d
    inc  eax
    add  eax, eax
    cmp  [pHealth], eax
    jl   .hp_empty
    movss xmm0, [hpFull]
    movss xmm1, [hpFull+4]
    movss xmm2, [hpFull+8]
    jmp  .hp_col
.hp_empty:
    movss xmm0, [hpEmpty]
    movss xmm1, [hpEmpty+4]
    movss xmm2, [hpEmpty+8]
.hp_col:
    movss xmm3, [one]
    WINAPI glColor4f
    movss xmm0, [rsp+0]
    movss xmm1, [hpY0]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+4]
    movss xmm1, [hpY0]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+4]
    movss xmm1, [hpY1]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+0]
    movss xmm1, [hpY1]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    inc  r13d
    jmp  .hp_loop
.hp_done:
    WINAPI glEnd
    ; ---- M56: leather tunic bar right under the health bar: 12 pips, steel
    ;      blue while worn and dark once spent. Not drawn at all without a
    ;      tunic, so every older screenshot stays exactly the same.
    mov  eax, [armorHp]
    test eax, eax
    jz   .hp_nobar
    mov  ecx, GL_QUADS
    WINAPI glBegin
    xor  r13d, r13d
.ar_loop:
    cmp  r13d, 12
    jge  .ar_done
    mov  eax, [armorHp]
    cmp  r13d, eax
    jl   .ar_full
    movss xmm0, [armorBg+0]
    movss xmm1, [armorBg+4]
    movss xmm2, [armorBg+8]
    jmp  .ar_col
.ar_full:
    movss xmm0, [armorFull+0]
    movss xmm1, [armorFull+4]
    movss xmm2, [armorFull+8]
.ar_col:
    movss xmm3, [one]
    WINAPI glColor4f
    mov  eax, r13d
    imul eax, 10
    add  eax, 440
    cvtsi2ss xmm0, eax
    mulss xmm0, [milli]
    movss [rsp+0], xmm0
    addss xmm0, [armorW]
    movss [rsp+4], xmm0
    movss xmm0, [rsp+0]
    movss xmm1, [armorY0]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+4]
    movss xmm1, [armorY0]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+4]
    movss xmm1, [armorY1]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+0]
    movss xmm1, [armorY1]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    inc  r13d
    jmp  .ar_loop
.ar_done:
    WINAPI glEnd
.hp_nobar:
    mov  ecx, GL_TEXTURE_2D
    WINAPI glEnable
    mov  rsp, rbp
    pop  rbp
    pop  r13
    ret

; ---------------------------------------------------------------------------
; hud_quad - one flat quad in HUD space. XMM0/1 = x0/y0, XMM2/3 = x1/y1,
;            RCX = pointer to three floats of colour.
; ---------------------------------------------------------------------------
%macro HUD_QUAD 6
    ; %1,%2 = x0,y0  %3,%4 = x1,y1  %5 = colour address  %6 = alpha
    movss xmm0, [%5]
    movss xmm1, [%5+4]
    movss xmm2, [%5+8]
    movss xmm3, [%6]
    WINAPI glColor4f
    movss xmm0, [%1]
    movss xmm1, [%2]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [%3]
    movss xmm1, [%2]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [%3]
    movss xmm1, [%4]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [%1]
    movss xmm1, [%4]
    xorps xmm2, xmm2
    WINAPI glVertex3f
%endmacro

; ---------------------------------------------------------------------------
; draw_pause - dim the frame and show two buttons: continue (green) and quit
;              (red). No text: there is no font in this renderer, so the
;              buttons are blocks and the menu is driven by clicking them.
; ---------------------------------------------------------------------------
draw_pause:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 128

    mov  ecx, GL_BLEND
    WINAPI glEnable
    mov  ecx, GL_SRC_ALPHA
    mov  edx, GL_ONE_MINUS_SRC_ALPHA
    WINAPI glBlendFunc
    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable
    mov  ecx, GL_QUADS
    WINAPI glBegin

    ; ---- full-frame dim
    xorps xmm0, xmm0
    movss [rsp+0], xmm0
    movss [rsp+4], xmm0
    movss xmm0, [one]
    movss [rsp+8], xmm0
    movss [rsp+12], xmm0
    movss xmm0, [pauseDim]
    movss [rsp+64], xmm0
    HUD_QUAD rsp+0, rsp+4, rsp+8, rsp+12, pauseBg, rsp+64

    ; ---- panel
    movss xmm0, [pausePanelX0]
    movss [rsp+0], xmm0
    movss xmm0, [pausePanelY0]
    movss [rsp+4], xmm0
    movss xmm0, [pausePanelX1]
    movss [rsp+8], xmm0
    movss xmm0, [pausePanelY1]
    movss [rsp+12], xmm0
    movss xmm0, [one]
    movss [rsp+64], xmm0
    HUD_QUAD rsp+0, rsp+4, rsp+8, rsp+12, pausePanel, rsp+64

    ; ---- continue button (green)
    movss xmm0, [pbtnX0]
    movss [rsp+0], xmm0
    movss xmm0, [pbtnGoY0]
    movss [rsp+4], xmm0
    movss xmm0, [pbtnX1]
    movss [rsp+8], xmm0
    movss xmm0, [pbtnGoY1]
    movss [rsp+12], xmm0
    HUD_QUAD rsp+0, rsp+4, rsp+8, rsp+12, btnGo, rsp+64

    ; ---- quit button (red)
    movss xmm0, [pbtnX0]
    movss [rsp+0], xmm0
    movss xmm0, [pbtnQuitY0]
    movss [rsp+4], xmm0
    movss xmm0, [pbtnX1]
    movss [rsp+8], xmm0
    movss xmm0, [pbtnQuitY1]
    movss [rsp+12], xmm0
    HUD_QUAD rsp+0, rsp+4, rsp+8, rsp+12, btnQuit, rsp+64

    WINAPI glEnd
    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable

    ; ---- labels. Three unlabelled colour blocks used to be a small codex.
    lea  rcx, [szPaused]
    movss xmm0, [half]
    movss xmm1, [pauseTitleY]
    movss xmm2, [pauseTitleCell]
    call text_center

    lea  rcx, [szResume]
    movss xmm0, [half]
    movss xmm1, [pauseGoYc]
    movss xmm2, [pauseBtnCell]
    call text_center

    lea  rcx, [szQuitTxt]
    movss xmm0, [half]
    movss xmm1, [pauseQuitYc]
    movss xmm2, [pauseBtnCell]
    call text_center

    mov  ecx, GL_TEXTURE_2D
    WINAPI glEnable
    mov  ecx, GL_BLEND
    WINAPI glDisable
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; handle_pause_click - left click inside a button: continue or leave
; ---------------------------------------------------------------------------
handle_pause_click:
    push rbx
    sub  rsp, 48
    xor  ebx, ebx
    mov  ecx, 0x01
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .pc_edge
    mov  ebx, 1
.pc_edge:
    cmp  ebx, [pauseClickPrev]
    je   .pc_out
    mov  [pauseClickPrev], ebx
    test ebx, ebx
    jz   .pc_out

    ; ---- cursor in HUD space
    lea  rcx, [pt]
    WINAPI GetCursorPos
    cvtsi2ss xmm0, dword [pt]
    mov  eax, [centerX]
    cvtsi2ss xmm1, eax
    subss xmm0, xmm1
    mov  eax, [vpW]
    cvtsi2ss xmm1, eax
    divss xmm0, xmm1
    addss xmm0, [half]
    movss [pauseMx], xmm0
    cvtsi2ss xmm0, dword [pt+4]
    mov  eax, [centerY]
    cvtsi2ss xmm1, eax
    subss xmm0, xmm1
    mov  eax, [vpH]
    cvtsi2ss xmm1, eax
    divss xmm0, xmm1
    movss xmm1, [half]
    subss xmm1, xmm0
    movss [pauseMy], xmm1

    ; ---- continue button?
    movss xmm0, [pauseMx]
    comiss xmm0, [pbtnX0]
    jb   .pc_try_quit
    comiss xmm0, [pbtnX1]
    jae  .pc_try_quit
    movss xmm0, [pauseMy]
    comiss xmm0, [pbtnGoY0]
    jb   .pc_try_quit
    comiss xmm0, [pbtnGoY1]
    jae  .pc_try_quit
    mov  dword [paused], 0
    jmp  .pc_out

.pc_try_quit:
    movss xmm0, [pauseMx]
    comiss xmm0, [pbtnX0]
    jb   .pc_out
    comiss xmm0, [pbtnX1]
    jae  .pc_out
    movss xmm0, [pauseMy]
    comiss xmm0, [pbtnQuitY0]
    jb   .pc_out
    comiss xmm0, [pbtnQuitY1]
    jae  .pc_out
    ; ---- quit through the normal close path so the world is saved (M36:
    ;      the old code only exited; the comment promised a save nobody did)
    call do_save
    mov  ecx, [runFail]
    WINAPI ExitProcess
.pc_out:
    add  rsp, 48
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; A baked-in 5x7 dot-matrix font covers ASCII 32..95 (space .. underscore):
; 64 glyphs, one byte per row, bit 0 = leftmost of the five columns, top row
; first. Low case is folded to upper case in char_draw, because five columns
; cannot hold a descender and every label the HUD shows is short enough to
; shout. tools/gen_font.py regenerates the table if it ever needs restyling.
;
; The renderer used to carry digits only: every interface that wanted to say
; something had to invent a colour marker instead of a word. Now menus, the
; debug overlay and the hotbar can be labelled, and number_draw is just a
; special case of the same path.
; ---------------------------------------------------------------------------
; glyph_draw - EAX = glyph index 0..63, XMM0 = x, XMM1 = y (bottom-left),
;              XMM2 = cell size. Draws the glyph as a batch of small quads.
;              Textures must be off. RBX is preserved: the callers are string
;              walkers that keep their cursor there, and the very first version
;              of this routine clobbered it, which quietly corrupted every
;              multi-digit number drawn after a single digit (number_draw kept
;              the digit in EBX and read back the last row of the glyph).
; ---------------------------------------------------------------------------
glyph_draw:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 176
    mov  [rsp+96], rbx
    mov  [rsp+104], r12
    mov  [rsp+112], r13
    mov  [rsp+120], r14

    and  eax, 63                    ; keep the table read in bounds
    mov  [rsp+128], eax
    movss [rsp+132], xmm0
    movss [rsp+136], xmm1
    movss [rsp+140], xmm2
    mulss xmm2, [hudAspect]         ; square cells in pixels, not in HUD units
    movss [rsp+144], xmm2

    mov  ecx, GL_QUADS
    WINAPI glBegin
    xor  r14d, r14d                 ; row
.gd_row:
    mov  eax, [rsp+128]
    imul eax, 7
    add  eax, r14d
    lea  rdx, [fontGlyphs]
    movzx ebx, byte [rdx + rax]
    xor  r13d, r13d                 ; column
.gd_col:
    mov  eax, ebx
    mov  ecx, r13d
    shr  eax, cl
    test eax, 1
    jz   .gd_next
    ; ---- one lit pixel: a small square
    movss xmm4, [rsp+144]           ; cell width in pixels-per-HUD-unit terms
    cvtsi2ss xmm0, r13d
    mulss xmm0, xmm4
    addss xmm0, [rsp+132]           ; x0
    movss [rsp+0], xmm0
    addss xmm0, xmm4
    movss [rsp+4], xmm0             ; x1
    movss xmm4, [rsp+140]           ; cell height stays as handed in
    mov  eax, 6
    sub  eax, r14d
    cvtsi2ss xmm0, eax
    mulss xmm0, xmm4
    addss xmm0, [rsp+136]           ; y0
    movss [rsp+8], xmm0
    addss xmm0, xmm4
    movss [rsp+12], xmm0            ; y1
    movss xmm0, [digitR]
    movss xmm1, [digitG]
    movss xmm2, [digitB]
    movss xmm3, [digitA]
    WINAPI glColor4f
    movss xmm0, [rsp+0]
    movss xmm1, [rsp+8]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+4]
    movss xmm1, [rsp+8]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+4]
    movss xmm1, [rsp+12]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+0]
    movss xmm1, [rsp+12]
    xorps xmm2, xmm2
    WINAPI glVertex3f
.gd_next:
    inc  r13d
    cmp  r13d, 5
    jl   .gd_col
    inc  r14d
    cmp  r14d, 7
    jl   .gd_row
    WINAPI glEnd

    mov  r14, [rsp+120]
    mov  r13, [rsp+112]
    mov  r12, [rsp+104]
    mov  rbx, [rsp+96]
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; digit_draw - EAX = 0..9, XMM0/1/2 = x/y/cell. Glyph 16 is '0'.
; ---------------------------------------------------------------------------
digit_draw:
    cmp  eax, 9
    jbe  .dd_ok
    xor  eax, eax
.dd_ok:
    add  eax, 16
    jmp  glyph_draw

; ---------------------------------------------------------------------------
; char_draw - EAX = ASCII code, XMM0/1/2 = x/y/cell. Clamps to the table:
;             control codes draw as space, lower case folds to upper, anything
;             past 'z' draws '?' so a stray byte is visible instead of silent.
; ---------------------------------------------------------------------------
char_draw:
    cmp  eax, 32
    jae  .cd_high
    mov  eax, 32
    jmp  .cd_index
.cd_high:
    cmp  eax, 96
    jb   .cd_index
    cmp  eax, 123
    jae  .cd_unknown
    sub  eax, 32                    ; 'a'..'z' -> 'A'..'Z'
    jmp  .cd_index
.cd_unknown:
    mov  eax, 63                    ; '?'
.cd_index:
    sub  eax, 32
    jmp  glyph_draw

; ---------------------------------------------------------------------------
; text_draw - RCX = NUL-terminated string, XMM0 = x, XMM1 = y, XMM2 = cell.
;             Returns the x just past the last glyph in XMM0, so "label N"
;             can be drawn by chaining two calls. Textures must be off.
; ---------------------------------------------------------------------------
text_draw:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 96
    mov  [rsp+0], rbx
    movss [rsp+8], xmm0             ; x cursor
    movss [rsp+12], xmm1            ; y
    movss [rsp+16], xmm2            ; cell
    mov  rbx, rcx
.td_loop:
    movzx eax, byte [rbx]
    test eax, eax
    jz   .td_done
    movss xmm0, [rsp+8]
    movss xmm1, [rsp+12]
    movss xmm2, [rsp+16]
    call char_draw
    ; ---- advance one glyph + one cell of gap (six cells per character),
    ;      with the same square-cell correction glyph_draw uses
    mov  eax, 6
    cvtsi2ss xmm0, eax
    mulss xmm0, [rsp+16]
    mulss xmm0, [hudAspect]
    addss xmm0, [rsp+8]
    movss [rsp+8], xmm0
    inc  rbx
    jmp  .td_loop
.td_done:
    movss xmm0, [rsp+8]
    mov  rbx, [rsp+0]
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; text_width - RCX = string, XMM0 = cell size. Returns the drawn width in
;              XMM0: six cells per character, less the trailing gap.
; ---------------------------------------------------------------------------
text_width:
    xor  eax, eax
.tw_count:
    cmp  byte [rcx+rax], 0
    je   .tw_counted
    inc  eax
    cmp  eax, 200                   ; a runaway pointer must not spin forever
    jb   .tw_count
.tw_counted:
    test eax, eax
    jz   .tw_empty
    imul eax, eax, 6
    dec  eax
    cvtsi2ss xmm0, eax
    mulss xmm0, xmm2
    mulss xmm0, [hudAspect]
    ret
.tw_empty:
    xorps xmm0, xmm0
    ret

; ---------------------------------------------------------------------------
; text_center - RCX = string, XMM0 = centre x, XMM1 = centre y, XMM2 = cell.
;               Used by the menus, where nothing anchors to a left margin.
; ---------------------------------------------------------------------------
text_center:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 64
    mov  [rsp+0], rcx
    movss [rsp+8], xmm0             ; centre x
    movss [rsp+12], xmm1            ; centre y
    movss [rsp+16], xmm2            ; cell
    mov  rcx, [rsp+0]
    call text_width
    movss [rsp+20], xmm0            ; width
    mulss xmm0, [half]
    movss xmm1, [rsp+8]
    subss xmm1, xmm0
    movss [rsp+24], xmm1            ; x = cx - width/2
    movss xmm0, [rsp+16]
    mulss xmm0, [half]
    mulss xmm0, [sevenF]            ; half a seven-cell glyph block
    movss xmm1, [rsp+12]
    subss xmm1, xmm0
    movss [rsp+28], xmm1            ; y = cy - 3.5 cells
    mov  rcx, [rsp+0]
    movss xmm0, [rsp+24]
    movss xmm1, [rsp+28]
    movss xmm2, [rsp+16]
    call text_draw
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; number_draw - EAX = value (0..9999), XMM0 = x, XMM1 = y, XMM2 = cell size
;               Draws the decimal digits left to right.
; ---------------------------------------------------------------------------
number_draw:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 160
    mov  [rsp+96], r12
    mov  [rsp+104], r13
    mov  [rsp+136], rbx             ; M36 review: digit_draw/number_draw use rbx as divisor

    cmp  eax, 0
    jge  .nd_ok
    xor  eax, eax                   ; no negatives: every number shown is a
.nd_ok:                             ; coordinate, a count or a health value
    mov  [rsp+112], eax
    movss [rsp+116], xmm0
    movss [rsp+120], xmm1
    movss [rsp+124], xmm2

    ; ---- how many digits, and the leading divisor.
    ;      This used to multiply the divisor until the value was smaller, then
    ;      divide it back one time per digit *including* the first, which left
    ;      the divisor one power of ten short: 255 drew "05" and 1264 drew "0".
    ;      Count first, divide once.
    mov  r13d, 10                   ; first power of ten above a one-digit value
    mov  r12d, 1                    ; digit count
.nd_count:
    mov  eax, [rsp+112]
    cmp  eax, r13d
    jl   .nd_go
    mov  eax, r13d
    imul eax, 10
    mov  r13d, eax
    inc  r12d
    cmp  r12d, 4                    ; the interface never shows five digits
    jl   .nd_count
.nd_go:
    mov  eax, r13d
    xor  edx, edx
    mov  ebx, 10
    div  ebx
    mov  r13d, eax                  ; largest power of ten <= value

.nd_emit:
    mov  eax, [rsp+112]
    xor  edx, edx
    div  r13d                       ; eax = this digit
    ; ---- the digit lives in memory, not in EBX: glyph_draw owns RBX now and
    ;      the old version read the glyph's last row back as the digit, which
    ;      corrupted every digit after the first one of a multi-digit number.
    mov  [rsp+128], eax
    movss xmm0, [rsp+116]
    movss xmm1, [rsp+120]
    movss xmm2, [rsp+124]
    call digit_draw
    ; ---- advance one glyph + one cell of gap, then drop the digit.
    ;      The square-cell correction has to be applied here too, or every
    ;      digit after the first drifts right by 1/aspect (1.86 at 1264x681):
    ;      "25" came out with a gap the width of another character.
    movss xmm4, [rsp+124]
    mov  eax, 6
    cvtsi2ss xmm0, eax
    mulss xmm0, xmm4
    mulss xmm0, [hudAspect]
    addss xmm0, [rsp+116]
    movss [rsp+116], xmm0
    mov  eax, [rsp+128]
    imul eax, r13d
    mov  edx, [rsp+112]
    sub  edx, eax
    mov  [rsp+112], edx
    cmp  r13d, 1
    jle  .nd_done
    xor  edx, edx
    mov  eax, r13d
    mov  ecx, 10
    div  ecx
    mov  r13d, eax
    jmp  .nd_emit
.nd_done:
    mov  r13, [rsp+104]
    mov  r12, [rsp+96]
    mov  rbx, [rsp+136]
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; number_draw_right - EAX = value, XMM0 = right edge x, XMM1 = y, XMM2 = cell.
;                     Right-aligned, for stock counts in the corner of a slot.
; ---------------------------------------------------------------------------
number_draw_right:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 64
    mov  [rsp+0], eax
    movss [rsp+4], xmm0
    movss [rsp+8], xmm1
    movss [rsp+12], xmm2
    mov  ecx, 1
    mov  edx, 10
.nr_count:
    cmp  eax, edx
    jl   .nr_have
    inc  ecx
    imul edx, edx, 10
    cmp  ecx, 4
    jl   .nr_count
.nr_have:
    imul ecx, ecx, 6
    dec  ecx
    cvtsi2ss xmm0, ecx
    mulss xmm0, [rsp+12]
    mulss xmm0, [hudAspect]
    movss xmm1, [rsp+4]
    subss xmm1, xmm0
    movaps xmm0, xmm1
    movss xmm1, [rsp+8]
    movss xmm2, [rsp+12]
    mov  eax, [rsp+0]
    call number_draw
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; draw_debug - F3 overlay: one labelled row per value (the labels are what
;              retired the colour markers M19 needed).
; ---------------------------------------------------------------------------
draw_debug:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 128
    mov  [rsp+96], r12

    cmp  dword [debugOn], 0
    je   .dbg_done

    mov  ecx, GL_BLEND
    WINAPI glEnable
    mov  ecx, GL_SRC_ALPHA
    mov  edx, GL_ONE_MINUS_SRC_ALPHA
    WINAPI glBlendFunc
    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable

    ; ---- one labelled row per value. These rows used to be "colour marker +
    ;      number", which made reading the overlay a memory exercise; the font
    ;      is what retired the markers.
    movss xmm0, [pX]
    cvttss2si eax, xmm0
    lea  rcx, [szDbgX]
    movss xmm0, [dbgRow1]
    movss xmm1, [dbgCell]
    call dbg_row

    movss xmm0, [pY]
    cvttss2si eax, xmm0
    lea  rcx, [szDbgY]
    movss xmm0, [dbgRow2]
    movss xmm1, [dbgCell]
    call dbg_row

    movss xmm0, [pZ]
    cvttss2si eax, xmm0
    lea  rcx, [szDbgZ]
    movss xmm0, [dbgRow3]
    movss xmm1, [dbgCell]
    call dbg_row

    mov  eax, [pHealth]
    lea  rcx, [szDbgHp]
    movss xmm0, [dbgRow4]
    movss xmm1, [dbgCell]
    call dbg_row

    mov  eax, [drawnChunks]
    lea  rcx, [szDbgChk]
    movss xmm0, [dbgRow5]
    movss xmm1, [dbgCell]
    call dbg_row

    ; ---- connection mode as a word: "am I the server?" used to be a question
    ;      you answered by reading the source.
    lea  rcx, [szDbgNet]
    movss xmm0, [dbgX]
    movss xmm1, [dbgRow6]
    movss xmm2, [dbgCell]
    call text_draw

    cmp  dword [netStarted], 0
    je   .dbg_mode_off
    cmp  dword [netIsServer], 0
    je   .dbg_mode_cli
    lea  rcx, [szModeServer]
    jmp  .dbg_mode_draw
.dbg_mode_cli:
    lea  rcx, [szModeClient]
    jmp  .dbg_mode_draw
.dbg_mode_off:
    lea  rcx, [szModeOffline]
.dbg_mode_draw:
    movss xmm1, [dbgRow6]
    movss xmm2, [dbgCell]
    call text_draw

    mov  ecx, GL_TEXTURE_2D
    WINAPI glEnable
    mov  ecx, GL_BLEND
    WINAPI glDisable

.dbg_done:
    mov  r12, [rsp+96]
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; dbg_row - RCX = label, EAX = value, XMM0 = y, XMM1 = cell size.
;           Draws "<label> <value>" starting at dbgX on that row.
; ---------------------------------------------------------------------------
dbg_row:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 64
    mov  [rsp+0], eax
    mov  [rsp+8], rcx
    movss [rsp+16], xmm0
    movss [rsp+20], xmm1

    mov  rcx, [rsp+8]
    movss xmm0, [dbgX]
    movss xmm1, [rsp+16]
    movss xmm2, [rsp+20]
    call text_draw

    mov  eax, [rsp+0]
    movss xmm1, [rsp+16]
    movss xmm2, [rsp+20]
    call number_draw

    mov  rsp, rbp
    pop  rbp
    ret

draw_hotbar:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 192
    mov  [rsp+128], r12
    mov  [rsp+136], r13
    mov  [rsp+144], r14

    ; ---- pass 1: slot plates, flat colour, brighter for the selected slot
    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable
    mov  ecx, GL_QUADS
    WINAPI glBegin
    xor  r13d, r13d
.hb_plate:
    mov  eax, r13d
    imul eax, 60
    add  eax, 322
    cvtsi2ss xmm0, eax
    mulss xmm0, [milli]
    movss [rsp+0], xmm0             ; x0
    addss xmm0, [slotW]
    movss [rsp+4], xmm0             ; x1
    movss xmm0, [slotBg]
    ; ---- highlight the slot whose block is the one that will actually be
    ;      placed. Keying off selSlot lied whenever the selected block was not
    ;      in the hotbar (picking dirt from the inventory lit the stone slot).
    lea  rdx, [hotbar]
    mov  eax, [rdx + r13*4]
    cmp  eax, [selBlock]
    jne  .hb_plate_col
    movss xmm0, [slotBgSel]
.hb_plate_col:
    movss xmm1, xmm0
    movss xmm2, xmm0
    movss xmm3, [white]
    WINAPI glColor4f
    movss xmm0, [rsp+0]
    movss xmm1, [slotY0]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+4]
    movss xmm1, [slotY0]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+4]
    movss xmm1, [slotY1]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+0]
    movss xmm1, [slotY1]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    inc  r13d
    cmp  r13d, 6
    jl   .hb_plate
    WINAPI glEnd

    ; ---- pass 2: the block's own atlas texture (top face) as the icon.
    ;      No per-slot colour is involved any more, so the old "slot 1 black /
    ;      slot 2 without red" problem cannot come back through this path.
    mov  ecx, GL_TEXTURE_2D
    WINAPI glEnable
    movss xmm0, [white]
    movss xmm1, [white]
    movss xmm2, [white]
    movss xmm3, [white]
    WINAPI glColor4f
    mov  ecx, GL_QUADS
    WINAPI glBegin
    xor  r13d, r13d
.hb_icon:
    ; ---- an empty slot has nothing to show
    lea  rdx, [hotbar]
    mov  eax, [rdx + r13*4]
    test eax, eax
    jz   .hb_icon_next
    ; ---- slot rect, inset by slotPad on every side
    mov  eax, r13d
    imul eax, 60
    add  eax, 322
    cvtsi2ss xmm0, eax
    mulss xmm0, [milli]
    addss xmm0, [slotPad]
    movss [rsp+0], xmm0             ; x0
    mov  eax, r13d
    imul eax, 60
    add  eax, 322
    cvtsi2ss xmm0, eax
    mulss xmm0, [milli]
    addss xmm0, [slotW]
    subss xmm0, [slotPad]
    movss [rsp+4], xmm0             ; x1
    movss xmm0, [slotY0]
    addss xmm0, [slotPad]
    movss [rsp+8], xmm0             ; y0
    movss xmm0, [slotY1]
    subss xmm0, [slotPad]
    movss [rsp+12], xmm0            ; y1

    ; ---- tile = tileIndex[block * 16 + 0] (top face); atlas is 8 x 8 cells
    lea  rdx, [hotbar]
    mov  eax, [rdx + r13*4]
    shl  eax, 4
    lea  rdx, [tileIndex]
    movzx eax, byte [rdx + rax]
    mov  [rsp+16], eax
    and  eax, 7
    cvtsi2ss xmm4, eax
    mulss xmm4, [quarter]
    movss [rsp+24], xmm4            ; u0
    mov  eax, [rsp+16]
    shr  eax, 3
    and  eax, 7
    cvtsi2ss xmm5, eax
    mulss xmm5, [quarter]
    movss [rsp+28], xmm5            ; v0
    addss xmm4, [quarter]
    movss [rsp+32], xmm4            ; u1
    addss xmm5, [quarter]
    movss [rsp+36], xmm5            ; v1

    ; top-left
    movss xmm0, [rsp+24]
    movss xmm1, [rsp+28]
    WINAPI glTexCoord2f
    movss xmm0, [rsp+0]
    movss xmm1, [rsp+12]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    ; top-right
    movss xmm0, [rsp+32]
    movss xmm1, [rsp+28]
    WINAPI glTexCoord2f
    movss xmm0, [rsp+4]
    movss xmm1, [rsp+12]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    ; bottom-right
    movss xmm0, [rsp+32]
    movss xmm1, [rsp+36]
    WINAPI glTexCoord2f
    movss xmm0, [rsp+4]
    movss xmm1, [rsp+8]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    ; bottom-left
    movss xmm0, [rsp+24]
    movss xmm1, [rsp+36]
    WINAPI glTexCoord2f
    movss xmm0, [rsp+0]
    movss xmm1, [rsp+8]
    xorps xmm2, xmm2
    WINAPI glVertex3f

.hb_icon_next:
    inc  r13d
    cmp  r13d, 6
    jl   .hb_icon
    WINAPI glEnd

    ; ---- the name of the block that would be placed, over the bar
    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable
    mov  eax, [selBlock]
    test eax, eax                   ; M58: empty hand -> no label (not "AIR")
    jz   .hb_name_done
    cmp  eax, 23                    ; M105: table bound: air .. wool (23)
    jbe  .hb_name_ok
    xor  eax, eax
    jmp  .hb_name_done
.hb_name_ok:
    lea  rdx, [blockNames]
    mov  r12, [rdx + rax*8]
    mov  rcx, r12
    movss xmm0, [half]
    movss xmm1, [hotNameY]
    movss xmm2, [hotNameCell]
    call text_center
.hb_name_done:
    mov  ecx, GL_TEXTURE_2D
    WINAPI glEnable

    ; ---- stock count in the corner of every slot that holds something
    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable
    xor  r13d, r13d
.hb_count:
    cmp  r13d, 6
    jge  .hb_count_done
    lea  rdx, [hotbarCount]
    mov  eax, [rdx + r13*4]
    test eax, eax
    jz   .hb_count_next
    mov  eax, r13d
    imul eax, 60
    add  eax, 322
    cvtsi2ss xmm0, eax
    mulss xmm0, [milli]
    addss xmm0, [slotW]
    subss xmm0, [countPad]          ; right edge of the slot
    movss xmm1, [slotY0]
    addss xmm1, [countPad]
    movss xmm2, [countCell]
    lea  rdx, [hotbarCount]
    mov  eax, [rdx + r13*4]
    call number_draw_right
.hb_count_next:
    inc  r13d
    jmp  .hb_count
.hb_count_done:
    mov  ecx, GL_TEXTURE_2D
    WINAPI glEnable

    mov  r14, [rsp+144]
    mov  r13, [rsp+136]
    mov  r12, [rsp+128]
    mov  rsp, rbp
    pop  rbp
    ret

draw_crosshair:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 64
    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable
    movss xmm0, [white]
    movss xmm1, [white]
    movss xmm2, [white]
    movss xmm3, [white]
    WINAPI glColor4f
    mov  ecx, GL_QUADS
    WINAPI glBegin
    movss xmm0, [chX0]
    movss xmm1, [chYH0]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [chX1]
    movss xmm1, [chYH0]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [chX1]
    movss xmm1, [chYH1]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [chX0]
    movss xmm1, [chYH1]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [chYH0]
    movss xmm1, [chX0]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [chYH1]
    movss xmm1, [chX0]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [chYH1]
    movss xmm1, [chX1]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [chYH0]
    movss xmm1, [chX1]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    WINAPI glEnd
    mov  ecx, GL_TEXTURE_2D
    WINAPI glEnable
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; handle_inventory - E opens or closes the block panel. While it is open the
;                    cursor is left alone, the cell under it is highlighted, and
;                    a left click picks that block into the hotbar and closes
;                    the panel. World interaction is switched off by the caller.
; ---------------------------------------------------------------------------
handle_inventory:
    push rbx
    push r12
    push r13
    sub  rsp, 48

    ; ---- E, edge detected
    xor  ebx, ebx
    mov  ecx, 0x45
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .iv_e0
    mov  ebx, 1
.iv_e0:
    cmp  ebx, [invPrev]
    je   .iv_after_e
    mov  [invPrev], ebx
    test ebx, ebx
    jz   .iv_after_e
    mov  eax, [invOpen]
    xor  eax, 1
    mov  [invOpen], eax
    mov  dword [invHit], -1
    test eax, eax
    jnz  .iv_after_e
    ; ---- the click that closed the panel must not also dig: park both mouse
    ;      buttons as "already down" for one frame so handle_hotbar's edge
    ;      detection sees no fresh press
    mov  dword [mousePrev], 3
.iv_after_e:
    cmp  dword [invOpen], 0
    je   .iv_out

    ; ---- cursor into HUD space (0..1, y up)
    lea  rcx, [pt]
    WINAPI GetCursorPos
    cvtsi2ss xmm0, dword [pt]
    mov  eax, [centerX]
    cvtsi2ss xmm1, eax
    subss xmm0, xmm1
    mov  eax, [vpW]
    cvtsi2ss xmm1, eax
    divss xmm0, xmm1
    addss xmm0, [half]
    movss [invMx], xmm0
    cvtsi2ss xmm0, dword [pt+4]
    mov  eax, [centerY]
    cvtsi2ss xmm1, eax
    subss xmm0, xmm1
    mov  eax, [vpH]
    cvtsi2ss xmm1, eax
    divss xmm0, xmm1
    movss xmm1, [half]
    subss xmm1, xmm0
    movss [invMy], xmm1

    ; ---- which cell is under the cursor
    mov  dword [invHit], -1
    xor  r12d, r12d
.iv_hit:
    cmp  r12d, INVGRID
    jge  .iv_hit_btn
    mov  eax, r12d
    and  eax, 3
    cvtsi2ss xmm4, eax
    mulss xmm4, [invStep]
    addss xmm4, [invGx0]            ; x0
    movss xmm5, xmm4
    addss xmm5, [invCell]           ; x1
    mov  eax, r12d
    shr  eax, 2
    cvtsi2ss xmm6, eax
    mulss xmm6, [invStepY]
    movss xmm7, [invGyTop]
    subss xmm7, xmm6                ; y1
    movss [rsp+0], xmm7
    subss xmm7, [invCell]           ; y0
    movss [rsp+4], xmm7
    movss xmm0, [invMx]
    comiss xmm0, xmm4
    jb   .iv_hit_next
    comiss xmm0, xmm5
    jae  .iv_hit_next
    movss xmm0, [invMy]
    comiss xmm0, [rsp+4]
    jb   .iv_hit_next
    comiss xmm0, [rsp+0]
    jae  .iv_hit_next
    mov  [invHit], r12d
    jmp  .iv_click
.iv_hit_next:
    inc  r12d
    cmp  r12d, INVGRID+NRECIPE
    jl   .iv_hit
    jmp  .iv_click
.iv_hit_btn:
    ; ---- M38/M53: buttons are a 3-wide grid, three rows deep (9 recipes)
    mov  eax, r12d
    sub  eax, INVGRID
    xor  edx, edx
    mov  ecx, BTNCOLS
    div  ecx                        ; eax = row, edx = column
    mov  [rsp+8], eax               ; row
    mov  [rsp+12], edx              ; column
    cvtsi2ss xmm4, edx
    mulss xmm4, [btnStep]
    addss xmm4, [btnX0]             ; x0
    movss xmm5, xmm4
    addss xmm5, [btnW]              ; x1
    cvtsi2ss xmm6, eax
    mulss xmm6, [btnRowDrop]
    movss xmm7, [btnY1]
    subss xmm7, xmm6
    movss [rsp+0], xmm7             ; y1
    movss xmm7, [btnY0]
    subss xmm7, xmm6
    movss [rsp+4], xmm7             ; y0
    movss xmm0, [invMx]
    comiss xmm0, xmm4
    jb   .iv_hit_next
    comiss xmm0, xmm5
    jae  .iv_hit_next
    movss xmm0, [invMy]
    comiss xmm0, [rsp+4]
    jb   .iv_hit_next
    comiss xmm0, [rsp+0]
    jae  .iv_hit_next
    mov  [invHit], r12d
    jmp  .iv_click

.iv_click:
    ; ---- left click, edge detected: take the highlighted block
    xor  ebx, ebx
    mov  ecx, 0x01
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .iv_c0
    mov  ebx, 1
.iv_c0:
    cmp  ebx, [invPrevClick]
    je   .iv_out
    mov  [invPrevClick], ebx
    test ebx, ebx
    jz   .iv_out
    mov  eax, [invHit]
    cmp  eax, 0
    jl   .iv_out
    cmp  eax, INVGRID
    jge  .iv_craft
    cmp  eax, INVCELLS              ; M53: cells past the block list are empty
    jge  .iv_out
    lea  rdx, [invItems]
    mov  ecx, [rdx + rax*4]
    call hotbar_count_of            ; ecx survives: the helper only uses edx/eax
    test eax, eax
    jz   .iv_out                    ; do not carry it: nothing to select
    call set_sel_block
    mov  dword [invOpen], 0
    mov  dword [mousePrev], 3       ; the closing click is not a dig
    jmp  .iv_out
.iv_craft:
    sub  eax, INVGRID
    mov  ecx, eax
    call recipe_take                ; consumes the input, adds the output
    mov  dword [invOpen], 0
    mov  dword [mousePrev], 3
.iv_out:
    add  rsp, 48
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; draw_block_icon - one block's top-face atlas tile into the rect held in
;                   icoX0/icoY0..icoX1/icoY1 (HUD space). Textures must be on.
; ---------------------------------------------------------------------------
draw_block_icon:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 96
    mov  eax, [icoBlock]
    shl  eax, 4
    lea  rdx, [tileIndex]
    movzx eax, byte [rdx + rax]
    mov  [rsp+0], eax
    and  eax, 7
    cvtsi2ss xmm4, eax
    mulss xmm4, [quarter]
    movss [rsp+4], xmm4             ; u0
    mov  eax, [rsp+0]
    shr  eax, 3
    and  eax, 7
    cvtsi2ss xmm5, eax
    mulss xmm5, [quarter]
    movss [rsp+8], xmm5             ; v0
    addss xmm4, [quarter]
    movss [rsp+12], xmm4            ; u1
    addss xmm5, [quarter]
    movss [rsp+16], xmm5            ; v1
    mov  ecx, GL_QUADS
    WINAPI glBegin
    movss xmm0, [rsp+4]
    movss xmm1, [rsp+8]
    WINAPI glTexCoord2f
    movss xmm0, [icoX0]
    movss xmm1, [icoY1]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+12]
    movss xmm1, [rsp+8]
    WINAPI glTexCoord2f
    movss xmm0, [icoX1]
    movss xmm1, [icoY1]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+12]
    movss xmm1, [rsp+16]
    WINAPI glTexCoord2f
    movss xmm0, [icoX1]
    movss xmm1, [icoY0]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+4]
    movss xmm1, [rsp+16]
    WINAPI glTexCoord2f
    movss xmm0, [icoX0]
    movss xmm1, [icoY0]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    WINAPI glEnd
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; draw_inventory - dim the frame, draw the panel, a 4 x 3 grid of every block
;                  (highlighted where the cursor is), each with its atlas icon.
; ---------------------------------------------------------------------------
draw_inventory:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 160
    mov  [rsp+96], r12
    mov  [rsp+104], r13

    mov  ecx, GL_BLEND
    WINAPI glEnable
    mov  ecx, GL_SRC_ALPHA
    mov  edx, GL_ONE_MINUS_SRC_ALPHA
    WINAPI glBlendFunc
    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable

    ; ---- dim the frame
    xorps xmm0, xmm0
    xorps xmm1, xmm1
    xorps xmm2, xmm2
    movss xmm3, [invDim]
    WINAPI glColor4f
    mov  ecx, GL_QUADS
    WINAPI glBegin
    xorps xmm0, xmm0
    xorps xmm1, xmm1
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [one]
    xorps xmm1, xmm1
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [one]
    movss xmm1, [one]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    xorps xmm0, xmm0
    movss xmm1, [one]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    WINAPI glEnd

    ; ---- panel plate
    movss xmm0, [invPanel]
    movss xmm1, xmm0
    movss xmm2, xmm0
    movss xmm3, [one]
    WINAPI glColor4f
    mov  ecx, GL_QUADS
    WINAPI glBegin
    movss xmm0, [invPanelX0]
    movss xmm1, [invPanelY0]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [invPanelX1]
    movss xmm1, [invPanelY0]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [invPanelX1]
    movss xmm1, [invPanelY1]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [invPanelX0]
    movss xmm1, [invPanelY1]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    WINAPI glEnd

    ; ---- cell plates, brighter where the cursor is
    mov  ecx, GL_QUADS
    WINAPI glBegin
    xor  r13d, r13d
.di_cell:
    mov  eax, r13d
    and  eax, 3
    cvtsi2ss xmm4, eax
    mulss xmm4, [invStep]
    addss xmm4, [invGx0]
    movss [rsp+0], xmm4             ; x0
    addss xmm4, [invCell]
    movss [rsp+4], xmm4             ; x1
    mov  eax, r13d
    shr  eax, 2
    cvtsi2ss xmm6, eax
    mulss xmm6, [invStepY]
    movss xmm7, [invGyTop]
    subss xmm7, xmm6
    movss [rsp+8], xmm7             ; y1
    subss xmm7, [invCell]
    movss [rsp+12], xmm7            ; y0
    ; ---- blocks you do not carry get a dark plate: the panel is a list of
    ;      what you own, not a shop. M53: the grid is 4x4 (16 cells) while only
    ;      13 blocks are listed, so the last three cells are always empty.
    cmp  r13d, INVCELLS
    jge  .di_col_empty
    lea  rdx, [invItems]
    mov  ecx, [rdx + r13*4]
    call hotbar_count_of
    test eax, eax
    jnz  .di_col_stocked
.di_col_empty:
    movss xmm0, [cellBgEmpty]
    jmp  .di_col
.di_col_stocked:
    movss xmm0, [cellBg]
    mov  eax, [invHit]
    cmp  eax, r13d
    jne  .di_col
    movss xmm0, [cellBgHi]
.di_col:
    movss xmm1, xmm0
    movss xmm2, xmm0
    movss xmm3, [one]
    WINAPI glColor4f
    movss xmm0, [rsp+0]
    movss xmm1, [rsp+12]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+4]
    movss xmm1, [rsp+12]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+4]
    movss xmm1, [rsp+8]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+0]
    movss xmm1, [rsp+8]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    inc  r13d
    cmp  r13d, INVGRID
    jl   .di_cell
    WINAPI glEnd

    ; ---- recipe button plates
    mov  ecx, GL_QUADS
    WINAPI glBegin
    xor  r13d, r13d
.di_btn:
    ; ---- M38: 3 x 2 recipe grid
    mov  eax, r13d
    xor  edx, edx
    mov  ecx, BTNCOLS
    div  ecx
    cvtsi2ss xmm4, edx
    mulss xmm4, [btnStep]
    addss xmm4, [btnX0]
    movss [rsp+0], xmm4             ; x0
    addss xmm4, [btnW]
    movss [rsp+4], xmm4             ; x1
    cvtsi2ss xmm6, eax
    mulss xmm6, [btnRowDrop]
    movss xmm7, [btnY1]
    subss xmm7, xmm6
    movss [rsp+8], xmm7
    movss xmm7, [btnY0]
    subss xmm7, xmm6
    movss [rsp+12], xmm7
    movss xmm0, [btnBg]
    mov  eax, [invHit]
    sub  eax, INVGRID
    cmp  eax, r13d
    jne  .di_btn_col
    movss xmm0, [cellBgHi]
.di_btn_col:
    movss xmm1, xmm0
    movss xmm2, xmm0
    movss xmm3, [one]
    WINAPI glColor4f
    movss xmm0, [rsp+0]
    movss xmm1, [rsp+12]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+4]
    movss xmm1, [rsp+12]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+4]
    movss xmm1, [rsp+8]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+0]
    movss xmm1, [rsp+8]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    inc  r13d
    cmp  r13d, NRECIPE
    jl   .di_btn
    WINAPI glEnd

    ; ---- icons
    mov  ecx, GL_TEXTURE_2D
    WINAPI glEnable
    movss xmm0, [one]
    movss xmm1, [one]
    movss xmm2, [one]
    movss xmm3, [one]
    WINAPI glColor4f
    xor  r13d, r13d
.di_icon:
    ; ---- no stock means no icon: dimming the plate alone was invisible
    ;      underneath the icon it was dimming
    lea  rdx, [invItems]
    mov  ecx, [rdx + r13*4]
    call hotbar_count_of
    test eax, eax
    jz   .di_icon_next
    mov  eax, r13d
    and  eax, 3
    cvtsi2ss xmm4, eax
    mulss xmm4, [invStep]
    addss xmm4, [invGx0]
    addss xmm4, [slotPad]
    movss [icoX0], xmm4
    movss xmm5, xmm4
    addss xmm5, [invCell]
    subss xmm5, [slotPad]
    subss xmm5, [slotPad]
    movss [icoX1], xmm5
    mov  eax, r13d
    shr  eax, 2
    cvtsi2ss xmm6, eax
    mulss xmm6, [invStepY]
    movss xmm7, [invGyTop]
    subss xmm7, xmm6
    subss xmm7, [slotPad]
    movss [icoY1], xmm7
    subss xmm7, [invCell]
    addss xmm7, [slotPad]
    addss xmm7, [slotPad]
    movss [icoY0], xmm7
    lea  rdx, [invItems]
    mov  eax, [rdx + r13*4]
    mov  [icoBlock], eax
    call draw_block_icon
.di_icon_next:
    inc  r13d
    cmp  r13d, INVCELLS
    jl   .di_icon

    ; ---- stock counts on every cell, plus the panel's own labels
    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable
    xor  r13d, r13d
.di_count:
    cmp  r13d, INVCELLS
    jge  .di_count_done
    lea  rdx, [invItems]
    mov  ecx, [rdx + r13*4]
    call hotbar_count_of
    test eax, eax
    jz   .di_count_next
    mov  [rsp+32], eax
    mov  eax, r13d
    and  eax, 3
    cvtsi2ss xmm0, eax
    mulss xmm0, [invStep]
    addss xmm0, [invGx0]
    addss xmm0, [invCell]
    subss xmm0, [countPad]
    mov  eax, r13d
    shr  eax, 2
    cvtsi2ss xmm1, eax
    mulss xmm1, [invStepY]
    movss xmm2, [invGyTop]
    subss xmm2, xmm1
    subss xmm2, [invCell]
    addss xmm2, [countPad]
    movaps xmm1, xmm2
    movss xmm2, [countCell]
    mov  eax, [rsp+32]
    call number_draw_right
.di_count_next:
    inc  r13d
    jmp  .di_count
.di_count_done:

    ; ---- title, and the name of whatever the cursor is over
    lea  rcx, [invTitle]
    movss xmm0, [half]
    movss xmm1, [invTitleY]
    movss xmm2, [invTitleCell]
    call text_center

    mov  eax, [invHit]
    cmp  eax, 0
    jl   .di_foot_skip
    cmp  eax, INVCELLS
    jge  .di_foot_skip
    ; ---- M52 review follow-up: an empty grid cell has no name. Every cell maps
    ;      to a fixed invItems entry, so without this check hovering an empty
    ;      cell named the block that *would* sort there (or "AIR" when the index
    ;      was past the list). Only name a block that is actually carried.
    lea  rdx, [invItems]
    mov  r8d, [rdx + rax*4]
    xor  ecx, ecx
    lea  r9, [hotbar]
    lea  r10, [hotbarCount]
.di_foot_chk:
    cmp  ecx, 6
    jge  .di_foot_skip
    cmp  [r9 + rcx*4], r8d
    jne  .di_foot_next
    cmp  dword [r10 + rcx*4], 0
    jg   .di_foot_name
.di_foot_next:
    inc  ecx
    jmp  .di_foot_chk
.di_foot_name:
    mov  eax, r8d
    cmp  eax, 23                    ; M105: real blocks 0..15 and wool 23
    ja   .di_foot_skip
    cmp  eax, 16
    jb   .di_foot_show
    cmp  eax, B_WOOL
    jne  .di_foot_skip
.di_foot_show:
    lea  rdx, [blockNames]
    mov  rcx, [rdx + rax*8]
    movss xmm0, [half]
    movss xmm1, [invFootY]
    movss xmm2, [invFootCell]
    call text_center
.di_foot_skip:
    mov  ecx, GL_TEXTURE_2D
    WINAPI glEnable

    ; ---- recipe button icons (the crafted result)
    xor  r13d, r13d
.di_btn_ico:
    mov  eax, r13d
    xor  edx, edx
    mov  ecx, BTNCOLS
    div  ecx
    cvtsi2ss xmm4, edx
    mulss xmm4, [btnStep]
    addss xmm4, [btnX0]
    addss xmm4, [btnPadX]
    movss [icoX0], xmm4
    addss xmm4, [btnSize]
    movss [icoX1], xmm4
    cvtsi2ss xmm6, eax
    mulss xmm6, [btnRowDrop]
    movss xmm7, [btnY0]
    subss xmm7, xmm6
    addss xmm7, [btnPadY]
    movss [icoY0], xmm7
    movss xmm7, [btnY1]
    subss xmm7, xmm6
    subss xmm7, [btnPadY]
    movss [icoY1], xmm7
    lea  rdx, [recipeOut]
    mov  eax, [rdx + r13*4]
    mov  [icoBlock], eax
    call draw_block_icon
    inc  r13d
    cmp  r13d, NRECIPE
    jl   .di_btn_ico

    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable
    mov  ecx, GL_BLEND
    WINAPI glDisable
    mov  r13, [rsp+104]
    mov  r12, [rsp+96]
    mov  rsp, rbp
    pop  rbp
    ret

; ============================================================================
; Chat. One input line, a four-line scrollback and a tiny command parser. The
; font made this possible (M21); the point is that the game can now tell you
; what it is doing, and a command can poke at it without a debugger.
; ============================================================================

; ---------------------------------------------------------------------------
; arg_scan_start - RAX = pointer into GetCommandLineA() just past argv[0].
;   Every scan must start here: the program path is part of the command line
;   and a path like build\mc.exe or C:\games\text\mc.exe used to match words
;   (M46 found "build", M48 routes the other scans through this helper too).
; ---------------------------------------------------------------------------
arg_scan_start:
    sub  rsp, 40
    WINAPI GetCommandLineA
    mov  rdi, rax
    cmp  byte [rdi], '"'
    jne  .as_path
    inc  rdi
.as_q:
    cmp  byte [rdi], 0
    je   .as_out
    cmp  byte [rdi], '"'
    je   .as_after
    inc  rdi
    jmp  .as_q
.as_after:
    inc  rdi
    jmp  .as_out
.as_path:
    cmp  byte [rdi], 0
    je   .as_out
    cmp  byte [rdi], ' '
    je   .as_sp
    cmp  byte [rdi], 9
    je   .as_sp
    inc  rdi
    jmp  .as_path
.as_sp:
    inc  rdi
.as_out:
    mov  rax, rdi
    add  rsp, 40
    ret


; ---------------------------------------------------------------------------
; cmd_has - RCX = NUL-terminated word, EAX = 1 when the command line contains
;           it as a WHOLE argument; on a hit R8 points just past the matched
;           word (the connect handler reads the IP address after "connect").
;           M85: the match is word-bounded - a token must start the argument
;           string or follow a space/tab, and the needle must end the token
;           (NUL/space/tab).  The old substring scan made "craft" match
;           "craftcmd"/"craftx", "rain" match "rainedge"/"xrain" and "snow"
;           match "snowedge"; every existing photo argument is space-separated,
;           so all documented grabs still match (and rainedge/snowedge no
;           longer run rain/snow first).
;           M86: all 14 formerly-inline argument scans (selftest/playtest/shot/
;           dump/grab/inv/pause/debug/text/stock/chat/longrun/server/connect)
;           now call this function too, so every argument in the program is
;           whole-word and there are no substring scans left.
; ---------------------------------------------------------------------------
cmd_has:
    push rbx
    sub  rsp, 32
    mov  rbx, rcx
    call arg_scan_start             ; rax = first byte after argv[0]
    mov  rdi, rax
    mov  r9, rax                    ; start of the argument string
.ch_scan:
    cmp  byte [rdi], 0
    je   .ch_no
    ; ---- left boundary: start of args, or the previous byte is space/tab
    cmp  rdi, r9
    je   .ch_try
    mov  al, [rdi - 1]
    cmp  al, ' '
    je   .ch_try
    cmp  al, 9
    jne  .ch_next
.ch_try:
    mov  r8, rdi
    mov  r10, rbx
.ch_cmp:
    mov  al, [r10]
    test al, al
    jz   .ch_end
    cmp  al, [r8]
    jne  .ch_next
    inc  r8
    inc  r10
    jmp  .ch_cmp
.ch_end:
    ; ---- right boundary: the needle must end the token
    mov  al, [r8]
    test al, al
    jz   .ch_yes
    cmp  al, ' '
    je   .ch_yes
    cmp  al, 9
    je   .ch_yes
.ch_next:
    inc  rdi
    jmp  .ch_scan
.ch_yes:
    mov  eax, 1
    jmp  .ch_out
.ch_no:
    xor  eax, eax
.ch_out:
    add  rsp, 32
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; chat_add_line - RCX = NUL-terminated string. Pushes it into the scrollback
;                 ring and keeps it on screen for ten seconds.
; ---------------------------------------------------------------------------
chat_add_line:
    push r12
    sub  rsp, 32
    mov  r12, rcx
    ; ---- which slot: (count mod CHATMAX)
    mov  eax, [chatCount]
    xor  edx, edx
    mov  ecx, CHATMAX
    div  ecx
    mov  eax, edx                   ; slot
    imul eax, CHATLEN
    lea  rdi, [chatLines]
    add  rdi, rax
    ; ---- copy, clamped
    mov  ecx, 0
.cal_copy:
    mov  al, [r12]
    test al, al
    jz   .cal_end
    cmp  ecx, CHATLEN-1
    jge  .cal_end
    mov  [rdi + rcx], al
    inc  r12
    inc  ecx
    jmp  .cal_copy
.cal_end:
    mov  byte [rdi + rcx], 0
    inc  dword [chatCount]
    mov  dword [chatHold], 600      ; ~10 s at 60 fps
    add  rsp, 32
    pop  r12
    ret

; ---------------------------------------------------------------------------
; chat_set_input - RCX = NUL-terminated string. Copies it into the input line,
;                  clamped to CHATLEN-1, and sets chatLen to match. Typing goes
;                  through WM_CHAR; only the screenshot demo uses this.
; ---------------------------------------------------------------------------
chat_set_input:
    lea  rdx, [chatBuf]
    xor  eax, eax
.si_copy:
    mov  r8b, [rcx + rax]
    test r8b, r8b
    jz   .si_done
    cmp  eax, CHATLEN-1
    jge  .si_done
    mov  [rdx + rax], r8b
    inc  eax
    jmp  .si_copy
.si_done:
    mov  byte [rdx + rax], 0
    mov  [chatLen], eax
    ret

; ---------------------------------------------------------------------------
; chat_needle - RCX = haystack, RDX = needle. EAX = 1 when the haystack starts
;               with the needle. Used by the command parser.
; ---------------------------------------------------------------------------
chat_needle:
    xor  eax, eax
.cn_loop:
    mov  r8b, [rdx]
    test r8b, r8b
    jz   .cn_yes
    mov  r9b, [rcx]
    cmp  r9b, r8b
    jne  .cn_no
    inc  rcx
    inc  rdx
    jmp  .cn_loop
.cn_yes:
    mov  eax, 1
.cn_no:
    ret

; ---------------------------------------------------------------------------
; chat_arg_uint - M118 shared strict numeric argument parser (/give /tp /time
;   /craft). In: RCX = text, EDX = min, R8D = max (both preserved), R9D bit0 =
;   1 whole-argument mode (only spaces after digits) or 0 (stop at next token).
;   Out: EAX = value (overflow saturates to CHAT_INT_MAX, old M80 sentinel),
;   CF=0 ok, CF=1 fail; R9D = 1 ok / 0 syntax (no digit or trailing junk) /
;   2 out of range; RCX = first non-space byte after the number. Volatile regs
;   only (RAX, RCX, R9, R10, R11), so EDX/R8D survive for the next token.
;   The overflow sentinel still fails each caller's range: /give, /craft -> bad,
;   /time -> help, /tp -> clamped to the map edge (existing M80 behavior).
; ---------------------------------------------------------------------------
CHAT_INT_MAX equ 0x7FFFFFFF
chat_arg_uint:
    xor  r11d, r11d                 ; M80: 1 once the value overflowed
.ag_lead:
    cmp  byte [rcx], ' '
    jne  .ag_first
    inc  rcx
    jmp  .ag_lead
.ag_first:
    movzx r10d, byte [rcx]
    sub  r10d, '0'
    cmp  r10d, 9
    ja   .ag_syntax
    xor  eax, eax
.ag_loop:
    inc  rcx
    test r11d, r11d
    jnz  .ag_next                   ; already overflowed: just skip more digits
    imul eax, eax, 10
    jo   .ag_overflow
    add  eax, r10d
    jo   .ag_overflow
    jmp  .ag_next
.ag_overflow:
    mov  r11d, 1
.ag_next:
    movzx r10d, byte [rcx]
    sub  r10d, '0'
    cmp  r10d, 9
    jbe  .ag_loop
    test r11d, r11d
    jz   .ag_trail
    mov  eax, CHAT_INT_MAX
.ag_trail:
    cmp  byte [rcx], ' '
    jne  .ag_after
    inc  rcx
    jmp  .ag_trail
.ag_after:
    test r9d, 1
    jz   .ag_range
    cmp  byte [rcx], 0
    jne  .ag_syntax
.ag_range:
    cmp  eax, edx
    jb   .ag_range_bad
    cmp  eax, r8d
    ja   .ag_range_bad
    mov  r9d, 1
    clc
    ret
.ag_syntax:
    xor  r9d, r9d
    stc
    ret
.ag_range_bad:
    mov  r9d, 2
    stc
    ret

; ---------------------------------------------------------------------------
; tp_coord_arg - M143 /tp coordinate parser (legacy absolute or ~ relative).
;   In: RCX = argument text, EDX = base block cell for relative offsets
;       (floor of the player's current coordinate), R8D = max map cell
;       (wxDim-1 / syDim-1 / wzDim-1), R9D bit0 = 1 for the last argument.
;   Out: EAX = final cell clamped to 0..max (no +0.5 here), CF=0; on syntax
;       error CF=1. RCX = first non-space byte after the token (same as
;       chat_arg_uint). Callee-saved registers preserved.
;   Absolute form delegates to chat_arg_uint with 0..CHAT_INT_MAX (old
;   strictness/overflow saturation unchanged), then clamps to the map edge;
;   a token must still end at a space or NUL so legacy numeric strictness is
;   not loosened by the new '~' paths.
;   Relative form accepts "~", "~<digits>", "~-<digits>" (non-empty digit
;   run, leading zeros allowed, ~0 / ~-0 = 0). Rejects ~+, lone ~-, ~--1,
;   ~~, ~1x, ~1.5 and negative absolute numbers. Magnitude saturates at
;   CHAT_INT_MAX before base +/- so enormous offsets can never wrap; the
;   signed 64-bit target is then clamped to 0..max. Stack: 3 pushes + 48 B
;   keeps rsp 16-byte aligned for chat_arg_uint and leaves [rsp..31] home.
; ---------------------------------------------------------------------------
tp_coord_arg:
    push rbx
    push r12
    push r13
    sub  rsp, 48
    mov  ebx, edx                  ; base block cell
    mov  r12d, r8d                 ; max map cell
    mov  r13d, r9d
    and  r13d, 1                   ; last-argument flag
.skip:
    cmp  byte [rcx], ' '
    jne  .first
    inc  rcx
    jmp  .skip
.first:
    mov  [rsp+32], rcx
    cmp  byte [rcx], '~'
    je   .rel
    ; ---- absolute: old numeric parser 0..CHAT_INT_MAX, then map clamp
    xor  edx, edx
    mov  r8d, CHAT_INT_MAX
    mov  r9d, r13d
    call chat_arg_uint
    jc   .fail
    mov  r11d, eax                 ; keep value across the delimiter scan
    mov  r10, [rsp+32]
.abs_digits:
    movzx eax, byte [r10]
    sub  eax, '0'
    cmp  eax, 9
    ja   .abs_delim
    inc  r10
    jmp  .abs_digits
.abs_delim:
    mov  al, [r10]
    test al, al
    jz   .abs_delim_ok
    cmp  al, ' '
    jne  .fail
.abs_delim_ok:
    mov  eax, r11d
    cmp  eax, r12d
    jle  .ok
    mov  eax, r12d
    jmp  .ok
.rel:
    inc  rcx                       ; past '~'
    movzx eax, byte [rcx]
    cmp  al, ' '
    je   .rel_zero
    test al, al
    jz   .rel_zero
    xor  r11d, r11d                ; sign flag: 0 positive, 1 negative
    cmp  al, '-'
    jne  .rel_digits
    mov  r11d, 1
    inc  rcx
.rel_digits:
    xor  r10d, r10d                ; magnitude (64-bit)
    xor  r9d, r9d                  ; digit count
.rel_loop:
    movzx eax, byte [rcx]
    sub  eax, '0'
    cmp  eax, 9
    ja   .rel_end
    inc  r9d
    inc  rcx
    cmp  r10, CHAT_INT_MAX
    jae  .rel_loop
    imul r10, r10, 10
    add  r10, rax
    cmp  r10, CHAT_INT_MAX
    jbe  .rel_loop
    mov  r10d, CHAT_INT_MAX
    jmp  .rel_loop
.rel_end:
    test r9d, r9d
    jz   .fail
    mov  al, [rcx]
    test al, al
    jz   .rel_trail
    cmp  al, ' '
    jne  .fail
    jmp  .rel_trail
.rel_zero:
    xor  r10d, r10d
    xor  r11d, r11d
.rel_trail:
    cmp  byte [rcx], ' '
    jne  .rel_after
    inc  rcx
    jmp  .rel_trail
.rel_after:
    test r13d, r13d
    jz   .rel_apply
    cmp  byte [rcx], 0
    jne  .fail
.rel_apply:
    mov  rax, rbx                  ; base zero-extended in rbx
    test r11d, r11d
    jnz  .rel_neg
    add  rax, r10
    jmp  .rel_clamp
.rel_neg:
    sub  rax, r10
.rel_clamp:
    test rax, rax
    js   .rel_lo
    mov  edx, r12d                 ; zero-extended max
    cmp  rax, rdx
    jle  .ok
    mov  eax, r12d
    jmp  .ok
.rel_lo:
    xor  eax, eax
.ok:
    clc
    jmp  .out
.fail:
    stc
.out:
    setc r11b                      ; add/pop below clobber CF; keep the result
    add  rsp, 48
    pop  r13
    pop  r12
    pop  rbx
    bt   r11d, 0
    ret

; ---------------------------------------------------------------------------
; chat_skip_space - RCX = string, returns RCX at the first non-space
; ---------------------------------------------------------------------------
chat_skip_space:
.sk_loop:
    cmp  byte [rcx], ' '
    jne  .sk_done
    inc  rcx
    jmp  .sk_loop
.sk_done:
    ret

; ---------------------------------------------------------------------------
; M124 summon helpers.  summon_solid_at: ECX/EDX/R8D = x/y/z block -> EAX 1
; when that cell is a solid world block (sparse ids 0..15/23 + blockDef).
; ---------------------------------------------------------------------------
summon_solid_at:
    sub  rsp, 40
    call world_get_block
    test eax, eax
    jz   .no
    cmp  eax, 15
    jbe  .id_ok
    cmp  eax, 23
    jne  .no
.id_ok:
    lea  rdx, [blockDef]
    shl  eax, 2
    movzx eax, byte [rdx + rax]
    test eax, eax
    setnz al
    movzx eax, al
    add  rsp, 40
    ret
.no:
    xor  eax, eax
    add  rsp, 40
    ret

; summon_spawn - ECX = mob type 0..5.  EAX = 1 appended, 0 when mobCount is
; already at mobMax (nothing written).  Deterministic: 2 blocks ahead of the
; player (floats clamped to x,z in [0.5,dim-0.5]), highest solid block with
; two free cells above it (feet on its top face), yaw facing the player.
; ---------------------------------------------------------------------------
summon_spawn:
    push rbx
    push r12
    push r13
    sub  rsp, 80
    mov  [rsp+36], ecx              ; type
    mov  eax, [mobCount]
    cmp  eax, [mobMax]
    jl   .room
    xor  eax, eax
    jmp  .out
.room:
    mov  [rsp+32], eax              ; index
    ; ---- forward = (-sin(pYaw), -cos(pYaw)) * summonDist
    movss xmm0, [pYaw]
    call sinf
    xorps xmm1, xmm1
    subss xmm1, xmm0
    mulss xmm1, [summonDist]
    addss xmm1, [pX]
    movss [rsp+40], xmm1            ; raw x
    movss xmm0, [pYaw]
    call cosf
    xorps xmm1, xmm1
    subss xmm1, xmm0
    mulss xmm1, [summonDist]
    addss xmm1, [pZ]
    movss [rsp+44], xmm1            ; raw z
    ; ---- clamp x to [0.5, wxDim-0.5]
    mov  eax, [wxDim]
    dec  eax
    cvtsi2ss xmm2, eax
    addss xmm2, [summonHalf]
    movss xmm0, [rsp+40]
    comiss xmm0, [summonHalf]
    jae  .x_lo_ok
    movss xmm0, [summonHalf]
.x_lo_ok:
    comiss xmm2, xmm0
    jae  .x_hi_ok
    movss xmm0, xmm2
.x_hi_ok:
    movss [rsp+40], xmm0
    ; ---- clamp z to [0.5, wzDim-0.5]
    mov  eax, [wzDim]
    dec  eax
    cvtsi2ss xmm2, eax
    addss xmm2, [summonHalf]
    movss xmm0, [rsp+44]
    comiss xmm0, [summonHalf]
    jae  .z_lo_ok
    movss xmm0, [summonHalf]
.z_lo_ok:
    comiss xmm2, xmm0
    jae  .z_hi_ok
    movss xmm0, xmm2
.z_hi_ok:
    movss [rsp+44], xmm0
    ; ---- column (clamped floats are >= 0.5, so trunc == floor)
    cvttss2si eax, xmm0
    mov  [rsp+52], eax              ; zi
    movss xmm0, [rsp+40]
    cvttss2si eax, xmm0
    mov  [rsp+48], eax              ; xi
    ; ---- highest solid ground y <= syDim-3 with two non-solid cells above
    mov  r12d, [syDim]
    sub  r12d, 3
.ground_loop:
    cmp  r12d, 0
    jl   .ground_fallback
    mov  ecx, [rsp+48]
    mov  edx, r12d
    mov  r8d, [rsp+52]
    call summon_solid_at
    test eax, eax
    jz   .ground_next
    mov  ecx, [rsp+48]
    lea  edx, [r12d + 1]
    mov  r8d, [rsp+52]
    call summon_solid_at
    test eax, eax
    jnz  .ground_next
    mov  ecx, [rsp+48]
    lea  edx, [r12d + 2]
    mov  r8d, [rsp+52]
    call summon_solid_at
    test eax, eax
    jnz  .ground_next
    lea  eax, [r12d + 1]            ; feet on the ground top face
    jmp  .ground_found
.ground_next:
    dec  r12d
    jmp  .ground_loop
.ground_fallback:
    mov  eax, 1
.ground_found:
    cvtsi2ss xmm0, eax
    movss [rsp+56], xmm0            ; foot y
    ; ---- yaw facing the player (mob forward = (sin yaw, cos yaw))
    movss xmm0, [pX]
    subss xmm0, [rsp+40]
    movss xmm1, [pZ]
    subss xmm1, [rsp+44]
    call atan2_approx
    movss [rsp+60], xmm0
    ; ---- append at mobCount and initialize every per-mob field
    mov  r12d, [rsp+32]
    lea  rax, [mobX]
    movss xmm0, [rsp+40]
    movss [rax + r12*4], xmm0
    lea  rax, [mobY]
    movss xmm0, [rsp+56]
    movss [rax + r12*4], xmm0
    lea  rax, [mobZ]
    movss xmm0, [rsp+44]
    movss [rax + r12*4], xmm0
    lea  rax, [mobYaw]
    movss xmm0, [rsp+60]
    movss [rax + r12*4], xmm0
    lea  rax, [mobTimer]
    mov  dword [rax + r12*4], 0x3F000000
    lea  rax, [mobFlee]
    mov  dword [rax + r12*4], 0
    lea  rax, [mobFuse]
    mov  dword [rax + r12*4], 0
    lea  rax, [mobShootCd]
    mov  dword [rax + r12*4], 0
    lea  rax, [mobSpiderCd]
    mov  dword [rax + r12*4], 0
    lea  rax, [mobSpiderLeap]
    mov  dword [rax + r12*4], 0
    lea  rax, [mobSpiderBiteCd]
    mov  dword [rax + r12*4], 0
    lea  rax, [mobMoving]
    mov  dword [rax + r12*4], 0
    lea  rax, [mobLegPhase]
    mov  dword [rax + r12*4], 0
    lea  rax, [mobType]
    mov  edx, [rsp+36]
    mov  [rax + r12*4], edx
    lea  rax, [mobHp]
    mov  dword [rax + r12*4], 3
    lea  rax, [mobDetour]
    mov  dword [rax + r12*4], 0
    lea  rax, [mobDetourSide]
    mov  dword [rax + r12*4], 0
    inc  dword [mobCount]
    mov  eax, 1
.out:
    add  rsp, 80
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---- leaf string/state helpers for summon_probe (volatile registers only) ----
summon_streq:
.loop:
    mov  al, [rcx]
    cmp  al, [rdx]
    jne  .no
    test al, al
    jz   .yes
    inc  rcx
    inc  rdx
    jmp  .loop
.yes:
    mov  eax, 1
    ret
.no:
    xor  eax, eax
    ret

summon_contains:
.outer:
    mov  al, [rcx]
    test al, al
    jz   .no
    mov  r8, rcx
    mov  r9, rdx
.inner:
    mov  al, [r9]
    test al, al
    jz   .yes
    cmp  al, [r8]
    jne  .next
    inc  r8
    inc  r9
    jmp  .inner
.next:
    inc  rcx
    jmp  .outer
.yes:
    mov  eax, 1
    ret
.no:
    xor  eax, eax
    ret

; order: X,Y,Z,Yaw,Timer,Flee,Moving,LegPhase,Type,Hp,Detour,DetourSide,Fuse,ShootCd
summon_mobs_save:
    cld
    lea  rsi, [mobX]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobY]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobZ]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobYaw]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobTimer]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobFlee]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobMoving]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobLegPhase]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobType]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobHp]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobDetour]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobDetourSide]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobFuse]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [mobShootCd]
    mov  ecx, 64
    rep  movsb
    ret

summon_mobs_restore:
    cld
    lea  rdi, [mobX]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [mobY]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [mobZ]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [mobYaw]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [mobTimer]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [mobFlee]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [mobMoving]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [mobLegPhase]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [mobType]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [mobHp]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [mobDetour]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [mobDetourSide]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [mobFuse]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [mobShootCd]
    mov  ecx, 64
    rep  movsb
    ret

summon_mobs_equal:
    cld
    lea  rdi, [mobX]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [mobY]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [mobZ]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [mobYaw]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [mobTimer]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [mobFlee]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [mobMoving]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [mobLegPhase]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [mobType]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [mobHp]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [mobDetour]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [mobDetourSide]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [mobFuse]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [mobShootCd]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    mov  eax, 1
    ret
.no:
    xor  eax, eax
    ret

; items order: T,X,Y,Z,VY,Rot,Life,Delay (8 x 16 dwords)
summon_items_save:
    cld
    lea  rsi, [itemT]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [itemX]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [itemY]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [itemZ]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [itemVY]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [itemRot]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [itemLife]
    mov  ecx, 64
    rep  movsb
    lea  rsi, [itemDelay]
    mov  ecx, 64
    rep  movsb
    ret

summon_items_restore:
    cld
    lea  rdi, [itemT]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [itemX]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [itemY]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [itemZ]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [itemVY]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [itemRot]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [itemLife]
    mov  ecx, 64
    rep  movsb
    lea  rdi, [itemDelay]
    mov  ecx, 64
    rep  movsb
    ret

summon_items_equal:
    cld
    lea  rdi, [itemT]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [itemX]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [itemY]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [itemZ]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [itemVY]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [itemRot]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [itemLife]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    lea  rdi, [itemDelay]
    mov  ecx, 64
    repe cmpsb
    jne  .no
    mov  eax, 1
    ret
.no:
    xor  eax, eax
    ret

; summon_probe_slot_safe - ECX = mob slot -> EAX 1 when x/z are inside
; [0.5,dim-0.5], y is a legal integer 1..syDim-2, feet+head cells are not
; solid, the cell below is solid, and |yaw| <= 3.15.  Uses calls with 48 B
; stack (home + locals), preserves rbx.
summon_probe_slot_safe:
    push rbx
    sub  rsp, 48
    mov  [rsp+32], ecx
    mov  ebx, 1
    ; ---- x in [0.5, wxDim-0.5]
    lea  rax, [mobX]
    movss xmm0, [rax + rcx*4]
    comiss xmm0, [summonHalf]
    setae al
    movzx eax, al
    and  ebx, eax
    mov  eax, [wxDim]
    dec  eax
    cvtsi2ss xmm1, eax
    addss xmm1, [summonHalf]
    comiss xmm1, xmm0
    setae al
    movzx eax, al
    and  ebx, eax
    cvttss2si eax, xmm0
    mov  [rsp+36], eax              ; xi
    cmp  eax, 0
    jl   .bad
    mov  edx, [wxDim]
    cmp  eax, edx
    jae  .bad
    ; ---- z in [0.5, wzDim-0.5]
    lea  rax, [mobZ]
    mov  ecx, [rsp+32]
    movss xmm0, [rax + rcx*4]
    comiss xmm0, [summonHalf]
    setae al
    movzx eax, al
    and  ebx, eax
    mov  eax, [wzDim]
    dec  eax
    cvtsi2ss xmm1, eax
    addss xmm1, [summonHalf]
    comiss xmm1, xmm0
    setae al
    movzx eax, al
    and  ebx, eax
    cvttss2si eax, xmm0
    mov  [rsp+40], eax              ; zi
    cmp  eax, 0
    jl   .bad
    mov  edx, [wzDim]
    cmp  eax, edx
    jae  .bad
    ; ---- y legal integer 1..syDim-2
    lea  rax, [mobY]
    mov  ecx, [rsp+32]
    movss xmm0, [rax + rcx*4]
    cvttss2si eax, xmm0
    mov  [rsp+44], eax              ; yi
    cmp  eax, 1
    jl   .bad
    mov  edx, [syDim]
    sub  edx, 2
    cmp  eax, edx
    jg   .bad
    ; ---- feet non-solid
    mov  ecx, [rsp+36]
    mov  edx, [rsp+44]
    mov  r8d, [rsp+40]
    call summon_solid_at
    test eax, eax
    jnz  .bad
    ; ---- head non-solid
    mov  ecx, [rsp+36]
    mov  edx, [rsp+44]
    inc  edx
    mov  r8d, [rsp+40]
    call summon_solid_at
    test eax, eax
    jnz  .bad
    ; ---- support below solid
    mov  ecx, [rsp+36]
    mov  edx, [rsp+44]
    dec  edx
    mov  r8d, [rsp+40]
    call summon_solid_at
    test eax, eax
    jz   .bad
    ; ---- finite reasonable yaw
    lea  rax, [mobYaw]
    mov  ecx, [rsp+32]
    movss xmm0, [rax + rcx*4]
    andps xmm0, [absMask]
    movss xmm1, [summonYawMax]
    comiss xmm1, xmm0
    setae al
    movzx eax, al
    and  ebx, eax
    mov  eax, ebx
    jmp  .out
.bad:
    xor  eax, eax
.out:
    add  rsp, 48
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; chat_exec - RCX = command line (starts with '/'). EAX = 1 when handled.
;             Commands are executed locally and their result is echoed as a
;             line, so a typo never looks like a silent no-op.
; ---------------------------------------------------------------------------
chat_exec:
    push rbx
    push r12
    push r13
    push r14
    sub  rsp, 120                  ; M94: r14=z for /tp; M124: +32 B for the
                                   ; SUMMONED reply buffer; M131: /fill needs
                                   ; 7 parsed values + min/max/loop locals in
                                   ; [rsp+32..71], 4 pushes leaves rsp 8 mod 16,
                                   ; sub 120 -> 0 mod 16, home [rsp..31] free
    mov  r12, rcx

    lea  rdx, [szCmdGive]
    mov  rcx, r12
    call chat_needle
    test eax, eax
    jz   .ce_tp
    ; ---- M94: strict whole-argument syntax (same rules as /time, M84):
    ;      "/give <block> <count>", both numbers must start with a digit and
    ;      the rest of the line may only be spaces.  "/give", "/give 9",
    ;      "/give x 7", "/give 9 7x" and "/give 9 7 8" now print the GIVE NEEDS
    ;      line instead of silently giving 0 blocks or ignoring the tail;
    ;      "/give9 7" works by the same prefix leniency as "/time50"/"/craft3".
    ;      M118: both tokens go through chat_arg_uint; M129: block/item range is
    ;      1..23 (every real id, including tools 17/18 and items 16..22; 0=air
    ;      and 24+ are rejected by the range), count 1..GIVEMAX.
    lea  rcx, [r12+5]               ; past "/give"
    mov  edx, 1                     ; block/item 1..23
    mov  r8d, B_WOOL
    xor  r9d, r9d                   ; block is followed by the count
    call chat_arg_uint
    jc   .ce_bad_block
    mov  ebx, eax                   ; block/item (M129: 1..23, no sparse reject)
    mov  edx, 1                     ; count 1..GIVEMAX
    mov  r8d, GIVEMAX
    mov  r9d, 1                     ; last argument: must end after spaces
    call chat_arg_uint
    jnc  .ce_give_count_ok
    test r9d, r9d
    jz   .ce_bad_block              ; missing digit / trailing junk
    jmp  .ce_bad_count              ; out of range (0, >384, overflow)
.ce_give_count_ok:
    mov  r13d, eax                  ; count
    ; count is already 1..GIVEMAX from chat_arg_uint (an unbounded count is a
    ; hang, not a gift: add_n walks the number one block at a time).
    mov  ecx, ebx
    mov  edx, r13d
    call add_n
    test eax, eax
    jz   .ce_give_full              ; M95/M129: full bag must not claim "GAVE ITEMS"
    lea  rcx, [szChatGiven]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out
.ce_give_full:
    lea  rcx, [szChatBadFull]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out

.ce_tp:
    lea  rdx, [szCmdTp]
    mov  rcx, r12
    call chat_needle
    test eax, eax
    jz   .ce_time
    ; ---- M143: each coordinate is either the legacy nonnegative integer
    ;      or a relative form.  Legacy syntax/range/overflow semantics stay
    ;      in chat_arg_uint (0..CHAT_INT_MAX, strict whole argument, overflow
    ;      saturates then clamps); relative offsets use floor(pX/pY/pZ) as
    ;      their base and all three results are clamped to map cells.
    movss xmm0, [pX]
    call floorf
    mov  [rsp+32], eax              ; baseX = floor(pX)
    movss xmm0, [pY]
    call floorf
    mov  [rsp+36], eax              ; baseY = floor(pY)
    movss xmm0, [pZ]
    call floorf
    mov  [rsp+40], eax              ; baseZ = floor(pZ)
    lea  rcx, [r12+3]               ; M95/M143: past the 3-byte "/tp" keeps
                                    ; "/tp30 ..." and "/tp~1 ..." leniency
    mov  edx, [rsp+32]
    mov  r8d, [wxDim]
    dec  r8d                        ; 0..wxDim-1
    xor  r9d, r9d
    call tp_coord_arg
    jc   .ce_tp_bad
    mov  ebx, eax                   ; final x cell
    mov  edx, [rsp+36]
    mov  r8d, [syDim]
    dec  r8d                        ; 0..syDim-1
    xor  r9d, r9d
    call tp_coord_arg
    jc   .ce_tp_bad
    mov  r13d, eax                  ; final y cell
    mov  edx, [rsp+40]
    mov  r8d, [wzDim]
    dec  r8d                        ; 0..wzDim-1
    mov  r9d, 1                     ; last argument: only spaces to NUL
    call tp_coord_arg
    jc   .ce_tp_bad
    mov  r14d, eax                  ; final z cell
    ; ---- store the clamped cells: x/z = cell+0.5, y = integer, eye synced.
    ;      Velocity/yaw/pitch/fall state are intentionally untouched (M35).
    cvtsi2ss xmm0, ebx
    addss xmm0, [half]
    movss [pX], xmm0
    movss [pEyeX], xmm0
    cvtsi2ss xmm0, r13d
    movss [pY], xmm0
    addss xmm0, [one62]
    movss [pEyeY], xmm0
    cvtsi2ss xmm0, r14d
    addss xmm0, [half]
    movss [pZ], xmm0
    movss [pEyeZ], xmm0
    lea  rcx, [szChatTp]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out
.ce_tp_bad:
    lea  rcx, [szChatBadTp]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out

.ce_time:
    lea  rdx, [szCmdTime]
    mov  rcx, r12
    call chat_needle
    test eax, eax
    jz   .ce_craft
    lea  rcx, [r12+5]               ; past "/time"
    ; ---- M84: the numeric argument must be a non-empty run of digits (0..100)
    ;      with nothing but spaces after it.  Before this, "/time " / "/time x"
    ;      parsed 0 and set midnight with TIME SET, and "/time 50x" set 50;
    ;      "/time" alone did not even match the "/time " needle.
    ;      M118: chat_arg_uint does skip-space/digit/whole-argument/range.
    ;      M140: the legacy numeric semantics (value * 0.001, 0..100) are
    ;      untouched; anything that fails this parse falls through to the
    ;      named-alias parser below.
    xor  edx, edx                   ; 0..100
    mov  r8d, 100
    mov  r9d, 1                     ; whole argument
    call chat_arg_uint
    jc   .ce_time_name
    ; public mapping: 0 = midnight, 50 = noon, 100 = midnight again
    add  eax, 75
    cmp  eax, 100
    jb   .ce_time_pub_mod
    sub  eax, 100
.ce_time_pub_mod:
    cvtsi2ss xmm0, eax
    divss xmm0, [hundred]
    movss [dayTime], xmm0
.ce_time_ok:
    lea  rcx, [szChatTime]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out

.ce_time_name:
    ; ---- M140: single-token case-insensitive names: day/noon -> 25, dusk -> 50,
    ;      night/midnight -> 75, dawn -> 0.  dayTime is value / 100 (exact
    ;      0.25/0.50/0.75/0.00, matching sin's noon at .25 and midnight at .75);
    ;      the old numeric path above keeps its own x0.001 scaling.  Leading
    ;      spaces and "/timeday" prefix leniency match the numeric path; the
    ;      token must be letters only, at most 8, followed only by spaces to
    ;      NUL (rejects DAYX/day time/noon x/etc. with zero state change).
    lea  rsi, [r12+5]
.tn_skip_space:
    cmp  byte [rsi], ' '
    jne  .tn_tok_start
    inc  rsi
    jmp  .tn_skip_space
.tn_tok_start:
    xor  r10d, r10d                 ; packed upper-case token bytes
    xor  r11d, r11d                 ; token length
.tn_tok_loop:
    movzx eax, byte [rsi]
    test al, al
    jz   .tn_tok_end
    cmp  al, ' '
    je   .tn_tok_end
    cmp  al, 'a'
    jb   .tn_upper
    cmp  al, 'z'
    ja   .ce_time_bad
    sub  al, 32
    jmp  .tn_letter
.tn_upper:
    cmp  al, 'A'
    jb   .ce_time_bad
    cmp  al, 'Z'
    ja   .ce_time_bad
.tn_letter:
    cmp  r11d, 8
    jae  .ce_time_bad
    movzx edx, al
    mov  ecx, r11d
    shl  ecx, 3
    shl  rdx, cl
    or   r10, rdx
    inc  r11d
    inc  rsi
    jmp  .tn_tok_loop
.tn_tok_end:
    test r11d, r11d
    jz   .ce_time_bad
.tn_tail:
    mov  al, [rsi]
    test al, al
    jz   .tn_match
    cmp  al, ' '
    jne  .ce_time_bad
    inc  rsi
    jmp  .tn_tail
.tn_match:
    cmp  r11d, 3
    je   .tn_len3
    cmp  r11d, 4
    je   .tn_len4
    cmp  r11d, 5
    je   .tn_len5
    cmp  r11d, 8
    je   .tn_len8
    jmp  .ce_time_bad
.tn_len3:
    cmp  r10d, 0x00594144           ; "DAY"
    jne  .ce_time_bad
    mov  eax, 25
    jmp  .tn_apply
.tn_len4:
    cmp  r10d, 0x4E4F4F4E           ; "NOON"
    je   .tn_v25
    cmp  r10d, 0x4B535544           ; "DUSK"
    je   .tn_v50
    cmp  r10d, 0x4E574144           ; "DAWN"
    je   .tn_v0
    jmp  .ce_time_bad
.tn_len5:
    mov  rax, 0x000000544847494E    ; "NIGHT"
    cmp  r10, rax
    jne  .ce_time_bad
    mov  eax, 75
    jmp  .tn_apply
.tn_len8:
    mov  rax, 0x544847494E44494D    ; "MIDNIGHT"
    cmp  r10, rax
    jne  .ce_time_bad
    mov  eax, 75
    jmp  .tn_apply
.tn_v25:
    mov  eax, 25
    jmp  .tn_apply
.tn_v50:
    mov  eax, 50
    jmp  .tn_apply
.tn_v0:
    xor  eax, eax
.tn_apply:
    cvtsi2ss xmm0, eax
    mulss xmm0, [centi]
    movss [dayTime], xmm0
    jmp  .ce_time_ok
.ce_time_bad:
    ; ---- M82: a bad or overflowed /time (e.g. "/time 200", "/time 4294967296")
    ;      now prints the help text.  It used to jump to .ce_help, which only
    ;      matches "/help" and answered UNKNOWN COMMAND instead.
    lea  rcx, [szChatHelp]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out

.ce_craft:
    ; ---- M79/M81 "/craft": craft through the same recipe_take as the panel
    ;      button.  Three argument forms:
    ;        "/craft N"     recipe number 0..11 (digits, overflow-guarded by
    ;                       chat_arg_uint M80/M118)
    ;        "/craft NAME"  the recipe's output name, case-insensitive and
    ;                       spaces allowed ("/craft stick", "/craft stone pick"),
    ;                       looked up in blockNames via recipeOut
    ;        "/craft"       no argument: print the 3-line recipe list
    ;      The reply line is the "CRAFTED <NAME>" string recipe_take just built
    ;      in toastBuf (same text as the toast).  An unknown number/name and a
    ;      failed craft (materials / workbench / full bag) each get one
    ;      explanatory line and leave the bag untouched.
    lea  rdx, [szCmdCraft]
    mov  rcx, r12
    call chat_needle
    test eax, eax
    jz   .ce_summon
    lea  rcx, [r12+6]               ; past "/craft"
    call chat_skip_space
    mov  al, [rcx]
    test al, al
    jz   .ce_craft_list             ; "/craft" alone -> recipe list
    cmp  al, '0'
    jb   .ce_craft_name
    cmp  al, '9'
    ja   .ce_craft_name
    ; ---- M99: the numeric form is whole-argument strict like /give, /tp and
    ;      /time: after the digits only spaces may follow.  Before this,
    ;      "/craft 3x", "/craft 3 4" and "/craft 3.5" all crafted recipe 3
    ;      (the trailing bytes were ignored); now they print the bad-recipe
    ;      line and leave the bag alone.  "/craft3" still works by the same
    ;      prefix leniency as "/time50"/"/give9 7".  M118: range 0..NRECIPE-1.
    xor  edx, edx
    mov  r8d, NRECIPE-1
    mov  r9d, 1
    call chat_arg_uint
    jc   .ce_bad_recipe
    jmp  .ce_craft_do
.ce_craft_name:
    ; ---- M81: upper-case the rest of the line into cmdTok (trailing spaces
    ;      trimmed, at most 23 chars) and match it against the output names
    lea  r8, [cmdTok]
    xor  r9d, r9d
.cn_loop:
    mov  al, [rcx]
    test al, al
    jz   .cn_trim
    cmp  al, 'a'
    jb   .cn_up
    cmp  al, 'z'
    ja   .cn_up
    sub  al, 32
.cn_up:
    cmp  r9d, 23
    jb   .cn_store
    ; ---- M82: 23 chars are already buffered; anything after them must be a
    ;      trailing space (a 24th real character cannot be a recipe name).
    ;      Skipping the spaces here lets .cn_trim strip them, so "/craft stick"
    ;      with 20+ trailing spaces still resolves to STICK.  The 23-char limit
    ;      is on the trimmed name, not on the raw line length.
    cmp  al, ' '
    jne  .ce_bad_recipe
    inc  rcx
    jmp  .cn_loop
.cn_store:
    mov  [r8 + r9], al
    inc  r9d
    inc  rcx
    jmp  .cn_loop
.cn_trim:
    test r9d, r9d
    jz   .ce_bad_recipe
    cmp  byte [r8 + r9 - 1], ' '
    jne  .cn_term
    dec  r9d
    jmp  .cn_trim
.cn_term:
    mov  byte [r8 + r9], 0
    xor  r10d, r10d                 ; recipe index
.cn_find:
    cmp  r10d, NRECIPE
    jae  .ce_bad_recipe
    lea  rdx, [recipeOut]
    mov  eax, [rdx + r10*4]
    lea  rdx, [blockNames]
    mov  r11, [rdx + rax*8]         ; output name of recipe r10
    xor  r9d, r9d
.cn_cmp:
    mov  al, [r8 + r9]
    cmp  al, [r11 + r9]
    jne  .cn_next
    test al, al
    jz   .cn_found
    inc  r9d
    jmp  .cn_cmp
.cn_next:
    inc  r10d
    jmp  .cn_find
.cn_found:
    mov  eax, r10d
.ce_craft_do:
    mov  ecx, eax
    call recipe_take
    test eax, eax
    jz   .ce_craft_fail
    lea  rcx, [toastBuf]            ; recipe_take built "CRAFTED <NAME>" here
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out
.ce_craft_list:
    lea  rcx, [szRecipes1]
    call chat_add_line
    lea  rcx, [szRecipes2]
    call chat_add_line
    lea  rcx, [szRecipes3]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out
.ce_bad_recipe:
    lea  rcx, [szChatBadRecipe]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out
.ce_craft_fail:
    lea  rcx, [szChatCraftFail]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out

.ce_summon:
    ; ---- M124: "/summon <mob>" - exactly one name from summonNames
    ;      (pig/zombie/cow/sheep/creeper/skeleton, case-insensitive), trailing
    ;      spaces
    ;      allowed; bad/missing/extra tokens print the NEEDS line and change
    ;      no game state.  Matching/folding reuses cmdTok like /craft.
    lea  rdx, [szCmdSummon]
    mov  rcx, r12
    call chat_needle
    test eax, eax
    jz   .ce_weather
    lea  rcx, [r12+7]              ; past "/summon"
    mov  al, [rcx]
    cmp  al, ' '
    je   .su_skip_space
    cmp  al, 0
    je   .su_bad
    jmp  .su_bad                   ; "/summonpig": no separating space
.su_skip_space:
    cmp  byte [rcx], ' '
    jne  .su_start
    inc  rcx
    jmp  .su_skip_space
.su_start:
    lea  r8, [cmdTok]
    xor  r9d, r9d
.su_copy:
    mov  al, [rcx]
    test al, al
    jz   .su_tail
    cmp  al, ' '
    je   .su_tail
    cmp  al, 'a'
    jb   .su_up
    cmp  al, 'z'
    ja   .su_up
    sub  al, 32
.su_up:
    cmp  r9d, 23
    jae  .su_bad
    mov  [r8 + r9], al
    inc  r9d
    inc  rcx
    jmp  .su_copy
.su_tail:
    ; only trailing spaces may follow the single token
.su_tail_loop:
    mov  al, [rcx]
    test al, al
    jz   .su_tail_ok
    cmp  al, ' '
    jne  .su_bad
    inc  rcx
    jmp  .su_tail_loop
.su_tail_ok:
    test r9d, r9d
    jz   .su_bad
    mov  byte [r8 + r9], 0
    xor  r10d, r10d
.su_find:
    cmp  r10d, 8
    jae  .su_bad
    lea  rdx, [summonNames]
    mov  r11, [rdx + r10*8]
    xor  r9d, r9d
.su_cmp:
    mov  al, [r8 + r9]
    cmp  al, [r11 + r9]
    jne  .su_next
    test al, al
    jz   .su_found
    inc  r9d
    jmp  .su_cmp
.su_next:
    inc  r10d
    jmp  .su_find
.su_found:
    mov  r13, r11                  ; name constant for the reply
    mov  r14d, r10d                ; mob type 0..7
    mov  ecx, r14d
    call summon_spawn
    test eax, eax
    jz   .su_full
    ; ---- build "SUMMONED <NAME>" from the same table entry just matched
    lea  rdi, [rsp+32]
    lea  rsi, [szSummonedPrefix]
.su_pfx:
    mov  al, [rsi]
    test al, al
    jz   .su_name_copy
    mov  [rdi], al
    inc  rdi
    inc  rsi
    jmp  .su_pfx
.su_name_copy:
    mov  al, [r13]
    test al, al
    jz   .su_reply_done
    mov  [rdi], al
    inc  rdi
    inc  r13
    jmp  .su_name_copy
.su_reply_done:
    mov  byte [rdi], 0
    lea  rcx, [rsp+32]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out
.su_bad:
    lea  rcx, [szChatSummonNeeds]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out
.su_full:
    lea  rcx, [szChatSummonFull]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out

.ce_weather:
    ; ---- M126: "/weather <clear|rain|snow>" - exactly one argument from
    ;      weatherNames (case-insensitive, trailing spaces allowed).  The
    ;      separator after "/weather" must be a space, so "/weatherrain" is
    ;      refused; missing/empty/unknown/numeric/multi-token forms print the
    ;      NEEDS line and leave weatherForce plus all weather clocks untouched.
    lea  rdx, [szCmdWeather]
    mov  rcx, r12
    call chat_needle
    test eax, eax
    jz   .ce_fill
    lea  rcx, [r12+8]              ; past "/weather"
    cmp  byte [rcx], ' '
    jne  .we_bad                   ; missing arg or "/weatherrain"
.we_skip_space:
    cmp  byte [rcx], ' '
    jne  .we_start
    inc  rcx
    jmp  .we_skip_space
.we_start:
    lea  r8, [cmdTok]
    xor  r9d, r9d
.we_copy:
    mov  al, [rcx]
    test al, al
    jz   .we_tail
    cmp  al, ' '
    je   .we_tail
    cmp  al, 'a'
    jb   .we_up
    cmp  al, 'z'
    ja   .we_up
    sub  al, 32
.we_up:
    cmp  r9d, 23
    jae  .we_bad
    mov  [r8 + r9], al
    inc  r9d
    inc  rcx
    jmp  .we_copy
.we_tail:
    ; only trailing spaces may follow the single token
.we_tail_loop:
    mov  al, [rcx]
    test al, al
    jz   .we_tail_ok
    cmp  al, ' '
    jne  .we_bad
    inc  rcx
    jmp  .we_tail_loop
.we_tail_ok:
    test r9d, r9d
    jz   .we_bad
    mov  byte [r8 + r9], 0
    xor  r10d, r10d
.we_find:
    cmp  r10d, 3
    jae  .we_bad
    lea  rdx, [weatherNames]
    mov  r11, [rdx + r10*8]
    xor  r9d, r9d
.we_cmp:
    mov  al, [r8 + r9]
    cmp  al, [r11 + r9]
    jne  .we_next
    test al, al
    jz   .we_found
    inc  r9d
    jmp  .we_cmp
.we_next:
    inc  r10d
    jmp  .we_find
.we_found:
    mov  eax, r10d
    inc  eax
    mov  [weatherForce], eax        ; table index 0..2 -> force 1..3
    lea  rdx, [weatherReplies]
    mov  rcx, [rdx + r10*8]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out
.we_bad:
    lea  rcx, [szChatWeatherNeeds]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out

; ---- M131/M135: /fill <x1> <y1> <z1> <x2> <y2> <z2> <id> [replaceId]
;      Seven or eight unsigned decimal arguments separated by spaces (single
;      or multiple spaces and trailing spaces allowed); the command name needs
;      a separating space.  chat_arg_uint gives whole-argument/trailing-junk/
;      overflow strictness.  x1/x2 and z1/z2 must be 0..79, y1/y2 0..63, id
;      must be a real placeable world block (1..15 or 23; 0 air, 16..22 items
;      and 24+ are refused).  Endpoints are normalised with min/max, volume
;      must be <= 512.  Optional replaceId accepts 0 (air only) or 1..15/23;
;      16..22 and 24+ are refused.  With replaceId only cells whose current
;      block equals replaceId are written; other cells stay untouched.  Every
;      failure replies one exact error line and has made no world change / no
;      rebuild.  Success writes real blocks through world_set_block (no
;      inventory or drop side effects), calls world_rebuild exactly once,
;      replies FILLED and returns 1.
.ce_fill:
    lea  rdx, [szCmdFill]
    mov  rcx, r12
    call chat_needle
    test eax, eax
    jz   .ce_heal
    lea  rcx, [r12+5]              ; past "/fill"
    cmp  byte [rcx], ' '
    jne  .ff_needs                 ; missing arg or "/fill70 ..."
    ; x1: 0..79
    xor  edx, edx
    mov  r8d, 79
    xor  r9d, r9d
    call chat_arg_uint
    jc   .ff_argerr
    mov  ebx, eax
    ; y1: 0..63
    xor  edx, edx
    mov  r8d, 63
    xor  r9d, r9d
    call chat_arg_uint
    jc   .ff_argerr
    mov  r13d, eax
    ; z1: 0..79
    xor  edx, edx
    mov  r8d, 79
    xor  r9d, r9d
    call chat_arg_uint
    jc   .ff_argerr
    mov  r14d, eax
    ; x2: 0..79
    xor  edx, edx
    mov  r8d, 79
    xor  r9d, r9d
    call chat_arg_uint
    jc   .ff_argerr
    mov  [rsp+32], eax
    ; y2: 0..63
    xor  edx, edx
    mov  r8d, 63
    xor  r9d, r9d
    call chat_arg_uint
    jc   .ff_argerr
    mov  [rsp+36], eax
    ; z2: 0..79
    xor  edx, edx
    mov  r8d, 79
    xor  r9d, r9d
    call chat_arg_uint
    jc   .ff_argerr
    mov  [rsp+40], eax
    ; id: 1..23 here, then sparse world-block predicate below.  M135: parse it
    ; in non-last mode so an optional 8th replaceId token may follow; RCX is
    ; left on the first non-space byte after the digits.
    mov  edx, 1
    mov  r8d, 23
    xor  r9d, r9d                  ; bit0=0: an 8th argument may follow
    call chat_arg_uint
    jc   .ff_argerr
    mov  [rsp+44], eax
    ; ---- only real world blocks: 1..15 and 23 (0 already excluded by min=1)
    cmp  eax, 15
    jbe  .ff_id_ok
    cmp  eax, 23
    jne  .ff_bad
.ff_id_ok:
    cmp  byte [rcx], 0
    je   .ff_seven
    ; ---- M135 optional 8th argument replaceId: 0..23 here, then sparse
    ;      world-block predicate (0 air or 1..15/23; 16..22 refused)
    xor  edx, edx
    mov  r8d, 23
    mov  r9d, 1                    ; last argument: must end after spaces
    call chat_arg_uint
    jc   .ff_argerr
    cmp  eax, 15
    jbe  .ff_rep_ok
    cmp  eax, 23
    jne  .ff_bad
.ff_rep_ok:
    mov  [rsp+72], eax
    jmp  .ff_have_rep
.ff_seven:
    mov  dword [rsp+72], -1        ; no filter: classic 7-arg fill
.ff_have_rep:
    ; ---- normalise endpoints: min/max on each axis, all values fit signed
    mov  eax, ebx
    mov  ecx, [rsp+32]
    mov  edx, eax
    cmp  ecx, edx
    cmovl edx, ecx                 ; xlo
    mov  r8d, eax
    cmovg r8d, ecx                 ; xhi
    mov  [rsp+48], edx
    mov  [rsp+52], r8d
    mov  eax, r13d
    mov  ecx, [rsp+36]
    mov  edx, eax
    cmp  ecx, edx
    cmovl edx, ecx                 ; ylo
    mov  r8d, eax
    cmovg r8d, ecx                 ; yhi
    mov  [rsp+56], edx
    mov  [rsp+60], r8d
    mov  eax, r14d
    mov  ecx, [rsp+40]
    mov  edx, eax
    cmp  ecx, edx
    cmovl edx, ecx                 ; zlo
    mov  r8d, eax
    cmovg r8d, ecx                 ; zhi
    mov  [rsp+64], edx
    mov  [rsp+68], r8d
    ; ---- volume = dx*dy*dz, must be <= 512 (max 80*64*80 fits 32 bits)
    mov  eax, [rsp+52]
    sub  eax, [rsp+48]
    inc  eax
    mov  ecx, [rsp+60]
    sub  ecx, [rsp+56]
    inc  ecx
    imul eax, ecx
    mov  ecx, [rsp+68]
    sub  ecx, [rsp+64]
    inc  ecx
    imul eax, ecx
    cmp  eax, 512
    ja   .ff_too_big
    ; ---- bounded loops: at most 512 cells, then one rebuild.  With replaceId
    ;      ([rsp+72] != -1) only cells whose live block equals replaceId are
    ;      written; the 7-arg path (-1) skips the read and writes every cell.
    mov  ebx, [rsp+48]             ; x = xlo
.ff_xloop:
    cmp  ebx, [rsp+52]
    jg   .ff_done
    mov  r13d, [rsp+56]            ; y = ylo
.ff_yloop:
    cmp  r13d, [rsp+60]
    jg   .ff_next_x
    mov  r14d, [rsp+64]            ; z = zlo
.ff_zloop:
    cmp  r14d, [rsp+68]
    jg   .ff_next_y
    cmp  dword [rsp+72], -1
    je   .ff_write
    mov  ecx, ebx
    mov  edx, r13d
    mov  r8d, r14d
    call world_get_block
    cmp  eax, [rsp+72]
    jne  .ff_skip_write
    mov  ecx, ebx
    mov  edx, r13d
    mov  r8d, r14d
.ff_write:
    mov  ecx, ebx
    mov  edx, r13d
    mov  r8d, r14d
    mov  r9d, [rsp+44]
    call world_set_block
.ff_skip_write:
    inc  r14d
    jmp  .ff_zloop
.ff_next_y:
    inc  r13d
    jmp  .ff_yloop
.ff_next_x:
    inc  ebx
    jmp  .ff_xloop
.ff_done:
    call world_rebuild
    lea  rcx, [szChatFilled]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out
.ff_argerr:
    ; r9d=2 means out of range, r9d=0 means syntax/trailing junk/extra token
    cmp  r9d, 2
    je   .ff_bad
.ff_needs:
    lea  rcx, [szChatFillNeeds]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out
.ff_bad:
    lea  rcx, [szChatFillBad]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out
.ff_too_big:
    lea  rcx, [szChatFillTooBig]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out

; ---- M132: /heal and /clear are strictly argument-free.  After the command
;      name only spaces or the terminating NUL may follow; anything else
;      replies with the TAKES NO ARGUMENTS line and changes no state.
.ce_heal:
    lea  rdx, [szCmdHeal]
    mov  rcx, r12
    call chat_needle
    test eax, eax
    jz   .ce_clear
    lea  rcx, [r12+5]              ; past "/heal"
.ce_heal_tail:
    mov  al, [rcx]
    cmp  al, ' '
    je   .ce_heal_skip
    test al, al
    jz   .ce_heal_ok
    lea  rcx, [szChatHealArgs]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out
.ce_heal_skip:
    inc  rcx
    jmp  .ce_heal_tail
.ce_heal_ok:
    mov  dword [pHealth], 20        ; keep the 20 health cap
    xorps xmm0, xmm0                ; a full-health player restarts the regen timer
    movss [regenT], xmm0
    lea  rcx, [szChatHealed]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out

.ce_clear:
    lea  rdx, [szCmdClear]
    mov  rcx, r12
    call chat_needle
    test eax, eax
    jz   .ce_help
    lea  rcx, [r12+6]              ; past "/clear"
.ce_clear_tail:
    mov  al, [rcx]
    cmp  al, ' '
    je   .ce_clear_skip
    test al, al
    jz   .ce_clear_ok
    lea  rcx, [szChatClearArgs]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out
.ce_clear_skip:
    inc  rcx
    jmp  .ce_clear_tail
.ce_clear_ok:
    xor  eax, eax
    xor  r10d, r10d
.ce_clear_loop:
    lea  rdx, [hotbar]
    mov  [rdx + r10*4], eax
    lea  rdx, [hotbarCount]
    mov  [rdx + r10*4], eax
    lea  rdx, [hotbarDur]
    mov  [rdx + r10*4], eax
    inc  r10d
    cmp  r10d, 6
    jb   .ce_clear_loop
    mov  [selSlot], eax
    call refresh_selection          ; selBlock <- hotbar[0] == 0
    lea  rcx, [szChatCleared]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out

.ce_help:
    mov  rcx, r12                   ; haystack is what was typed, needle is the
    lea  rdx, [szCmdHelp]           ; command: these two were swapped, so "/h"
    call chat_needle                ; used to match and "/help me" did not
    test eax, eax
    jz   .ce_unknown
    lea  rcx, [szChatHelp]          ; M132: two lines, each <= 71 bytes
    call chat_add_line
    lea  rcx, [szChatHelp2]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out

.ce_unknown:
    lea  rcx, [szChatUnknown]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out
.ce_bad_count:
    lea  rcx, [szChatBadCount]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out
.ce_bad_block:
    lea  rcx, [szChatBadGive]
    call chat_add_line
    mov  eax, 1
.ce_out:
    add  rsp, 120
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ===========================================================================
; M142 chat history ring - runtime-only Up/Down recall for the chat input.
;   CHATHIST_N=8 slots of CHATLEN bytes, plus a draft buffer for the input
;   being typed before the first Up.  Never saved, never touches chat_add_line.
; ===========================================================================
global chat_history_add, chat_history_up, chat_history_down, chat_history_key

; chat_history_add - RCX = NUL-terminated input. Empty returns EAX=0 and
;   changes nothing. Otherwise copies up to CHATLEN-1 chars + NUL into slot
;   (chatHistTotal % CHATHIST_N), increments chatHistTotal, clears
;   chatHistPos/chatHistDraftLen, returns EAX=1. Leaf, volatile regs only.
chat_history_add:
    test rcx, rcx
    jz   .cha_fail
    mov  al, [rcx]
    test al, al
    jz   .cha_fail
    mov  eax, [chatHistTotal]
    and  eax, CHATHIST_N-1
    imul eax, eax, CHATLEN
    lea  r9, [chatHistBuf]
    add  r9, rax
    xor  edx, edx
.cha_copy:
    cmp  edx, CHATLEN-1
    jae  .cha_term
    mov  al, [rcx + rdx]
    test al, al
    jz   .cha_term
    mov  [r9 + rdx], al
    inc  edx
    jmp  .cha_copy
.cha_term:
    mov  byte [r9 + rdx], 0
    inc  dword [chatHistTotal]
    mov  dword [chatHistPos], 0
    mov  dword [chatHistDraftLen], 0
    mov  eax, 1
    ret
.cha_fail:
    xor  eax, eax
    ret

; chat_history_up - recall older entry. Empty history returns EAX=0 without
;   touching chatBuf/chatLen/pos. At pos==0 saves chatBuf/chatLen into the
;   draft (NUL-terminated) and sets pos=1; otherwise pos++ up to
;   min(total,CHATHIST_N) (clamped). Loads entry (total-pos)%8 into chatBuf
;   (max CHATLEN-1 + NUL), updates chatLen, returns EAX=1. Leaf, volatile.
chat_history_up:
    mov  eax, [chatHistTotal]
    test eax, eax
    jz   .chu_fail
    mov  r8d, eax
    cmp  r8d, CHATHIST_N
    jbe  .chu_max_ok
    mov  r8d, CHATHIST_N
.chu_max_ok:
    mov  edx, [chatHistPos]
    test edx, edx
    jnz  .chu_advance
    mov  ecx, [chatLen]
    cmp  ecx, CHATLEN-1
    jbe  .chu_draft_len_ok
    mov  ecx, CHATLEN-1
.chu_draft_len_ok:
    xor  r9d, r9d
    lea  r10, [chatBuf]
    lea  r11, [chatHistDraft]
.chu_draft_copy:
    cmp  r9d, ecx
    jae  .chu_draft_term
    mov  al, [r10 + r9]
    mov  [r11 + r9], al
    inc  r9d
    jmp  .chu_draft_copy
.chu_draft_term:
    mov  byte [r11 + r9], 0
    mov  [chatHistDraftLen], ecx
    mov  edx, 1
    jmp  .chu_load
.chu_advance:
    cmp  edx, r8d
    jae  .chu_clamped
    inc  edx
.chu_clamped:
.chu_load:
    mov  [chatHistPos], edx
    mov  eax, [chatHistTotal]
    sub  eax, edx
    and  eax, CHATHIST_N-1
    imul eax, eax, CHATLEN
    lea  r9, [chatHistBuf]
    add  r9, rax
    lea  r10, [chatBuf]
    xor  ecx, ecx
.chu_copy:
    cmp  ecx, CHATLEN-1
    jae  .chu_term
    mov  al, [r9 + rcx]
    test al, al
    jz   .chu_term
    mov  [r10 + rcx], al
    inc  ecx
    jmp  .chu_copy
.chu_term:
    mov  byte [r10 + rcx], 0
    mov  [chatLen], ecx
    mov  eax, 1
    ret
.chu_fail:
    xor  eax, eax
    ret

; chat_history_down - pos==0 returns EAX=0 with no change. pos>1 decrements
;   and loads entry (total-pos)%8 into chatBuf and returns 1; pos==1 sets
;   pos=0 and restores the draft using chatHistDraftLen, returns 1. Leaf.
chat_history_down:
    mov  edx, [chatHistPos]
    test edx, edx
    jz   .chd_fail
    cmp  edx, 1
    je   .chd_draft
    dec  edx
    mov  [chatHistPos], edx
    mov  eax, [chatHistTotal]
    sub  eax, edx
    and  eax, CHATHIST_N-1
    imul eax, eax, CHATLEN
    lea  r9, [chatHistBuf]
    add  r9, rax
    lea  r10, [chatBuf]
    xor  ecx, ecx
.chd_copy:
    cmp  ecx, CHATLEN-1
    jae  .chd_term
    mov  al, [r9 + rcx]
    test al, al
    jz   .chd_term
    mov  [r10 + rcx], al
    inc  ecx
    jmp  .chd_copy
.chd_term:
    mov  byte [r10 + rcx], 0
    mov  [chatLen], ecx
    mov  eax, 1
    ret
.chd_draft:
    mov  dword [chatHistPos], 0
    mov  ecx, [chatHistDraftLen]
    cmp  ecx, CHATLEN-1
    jbe  .chd_draft_len_ok
    mov  ecx, CHATLEN-1
.chd_draft_len_ok:
    lea  r9, [chatHistDraft]
    lea  r10, [chatBuf]
    xor  edx, edx
.chd_draft_copy:
    cmp  edx, ecx
    jae  .chd_draft_term
    mov  al, [r9 + rdx]
    mov  [r10 + rdx], al
    inc  edx
    jmp  .chd_draft_copy
.chd_draft_term:
    mov  byte [r10 + rdx], 0
    mov  [chatLen], edx
    mov  eax, 1
    ret
.chd_fail:
    xor  eax, eax
    ret

; chat_history_key - ECX = virtual key. 0x26 (VK_UP) -> up, 0x28 (VK_DOWN)
;   -> down, any other key returns EAX=0 without touching any state.
chat_history_key:
    cmp  ecx, 0x26
    je   chat_history_up
    cmp  ecx, 0x28
    je   chat_history_down
    xor  eax, eax
    ret

; ---------------------------------------------------------------------------
; chat_submit - RCX = the input line. Commands run locally, anything else is a
;               message: echoed here and sent to the peer when connected.
; ---------------------------------------------------------------------------
chat_submit:
    push rbx
    sub  rsp, 32
    mov  rbx, rcx
    cmp  byte [rbx], 0
    je   .cs_close
    mov  rcx, rbx                   ; M142: record non-empty input (command or message)
    call chat_history_add
    cmp  byte [rbx], '/'
    jne  .cs_message
    mov  rcx, rbx
    call chat_exec
    jmp  .cs_close
.cs_message:
    mov  rcx, rbx
    call chat_add_line
    cmp  dword [netConnected], 0
    je   .cs_close
    mov  rcx, rbx
    call net_send_chat
.cs_close:
    mov  dword [chatOpen], 0
    mov  dword [chatLen], 0
    mov  dword [chatHistPos], 0
    lea  rax, [chatBuf]
    mov  byte [rax], 0
    add  rsp, 32
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; chat_tick - T opens the input; the scrollback fades after ten seconds
; ---------------------------------------------------------------------------
chat_tick:
    push rbx
    sub  rsp, 32
    mov  dword [chatSwallow], 0     ; lives for exactly one frame
    ; ---- a grab frame is a photograph, not a play session: no T key
    cmp  dword [grabMode], 0
    jne  .ct_hold
    ; ---- only when this window has the keyboard
    WINAPI GetForegroundWindow
    cmp  rax, [hwndMain]
    jne  .ct_hold
    xor  ebx, ebx
    mov  ecx, 0x54                  ; 'T'
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .ct_edge
    mov  ebx, 1
.ct_edge:
    cmp  ebx, [chatPrev]
    je   .ct_hold
    mov  [chatPrev], ebx
    test ebx, ebx
    jz   .ct_hold
    ; ---- while the input line is open, 'T' is a letter to type, not the chat
    ;      key; ESC and Enter close it (WndProc). The edge is still tracked, so
    ;      the key has to be released and pressed again after it closes.
    cmp  dword [chatOpen], 0
    jne  .ct_hold
    cmp  dword  [paused], 0         ; not while the menu is up
    jne  .ct_hold
    mov  dword [chatOpen], 1
    mov  dword [chatSwallow], 1
    mov  dword [chatLen], 0
    mov  dword [chatHistPos], 0       ; M142: fresh input starts at the bottom
    mov  dword [chatHistDraftLen], 0
    lea  rax, [chatBuf]
    mov  byte [rax], 0
.ct_hold:
    cmp  dword [chatHold], 0
    je   .ct_out
    dec  dword [chatHold]
.ct_out:
    add  rsp, 32
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; draw_toast - M65: the transient message above the hotbar (TUNIC EQUIPPED /
;   TUNIC BROKEN), warm yellow, centred; nothing while a panel is open or
;   paused.  Owns its GL state (texture off, blend on) and the glyph colour:
;   digitR/G/B/A are saved, tinted and restored.
; ---------------------------------------------------------------------------
draw_toast:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 64
    movss xmm0, [toastT]
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jbe  .dt_out
    cmp  dword [invOpen], 0
    jne  .dt_out
    cmp  dword [paused], 0
    jne  .dt_out
    mov  rcx, [toastStr]
    test rcx, rcx
    jz   .dt_out
    ; ---- M67 review: locals sit at [rbp-8..] (not [rsp+..]), so they never
    ;      share memory with the home space of the direct calls below/window
    mov  [rbp-8], rcx
    movss xmm0, [digitR]
    movss [rbp-12], xmm0
    movss xmm0, [digitG]
    movss [rbp-16], xmm0
    movss xmm0, [digitB]
    movss [rbp-20], xmm0
    movss xmm0, [digitA]
    movss [rbp-24], xmm0
    movss xmm0, [toastR]
    movss [digitR], xmm0
    movss xmm0, [toastG]
    movss [digitG], xmm0
    movss xmm0, [toastB]
    movss [digitB], xmm0
    ; ---- M67 review: real fade-out over the last toastFade seconds:
    ;      alpha = toastA * min(1, toastT / toastFade)   (toastT > 0 here)
    movss xmm0, [toastT]
    divss xmm0, [toastFade]
    minss xmm0, [one]
    mulss xmm0, [toastA]
    movss [digitA], xmm0
    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable
    mov  ecx, GL_BLEND
    WINAPI glEnable
    mov  ecx, GL_SRC_ALPHA
    mov  edx, GL_ONE_MINUS_SRC_ALPHA
    WINAPI glBlendFunc
    mov  rcx, [rbp-8]
    movss xmm0, [half]
    movss xmm1, [toastY]
    movss xmm2, [toastCell]
    call text_center
    mov  ecx, GL_BLEND
    WINAPI glDisable
    mov  ecx, GL_TEXTURE_2D
    WINAPI glEnable
    movss xmm0, [rbp-12]
    movss [digitR], xmm0
    movss xmm0, [rbp-16]
    movss [digitG], xmm0
    movss xmm0, [rbp-20]
    movss [digitB], xmm0
    movss xmm0, [rbp-24]
    movss [digitA], xmm0
.dt_out:
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; draw_chat - scrollback in the lower left, plus the input line and a cursor
; ---------------------------------------------------------------------------
draw_chat:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 96
    mov  [rsp+64], r12
    mov  [rsp+72], r13

    cmp  dword [chatOpen], 0
    jne  .dc_draw
    cmp  dword [chatHold], 0
    je   .dc_out
.dc_draw:
    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable
    mov  ecx, GL_BLEND
    WINAPI glEnable
    mov  ecx, GL_SRC_ALPHA
    mov  edx, GL_ONE_MINUS_SRC_ALPHA
    WINAPI glBlendFunc

    ; ---- draw from the newest line upward: the newest sits on chatY0, just above
    ;      the input line, and older lines climb the screen (a chat that reads
    ;      newest-first is a log, not a chat)
    mov  r12d, CHATMAX
.dc_line:
    dec  r12d
    cmp  r12d, 0
    jl   .dc_input
    ; ---- line index = chatCount - CHATMAX + r12, clamped at 0
    mov  eax, [chatCount]
    sub  eax, CHATMAX
    add  eax, r12d
    cmp  eax, 0
    jl   .dc_line
    ; ---- skip lines that are longer gone
    cmp  eax, [chatCount]
    jge  .dc_line
    xor  edx, edx
    mov  ecx, CHATMAX
    div  ecx                        ; edx = slot
    imul edx, CHATLEN
    lea  rcx, [chatLines]
    add  rcx, rdx
    cmp  byte [rcx], 0
    je   .dc_line
    mov  eax, CHATMAX-1
    sub  eax, r12d                  ; r12 = CHATMAX-1 is the newest -> row 0
    cvtsi2ss xmm0, eax
    mulss xmm0, [chatStep]
    addss xmm0, [chatY0]
    movaps xmm1, xmm0
    movss xmm0, [chatX]
    movss xmm2, [chatCell]
    call text_draw
    jmp  .dc_line

.dc_input:
    cmp  dword [chatOpen], 0
    je   .dc_restore
    lea  rcx, [chatBuf]
    movss xmm0, [chatX]
    movss xmm1, [chatY0]
    subss xmm1, [chatStep]
    movss xmm2, [chatCell]
    call text_draw
    ; ---- caret: a small block after the text. text_draw advances six cells per
    ;      character, corrected by hudAspect, so the caret uses the same step.
    mov  eax, [chatLen]
    imul eax, eax, 6
    cvtsi2ss xmm0, eax
    mulss xmm0, [chatCell]
    mulss xmm0, [hudAspect]
    addss xmm0, [chatX]
    movss xmm1, [chatY0]
    subss xmm1, [chatStep]
    mov  ecx, GL_QUADS
    WINAPI glBegin
    movss xmm2, [one]
    movss xmm3, [one]
    WINAPI glColor4f
    movss xmm4, [chatCell]
    mulss xmm4, [hudAspect]
    movss [rsp+0], xmm0
    addss xmm0, xmm4
    movss [rsp+4], xmm0
    movss [rsp+8], xmm1
    movss xmm0, [chatCell]
    mulss xmm0, [sevenF]
    addss xmm1, xmm0
    movss [rsp+12], xmm1
    movss xmm0, [rsp+0]
    movss xmm1, [rsp+8]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+4]
    movss xmm1, [rsp+8]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+4]
    movss xmm1, [rsp+12]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    movss xmm0, [rsp+0]
    movss xmm1, [rsp+12]
    xorps xmm2, xmm2
    WINAPI glVertex3f
    WINAPI glEnd

.dc_restore:
    mov  ecx, GL_TEXTURE_2D
    WINAPI glEnable
    mov  ecx, GL_BLEND
    WINAPI glDisable
.dc_out:
    mov  r12, [rsp+64]
    mov  r13, [rsp+72]
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; draw_text_probe - the font's own regression test. `grab text` renders the
;   whole table over whatever the camera sees; tools/verify_text.py then checks
;   every lit and unlit cell of every glyph against the bitmap in this file, so
;   "the letters look fine" is not the evidence, a diff is.
; ---------------------------------------------------------------------------
draw_text_probe:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 64
    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable
    mov  ecx, GL_BLEND
    WINAPI glEnable
    mov  ecx, GL_SRC_ALPHA
    mov  edx, GL_ONE_MINUS_SRC_ALPHA
    WINAPI glBlendFunc
    lea  rcx, [szProbeUpper]
    movss xmm0, [dbgX]
    movss xmm1, [probeY1]
    movss xmm2, [probeCell]
    call text_draw
    lea  rcx, [szProbeDigits]
    movss xmm0, [dbgX]
    movss xmm1, [probeY2]
    movss xmm2, [probeCell]
    call text_draw
    ; ---- and one number through number_draw: four digits exercise the
    ;      divisor fix, and the advance check catches digits that drift.
    mov  eax, 1264
    movss xmm0, [dbgX]
    movss xmm1, [probeY3]
    movss xmm2, [probeCell]
    call number_draw
    mov  ecx, GL_TEXTURE_2D
    WINAPI glEnable
    mov  ecx, GL_BLEND
    WINAPI glDisable
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; draw_block_outline - the black wireframe box around the block the crosshair is
;   on. It is the one piece of feedback every Minecraft player expects this
;   early, and until now the only sign of the selection was the block name in
;   the hotbar. 24 vertices from a table, so the cube cannot be mis-wired.
; ---------------------------------------------------------------------------
draw_block_outline:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 64
    ; ---- the ray is cast here and not only on a click: the outline has to
    ;      follow the crosshair every frame, and until now rayOk was the stale
    ;      result of the last swing, so a player saw no box at all
    call ray_hit
    cmp  dword [rayOk], 0
    je   .dbo_out
    inc  dword [outlineFrames]
    ; ---- the cell, nudged out by half a thousandth so the lines are not
    ;      coplanar with the faces they sit on
    cvtsi2ss xmm0, dword [hitX]
    subss xmm0, [lineEps]
    movss [rsp+0], xmm0             ; x0
    cvtsi2ss xmm0, dword [hitY]
    subss xmm0, [lineEps]
    movss [rsp+4], xmm0             ; y0
    cvtsi2ss xmm0, dword [hitZ]
    subss xmm0, [lineEps]
    movss [rsp+8], xmm0             ; z0
    movss xmm0, [lineEps]
    addss xmm0, xmm0
    addss xmm0, [one]
    movss [rsp+12], xmm0            ; scale = 1 + 2*eps

    mov  ecx, GL_BLEND
    WINAPI glEnable
    mov  ecx, GL_SRC_ALPHA
    mov  edx, GL_ONE_MINUS_SRC_ALPHA
    WINAPI glBlendFunc
    movss xmm0, [lineWidth]
    WINAPI glLineWidth
    xorps xmm0, xmm0
    xorps xmm1, xmm1
    xorps xmm2, xmm2
    movss xmm3, [lineAlpha]
    WINAPI glColor4f
    mov  ecx, GL_LINES
    WINAPI glBegin
    lea  rsi, [outlineTbl]
    mov  dword [rsp+16], 0
.dbo_v:
    cmp  dword [rsp+16], 24
    jge  .dbo_end
    mov  eax, [rsp+16]
    imul eax, eax, 3                ; three bytes per corner
    lea  rdx, [rsi + rax]
    movzx eax, byte [rdx]
    cvtsi2ss xmm0, eax
    mulss xmm0, [rsp+12]
    addss xmm0, [rsp+0]
    movzx eax, byte [rdx+1]
    cvtsi2ss xmm1, eax
    mulss xmm1, [rsp+12]
    addss xmm1, [rsp+4]
    movzx eax, byte [rdx+2]
    cvtsi2ss xmm2, eax
    mulss xmm2, [rsp+12]
    addss xmm2, [rsp+8]
    WINAPI glVertex3f
    inc  dword [rsp+16]
    jmp  .dbo_v
.dbo_end:
    WINAPI glEnd
    movss xmm0, [one]
    WINAPI glLineWidth              ; back to the default width
    mov  ecx, GL_BLEND
    WINAPI glDisable
.dbo_out:
    mov  rsp, rbp
    pop  rbp
    ret

; ---------------------------------------------------------------------------
; draw_hud - the 2D overlay: hotbar, health, debug, panels, chat
; ---------------------------------------------------------------------------
draw_hud:
    push rbp
    mov  rbp, rsp
    and  rsp, -16
    sub  rsp, 64
    mov  ecx, GL_DEPTH_TEST
    WINAPI glDisable
    ; ---- 2D overlay: no culling here. The HUD quads are wound clockwise from
    ;      the ortho camera's point of view, so leaving GL_CULL_FACE on makes
    ;      GL_BACK throw every icon away.
    mov  ecx, GL_CULL_FACE
    WINAPI glDisable
    ; ---- fog off for the overlay. Harmless today because every HUD vertex has
    ;      eye-space z == 0, but one layered panel with a z offset would tint the
    ;      whole HUD with the sky colour, and only at night, where it is hardest
    ;      to notice
    mov  ecx, 0x0B60                ; GL_FOG
    WINAPI glDisable
    mov  ecx, GL_TEXTURE_2D
    WINAPI glDisable
    mov  ecx, GL_PROJECTION
    WINAPI glMatrixMode
    lea  rcx, [matHud]
    WINAPI glLoadMatrixf
    mov  ecx, GL_MODELVIEW
    WINAPI glMatrixMode
    WINAPI glLoadIdentity
    ; ---- M29: damage flash, under everything else in the overlay
    movss xmm0, [hurtFlash]
    mulss xmm0, [flashAlpha]
    movss [hurtAlpha], xmm0
    xorps xmm1, xmm1
    comiss xmm0, xmm1
    jbe  .dh_no_flash
    mov  ecx, GL_BLEND
    WINAPI glEnable
    mov  ecx, GL_SRC_ALPHA
    mov  edx, GL_ONE_MINUS_SRC_ALPHA
    WINAPI glBlendFunc
    mov  ecx, GL_QUADS
    WINAPI glBegin
    xorps xmm0, xmm0
    movss [rsp+0], xmm0
    movss [rsp+4], xmm0
    movss xmm0, [one]
    movss [rsp+8], xmm0
    movss [rsp+12], xmm0
    HUD_QUAD rsp+0, rsp+4, rsp+8, rsp+12, hurtTint, hurtAlpha
    WINAPI glEnd
.dh_no_flash:
    call draw_hotbar
    call draw_health
    call draw_mining_bar
    call draw_debug
    cmp  dword [paused], 0
    je   .dh_no_pause
    call draw_pause
    jmp  .dh_after_pause
.dh_no_pause:
    cmp  dword [invOpen], 0
    je   .dh_cross
    call draw_inventory
    jmp  .dh_after_pause
.dh_cross:
    call draw_crosshair
.dh_after_pause:
    call draw_chat
    call draw_toast                ; M67: toast is topmost, above the chat rows
    cmp  dword [textProbe], 0
    je   .dh_no_probe
    call draw_text_probe
.dh_no_probe:
    mov  ecx, GL_PROJECTION
    WINAPI glMatrixMode
    lea  rcx, [matProj]
    WINAPI glLoadMatrixf
    mov  ecx, GL_MODELVIEW
    WINAPI glMatrixMode
    mov  ecx, GL_TEXTURE_2D
    WINAPI glEnable
    mov  ecx, GL_CULL_FACE
    WINAPI glEnable
    mov  ecx, 0x0B60                ; GL_FOG back on for the world
    WINAPI glEnable
    mov  ecx, GL_DEPTH_TEST
    WINAPI glEnable
    mov  rsp, rbp
    pop  rbp
    ret
; ---------------------------------------------------------------------------
WndProc:
    ; Win64: rcx = hWnd, edx = message, r8 = wParam, r9 = lParam.
    ; (This used to compare ecx - the window handle - against the message ids,
    ;  so WM_CLOSE and ESC never matched and the window could not be closed.)
    sub  rsp, 40
    cmp  edx, WM_DESTROY
    je   .quit
    cmp  edx, WM_CLOSE
    je   .quit
    cmp  edx, WM_CHAR
    je   .char
    cmp  edx, WM_KEYDOWN
    jne  .not_key
    ; ESC no longer quits: it opens the pause menu from inside the frame loop,
    ; where the game can actually stop ticking. Closing is the menu's job now.
    ; ---- M142: while the input line is open, Up/Down browse chat history.
    ;      Other keys fall through to the original path unchanged; preserve
    ;      the four window-proc arguments across the helper call.
    cmp  dword [chatOpen], 0
    je   .not_key
    push rcx
    push rdx
    push r8
    push r9
    sub  rsp, 32                    ; M142 review: shadow space for the callee;
                                    ; saved args stay above it and volatile r8d
                                    ; is still our own wParam before the call
    mov  ecx, r8d
    call chat_history_key
    add  rsp, 32
    pop  r9
    pop  r8
    pop  rdx
    pop  rcx
    test eax, eax
    jz   .not_key
    xor  eax, eax
    add  rsp, 40
    ret
.not_key:
    cmp  edx, WM_MOUSEWHEEL
    je   .wheel
    cmp  edx, WM_SIZE
    je   .resize
    cmp  edx, WM_MOVE
    je   .resize
    ; ---- everything else belongs to DefWindowProc. This jump is the fix for
    ;      "the last character of the input line goes missing": without it every
    ;      WM_KEYDOWN / WM_SIZE / WM_MOVE fell through into the WM_CHAR handler,
    ;      and a VK_BACK keydown (wParam 8) quietly deleted a character.
    jmp  .def
.char:
    ; ---- count the characters the window really delivered. In a scripted run
    ;      nobody types, so this must stay 0; it was 34 while the fall-through
    ;      above existed.
    inc  dword [wndChars]
    ; ---- the 'T' that opens the input line also produces a WM_CHAR, and it
    ;      arrives after chat_tick has already opened the line: without this the
    ;      first character of every message would be a stray 't'.
    cmp  dword [chatSwallow], 0
    jne  .char_eat
    ; ---- WM_CHAR only matters while the chat line is open. edx still holds the
    ;      message id here; r8d is wParam (the character).
    cmp  dword [chatOpen], 0
    je   .def
    mov  eax, r8d
    cmp  eax, 13
    je   .char_enter
    cmp  eax, 27
    je   .char_esc
    cmp  eax, 8
    je   .char_back
    cmp  eax, 32
    jb   .def
    cmp  eax, 127
    jae  .def
    mov  ecx, [chatLen]
    cmp  ecx, CHATLEN-1
    jge  .char_eat
    lea  rdx, [chatBuf]
    mov  [rdx + rcx], al
    inc  ecx
    mov  [chatLen], ecx
    mov  byte [rdx + rcx], 0
    jmp  .char_eat
.char_back:
    mov  ecx, [chatLen]
    test ecx, ecx
    jz   .char_eat
    dec  ecx
    mov  [chatLen], ecx
    lea  rdx, [chatBuf]
    mov  byte [rdx + rcx], 0
    jmp  .char_eat
.char_enter:
    lea  rcx, [chatBuf]
    call chat_submit
    jmp  .char_eat
.char_esc:
    mov  dword [chatOpen], 0
    mov  dword [chatLen], 0
    mov  dword [chatHistPos], 0       ; M142: cancel drops the browse cursor
    mov  dword [chatHistDraftLen], 0
    lea  rdx, [chatBuf]
    mov  byte [rdx], 0
.char_eat:
    xor  eax, eax
    add  rsp, 40
    ret

.wheel:
    ; ---- M112/M114: mouse wheel cycles the hotbar only while the game is
    ;      genuinely playable in THIS foreground window: not in chat/pause/
    ;      inventory, not grab/scripted (scriptMode covers selftest, playtest,
    ;      shot, grab), and the window must be the foreground window. wParam
    ;      high word is a signed delta: forward (+) = next slot, backward (-) =
    ;      previous slot; zero is ignored. Any rejected message returns 0
    ;      without touching hotbar_cycle or the selection.
    cmp  dword [chatOpen], 0
    jne  .wheel_eat
    cmp  dword [paused], 0
    jne  .wheel_eat
    cmp  dword [invOpen], 0
    jne  .wheel_eat
    cmp  dword [grabMode], 0
    jne  .wheel_eat
    cmp  dword [scriptMode], 0
    jne  .wheel_eat
    mov  eax, r8d
    sar  eax, 16
    test eax, eax
    jz   .wheel_eat
    mov  [rsp+32], eax              ; save signed delta across GetForegroundWindow
    WINAPI GetForegroundWindow
    cmp  rax, [hwndMain]
    jne  .wheel_eat
    mov  eax, [rsp+32]
    mov  ecx, 1
    test eax, eax
    jns  .wheel_go
    mov  ecx, -1
.wheel_go:
    call hotbar_cycle
.wheel_eat:
    xor  eax, eax
    add  rsp, 40
    ret

.def:
    call qword [p_DefWindowProcA]
    add  rsp, 40
    ret
.resize:
    ; ---- the window was moved or resized. The viewport, the cursor-park point
    ;      and the inventory hit test all derive from these two values, and they
    ;      used to be captured once at startup: resizing left the picture in the
    ;      old rect and made the panel pick the wrong cell.
    mov  [hwndTmp], rcx
    lea  rdx, [rect]
    WINAPI GetClientRect
    mov  eax, [rect+8]
    mov  [vpW], eax
    mov  eax, [rect+12]
    mov  [vpH], eax
    mov  eax, [vpW]
    shr  eax, 1
    mov  [rect], eax
    mov  eax, [vpH]
    shr  eax, 1
    mov  [rect+4], eax
    mov  rcx, [hwndTmp]
    lea  rdx, [rect]
    WINAPI ClientToScreen
    mov  eax, [rect]
    mov  [centerX], eax
    mov  eax, [rect+4]
    mov  [centerY], eax
    ; M109: the centre moved; drop cursor tracking so the next active frame
    ; only re-syncs prev (and may then re-centre against the new centre).
    mov  dword [mouseTrack], 0
    xor  eax, eax
    add  rsp, 40
    ret
.quit:
    ; ---- closing the window: persist the world, then leave immediately.
    ;      (PostQuitMessage alone is not enough here - the frame loop never
    ;      drains WM_QUIT, so the process used to hang on close.)
    cmp  dword [isInteractive], 0
    jne  .quit_nosave
    cmp  dword [saveDone], 0
    jne  .quit_nosave
    mov  dword [saveDone], 1
    call do_save
.quit_nosave:
    mov  ecx, [runFail]             ; M127: a failed probe/migrate save exits nonzero
    WINAPI ExitProcess

; ============================================================================
section .data
szClass     db "VoxelASMClass", 0
szTitle     db "VoxelASM - voxel sandbox in x64 assembly", 0
szLogPath   db "logs\m0.log", 0
szLogSrvPath db "logs\net-server.log", 0
szDumpPath  db "logs\m0.rgba", 0
szSelftest  db "selftest", 0
szPlaytest  db "playtest", 0
szShot      db "shot", 0
szGrab      db "grab", 0
szMigrateArg db "migrate", 0     ; M125: hidden save round-trip for migration check
szInv       db "inv", 0
szPause     db "pause", 0
szDebug     db "debug", 0
szTextArg   db "text", 0
szStockArg  db "stock", 0
szChatArg   db "chat", 0
szNightArg  db "night", 0
szSkyArg    db "sky", 0
skyPitch   dd 0.30             ; M68 "sky" photo: look 17 degrees up
szSunArg    db "sun", 0
szCloudsArg db "clouds", 0
szBreakArg  db "break", 0
szHitArg    db "hit", 0
szFleeArg   db "flee", 0            ; M101: hit without mobFreeze -> cow runs away
sunTime     dd 0.25            ; M83 "sun" photo: noon -> dayFactor 1, sun el 0.80
sunX        dd 21.5            ; clear-sky spot: no tree blocks the +x/+z view cone
sunY        dd 17.0            ; ground top at (21,21) = 17 (base_h, no hills)
sunZ        dd 21.5
sunYaw      dd -2.79159        ; face azimuth pi - 0.35 (opposite the moon)
sunPitch    dd 0.80            ; sun el at noon = skSunElMax * (2*1 - 1)
cloudX      dd 40.5            ; M88 "clouds" photo: map centre, looking up
cloudY      dd 23.0            ; ground top at (40,50): geth=22 -> surface 23
cloudZ      dd 50.5
cloudYaw    dd -0.38           ; face the cloud clusters in the +x/-z sky
cloudPitch  dd 0.78
; M90 "break" photo: map-centre grass (geth(40,40)=24 -> surface 25), looking
; down-forward at the ground ~2.5 blocks ahead
breakX      dd 40.5
breakY      dd 25.0
breakZ      dd 40.5
breakPitch  dd -0.72
; M92 "hit" photo: distance of the cow from the player at the frame-100 punch
hitCowDist  dd 1.7
szLookArg   db "look", 0
szSteadyArg db "steady", 0
szBuildArg  db "build", 0
szHoldArg   db "hold", 0
szCowsArg   db "cows", 0
szCreeperArg db "creeper", 0        ; M123: stand a creeper in the stock photo
szSkeletonArg db "skeleton", 0      ; M128: stand a skeleton in the stock photo
szSpiderArg db "spider", 0          ; M133: stand a spider in the stock photo
szChickenArg db "chicken", 0        ; M136: stand a chicken in the stock photo
szHillsArg  db "hills", 0
szArmorArg  db "armor", 0
szEatArg    db "eat", 0
szCraftArg  db "craft", 0
szCmdArg    db "cmd", 0
szListArg   db "list", 0
szBurnArg   db "burn", 0
szRainArg   db "rain", 0
szBoltArg   db "bolt", 0
szSnowArg   db "snow", 0
szRainEdgeArg db "rainedge", 0
szSnowEdgeArg db "snowedge", 0
rainEdgeDay dd 0.127            ; M77: inside the rain window, fade ~0.467
snowEdgeDay dd 0.447            ; M77: inside the snow window, fade ~0.467
szPondArg   db "pond", 0
szCraftExpect db "CRAFTED PLANKS", 0   ; M76: inv_craft probe compares toastBuf
szCraftExpectStick db "CRAFTED STICK", 0   ; M79: /craft 3 probe
pondX      dd 12.2             ; M66 "pond" photo: dry sand south of the pond
pondY      dd 15.0             ; feet on the flat ground (surface 15)
pondZ      dd 16.6             ; on dry sand one block south of the water
pondYaw    dd -0.205           ; look north across the pond at the glass tower
pondPitch  dd -0.14
wstX40     dd 40.0             ; M74: world_surface_top probe columns
wstZ40     dd 40.0
wstX11     dd 11.0
wstX14     dd 14.0
wstZ8      dd 8.0
wstNeg     dd -0.7
snowTime   dd 0.47             ; M63 "snow" photo dayTime
snowDt     dd 0.016            ; M63 snow probe tick
snowSkyDim dd 0.86
snowSunDim dd 0.90
fadeLo     dd 0.30             ; M77 probe: edge fade must be inside (0.30, 0.60)
fadeHi     dd 0.60
rainTime   dd 0.16             ; M60 "rain" photo dayTime
rainDt     dd 0.016            ; M60 rain probe tick
rainSkyDim dd 0.80
rainSunDim dd 0.88
lightSky   dd 0.55             ; M61 lightning: sky -> white fraction
lightAmb   dd 0.35             ; M61 lightning: ambient lift
burnPitch  dd -0.18             ; M59 "burn" photo pitch
szDemoLine1 db "WELCOME TO VOXELASM", 0
szDemoLine2 db "T OPENS CHAT  /HELP LISTS COMMANDS", 0
szDemoLine3 db "ESC PAUSES, M MUTES, F3 IS THE DEBUG OVERLAY", 0
szDemoLine4 db "/CRAFT 9 CRAFTS A LEATHER TUNIC", 0
szDemoInput db "HELLO THERE", 0
szProbeChat db "HELLO FROM THE OTHER SIDE", 0
szLongrun   db "longrun", 0
szDump      db "dump", 0
dumpMode    dd 0
szMatPath   db "logs\matdump.bin", 0
grabMode    dd 0
migrateMode dd 0                  ; M125: 1 for the hidden save round-trip mode
scriptMode  dd 0                  ; M114/M125: 1 for selftest/playtest/shot/grab/migrate
photoBreak  dd 0                  ; M90: "break" photo, force a dig at frame 100
photoHit    dd 0                  ; M92: "hit" photo, punch the cow at frame 100
photoFlee   dd 0                  ; M101: "flee" photo, punch at frame 96 and let it run
szGrabPath  db "logs\grab.rgba", 0
szShotPath  db "logs\shot.rgba", 0
shotX       dd 11.0
shotY       dd 28.0
shotZ       dd 20.0
shotYaw     dd 0.0
shotPitch   dd -0.45
szKernel32  db "kernel32.dll", 0
isInteractive dd 1
saveDone dd 0
global hotbar, hotbarCount, selBlock, hotbarDur
global dayTime, dayFactor, armorHp, mobFreeze, fwdX, fwdZ
selBlock   dd 0
; ---- the bag starts empty and fills as blocks are dug and picked up. The six
;      slots are the whole inventory, so what you carry is what you can build
;      with - until M23 every slot started with 64 and the E panel handed out
;      64 more of anything it listed.
hotbar     dd 0, 0, 0, 0, 0, 0            ; block type in each of the six slots
hotbarCount dd 0, 0, 0, 0, 0, 0           ; how many are left; 0 empties the slot
mousePrev  dd 0
dropPrev   dd 0                   ; M115: previous Q state for edge detection
align 16
absMask    dd 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF, 0
cobbleBefore dd 0
selSlot    dd 0
vpW       dd 1280
vpH       dd 720
rect      dd 0, 0, 0, 0
matBuf     times 32 dd 0.0
inv16      dd 0.0625
; (hudColors lived here. The hotbar draws atlas icons now and nothing reads this
;  table; keeping dead data the docs still describe is how "the colour table is
;  fine" kept misleading bug hunts.)
inv255     dd 0.003921569
slotW      dd 0.052
slotY0     dd 0.022
slotY1     dd 0.074
slotBg     dd 0.15
slotBgSel  dd 0.42
slotPad    dd 0.008
; ---- inventory panel (E): 4 x 3 grid of every placeable block
half       dd 0.5
dropFwd    dd 0.8                 ; M115: drop spawn distance in front of player
dropUp     dd 1.0                 ; M115: drop spawn height above player's feet
dropMaxX   dd 79.5                ; M117: drop clamp WX-0.5 (world is 80x64x80)
dropMaxY   dd 63.5                ; M117: drop clamp SY-0.5
dropMaxZ   dd 79.5                ; M117: drop clamp WZ-0.5
invGx0     dd 0.308
invGyTop   dd 0.655
invStep    dd 0.105             ; horizontal cell step
invStepY   dd 0.081             ; vertical cell step (M53: 4 rows)
invCell    dd 0.070             ; M53: 4x4 grid needs smaller cells
invDim     dd 0.55
invPanel   dd 0.20
invPanelX0 dd 0.265
invPanelX1 dd 0.735
invPanelY0 dd 0.090             ; M56: 4 recipe rows reach down to 0.106/.140
invPanelY1 dd 0.690
cellBg     dd 0.30
cellBgHi   dd 0.85
cellBgEmpty dd 0.07              ; a block you do not carry
countCell  dd 0.0035             ; hotbar stock digits
countPad   dd 0.006
invTitle    db "INVENTORY", 0
invTitleY   dd 0.660
invTitleCell dd 0.004
invFootY    dd 0.320
invFootCell dd 0.0045
; ---- crafting row along the bottom of the panel (data driven: add a recipe by
;      adding one entry to both tables and bumping the button count)
btnX0      dd 0.300
btnStep    dd 0.135             ; M38: three buttons per row, two rows
btnW       dd 0.120
btnY0      dd 0.262
btnY1      dd 0.302
btnRowDrop dd 0.052              ; second recipe row sits this far lower
btnBg      dd 0.14
btnPadX    dd 0.043
btnPadY    dd 0.003
btnSize    dd 0.034
; ---- M37: five recipes. Each has up to two inputs with counts and one output
;      with a count, because MC's stick/pick recipes are 1 -> N and 2 -> 1.
recipeIn   dd 5, 4, 9, 10, 10, 9, 10, 9, 4, 20, 9, 13  ; log/sand/cobble/planks/planks/cobble/planks/cobble/sand/leather/cobble/sandstone
recipeIn2  dd 0, 0, 0, 0, 16, 16, 0, 0, 0, 0, 6, 0      ; second input (0 = none) / stick (16) / leaves (6)
recipeInN  dd 1, 1, 1, 1, 3, 3, 4, 4, 4, 4, 4, 4        ; how many of the first input
recipeIn2N dd 1, 1, 1, 1, 2, 2, 1, 1, 1, 1, 1, 1        ; how many of the second
recipeOut  dd 10, 8, 1, 16, 17, 18, 11, 12, 13, 22, 14, 15 ; planks/glass/stone/stick/wood/stone pick/workbench/bricks/sandstone/tunic/mossy/chiseled
recipeOutN dd 4, 1, 1, 2, 1, 1, 1, 4, 4, 1, 4, 4        ; how many the craft yields
recipeNeedWb dd 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0     ; recipe 5 (stone pick) needs a workbench nearby
invItems   dd 1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,23   ; M105: 15 blocks + wool 23
icoX0      dd 0.0
icoY0      dd 0.0
icoX1      dd 0.0
icoY1      dd 0.0
icoBlock   dd 1
milli      dd 0.001
quarter    dd 0.125              ; M44: 1/8 for the 8x8 atlas
white      dd 1.0
dim        dd 0.72
chX0       dd 0.470
chX1       dd 0.530
chYH0      dd 0.4985
chYH1      dd 0.5015
align 16
matHud     dd 2.0, 0.0, 0.0, 0.0
           dd 0.0, 2.0, 0.0, 0.0
           dd 0.0, 0.0, -1.0, 0.0
           dd -1.0, -1.0, 0.0, 1.0
placeOk    dd 0
placeQuads dd 0
posOk      dd 0
; player state saved around the frame-108 save/load probe. The probe has to
; move pX outside the world to prove the position is really stored, so the real
; values are parked here and put back afterwards (see the probe itself).
probePX    dd 0.0
probePY    dd 0.0
probePZ    dd 0.0
probePYaw  dd 0.0
probePPitch dd 0.0
szCreateFileA db "CreateFileA", 0
szWriteFileN  db "WriteFile", 0
szCloseHandleN db "CloseHandle", 0

strHead  db "VOXELASM selftest", 13, 10, "frames=", 0
strMs    db 13, 10, "elapsed_ms=", 0
strPf    db 13, 10, "pf=", 0
strDepth db " depth=", 0
strColor db " color=", 0
strGlErr db 13, 10, "gl_error=", 0
strDiff  db 13, 10, "pixels_diff=", 0
strVer   db 13, 10, "gl_version=", 0
strPosX  db 13, 10, "pos_x100=", 0
strPT    db 13, 10, "pt_flag=", 0
strSelSlot db 13, 10, "sel_slot=", 0
strHotC3 db " hot_c3=", 0
strPicked db " picked=", 0
strDropped db " dropped=", 0
strHealth db " health=", 0
strDeaths db " deaths=", 0
strVp db 13, 10, "vp=", 0
strNet db 13, 10, "net=", 0
strNetReconn db " reconnects=", 0
strNetBlk db 13, 10, "netblk=", 0
strPeerPos db " peer=", 0

; ---- text for the interface. Everything here is drawn with the 5x7 font, so
;      it has to stay upper case: char_draw folds, and shouting is the house
;      style of every interface that had to do without letters for 20 sessions.
szDbgX    db "X ", 0
szDbgY    db "Y ", 0
szDbgZ    db "Z ", 0
szDbgHp   db "HP ", 0
szDbgChk  db "CHK ", 0
szDbgNet  db "NET ", 0
szModeServer  db "SERVER", 0
szModeClient  db "CLIENT", 0
szModeOffline db "OFFLINE", 0
szPaused  db "PAUSED", 0
szResume  db "CONTINUE", 0
szQuitTxt db "QUIT", 0
szProbeUpper  db "ABCDEFGHIJKLMNOPQRSTUVWXYZ", 0
szProbeDigits db "0123456789 .,:;!?-+/=<>[]_", 0
; ---- block names, indexed by block id (air .. planks)
szBlkAir    db "AIR", 0
szBlkStone  db "STONE", 0
szBlkDirt   db "DIRT", 0
szBlkGrass  db "GRASS", 0
szBlkSand   db "SAND", 0
szBlkLog    db "LOG", 0
szBlkLeaves db "LEAVES", 0
szBlkWater  db "WATER", 0
szBlkGlass  db "GLASS", 0
szBlkCobble db "COBBLESTONE", 0
szBlkPlanks db "PLANKS", 0
szBlkStick  db "STICK", 0
szBlkWPick  db "WOOD PICK", 0
szBlkSPick  db "STONE PICK", 0
szBlkWork   db "WORKBENCH", 0
szBlkApple  db "APPLE", 0
szBlkBrick  db "STONE BRICKS", 0
szBlkSandstone db "SANDSTONE", 0
szBlkMossy  db "MOSSY COBBLESTONE", 0
szBlkChisel db "CHISELED SANDSTONE", 0
szBlkLeather db "LEATHER", 0
szBlkPork   db "PORKCHOP", 0
szBlkTunic  db "LEATHER TUNIC", 0
szBlkWool   db "WOOL", 0               ; M105 block 23
align 8
blockNames:
    ; 0..15 blocks (14 mossy cobble, 15 chiseled sandstone); 16..22 items; 23 wool
    dq szBlkAir, szBlkStone, szBlkDirt, szBlkGrass, szBlkSand, szBlkLog
    dq szBlkLeaves, szBlkWater, szBlkGlass, szBlkCobble, szBlkPlanks
    dq szBlkWork, szBlkBrick, szBlkSandstone, szBlkMossy, szBlkChisel
    dq szBlkStick, szBlkWPick, szBlkSPick, szBlkApple, szBlkLeather, szBlkPork
    dq szBlkTunic, szBlkWool
; ---- 5x7 ASCII font, glyph n = character (32 + n):
;      space, punctuation, digits, upper case, brackets. Lower case is
;      folded to upper case in char_draw - five columns cannot hold a
;      descender - so 'Health' and 'HEALTH' draw the same pixels.
fontGlyphs:
    db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00   ; 32 'space'
    db 0x04, 0x04, 0x04, 0x04, 0x04, 0x00, 0x04   ; 33 '!'
    db 0x0A, 0x0A, 0x00, 0x00, 0x00, 0x00, 0x00   ; 34 '"'
    db 0x0A, 0x0A, 0x1F, 0x0A, 0x1F, 0x0A, 0x0A   ; 35 '#'
    db 0x04, 0x1E, 0x05, 0x0E, 0x14, 0x0F, 0x04   ; 36 '$'
    db 0x13, 0x13, 0x08, 0x04, 0x02, 0x19, 0x19   ; 37 '%'
    db 0x06, 0x09, 0x05, 0x02, 0x15, 0x09, 0x16   ; 38 '&'
    db 0x04, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00   ; 39 '''
    db 0x08, 0x04, 0x02, 0x02, 0x02, 0x04, 0x08   ; 40 '('
    db 0x02, 0x04, 0x08, 0x08, 0x08, 0x04, 0x02   ; 41 ')'
    db 0x00, 0x04, 0x15, 0x0E, 0x15, 0x04, 0x00   ; 42 '*'
    db 0x00, 0x04, 0x04, 0x1F, 0x04, 0x04, 0x00   ; 43 '+'
    db 0x00, 0x00, 0x00, 0x00, 0x00, 0x04, 0x02   ; 44 ','
    db 0x00, 0x00, 0x00, 0x1F, 0x00, 0x00, 0x00   ; 45 '-'
    db 0x00, 0x00, 0x00, 0x00, 0x00, 0x06, 0x06   ; 46 '.'
    db 0x10, 0x10, 0x08, 0x04, 0x02, 0x01, 0x01   ; 47 '/'
    db 0x0E, 0x11, 0x19, 0x15, 0x13, 0x11, 0x0E   ; 48 '0'
    db 0x04, 0x06, 0x04, 0x04, 0x04, 0x04, 0x0E   ; 49 '1'
    db 0x0E, 0x11, 0x10, 0x08, 0x04, 0x02, 0x1F   ; 50 '2'
    db 0x1F, 0x08, 0x04, 0x08, 0x10, 0x11, 0x0E   ; 51 '3'
    db 0x08, 0x0C, 0x0A, 0x09, 0x1F, 0x08, 0x08   ; 52 '4'
    db 0x1F, 0x01, 0x0F, 0x10, 0x10, 0x11, 0x0E   ; 53 '5'
    db 0x0C, 0x02, 0x01, 0x0F, 0x11, 0x11, 0x0E   ; 54 '6'
    db 0x1F, 0x10, 0x08, 0x04, 0x02, 0x02, 0x02   ; 55 '7'
    db 0x0E, 0x11, 0x11, 0x0E, 0x11, 0x11, 0x0E   ; 56 '8'
    db 0x0E, 0x11, 0x11, 0x1E, 0x10, 0x08, 0x06   ; 57 '9'
    db 0x00, 0x04, 0x04, 0x00, 0x04, 0x04, 0x00   ; 58 ':'
    db 0x00, 0x04, 0x04, 0x00, 0x04, 0x04, 0x02   ; 59 ';'
    db 0x08, 0x04, 0x02, 0x01, 0x02, 0x04, 0x08   ; 60 '<'
    db 0x00, 0x00, 0x1F, 0x00, 0x1F, 0x00, 0x00   ; 61 '='
    db 0x02, 0x04, 0x08, 0x10, 0x08, 0x04, 0x02   ; 62 '>'
    db 0x0E, 0x11, 0x10, 0x08, 0x04, 0x00, 0x04   ; 63 '?'
    db 0x0E, 0x11, 0x1D, 0x15, 0x1D, 0x01, 0x0E   ; 64 '@'
    db 0x04, 0x0A, 0x11, 0x11, 0x1F, 0x11, 0x11   ; 65 'A'
    db 0x0F, 0x11, 0x11, 0x0F, 0x11, 0x11, 0x0F   ; 66 'B'
    db 0x0E, 0x11, 0x01, 0x01, 0x01, 0x11, 0x0E   ; 67 'C'
    db 0x0F, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0F   ; 68 'D'
    db 0x1F, 0x01, 0x01, 0x0F, 0x01, 0x01, 0x1F   ; 69 'E'
    db 0x1F, 0x01, 0x01, 0x0F, 0x01, 0x01, 0x01   ; 70 'F'
    db 0x0E, 0x11, 0x01, 0x1D, 0x11, 0x11, 0x0E   ; 71 'G'
    db 0x11, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11   ; 72 'H'
    db 0x0E, 0x04, 0x04, 0x04, 0x04, 0x04, 0x0E   ; 73 'I'
    db 0x1C, 0x08, 0x08, 0x08, 0x08, 0x09, 0x06   ; 74 'J'
    db 0x11, 0x09, 0x05, 0x03, 0x05, 0x09, 0x11   ; 75 'K'
    db 0x01, 0x01, 0x01, 0x01, 0x01, 0x01, 0x1F   ; 76 'L'
    db 0x11, 0x1B, 0x15, 0x15, 0x11, 0x11, 0x11   ; 77 'M'
    db 0x11, 0x13, 0x15, 0x15, 0x19, 0x11, 0x11   ; 78 'N'
    db 0x0E, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E   ; 79 'O'
    db 0x0F, 0x11, 0x11, 0x0F, 0x01, 0x01, 0x01   ; 80 'P'
    db 0x0E, 0x11, 0x11, 0x11, 0x15, 0x09, 0x16   ; 81 'Q'
    db 0x0F, 0x11, 0x11, 0x0F, 0x05, 0x09, 0x11   ; 82 'R'
    db 0x1E, 0x01, 0x01, 0x0E, 0x10, 0x10, 0x0F   ; 83 'S'
    db 0x1F, 0x04, 0x04, 0x04, 0x04, 0x04, 0x04   ; 84 'T'
    db 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E   ; 85 'U'
    db 0x11, 0x11, 0x11, 0x11, 0x11, 0x0A, 0x04   ; 86 'V'
    db 0x11, 0x11, 0x11, 0x15, 0x15, 0x1B, 0x11   ; 87 'W'
    db 0x11, 0x11, 0x0A, 0x04, 0x0A, 0x11, 0x11   ; 88 'X'
    db 0x11, 0x11, 0x0A, 0x04, 0x04, 0x04, 0x04   ; 89 'Y'
    db 0x1F, 0x10, 0x08, 0x04, 0x02, 0x01, 0x1F   ; 90 'Z'
    db 0x1C, 0x04, 0x04, 0x04, 0x04, 0x04, 0x1C   ; 91 '['
    db 0x01, 0x01, 0x02, 0x04, 0x08, 0x10, 0x10   ; 92 '\'
    db 0x07, 0x04, 0x04, 0x04, 0x04, 0x04, 0x07   ; 93 ']'
    db 0x04, 0x0A, 0x11, 0x00, 0x00, 0x00, 0x00   ; 94 '^'
    db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x1F   ; 95 '_'
fontGlyphCount equ 64
digitR    dd 1.0
digitG    dd 1.0
digitB    dd 1.0
digitA    dd 0.95
sevenF        dd 7.0
dbgRow6       dd 0.725
pauseTitleY   dd 0.655
pauseTitleCell dd 0.010
pauseBtnCell  dd 0.007
pauseGoYc     dd 0.56
pauseQuitYc   dd 0.44
hotNameY      dd 0.115
hotNameCell   dd 0.0055
bigReach      dd 1.0e9
twoF          dd 2.0
fiveF         dd 5.0
hudAspect     dd 0.538772        ; vpH/vpW, refreshed every frame
probeY1       dd 0.800
probeY2       dd 0.700
probeCell     dd 0.006
probeY3       dd 0.600
dbgX      dd 0.02
dbgCell   dd 0.0045
dbgRow1   dd 0.950
dbgRow2   dd 0.905
dbgRow3   dd 0.860
dbgRow4   dd 0.815
dbgRow5   dd 0.770
dbgRowY0  dd 0
dbgMarkR  dd 0.90
dbgMarkG  dd 0.85
dbgMarkB  dd 0.30
szCmdGive   db "/give", 0
szCmdTp     db "/tp", 0
szCmdTime   db "/time", 0
szCmdCraft  db "/craft", 0
szCmdSummon db "/summon", 0
szCmdWeather db "/weather", 0
szCmdFill   db "/fill", 0
szCmdHeal   db "/heal", 0
szCmdClear  db "/clear", 0
szCmdHelp   db "/help", 0
szChatGiven db "GAVE ITEMS", 0
szChatTp    db "TELEPORTED", 0
szChatTime  db "TIME SET", 0
; ---- M132: /help is two lines (each <= 71 chars + NUL, CHATLEN=72)
szChatHelp  db "/GIVE 1-23 N /TP X Y Z /TIME N /CRAFT N /SUMMON M /WEATHER C/R/S", 0
szChatHelp2 db "/FILL /HEAL /CLEAR", 0
szChatUnknown db "UNKNOWN COMMAND", 0
szChatBadGive db "GIVE NEEDS ITEM 1-23 AND COUNT", 0
szChatBadTp   db "TP NEEDS X Y Z", 0
szChatBadFull db "GIVE FAILED - BAG FULL", 0
szChatBadCount db "COUNT 1-384", 0
; ---- M131: bounded /fill replies (each <= 71 chars + NUL, CHATLEN=72)
szChatFilled   db "FILLED", 0
szChatFillNeeds db "FILL NEEDS X1 Y1 Z1 X2 Y2 Z2 ID", 0
szChatFillBad  db "FILL BAD COORDS OR ID", 0
szChatFillTooBig db "FILL FAILED - AREA TOO BIG", 0
; ---- M132: /heal and /clear replies (each <= 71 chars + NUL)
szChatHealed   db "HEALED", 0
szChatHealArgs db "HEAL TAKES NO ARGUMENTS", 0
szChatCleared  db "CLEARED", 0
szChatClearArgs db "CLEAR TAKES NO ARGUMENTS", 0
szChatCraftFail db "CRAFT FAILED - MATERIALS, WORKBENCH OR SPACE", 0
szChatBadRecipe db "CRAFT NEEDS RECIPE 0-11 OR A NAME", 0
; ---- M124: /summon mobs; the reply name comes from this one table
szSummonedPrefix db "SUMMONED ", 0
szChatSummonNeeds db "SUMMON NEEDS PIG/ZOMBIE/COW/SHEEP/CREEPER/SKELETON/SPIDER/CHICKEN", 0
szChatSummonFull db "SUMMON FAILED - MOB FULL", 0
; ---- M126: /weather forced override; matching names and replies share one table
szWeatherClear db "CLEAR", 0
szWeatherRain  db "RAIN", 0
szWeatherSnow  db "SNOW", 0
szWeatherClearReply db "WEATHER CLEAR", 0
szWeatherRainReply  db "WEATHER RAIN", 0
szWeatherSnowReply  db "WEATHER SNOW", 0
szChatWeatherNeeds db "WEATHER NEEDS CLEAR/RAIN/SNOW", 0
align 8
weatherNames:
    dq szWeatherClear, szWeatherRain, szWeatherSnow
weatherReplies:
    dq szWeatherClearReply, szWeatherRainReply, szWeatherSnowReply
szMobPig     db "PIG", 0
szMobZombie  db "ZOMBIE", 0
szMobCow     db "COW", 0
szMobSheep   db "SHEEP", 0
szMobCreeper db "CREEPER", 0
szMobSkeleton db "SKELETON", 0
szMobSpider  db "SPIDER", 0
szMobChicken db "CHICKEN", 0
align 8
summonNames:
    dq szMobPig, szMobZombie, szMobCow, szMobSheep, szMobCreeper, szMobSkeleton, szMobSpider, szMobChicken
summonProbeNames:
    dq szMobPig, szMobZombie, szMobCow, szMobSheep, szMobCreeper, szMobSkeleton, szMobSpider, szMobChicken
; ---- M81: player-facing "/craft" recipe list.  KEEP IN SYNC with recipeOut /
;      blockNames below (order and names must match recipes 0..11); the probe
;      only checks that 3 lines are added, not their text.
szRecipes1  db "CRAFT 0 PLANKS 1 GLASS 2 STONE 3 STICK 4 WOOD PICK 5 STONE PICK", 0
szRecipes2  db "6 WORKBENCH 7 STONE BRICKS 8 SANDSTONE 9 LEATHER TUNIC", 0
szRecipes3  db "10 MOSSY COBBLESTONE 11 CHISELED SANDSTONE", 0
szProbeGive db "/give 9 7", 0
szProbeCraftCmd db "/craft 3", 0
szProbeCraftBad db "/craft 42", 0
szProbeCraftFail db "/craft 9", 0
szProbeCraftWrap db "/craft 4294967299", 0   ; M80: wraps to 3 without the overflow guard
szProbeGiveWrap db "/give 9 4294967297", 0    ; M80: wraps to count 1 without the guard
szProbeCraftStick db "/craft stick", 0     ; M81: recipe by output name
szProbeCraftWbName db "/craft workbench", 0   ; M81: valid name, fails on materials
szProbeCraftList db "/craft", 0            ; M81: no argument -> 3-line recipe list
szProbeCraftUnknown db "/craft foo", 0     ; M81: unknown name
szProbeCraftPad db "/craft stick                    ", 0   ; M82: 5 + 20 spaces = raw 25
szProbeCraftJunk1 db "/craft 3x", 0      ; M99: trailing junk after the number
szProbeCraftJunk2 db "/craft 3 4", 0     ; M99: extra argument
szProbeCraftJunk3 db "/craft 3.5", 0     ; M99: decimal tail
szProbeTimeWrap db "/time 4294967296", 0   ; M82: overflowed /time -> help text, time kept
szProbeTimeEmpty db "/time", 0              ; M84: no digits -> help text, time kept
szProbeTimeJunk db "/time 50x", 0           ; M84: trailing junk -> help text, time kept
szProbeGiveBig db "/give 9 5000", 0
szProbeTp   db "/tp 30 26 30", 0
szProbeTpFar db "/tp 5000 9000 5000", 0
; M94: malformed whole-argument forms that must be rejected without effect
szProbeBadGive1 db "/give", 0
szProbeBadGive2 db "/give x 7", 0
szProbeBadGive3 db "/give 9 7x", 0
szProbeBadGive4 db "/give 9 7 8", 0
szProbeBadGive5 db "/give 9", 0
szProbeBadGive6 db "/give 0 5", 0   ; M95: air is not giveable
szProbeBadTp1 db "/tp", 0
szProbeBadTp2 db "/tp 60", 0
szProbeBadTp3 db "/tp 60 26", 0
szProbeBadTp4 db "/tp 60 26 60x", 0
szProbeBadTp5 db "/tp 60 26 60 1", 0
szProbeBadTp6 db "/tp x 26 60", 0
szProbeBadTp7 db "/tp", 0, "60 26 60", 0
    ; M95: a stale chat-buffer tail after the NUL; with the old +4 offset
    ; the parser read "60 26 60" and teleported instead of refusing.
szProbeTpNoSpace db "/tp30 26 30", 0  ; M95: prefix leniency, x must be 30
szProbeGiveFull db "/give 15 1", 0     ; M95: into a deliberately full bag
szNeedPick  db "STONE NEEDS A PICKAXE", 0
szToastEquip db "TUNIC EQUIPPED", 0
szToastApple db "ATE APPLE", 0
szToastPork  db "ATE PORKCHOP", 0
szToastFull  db "HEALTH FULL", 0
szCrafted    db "CRAFTED ", 0
szToastRepair db "TUNIC REPAIRED", 0   ; M134: leather right-click repair feedback
szRepairExpect db "TUNIC REPAIRED", 0  ; M134: probe compares the live toast bytes to this
chatOpen    dd 0
chatPrev    dd 0
chatLen     dd 0
wndChars    dd 0                    ; WM_CHARs the window delivered (scripted: 0)
chatRx      dd 0                    ; chat lines that arrived over the wire
chatSent    dd 0                    ; the playtest line went out once
chatBuf     times CHATLEN db 0
cmdTok      times 24 db 0       ; M81: upper-cased "/craft <name>" argument (chatBuf block is .data)
chatLines   times CHATMAX*CHATLEN db 0
; ---- M142: chat input history (runtime only, zero-initialized, never saved)
global chatHistBuf, chatHistDraft, chatHistTotal, chatHistPos, chatHistDraftLen
chatHistBuf      times CHATHIST_N*CHATLEN db 0
chatHistDraft    times CHATLEN db 0
chatHistTotal    dd 0
chatHistPos      dd 0
chatHistDraftLen dd 0
chatCount   dd 0
chatHold    dd 0
chatX       dd 0.030
chatY0      dd 0.150
chatCell    dd 0.0045
chatStep    dd 0.032
chatGive    dd 0
chatGiveBig dd 0
chatTp      dd 0
chatTpClamp dd 0
debugOn   dd 0
textProbe dd 0
stockDemo dd 0
chatDemo  dd 0
f3Prev    dd 0
szServer  db "server", 0
szConnect db "connect", 0
szLoopback db "127.0.0.1", 0
paused    dd 0
pausePrev dd 0
muted     dd 0
mutePrev  dd 0
pauseBg   dd 0.02, 0.02, 0.03
alphaCutoff dd 0.05
global netStarted, netIsServer, netWant, hurtFlash
netWant dd 0
netStarted dd 0
netIsServer dd 0
frameLimit dd 120
scratchProbe dd 0
zdist30     dd 0
zdist110    dd 0
biteProof   dd 0
zdist96     dd 0
pathX100    dd 0
pathStepUps dd 0
mobFleeProof dd 0
mobFleeDiagProof dd 0
sprintProof dd 0
sneakProof dd 0
sneakEdgeProof dd 0
mouseProof dd 0
wheelProof dd 0
dropProof  dd 0
pathDetours dd 0
pausePanel dd 0.18, 0.18, 0.20
btnGo     dd 0.20, 0.62, 0.24
btnQuit   dd 0.66, 0.16, 0.16
pauseMx   dd 0.5
pauseMy   dd 0.5
pauseClickPrev dd 0
pauseDim    dd 0.62
pausePanelX0 dd 0.30
pausePanelX1 dd 0.70
pausePanelY0 dd 0.30
pausePanelY1 dd 0.70
pbtnX0     dd 0.36
pbtnX1     dd 0.64
pbtnGoY0   dd 0.52
pbtnGoY1   dd 0.60
pbtnQuitY0 dd 0.40
pbtnQuitY1 dd 0.48
hpFull    dd 0.90, 0.16, 0.16
hpEmpty   dd 0.24, 0.08, 0.08
hpCellW   dd 0.010
hpY0      dd 0.084
hpY1      dd 0.094
armorFull dd 0.55, 0.72, 0.88       ; M56: worn tunic pips
armorBg   dd 0.20, 0.24, 0.30       ; spent pips
armorW    dd 0.008
armorY0   dd 0.072
armorY1   dd 0.079
strPosY  db " pos_y100=", 0
strPosZ  db " pos_z100=", 0
strMobs  db 13, 10, "mobs=", 0
strPigX  db " pig_x100=", 0
strPigZ  db " pig_z100=", 0
strPigMoved db " pig_moved=", 0
strZombies  db " zombies=", 0
strMobHurt  db " mob_hurt=", 0
strZ30      db " z_d30=", 0
strZ96      db " z_d96=", 0
strBiteHp   db " mob_bite_hp=", 0
strZTicks   db " z_ticks=", 0
strPath     db " path_x100=", 0
strPathStep db " path_step=", 0
strPathGo   db " path_go=", 0
strSfxN     db " sfx_n=", 0
strGroans   db " groans=", 0
strOutline  db " outline=", 0
strMobHits  db " mob_hits=", 0
strMobKill  db " mob_kill=", 0
strMobFlee  db " mob_flee=", 0
strMobFleeD db " mob_flee_d=", 0
strSprint   db " sprint=", 0
strSneak    db " sneak=", 0
strSneakEdge db " sneak_edge=", 0
strMouse  db " mouse=", 0
strWheel  db " wheel=", 0
strDrop   db " drop=", 0
strSheep    db " sheep=", 0
strWool     db " wool=", 0
strCreeper  db " creeper=", 0
strSummon   db " summon=", 0
strWeather  db " weather=", 0
strSkeleton db " skeleton=", 0
strGiveAll  db " giveall=", 0
strFill     db " fill=", 0
strQol      db " qol=", 0
strSpider   db " spider=", 0
strRepair   db " repair=", 0
strChicken  db " chicken=", 0
strNatChick db " natchick=", 0
strHotkeys  db " hotkeys=", 0
strDropStack db " dropstack=", 0
strTimeName db " timename=", 0
strPickBlock db " pickblock=", 0
strChatHist db " chathist=", 0
strTprel    db " tprel=", 0
strMob5     db " mob5x=", 0
strQuads db 13, 10, "quads=", 0
strTexLoaded db 13, 10, "tex_loaded=", 0
strCensus db 13, 10, "census(sand,log,leaves,water,glass)=", 0
strTrans  db 13, 10, "trans_quads=", 0
strLeaf   db 13, 10, "leaf_quads=", 0
strLeafTile db " leaf_tile=", 0
strSand   db 13, 10, "sand_fell=", 0
strSave   db 13, 10, "save_bytes=", 0
strLoadOk db " load_ok=", 0
strReload db " reload_ok=", 0
strSel    db 13, 10, "sel_block=", 0
strPlace  db " place_ok=", 0
strPlaceQuads db " place_quads=", 0
strPos    db " pos_ok=", 0
strTexStage db " tex_stage=", 0
strFaces db 13, 10, "faces(+y,-y,+x,-x,+z,-z)=", 0
strLit   db 13, 10, "lit,shadow_faces=", 0
strTexErr db " tex_error=", 0
strChunks db 13, 10, "chunks=", 0
strDrawn  db " drawn_chunks=", 0
strFrameMs db " frame_ms_total=", 0
strTrace db 13, 10, "y30,y60,y90,vy90=", 0
strCollide db 13, 10, "collide_inside=", 0
strCollideAir db " collide_air=", 0
strHit   db 13, 10, "hit=", 0
strComma db ",", 0
strBlkB  db " block_before=", 0
strBlkA  db " block_after=", 0
strPickupOk   db 13, 10, "pickup_n=", 0
strInvStack   db 13, 10, "inv_stack=", 0
strInvEmpty   db " inv_empty=", 0
strInvCraft   db " inv_craft=", 0
strInvPick    db " inv_pick=", 0
strInvPick2   db " inv_pick2=", 0
strInvHard    db " inv_hard=", 0
strInvDur     db " inv_dur=", 0
strRegen      db " regen=", 0
strInvMine    db " mine_steps=", 0
strInvEat     db " inv_eat=", 0
strLeafApples db " leaf_apples=", 0
strNightSpawn db " night_spawn=", 0
strBurn       db " burn=", 0
strRain       db " rain=", 0
strSnow       db " snow=", 0
strInvTool    db " inv_tool=", 0
strInvRcp     db " inv_rcp=", 0
strInvBrick   db " inv_brick=", 0
strInvSst     db " inv_sst=", 0
strArmor      db " armor=", 0
strInvMossy   db " inv_mossy=", 0
strInvChis    db " inv_chis=", 0
strMobDrop    db " mob_drop=", 0
strKillDrop   db " kill_drop=", 0
strInvSaved   db " inv_saved=", 0
strSun       db 13, 10, "sun=", 0
strSky       db " sky=", 0
strChatLines  db " chat_lines=", 0
strChatLenLog db " chat_len=", 0
strWndChars db " chat_chars=", 0
strChatRx    db " chat_rx=", 0
strChatGive   db " chat_give=", 0
strChatTp     db " chat_tp=", 0
strChatTpClamp db " chat_tpclamp=", 0
strChatBig    db " chat_deny=", 0
strMobSaved   db " mob_saved=", 0
strItemSaved  db " item_saved=", 0
strDaySaved   db " day_saved=", 0
strCows       db " cows=", 0
strDurLoaded  db " dur_loaded=", 0
strSstSaved   db " sst_saved=", 0
strArmorSaved db " armor_saved=", 0
strDecoSaved  db " deco_saved=", 0
strDayX       db " day_x1000=", 0
strSaveMode   db 13, 10, "save_mode=", 0
strSaveAtomic db " atomic=", 0
strSaveBak    db " bak=", 0
strLoadBak    db " load_bak=", 0
strBakRecover db " bak_recover=", 0
strFont  db 13, 10, "font_glyphs=", 0
strProbe db " text_probe=", 0
strLen   db 13, 10, "len=", 0
strStatusOk   db 13, 10, "status=OK", 13, 10, 0
strStatusFail db 13, 10, "status=FAIL (see load_ok/reload_ok/place_ok/pos_ok)", 13, 10, 0

align 16
matProj:
    dd 0.8034, 0.0, 0.0, 0.0
    dd 0.0, 1.4282, 0.0, 0.0
    dd 0.0, 0.0, -1.0005, -1.0
    dd 0.0, 0.0, -0.10003, 0.0

skyR       dd 0.62
skyG       dd 0.78
skyB       dd 1.0
; ---- day/night: dayTime wraps 0..1 over dayRate seconds^-1, dayFactor is the
;      sun height mapped to 0..1, and the sky colour fades between the night
;      and day versions. The fog is tinted to match so the horizon melts away.
; ---- M126: runtime-only forced weather (never saved): 0 natural, 1 clear, 2 rain, 3 snow
weatherForce dd 0
dayTime    dd 0.28
probeDay   dd 0.30             ; M42: dayTime used by the save round-trip probe.
                               ; M44: kept close to morning on purpose: if a
                               ; .bak copy ever fails and the recovered save
                               ; still carries this value, sun stays ~98 instead
                               ; of flipping the scene to night mid-selftest
                               ; (seen once: sun=39 when CopyFileA flaked).
dayRate    dd 0.008
dayFactor  dd 1.0
mobFreeze  dd 0                 ; M59: burn photo only - freeze the herd
armorHp    dd 0                 ; M56: leather tunic points left (0 = not worn)
nightSkyR  dd 0.02
nightSkyG  dd 0.03
nightSkyB  dd 0.09
skyNowR    dd 0.62
skyNowG    dd 0.78
skyNowB    dd 1.0
fogColor   dd 0.62, 0.78, 1.0, 1.0
fogDensity dd 0.015
; ---- M27 sun scale: the light model ambient, and the range it sweeps
sunMul     dd 1.0
sunAmb     dd 1.0, 1.0, 1.0, 1.0
sunNight   dd 0.28
sunRange   dd 0.72
nightTime  dd 0.75
lookPitch  dd -0.45               ; "look" demo: about 26 degrees down
camSteady  dd 0                   ; "steady" demo: no selftest camera spin
; ---- M29 feedback: damage flash and the block outline
chatSwallow dd 0
hwndMain   dq 0
hurtFlash  dd 0.0
hurtAlpha  dd 0.0
hurtTint   dd 1.0, 0.18, 0.12
flashFade  dd 3.0
flashAlpha dd 0.45
lineEps    dd 0.004
lineWidth  dd 2.0
lineAlpha  dd 0.70
outlineFrames dd 0
; ---- the twelve edges of a unit cube as 24 corners (dx,dy,dz each 0 or 1):
;      bottom square, top square, four verticals
outlineTbl:
    db 0,0,0, 1,0,0
    db 1,0,0, 1,0,1
    db 1,0,1, 0,0,1
    db 0,0,1, 0,0,0
    db 0,1,0, 1,1,0
    db 1,1,0, 1,1,1
    db 1,1,1, 0,1,1
    db 0,1,1, 0,1,0
    db 0,0,0, 0,1,0
    db 1,0,0, 1,1,0
    db 1,0,1, 1,1,1
    db 0,0,1, 0,1,1

twoPiMain  dd 6.2831853
one        dd 1.0
ms2sec     dd 0.001
entDt      dd 0.0166667
dtMax      dd 0.05               ; M111: interactive dt hitch clamp (s)
qpcFreq    dq 10000000           ; M111: QueryPerformanceFrequency (counts/s), overwritten at startup
qpcOk      dd 0                   ; M114: 1 = QPF succeeded with freq>0; 0 = GetTickCount64 ms fallback
stepInterval dd 0.38
stepTimer  dd 0.0
sfxDig     db "assets\sfx\dig.wav", 0
sfxPlace   db "assets\sfx\place.wav", 0
sfxStep    db "assets\sfx\step.wav", 0
sfxHit     db "assets\sfx\hit.wav", 0
sfxHurt    db "assets\sfx\hurt.wav", 0
sfxZombie  db "assets\sfx\zombie.wav", 0
sfxDeath   db "assets\sfx\death.wav", 0
sfxThunder db "assets\sfx\thunder.wav", 0
sfxPlays   dd 0
cullBehind dd -18.0
cullS      dd 0.0
cullC      dd 0.0
cullCp     dd 0.0
fwdX       dd 0.0
fwdZ       dd 0.0
zero       dd 0.0
; (camDist lived here: the old shot-camera translate after .nodump, removed.)
rad2deg    dd 57.29578
hundred    dd 100.0
probeZ0    dd 9.5
regenT     dd 0.0              ; M41: seconds since the last heal step
regenEvery dd 1.5
oneTenth   dd 0.1
thousandF  dd 1000.0
; ---- M43: hold-to-mine state
mineProg   dd 0.0
mineTX     dd -999
mineTY     dd 0
mineTZ     dd 0
mineTable  dd 0.2, 3.0, 0.6, 0.7, 0.5, 1.4, 0.25, 0.0, 0.5, 2.5, 1.0, 1.2, 2.5, 0.8, 2.5, 0.8
           dd 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.6   ; M105: ids 16..22 unused, 23 wool (hand)
barX0      dd 0.40
barW       dd 0.20
barY0      dd 0.452
barH       dd 0.012
barBgA     dd 0.50
barFgA     dd 0.85
pointSix   dd 0.6
demoFX     dd 0.0
demoFZ     dd 0.0
mineQuarter dd 0.25             ; M51: stone pick breaks stone/cobble/bricks in a quarter
burnDt     dd 0.2               ; M54: 1.4 + 0.2 s crosses the 1.5 s burn tick
demoCowIdx dd -1
demoZombieIdx dd -1
demoCreeperIdx dd -1
demoSkeletonIdx dd -1
demoSpiderIdx dd -1
demoChickenIdx dd -1
hillX      dd 53.5             ; M52 review: tree-free column SW of the NE hill;
hillY      dd 20.0             ; feet on the surface: geth(53,51)=19 -> top block 19
hillZ      dd 51.5
hillYaw    dd -2.36
hillPitch  dd 0.35
mineDt     dd 0.0
mineMsgShown dd 0
toastDur   dd 2.5              ; M65: transient HUD message lifetime (s)
toastY     dd 0.305            ; M67/M69: toast spans .28225..0.32775, clears all 4 chat rows
                               ; (row 3 top .150+3*.032+7*.0045 = .2775) and the hotbar label
toastCell  dd 0.0065
toastFade  dd 0.4              ; M67: alpha fades over the last 0.4 s
toastR     dd 1.0
toastG     dd 0.90
toastB     dd 0.55
toastA     dd 1.0
; ---- M47: night zombie spawner
nightT     dd 0.0
nightRng   dd 7
nightStep  dd 0.00613592315         ; 2*pi/1024
nightDark  dd 0.35
nightEvery dd 8.0
creeperSpawnSeq dd 0           ; M123: successful night spawns so far (not saved)
thirtySix  dd 36.0
threeTwentyFour dd 324.0
appleRng   dd 1                  ; M45: leaf-drop LCG state (seeded for the selftest)
mouseSens  dd 0.0025
mouseWarp  dd 160               ; M111: screen-edge margin (clamped to screen/4)
mousePrevX dd 0                 ; M109: last sampled cursor x for relative look
mousePrevY dd 0                 ; M109: last sampled cursor y for relative look
mouseTrack dd 0                 ; M109: 0 = next active frame only syncs prev
million    dd 1000000.0         ; M109: mouse_probe scale for the 1 px delta
pitchMin   dd -1.5
pitchMax   dd 1.5
poseX      dd 24.5
poseY      dd 26.0
poseZ      dd 24.5
posePitch  dd -1.0
one62      dd 1.62
overviewY  dd 28.0
overviewPitch dd -0.45
solidX     dd 8.5
solidY     dd 10.0
solidZ     dd 8.5
airY       dd 40.0
spinStep   dd 0.35
tiltX      dd -22.0
negCenter  dd -8.0
negCenterY dd -12.0
; M105 wool_probe: ids world_set_block must reject as non-blocks
wpBadIds   db 16, 17, 18, 19, 20, 21, 22, 24, 0
; ---- M123 creeper_probe: synthetic stone arena 22..29 x 41..48 at y=54
cpX255     dd 25.5
cpX225     dd 22.5              ; M125 scheduler probe: sheep safely off the blast
cpY55      dd 55.0
cpZ425     dd 42.5
cpZ445     dd 44.5
cpZ465     dd 46.5
cpZ495     dd 49.5
cpZ505     dd 50.5
cpY574     dd 57.4
cpY576     dd 57.6
cpPhotoDist dd 2.0              ; M123 "creeper" photo: blocks ahead of the player
spiderPhotoDist dd 3.6          ; M133 "spider" photo: low body clear of HUD
spiderPhotoShift dd 0.85        ; M133: camera-left offset off the dark trunk
chickenPhotoDist dd 2.8         ; M136 "chicken" photo: clears the HUD/toast strip
chickenPhotoShift dd 0.35       ; M136: camera-left offset off the crosshair
; ---- M124 summon_spawn / summon_probe constants
summonDist   dd 2.0
summonHalf   dd 0.5
summonEps    dd 0.001
summonYawEps dd 0.01
summonYawMax dd 3.15
summonProbeX dd 40.5
summonProbeZ dd 40.5
summonProbeSpawnX dd 40.5
summonProbeSpawnZ dd 38.5
summonProbeCmdPrefix db "/summon ", 0
summonProbeHelpNeedle db "SUMMON", 0
summonProbeHelp db "/help", 0
; ---- malformed /summon arguments: all must be refused without touching mobs
szSummonBad1 db "/summon", 0
szSummonBad2 db "/summon   ", 0
szSummonBad3 db "/summon dragon", 0
szSummonBad4 db "/summon 123", 0
szSummonBad5 db "/summon pig zombie", 0
szSummonBad6 db "/summon pig 1", 0
szSummonBad7 db "/summonpig", 0
szSummonBad8 db "/summon sheepx", 0
align 8
summonBadTable:
    dq szSummonBad1, szSummonBad2, szSummonBad3, szSummonBad4
    dq szSummonBad5, szSummonBad6, szSummonBad7, szSummonBad8
summonBadCount equ 8
align 4
; x, z, yaw, expected clamped x, expected clamped z
summonBoundaryCases:
    dd 0.5, 0.5, 0.0, 0.5, 0.5
    dd 79.5, 79.5, -1.5707963, 79.5, 79.5
    dd 40.5, 79.5, 3.14159265, 40.5, 79.5
; ---- M126 weather_probe inputs (mixed case / trailing spaces / 8 bad forms)
szProbeWeatherRain db "/weather rAiN   ", 0
szProbeWeatherSnow db "/weather SNOW   ", 0
szProbeWeatherClear db "/weather clear", 0
weatherProbeHelp db "/help", 0
weatherProbeHelpNeedle db "WEATHER", 0
wpNearWrap   dd 7.999
wpWrapLo     dd 0.0
wpWrapHi     dd 0.05
szWeatherBad1 db "/weather", 0
szWeatherBad2 db "/weather    ", 0
szWeatherBad3 db "/weather fog", 0
szWeatherBad4 db "/weather 123", 0
szWeatherBad5 db "/weather rain snow", 0
szWeatherBad6 db "/weatherrain", 0
szWeatherBad7 db "/weather rAin{", 0
szWeatherBad8 db "/weather [LEAR", 0
align 8
weatherBadTable:
    dq szWeatherBad1, szWeatherBad2, szWeatherBad3, szWeatherBad4
    dq szWeatherBad5, szWeatherBad6, szWeatherBad7, szWeatherBad8
weatherBadCount equ 8

; ---- M128 skeleton_probe inputs / tolerances
skpCmdSummonSkeleton db "/summon skeleton", 0
skpReplySkeleton db "SUMMONED SKELETON", 0
skpNightExpect db 1, 1, 4, 1, 5, 6
align 4
skpDt             dd 0.0166667
skpHalf           dd 0.5
skpTwo            dd 2.0
skpOnePointFive   dd 1.5
skpDtRefill       dd 1.6
skpOnePointThree  dd 1.3
skpOnePointTwo    dd 1.2
skpTorsoY         dd 1.0
skpHeadAimY       dd 1.72
skpFive           dd 5.0
skpX40            dd 40.5
skpY26            dd 26.0
skpZ40            dd 40.5
skpX35            dd 35.5
skpY265           dd 26.5
skpChaseDX        dd 12.01
skpEps            dd 0.001
skpVxThresh       dd -11.0
skpVzAbs          dd 0.01
skpSpeedLo2       dd 143.0
skpSpeedHi2       dd 145.0
skpMoveLo         dd 0.01
skpMoveHi         dd 0.04
skpPosTwelve      dd 12.0
skpNegTwelve      dd -12.0
skpLife3          dd 3.0
skpLifeShort      dd 0.05
skpDtTenth        dd 0.1

; ---- M129 giveall_probe inputs: malformed /give cases + /help needle
szGaBad1 db "/give 0 1", 0
szGaBad2 db "/give 24 1", 0
szGaBad3 db "/give 16", 0
szGaBad4 db "/give 16 0", 0
szGaBad5 db "/give 16 385", 0
szGaBad6 db "/give 16 1x", 0
szGaBad7 db "/give 16 1 2", 0
szGaBad8 db "/give -1 1", 0
szGaBad9 db "/give 17 4294967297", 0
szGaBad10 db "/give 23 1.5", 0
align 8
gaBadCmds:
    dq szGaBad1, szGaBad2, szGaBad3, szGaBad4, szGaBad5
    dq szGaBad6, szGaBad7, szGaBad8, szGaBad9, szGaBad10
gaBadErrs:
    dq szChatBadGive, szChatBadGive, szChatBadGive, szChatBadCount, szChatBadCount
    dq szChatBadGive, szChatBadGive, szChatBadGive, szChatBadCount, szChatBadGive
gaHelpCmd    db "/help", 0
gaHelpNeedle db "/GIVE 1-23 N", 0

; ---- M131 fill_probe inputs: 4 success commands + 24 bad cases + /help
fpHelpCmd    db "/help", 0
fpHelpNeedle db "FILL", 0
; ---- M132 qol_probe inputs: /heal, /clear, /help and bad forms
qolCmdHeal    db "/heal", 0
qolCmdHealPad db "/heal   ", 0
qolCmdClear   db "/clear", 0
qolCmdClearPad db "/clear   ", 0
qolCmdHelp    db "/help", 0
qolHealBad1   db "/heal x", 0
qolHealBad2   db "/heal 1 2", 0
qolHealBad3   db "/heal 20", 0
qolHealBad4   db "/heal0", 0
qolHealBad5   db "/heal 5x", 0
qolHealBad6   db "/heal   x", 0
qolClearBad1  db "/clear x", 0
qolClearBad2  db "/clear 1", 0
qolClearBad3  db "/clear 3x", 0
qolClearBad4  db "/clearx", 0
qolClearBad5  db "/clear   x", 0
qolClearBad6  db "/clear 1 2", 0
qolGive1      db "/give 17 1", 0
qolGive2      db "/give 18 1", 0
qolGive3      db "/give 16 2", 0
qolGive4      db "/give 19 3", 0
qolGive5      db "/give 10 4", 0
qolGive6      db "/give 23 5", 0
qolNeedleGive  db "GIVE", 0
qolNeedleTp    db "TP", 0
qolNeedleTime  db "TIME", 0
qolNeedleCraft db "CRAFT", 0
qolNeedleSummon db "SUMMON", 0
qolNeedleWeather db "WEATHER", 0
qolNeedleHealClear db "/HEAL /CLEAR", 0
qolNeedleFill  db "FILL", 0
align 8
qolHealBadCmds:
    dq qolHealBad1, qolHealBad2, qolHealBad3
    dq qolHealBad4, qolHealBad5, qolHealBad6
qolClearBadCmds:
    dq qolClearBad1, qolClearBad2, qolClearBad3
    dq qolClearBad4, qolClearBad5, qolClearBad6
qolGiveCmds:
    dq qolGive1, qolGive2, qolGive3, qolGive4, qolGive5, qolGive6
; ---- M133 spider_probe inputs / tolerances
sdCmdSummonSpider   db "/summon spider", 0
sdReplySummonSpider db "SUMMONED SPIDER", 0
align 4
sdDt             dd 0.05
sdSix            dd 6.0
sdOne            dd 1.0
sdPointFour      dd 0.4
sdTwoPointFour   dd 2.4
sdThreePointFour dd 3.4
sdPointTwelve    dd 0.12
sdOnePointFive   dd 1.5
sdPointFive      dd 0.5
sdOnePointTwo    dd 1.2
sdEps            dd 0.001
sdTwoPointOne    dd 2.1
sdBiteAfter      dd 0.95
sdPointSix       dd 0.6
sdTenHalf        dd 10.5
sdTwelve         dd 12.0
sdFourteenHalf   dd 14.5
szFillOk1 db "/fill 70 50 70 72 51 71 12", 0
szFillOk2 db "/fill 72 51 71 70 50 70 23", 0
szFillOk3 db "/fill   69   50   70   72   51   71   23   ", 0
szFillOk4 db "/fill 60 48 70 75 55 73 12", 0
align 8
fillOkCmds:
    dq szFillOk1, szFillOk2, szFillOk3, szFillOk4
fillOkBoxes:
    dd 70,72,50,51,70,71,12
    dd 70,72,50,51,70,71,23
    dd 69,72,50,51,70,71,23
    dd 60,75,48,55,70,73,12
szFb1  db "/fill 70 50 70 72 51 71", 0
szFb2  db "/fill", 0
szFb3  db "/fill    ", 0
szFb4  db "/fill70 50 70 72 51 71 12", 0
szFb5  db "/fill 70 50 70 70 50 70 12 9 9", 0
szFb6  db "/fill 70 50 70 70 50 70 x", 0
szFb7  db "/fill 70 5x 70 72 51 71 23", 0
szFb8  db "/fill 70 50 70 70 50 70 -1", 0
szFb9  db "/fill -1 50 70 72 51 71 12", 0
szFb10 db "/fill 70 50 70 70 50 70 23x", 0
szFb11 db "/fill 70 50 70 72 51 71 1.5", 0
szFb12 db "/fill 4294967297 50 70 72 51 71 12", 0
szFb13 db "/fill 70 50 70 72 51 71 4294967297", 0
szFb14 db "/fill 80 50 70 72 51 71 12", 0
szFb15 db "/fill 70 50 70 80 51 71 12", 0
szFb16 db "/fill 70 64 70 72 51 71 12", 0
szFb17 db "/fill 70 50 70 72 64 71 12", 0
szFb18 db "/fill 70 50 80 72 51 71 12", 0
szFb19 db "/fill 70 50 70 72 51 80 12", 0
szFb20 db "/fill 70 50 70 70 50 70 0", 0
szFb21 db "/fill 70 50 70 70 50 70 16", 0
szFb22 db "/fill 70 50 70 70 50 70 22", 0
szFb23 db "/fill 70 50 70 70 50 70 24", 0
szFb24 db "/fill 60 48 70 79 55 73 12", 0
; ---- M135 bad optional 8th replaceId / 9+ args (zero-change refusals)
szFb25 db "/fill 70 50 70 70 50 70 12 16", 0
szFb26 db "/fill 70 50 70 70 50 70 12 22", 0
szFb27 db "/fill 70 50 70 70 50 70 12 24", 0
szFb28 db "/fill 70 50 70 70 50 70 12 -1", 0
szFb29 db "/fill 70 50 70 70 50 70 12 x", 0
szFb30 db "/fill 70 50 70 70 50 70 12 4294967297", 0
szFb31 db "/fill 70 50 70 70 50 70 23 5 9", 0
szFb32 db "/fill 70 50 70 70 50 70 12 9x", 0
szFb33 db "/fill 70 50 70 70 50 70 12 23.0", 0
szFb34 db "/fill 70 50 70 70 50 70 12 16x", 0
szFb35 db "/fill 70 50 70 70 50 70 12 0x1", 0
szFb36 db "/fill 70 50 70 70 50 70 12 16 0", 0
; ---- M135 replaceId success commands: 7-arg setup/mixed layers + 8-arg
;      filtered fills (all in the disjoint R/Q fixture cells)
szFr1 db "/fill 64 57 75 66 58 76 9", 0
szFr2 db "/fill 64 57 75 64 58 76 12", 0
szFr3 db "/fill 66 58 76 64 57 75 23 9", 0
szFr4 db "/fill 69 59 77 69 60 78 14", 0
szFr5 db "/fill 68 59 77 69 60 78 10 0", 0
szFr6 db "/fill 68 59 77 69 60 78 11 0", 0
szFr7 db "/fill   64   57   75   66   58   76   11   23   ", 0
szFr8 db "/fill 64 57 75 66 58 76 23 12", 0
align 4
; Ordered overlay boxes: each row xlo,xhi,ylo,yhi,zlo,zhi,id.  Base12 is the
; A4 fill (x60..75,y48..55,z70..73 = 12); every other box lies outside it.
fpTblD1:
    dd 60,75,48,55,70,73,12
    dd 64,66,57,58,75,76,9
    dd 68,68,59,60,77,78,0
fpTblD2:
    dd 60,75,48,55,70,73,12
    dd 64,66,57,58,75,76,9
    dd 68,68,59,60,77,78,0
    dd 64,64,57,58,75,76,12
fpTblD3:
    dd 60,75,48,55,70,73,12
    dd 64,66,57,58,75,76,23
    dd 68,68,59,60,77,78,0
    dd 64,64,57,58,75,76,12
fpTblD4:
    dd 60,75,48,55,70,73,12
    dd 64,66,57,58,75,76,23
    dd 69,69,59,60,77,78,14
    dd 68,68,59,60,77,78,0
    dd 64,64,57,58,75,76,12
fpTblD5:
    dd 60,75,48,55,70,73,12
    dd 64,66,57,58,75,76,23
    dd 69,69,59,60,77,78,14
    dd 68,68,59,60,77,78,10
    dd 64,64,57,58,75,76,12
fpTblD7:
    dd 60,75,48,55,70,73,12
    dd 64,66,57,58,75,76,11
    dd 69,69,59,60,77,78,14
    dd 68,68,59,60,77,78,10
    dd 64,64,57,58,75,76,12
fpTblD8:
    dd 60,75,48,55,70,73,12
    dd 64,66,57,58,75,76,11
    dd 69,69,59,60,77,78,14
    dd 68,68,59,60,77,78,10
    dd 64,64,57,58,75,76,23
align 8
fillBadCmds:
    dq szFb1, szFb2, szFb3, szFb4, szFb5, szFb6, szFb7, szFb8
    dq szFb9, szFb10, szFb11, szFb12, szFb13, szFb14, szFb15, szFb16
    dq szFb17, szFb18, szFb19, szFb20, szFb21, szFb22, szFb23, szFb24
    dq szFb25, szFb26, szFb27, szFb28, szFb29, szFb30, szFb31, szFb32
    dq szFb33, szFb34, szFb35, szFb36
fillBadErrs:
    dq szChatFillNeeds, szChatFillNeeds, szChatFillNeeds, szChatFillNeeds
    dq szChatFillNeeds, szChatFillNeeds, szChatFillNeeds, szChatFillNeeds
    dq szChatFillNeeds, szChatFillNeeds, szChatFillNeeds, szChatFillBad
    dq szChatFillBad, szChatFillBad, szChatFillBad, szChatFillBad
    dq szChatFillBad, szChatFillBad, szChatFillBad, szChatFillBad
    dq szChatFillBad, szChatFillBad, szChatFillBad, szChatFillTooBig
    dq szChatFillBad, szChatFillBad, szChatFillBad
    dq szChatFillNeeds, szChatFillNeeds, szChatFillBad
    dq szChatFillNeeds, szChatFillNeeds, szChatFillNeeds
    dq szChatFillNeeds, szChatFillNeeds, szChatFillNeeds
fillRepCmds:
    dq szFr1, szFr2, szFr3, szFr4, szFr5, szFr6, szFr7, szFr8
fillRepTbls:
    dq fpTblD1, fpTblD2, fpTblD3, fpTblD4
    dq fpTblD5, fpTblD5, fpTblD7, fpTblD8
fillRepCnts:
    dd 3, 4, 4, 5, 5, 5, 5, 5

; ---- M136 chicken_probe constants / inputs
szCmdSummonChicken   db "/summon chicken", 0
ckCmdBadChicken      db "/summon chickens", 0
ckReplySummonChicken db "SUMMONED CHICKEN", 0
align 4
ckDt          dd 0.05
ckNear        dd 0.25
ckGap         dd 1.0
ckMinDisp2    dd 0.10
ckMinStep2    dd 0.0041
ckMaxStep2    dd 0.0066
ckZero        dd 0.0
ckFleeTime    dd 3.0
ckFleeSpeed   dd 3.2
ckFleeMin     dd 0.5
ckZDriftMax   dd 0.20
ckEps         dd 0.001
ckBurnDt      dd 0.2
ckDayHot      dd 0.9
ckBurnStart   dd 1.4
ckMx          dd 10.5
ckMy          dd 12.0
ckMz          dd 14.5
ckMyaw        dd 0.1
ckMtimer      dd 0.5
ckMoving      dd 1
ckLeg         dd 0.4
ckMhp         dd 2
ckFlee        dd 0.2
ckFuse        dd 1.25
ckShoot       dd 0.75
ckDetour      dd 0.3
ckSide        dd -1
ckSpCd        dd 1.5
ckSpLeap      dd 0.4
ckSpBite      dd 0.8

; ---- M137 daytime natural chicken spawn (all runtime-only, never saved)
natDayLo       dd 0.25
natDayHi       dd 0.75
natEvery       dd 12.0
ncpFiveHalf    dd 5.5
ncpDtBig       dd 20.0
chickenSpawnT  dd 0.0
chickenSpawnSeed dd 0x5A17C0DE

; ---- M140 timename_probe: alias inputs, expected dayTime bits, snapshot table
centi           dd 0.01
tnCmdDay        db "/time day", 0
tnCmdDayUpper   db "/time DAY", 0
tnCmdDayMixPad  db "/time DaY   ", 0
tnCmdNoon       db "/time noon", 0
tnCmdNoonMix    db "/time NoOn", 0
tnCmdDusk       db "/time dusk", 0
tnCmdDuskMixPad db "/time DuSk ", 0
tnCmdNight      db "/time night", 0
tnCmdNightMix   db "/time NiGhT", 0
tnCmdMidnight   db "/time midnight", 0
tnCmdMidnightPad db "/time MIDNIGHT  ", 0
tnCmdDawn       db "/time dawn", 0
tnCmdDawnMix    db "/time dAwN", 0
tnCmdDuskSpaces db "/time   DUSK  ", 0
tnCmdPrefixDay  db "/timeday", 0
tnCmd0          db "/time 0", 0
tnCmd25         db "/time 25", 0
tnCmd50         db "/time 50", 0
tnCmd75         db "/time 75", 0
tnCmd100        db "/time 100", 0
tnCmd50Prefix   db "/time50", 0
tnCmd25Spaces   db "/time   25  ", 0
tnCmd100Pad     db "/time 100   ", 0
tnCmdHelp       db "/help", 0
tnBad101        db "/time 101", 0
tnBadNeg        db "/time -1", 0
tnBad25x        db "/time 25x", 0
tnBadOverflow   db "/time 4294967296", 0
tnBadEmpty      db "/time", 0
tnBadSpaces     db "/time ", 0
tnBadHex        db "/time 0x10", 0
tnBadPlus       db "/time +5", 0
tnBadFloat      db "/time 1.5", 0
tnBadDayX       db "/time dayx", 0
tnBadDAYX       db "/time DAYX", 0
tnBadDaytime    db "/time daytime", 0
tnBadDays       db "/time days", 0
tnBadNoonX      db "/time noon x", 0
tnBadDayDay     db "/time day day", 0
tnBadNightMid   db "/time night midnight", 0
tnBadDawn5      db "/time dawn 5", 0
tnBadMidnigh    db "/time midnigh", 0
tnBadX          db "/time x", 0
tnBadDay1       db "/time day1", 0
tnBadDayMinus   db "/time day-", 0
tnBadMidnightX  db "/time midnightx", 0
tnBadMidSpace   db "/time mid night", 0
tnBadNoonSpX    db "/time noon   x", 0
tnBadDuskComma  db "/time dusk,x", 0
tnBadD          db "/time d", 0
tnBadNoonX2     db "/time noonx", 0
tnBadAllSpaces  db "/time   ", 0
tnBadUpperMidX  db "/time MIDNIGHTX", 0
tnBadNegName    db "/time -day", 0
tnBadDayTrail   db "/time day x  ", 0
tnBadHugeDigits db "/time 999999999999999999999999", 0
tnBad101Pad     db "/time 101 ", 0

align 8
%macro TN_OK 2
    dq %1
    dd %2
    dd 0
%endmacro
tnOkCases:
    TN_OK tnCmdDay, 0x3E800000
    TN_OK tnCmdDayUpper, 0x3E800000
    TN_OK tnCmdDayMixPad, 0x3E800000
    TN_OK tnCmdNoon, 0x3E800000
    TN_OK tnCmdNoonMix, 0x3E800000
    TN_OK tnCmdDusk, 0x3F000000
    TN_OK tnCmdDuskMixPad, 0x3F000000
    TN_OK tnCmdNight, 0x3F400000
    TN_OK tnCmdNightMix, 0x3F400000
    TN_OK tnCmdMidnight, 0x3F400000
    TN_OK tnCmdMidnightPad, 0x3F400000
    TN_OK tnCmdDawn, 0x00000000
    TN_OK tnCmdDawnMix, 0x00000000
    TN_OK tnCmdDuskSpaces, 0x3F000000
    TN_OK tnCmdPrefixDay, 0x3E800000
    TN_OK tnCmd0, 0x3F400000
    TN_OK tnCmd25, 0x00000000
    TN_OK tnCmd50, 0x3E800000
    TN_OK tnCmd75, 0x3F000000
    TN_OK tnCmd100, 0x3F400000
    TN_OK tnCmd50Prefix, 0x3E800000
    TN_OK tnCmd25Spaces, 0x00000000
    TN_OK tnCmd100Pad, 0x3F400000
tnBadCases:
    dq tnBad101, tnBadNeg, tnBad25x, tnBadOverflow, tnBadEmpty, tnBadSpaces
    dq tnBadHex, tnBadPlus, tnBadFloat, tnBadDayX, tnBadDAYX, tnBadDaytime
    dq tnBadDays, tnBadNoonX, tnBadDayDay, tnBadNightMid, tnBadDawn5
    dq tnBadMidnigh, tnBadX, tnBadDay1, tnBadDayMinus, tnBadMidnightX
    dq tnBadMidSpace, tnBadNoonSpX, tnBadDuskComma, tnBadD, tnBadNoonX2
    dq tnBadAllSpaces, tnBadUpperMidX, tnBadNegName, tnBadDayTrail
    dq tnBadHugeDigits, tnBad101Pad
align 8
tnSnapAddrs:
    dq dayTime, dayRate, weatherForce, chatLen, chatCount, chatHold
    dq chatOpen, chatPrev, toastT, randSeed, sheepRandSeed, savedRand
    dq nightRng, appleRng, sfxPlays, chatGive, chatTp, chatTpClamp
    dq chatRx, chatSent, wndChars, chatGiveBig, quadCount, worldRebuildCount
    dq mobHits, mobKilled, mobHurt, itemPicked, itemSpawned, zombieTicks
    dq pHealth, pX, pY, pZ, pYaw, pPitch, selSlot, selBlock, partNext, pSpd

; ---- M141 pick_block_probe: invalid ids, snapshot table, feet offset
pbpFeetOff      dd 1.12
align 4
pbpBadIds:
    dd 0, 16, 17, 22, 24, 25, 255, -1
align 8
pbpSnapAddrs:
    dq selSlot, selBlock
    dq pX, pY, pZ, pVX, pVY, pVZ, pYaw, pPitch
    dq pEyeX, pEyeY, pEyeZ, pOnGround, pHealth, pDeaths
    dq inWater, armorHp, hurtFlash, regenT
    dq rayOk, hitX, hitY, hitZ

; ---- M142 chat_history_probe inputs and snapshot table
chpMsg1         db "HELLO ONE", 0
chpCmdHelp      db "/help", 0
chpEmpty        db 0
chpOrig         db "ORIG", 0
chpDraftC       db "DRAFT-C", 0
chpMyDraft      db "MY DRAFT", 0
chpKeyEntry     db "KEY-ENTRY", 0
chpH0           db "HIST-00", 0
chpH1           db "HIST-01", 0
chpH2           db "HIST-02", 0
chpH3           db "HIST-03", 0
chpH4           db "HIST-04", 0
chpH5           db "HIST-05", 0
chpH6           db "HIST-06", 0
chpH7           db "HIST-07", 0
chpH8           db "HIST-08", 0
chpH9           db "HIST-09", 0
align 8
chpHistStrs:
    dq chpH0, chpH1, chpH2, chpH3, chpH4
    dq chpH5, chpH6, chpH7, chpH8, chpH9
chpUpRest:
    dq chpH8, chpH7, chpH6, chpH5, chpH4, chpH3, chpH2
chpDownRest:
    dq chpH3, chpH4, chpH5, chpH6, chpH7, chpH8, chpH9
chpSnapAddrs:
    dq dayTime, dayRate, weatherForce, chatLen, chatCount, chatHold
    dq chatOpen, chatPrev, toastT, randSeed, sheepRandSeed, savedRand
    dq nightRng, appleRng, sfxPlays, chatGive, chatTp, chatTpClamp
    dq chatRx, chatSent, wndChars, chatGiveBig, quadCount, worldRebuildCount
    dq mobHits, mobKilled, mobHurt, itemPicked, itemSpawned, zombieTicks
    dq pHealth, pX, pY, pZ, pYaw, pPitch, selSlot, selBlock, partNext, pSpd
    dq chatSwallow, chatHistTotal, chatHistPos, chatHistDraftLen

; ---- M143 tprel_probe: /tp relative-coordinate inputs and snapshot table
tprCmdAbs        db "/tp 30 26 30", 0
tprCmdAbsNoSpace db "/tp30 26 30", 0
tprCmdAbsFar     db "/tp 5000 9000 5000", 0
tprCmdAbsHuge    db "/tp 99999999999999999999 99999999999999999999 99999999999999999999", 0
tprCmdRel0       db "/tp ~ ~ ~", 0
tprCmdMix        db "/tp ~2 ~1 ~-3", 0
tprCmdMixAbs     db "/tp 10 ~ ~2", 0
tprCmdRelDown    db "/tp ~-50 ~-50 ~-50", 0
tprCmdRelUp      db "/tp ~50 ~50 ~50", 0
tprCmdRelSpaced  db "/tp   ~2   ~1   ~-3   ", 0
tprCmdMixPrefix  db "/tp30 ~ ~1", 0
tprCmdRelPrefix  db "/tp~2 ~1 ~-3", 0
tprCmdRelZero    db "/tp ~0 ~0 ~0", 0
tprCmdHugePos    db "/tp ~99999999999999999999 ~99999999999999999999 ~99999999999999999999", 0
tprCmdHugeNeg    db "/tp ~-99999999999999999999 ~-99999999999999999999 ~-99999999999999999999", 0

tprOldBad1       db "/tp -1 26 30", 0
tprOldBad2       db "/tp 30 26", 0
tprOldBad3       db "/tp 30 26 30 1", 0
tprOldBad4       db "/tp 30 26 30x", 0
tprOldBad5       db "/tp x 26 30", 0

tprBadPlus1      db "/tp ~+1 26 30", 0
tprBadMinus      db "/tp ~- 26 30", 0
tprBadDoubleMinus db "/tp ~--1 26 30", 0
tprBadJunkX      db "/tp ~1x 26 30", 0
tprBadTildeTilde db "/tp ~~ 26 30", 0
tprBadFloat      db "/tp ~1.5 26 30", 0
tprBadMissing1   db "/tp ~ ~", 0
tprBadMissing2   db "/tp ~ 30", 0
tprBadExtra      db "/tp ~ ~ ~ 1", 0
tprBadLastJunk   db "/tp ~ ~ ~x", 0
tprBadThirdJunk  db "/tp ~1 ~2 ~3x", 0
tprBadNegAbs     db "/tp -1 ~ ~", 0
tprBadZMinus     db "/tp ~ ~- ~", 0
tprBadPlusBare   db "/tp ~+ ~ ~", 0
tprBadDot        db "/tp ~.5 ~ ~", 0
tprBadPlusAbs    db "/tp +1 ~ ~", 0
tprBadLastPlus   db "/tp ~ ~ +1", 0
tprBadPrefixPlus db "/tp~+1 ~ ~", 0
tprBadBare       db "/tp", 0
tprBadSpaces     db "/tp ", 0
tprBadNoSpaceAbsRel db "/tp 30~1 26 30", 0
tprBadMinusPrefix db "/tp-1 26 30", 0
tprBadLastMinus  db "/tp ~ ~ ~-", 0
tprBadZPlus      db "/tp ~ ~ ~+1", 0
tprBadNoDigitsNegLast db "/tp ~ ~-", 0

align 8
tprOldBadCmds:
    dq tprOldBad1, tprOldBad2, tprOldBad3, tprOldBad4, tprOldBad5
tprBadCmds:
    dq tprOldBad1, tprOldBad2, tprOldBad3, tprOldBad4, tprOldBad5
    dq tprBadPlus1, tprBadMinus, tprBadDoubleMinus, tprBadJunkX
    dq tprBadTildeTilde, tprBadFloat, tprBadMissing1, tprBadMissing2
    dq tprBadExtra, tprBadLastJunk, tprBadThirdJunk, tprBadNegAbs
    dq tprBadZMinus, tprBadPlusBare, tprBadDot, tprBadPlusAbs
    dq tprBadLastPlus, tprBadPrefixPlus, tprBadBare, tprBadSpaces
    dq tprBadNoSpaceAbsRel, tprBadMinusPrefix, tprBadLastMinus
    dq tprBadZPlus, tprBadNoDigitsNegLast
tprSnapAddrs:
    dq dayTime, dayRate, weatherForce, chatLen, chatCount, chatHold
    dq chatOpen, chatPrev, toastT, randSeed, sheepRandSeed, savedRand
    dq nightRng, appleRng, sfxPlays, chatGive, chatTp, chatTpClamp
    dq chatRx, chatSent, wndChars, chatGiveBig, quadCount, worldRebuildCount
    dq mobHits, mobKilled, mobHurt, itemPicked, itemSpawned, zombieTicks
    dq pHealth, pX, pY, pZ, pYaw, pPitch, selSlot, selBlock, partNext, pSpd
    dq chatSwallow, chatHistTotal, chatHistPos, chatHistDraftLen
    dq pVX, pVY, pVZ, pEyeX, pEyeY, pEyeZ, pOnGround, pFallStart
    dq inWater, deltaT, gravityDt, armorHp, hurtFlash, regenT, pDeaths


section .bss
logbuf  resb LOGBUF
ntmp    resb 32
written resq 1
fpCreate resq 1
fpWrite  resq 1
fpClose  resq 1
pt      resd 2
centerX resd 1
centerY resd 1
invOpen    resd 1
invPrev    resd 1
invPrevClick resd 1
invMx      resd 1
invMy      resd 1
invHit     resd 1
logLen  resq 1
elapsed resq 1
qpcTmp  resq 1                   ; M111: QueryPerformanceCounter scratch
pfIndex resq 1
pfColor resq 1
pfDepth resq 1
glErr   resq 1
pixDiff resq 1
blkBefore resq 1
blkAfter  resq 1
y30 resd 1
sandFell resd 1
saveBytes resd 1
bakRecover resd 1
invStack resd 1
invEmpty resd 1
invCraft resd 1
invPick  resd 1
invPick2 resd 1
invHard  resd 1
invDur   resd 1
regenOk  resd 1
invMine  resd 1
invEat   resd 1
leafApples resd 1
nightOk   resd 1
burnOk    resd 1
rainOk    resd 1
probeRainT resd 1
probeRainDay resd 1
snowOk    resd 1
probeSnowT resd 1
probeSnowDay resd 1
probeTmp2 resd 1
probeBurnT resd 1
probeKilled resd 1
probeHits resd 1
probeSfx resd 1
invTool   resd 1
invRcp    resd 1
invBrick  resd 1
invSst    resd 1
sstSaved  resd 1
armorOk   resd 1
armorSaved resd 1
probeHp   resd 1
probeArmor resd 1
probeFlash resd 1
probeRegen resd 1
probeToastT resd 1
probeZHp times 16 resd 1
invMossy  resd 1
invChis   resd 1
decoSaved resd 1
toastT    resd 1
toastStr  resq 1
toastBuf  resb 48               ; M76: "CRAFTED <NAME>" built here (max 27 + NUL)
probeToastPtr resq 1
mobDropOk resd 1
killSnap  times 9 resd 1
killIdx   resd 1
killHits  resd 1
killKilled resd 1
killSpawned resd 1
killRet   resd 1
killFound resd 1
killSlot  resd 1
killDropType resd 1
probeBagIds times 6 resd 1
probeBagCnt times 6 resd 1
probeBagDur times 6 resd 1
recipeSnapIds times 6 resd 1
recipeSnapCnt times 6 resd 1
recipeSnapDur times 6 resd 1
probeTmp  resd 1
probeMob  resd 1
hotbarDur times 6 resd 1
wbX resd 1
wbY resd 1
wbZ resd 1
wbPrev resd 1
invSaved resd 1
pickupOk resd 1
mobSaved resd 1
mobSaveX resd 1
itemSaved resd 1
daySaved  resd 1
dayOrig   resd 1
durLoaded resd 1
cowCount  resd 1
; ---- M105: sheep/wool closure probes + save probe bag snapshot
woolProof resd 1
creeperProof resd 1
summonProof resd 1
weatherProof resd 1
skeletonProof resd 1
giveallProof resd 1
fillProof resd 1
qolProof resd 1
spiderProof resd 1
repairProof resd 1
chickenProof resd 1
natChickProof resd 1
hotkeysProof resd 1
dropStackProof resd 1
timeNameProof resd 1
pickBlockProof resd 1
chatHistProof resd 1
tprelProof resd 1
spiderFlatX resd 1
spiderFlatY resd 1
spiderFlatZ resd 1
woolSaveProof resd 1
woolPrevBlk resd 1
saveBagIds times 6 resd 1
saveBagCnt times 6 resd 1
saveBagDur times 6 resd 1
saveProbeSel resd 1
saveProbeSlot resd 1
reachSave resd 1
probeSlot resd 1
probeCraft resd 1
probeQuads resd 1
probeOut resd 1
loadOk resd 1
reloadOk resd 1
censusA times 24 resd 1
y60 resd 1
y90 resd 1
vy90 resd 1
collideInside resd 1
collideAir resd 1
texErr resq 1
drawnChunks resd 1
frametimeMs resq 1
pixbuf  resb READ_W*READ_H*4
pixbuf2 resb 1280*720*4
rbW     resd 1
rbH     resd 1
runFail resd 1
hwndTmp resq 1
