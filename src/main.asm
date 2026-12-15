; ============================================================================
;  VOXELASM - Minecraft 1.7.10-style voxel sandbox in x86-64 assembly
;  (comments carry historical milestone tags from the incremental build-up;
;   they document design decisions, the numbers themselves are not important)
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
%define VK_ESCAPE             0x1B
%define CS_OWNDC              0x0020
%define WS_OVERLAPPEDWINDOW   0x00CF0000
%define CW_USEDEFAULT         0x80000000
%define WM_CHAR               0x0102
%define LOGBUF                8192    ; the selftest log; probes keep growing it
%define CHATMAX               4       ; lines on screen
%define CHATLEN               72      ; bytes per line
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
%define INVCELLS             15
%define INVGRID              16    ; 4x4 cells drawn (15 blocks, 1 empty)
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

extern imports_init
extern p_GetModuleHandleA, p_GetCommandLineA, p_ExitProcess, p_Sleep
extern p_RegisterClassExA, p_CreateWindowExA, p_DefWindowProcA, p_DestroyWindow
extern p_ShowWindow, p_GetDC, p_ReleaseDC, p_DescribePixelFormat
extern p_PeekMessageA, p_TranslateMessage, p_DispatchMessageA, p_PostQuitMessage
extern p_ChoosePixelFormat, p_SetPixelFormat, p_SwapBuffers
extern p_wglCreateContext, p_wglMakeCurrent, p_wglDeleteContext
extern p_CreateFileA, p_WriteFile, p_CloseHandle, p_GetTickCount64, p_SetFilePointer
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
extern world_gen, world_compile, world_get_block, world_set_block, world_rebuild
extern rain_tick, rain_draw, rainOn, rainT, rainFade, lightning, rainFreeze
extern szBrokenMsg
extern snow_tick, snow_draw, snowOn, snowT, snowFade
extern sky_draw
extern world_surface_top
extern world_chunks, world_nch, world_rebuild_chunk
extern wxDim, syDim, wzDim
extern world_setup_texture, quadCount, faceCount, texLoaded, world_census, census
extern world_update_sand, world_save, world_load, saveSelBlock, world_find_spawn, tileIndex, testSave
extern saveMode, saveAtomic, saveBakOk, loadFromBak, save_pick, save_wreck
extern itemReach2
extern litFaces, shadowFaces, transQuads, curAlpha, leafQuads, dbgLeafTile
extern player_reset, player_tick, ray_hit, player_set_dt, sinf, cosf
extern player_hurt
extern pig_init, pig_tick, pig_draw, pigX, pigY, pigZ, pigMoved
extern mobCount, mobX, mobY, mobZ, mobYaw, mobType, itemT, item_spawn
extern mobHp, mobTimer, mobMoving, mobLegPhase, mobMax
extern mobDetour, mobDetourSide
extern mobFlee, pigFlee
extern mobHits, mobKilled, mobHurt, mob_count_zombies, zombieTicks
extern mob_damage, mob_drop_item
extern zombie_burn_tick, burnT
extern mob_hit_scan, mob_place_front
extern pigType, pigTimer, pigMoving, pigHp, pigYaw, mob_load, mob_store, curMobIdx
extern pig_tick_one
extern mobStepUps, mobDetours
extern mobGroans
extern netReconnects
extern net_send_chat, netChatBuf, netChatPending
extern item_spawn, item_tick, item_draw, itemPicked, itemSpawned
extern particles_burst, particles_tick, particles_draw  ; M90 block-break debris
extern peer_draw
extern pX, pY, pZ, pVY, pYaw, pPitch, pEyeX, pEyeY, pEyeZ, pOnGround
extern pHealth, pDeaths
extern world_chunks
extern player_collide_at
extern hitX, hitY, hitZ, rayOk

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
    mov  edx, SW_SHOW
    WINAPI ShowWindow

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

    ; ---- interactive mode only: pick up the save file. selftest, playtest and
    ;      grab/photo runs must not read the player's world (isInteractive holds
    ;      the playtest flag - the name is backwards), so gate on all of them:
    ;      otherwise a screenshot would depend on what was played before.
    cmp  qword [rsp+0x30], 0        ; selftest
    jne  .no_autoload
    cmp  dword [isInteractive], 0   ; playtest
    jne  .no_autoload
    lea  rcx, [szGrab]
    call cmd_has
    test eax, eax
    jnz  .no_autoload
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

    ; ---- "text" argument: draw the font specimen (used by the glyph-table check)
    lea  rcx, [szTextArg]
    call cmd_has                    ; M86: whole-word match (was a substring scan)
    test eax, eax
    jz   .pt_end
    mov  dword [textProbe], 1

.pt_end:

    ; ---- "stock" argument: preload a demo bag so the hotbar counts and the
    ;      inventory panel can be photographed (the screenshot script lists all poses)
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
    ; ---- "nohud": hide the HUD for a clean landscape screenshot
    lea  rcx, [szNoHudArg]
    call cmd_has
    test eax, eax
    jz   .no_nohud
    mov  dword [photoNoHud], 1
.no_nohud:
    ; ---- "nomobs": hide the herd for a clean landscape screenshot
    lea  rcx, [szNoMobsArg]
    call cmd_has
    test eax, eax
    jz   .no_nomobs
    mov  dword [mobCount], 0
.no_nomobs:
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
    mov  dword [demoCowIdx], -1
    xor  ecx, ecx
.cow_find:
    cmp  ecx, [mobCount]
    jge  .cow_add
    lea  rdx, [mobType]
    cmp  dword [rdx + rcx*4], 2
    jne  .cow_find_next
    mov  [demoCowIdx], ecx
    jmp  .cow_found
.cow_find_next:
    inc  ecx
    jmp  .cow_find
.cow_add:
    mov  ecx, [mobCount]
    cmp  ecx, [mobMax]
    jge  .cow_found
    mov  [demoCowIdx], ecx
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
    inc  dword [mobCount]
.cow_found:
    cmp  dword [demoCowIdx], 0
    jge  .cow_ready
    ; ---- full herd of non-cows: turn the first mob into a cow for the photo
    mov  dword [demoCowIdx], 0
    lea  rdx, [mobType]
    mov  dword [rdx], 2
.cow_ready:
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
    mov  eax, [hitX]
    cvtsi2ss xmm0, eax
    addss xmm0, [half]
    movss xmm1, [demoFX]
    mulss xmm1, [one]
    subss xmm0, xmm1
    mov  eax, [demoCowIdx]
    lea  rdx, [mobX]
    movss [rdx + rax*4], xmm0
    mov  eax, [hitY]
    cvtsi2ss xmm0, eax
    addss xmm0, [one]
    mov  eax, [demoCowIdx]
    lea  rdx, [mobY]
    movss [rdx + rax*4], xmm0
    mov  eax, [hitZ]
    cvtsi2ss xmm0, eax
    addss xmm0, [half]
    movss xmm1, [demoFZ]
    mulss xmm1, [one]
    subss xmm0, xmm1
    mov  eax, [demoCowIdx]
    lea  rdx, [mobZ]
    movss [rdx + rax*4], xmm0
    movss xmm0, [pYaw]
    mov  eax, [demoCowIdx]
    lea  rdx, [mobYaw]
    movss [rdx + rax*4], xmm0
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
    mov  dword [demoCowIdx], -1
    xor  ecx, ecx
.hit_find:
    cmp  ecx, [mobCount]
    jge  .hit_add
    lea  rdx, [mobType]
    cmp  dword [rdx + rcx*4], 2
    jne  .hit_find_next
    mov  [demoCowIdx], ecx
    jmp  .no_hit_arg
.hit_find_next:
    inc  ecx
    jmp  .hit_find
.hit_add:
    mov  ecx, [mobCount]
    cmp  ecx, [mobMax]
    jge  .no_hit_arg
    mov  [demoCowIdx], ecx
    lea  rdx, [mobDetour]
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
    inc  dword [mobCount]
.no_hit_arg:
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
    mov  [rsp+0x38], rax
    mov  [rsp+0x40], rax            ; last frame tick
    mov  qword [rsp+0x48], 0        ; accumulated frame time (ms)
    mov  dword [drawnChunks], 0
.frame:
    ; ---- real dt: interactive mode only, playtest keeps the fixed 1/60 step
    cmp  qword [rsp+0x28], 0
    jne  .dtdone
    ; ---- grab is a photo mode: fixed step, so two grabs of the same scene
    ;      show the same frame no matter how busy the machine was
    cmp  dword [grabMode], 0
    jne  .dtdone
    WINAPI GetTickCount64
    mov  rbx, rax
    sub  rbx, [rsp+0x40]
    mov  [rsp+0x40], rax
    cmp  rbx, 1
    jae  .dt_lo
    mov  ebx, 1                     ; GetTickCount64 has ms resolution
.dt_lo:
    cmp  rbx, 50
    jbe  .dt_hi
    mov  ebx, 50                    ; clamp hitches so physics never explodes
.dt_hi:
    add  [rsp+0x48], rbx
    cvtsi2ss xmm0, ebx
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
    mov  eax, [pt]
    sub  eax, [centerX]
    ; deadzone: SetCursorPos rounds, so a few pixels of cursor jitter would otherwise
    ; spin the view every frame without anyone touching the mouse
    cmp  eax, 1
    jg   .mldx
    cmp  eax, -1
    jl   .mldx
    xor  eax, eax
.mldx:
    cmp  eax, 60                    ; junk jump (cursor was parked elsewhere)
    jle  .mlx2
    xor  eax, eax
.mlx2:
    cmp  eax, -60
    jge  .mlx3
    xor  eax, eax
.mlx3:
    cvtsi2ss xmm0, eax
    mulss xmm0, [mouseSens]
    movss xmm1, [pYaw]
    subss xmm1, xmm0
    movss [pYaw], xmm1
    mov  eax, [pt+4]
    sub  eax, [centerY]
    cmp  eax, 1
    jg   .mldy
    cmp  eax, -1
    jl   .mldy
    xor  eax, eax
.mldy:
    cmp  eax, 60
    jle  .mly2
    xor  eax, eax
.mly2:
    cmp  eax, -60
    jge  .mly3
    xor  eax, eax
.mly3:
    cvtsi2ss xmm0, eax
    mulss xmm0, [mouseSens]
    movss xmm1, [pPitch]
    subss xmm1, xmm0
    maxss xmm1, [pitchMin]
    minss xmm1, [pitchMax]
    movss [pPitch], xmm1
    mov  ecx, [centerX]
    mov  edx, [centerY]
    WINAPI SetCursorPos
.nomouse:    ; ---- input bits: 1 fwd, 2 back, 4 left, 8 right, 16 jump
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
    ; ---- valid /time: 0 = midnight, 50 = noon, 100 = midnight again; the
    ;      clock is restored afterwards so later probes see the same day
    mov  eax, [chatCount]
    mov  [rsp+0x68], eax            ; snapshot for the +3 line delta
    movss xmm0, [dayTime]
    movss [probeTmp], xmm0
    lea  rcx, [szProbeTime0]
    call chat_exec
    cmp  dword [dayTime], 0x3F400000   ; 0.75 = midnight
    jne  .inv_craft_bad
    lea  rcx, [szProbeTime50]
    call chat_exec
    cmp  dword [dayTime], 0x3E800000   ; 0.25 = noon
    jne  .inv_craft_bad
    lea  rcx, [szProbeTime100]
    call chat_exec
    cmp  dword [dayTime], 0x3F400000   ; 0.75 again
    jne  .inv_craft_bad
    movss xmm0, [probeTmp]
    movss [dayTime], xmm0
    mov  eax, [chatCount]
    mov  ecx, [rsp+0x68]
    add  ecx, 3                     ; exactly the three valid /time replies
    cmp  eax, ecx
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
    ; ---- 4h) M51: kill the last mob (a cow) through the real mob_damage path
    ;          and check that leather (20) drops; snapshot the row/counters and
    ;          free the item slot again so later probes see the old world.
    mov  dword [mobDropOk], 0
    mov  eax, [mobCount]
    dec  eax
    mov  [killIdx], eax
    mov  ecx, eax
    lea  rdx, [mobX]
    mov  eax, [rdx + rcx*4]
    mov  [killSnap+0], eax
    lea  rdx, [mobY]
    mov  eax, [rdx + rcx*4]
    mov  [killSnap+4], eax
    lea  rdx, [mobZ]
    mov  eax, [rdx + rcx*4]
    mov  [killSnap+8], eax
    lea  rdx, [mobYaw]
    mov  eax, [rdx + rcx*4]
    mov  [killSnap+12], eax
    lea  rdx, [mobTimer]
    mov  eax, [rdx + rcx*4]
    mov  [killSnap+16], eax
    lea  rdx, [mobMoving]
    mov  eax, [rdx + rcx*4]
    mov  [killSnap+20], eax
    lea  rdx, [mobLegPhase]
    mov  eax, [rdx + rcx*4]
    mov  [killSnap+24], eax
    lea  rdx, [mobType]
    mov  eax, [rdx + rcx*4]
    mov  [killSnap+28], eax
    lea  rdx, [mobHp]
    mov  eax, [rdx + rcx*4]
    mov  [killSnap+32], eax
    mov  dword [rdx + rcx*4], 1     ; one punch left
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
    ; ---- one fewer mob, and an item of type 20 somewhere in itemT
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
    mov  eax, [killSpawned]
    mov  [itemSpawned], eax
    mov  eax, [killHits]
    mov  [mobHits], eax
    mov  eax, [killKilled]
    mov  [mobKilled], eax
    mov  ecx, [killIdx]
    lea  rdx, [mobX]
    mov  eax, [killSnap+0]
    mov  [rdx + rcx*4], eax
    lea  rdx, [mobY]
    mov  eax, [killSnap+4]
    mov  [rdx + rcx*4], eax
    lea  rdx, [mobZ]
    mov  eax, [killSnap+8]
    mov  [rdx + rcx*4], eax
    lea  rdx, [mobYaw]
    mov  eax, [killSnap+12]
    mov  [rdx + rcx*4], eax
    lea  rdx, [mobTimer]
    mov  eax, [killSnap+16]
    mov  [rdx + rcx*4], eax
    lea  rdx, [mobMoving]
    mov  eax, [killSnap+20]
    mov  [rdx + rcx*4], eax
    lea  rdx, [mobLegPhase]
    mov  eax, [killSnap+24]
    mov  [rdx + rcx*4], eax
    lea  rdx, [mobType]
    mov  eax, [killSnap+28]
    mov  [rdx + rcx*4], eax
    lea  rdx, [mobHp]
    mov  eax, [killSnap+32]
    mov  [rdx + rcx*4], eax
    mov  ecx, [killIdx]
    inc  ecx
    mov  [mobCount], ecx
    ; ---- mapping helper: pig -> 21, zombie -> 0, cow -> 20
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
    cmp  byte [rdx+rax+1], 'I'     ; "GIVE NEEDS..." (not "GAVE BLOCKS")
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
    ; ---- M95: a full bag must not print "GAVE BLOCKS".  Save the real bag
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
    ; one line, and it must be "GIVE FAILED - BAG FULL" (not "GAVE BLOCKS")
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
    call world_census
    lea  rsi, [census]
    lea  rdi, [censusA]
    mov  ecx, 16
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
    ; ---- drop an item out of reach so the file carries one, and remember
    ;      where the first mob is: both have to come back from the load
    mov  eax, 9                     ; cobblestone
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
    mov  ecx, 16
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

    ; ---- mobs and items came back from the file
    movss xmm0, [mobX]
    ucomiss xmm0, [mobSaveX]
    sete al
    movzx eax, al
    mov  [mobSaved], eax
    mov  eax, [mobCount]
    cmp  eax, 10                    ; M46: 5 pigs + 3 zombies + 2 cows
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
    mov  eax, [itemT]
    test eax, eax
    setnz al
    movzx eax, al
    mov  [itemSaved], eax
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
    movss xmm0, [pYaw]
    call sinf
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss [demoFX], xmm1            ; forward x = -sin(yaw)
    movss xmm0, [pYaw]
    call cosf
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss [demoFZ], xmm1            ; forward z = -cos(yaw)
    mov  eax, [demoCowIdx]
    lea  rdx, [mobX]
    movss xmm0, [pX]
    movss xmm1, [demoFX]
    mulss xmm1, [hitCowDist]
    addss xmm0, xmm1
    movss [rdx + rax*4], xmm0
    lea  rdx, [mobZ]
    movss xmm0, [pZ]
    movss xmm1, [demoFZ]
    mulss xmm1, [hitCowDist]
    addss xmm0, xmm1
    movss [rdx + rax*4], xmm0
    lea  rdx, [mobY]
    movss xmm0, [pY]
    movss [rdx + rax*4], xmm0
    lea  rdx, [mobYaw]
    movss xmm0, [pYaw]
    movss [rdx + rax*4], xmm0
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
    ; ---- "nohud": landscape screenshots without the HUD
    cmp  dword [photoNoHud], 0
    jne  .no_hud_draw
    call draw_hud
.no_hud_draw:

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
    ; ---- the real game has no vsync (no wglSwapIntervalEXT), so it ran flat
    ;      out at one core per frame; a 1 ms nap keeps the loop sane without
    ;      slowing the scripted modes
    cmp  qword [rsp+0x30], 0
    jne  .no_nap
    cmp  qword [rsp+0x28], 0
    jne  .no_nap
    mov  ecx, 1
    WINAPI Sleep
.no_nap:
    inc  r12d

    cmp  qword [rsp+0x30], 0
    je   .frame
    cmp  r12d, [frameLimit]
    jb   .frame
    jmp  .loop_done

.loop_exit:
    ; closing the window: persist the world, then leave
    call do_save
    xor  ecx, ecx
    WINAPI ExitProcess
.loop_done:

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
    and  eax, [pickupOk]
    and  eax, [regenOk]
    and  eax, [nightOk]
    and  eax, [burnOk]
    and  eax, [rainOk]
    and  eax, [snowOk]
    and  eax, [armorOk]
    and  eax, [mobDropOk]
    and  eax, [saveBakOk]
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

; ---------------------------------------------------------------------------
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
; handle_hotbar - digits 1..6 pick the block to place, left click digs,
;                 right click places the selected block next to the hit one
; ---------------------------------------------------------------------------
; ---------------------------------------------------------------------------
; mine_seconds - ECX = block id, XMM0 = seconds to break it with the item in
;   hand. A wood pick (17) halves stone/cobble/bricks, a stone pick (18)
;   quarters them. (M43; tier split M51)
; ---------------------------------------------------------------------------
mine_seconds:
    cmp  ecx, 15                    ; M57: includes mossy cobble and chiseled sandstone
    jbe  .ms_ok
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


handle_hotbar:
    push rbx
    push r12
    push r13
    sub  rsp, 48                     ; keep rsp 16-aligned for the GL path inside dig/place

    xor  r13d, r13d
.hb_dig:
    mov  ecx, r13d
    add  ecx, 0x31
    WINAPI GetAsyncKeyState
    test ax, 0x8000
    jz   .hb_next
    ; ---- an empty slot selects nothing: with no stock there is no block to
    ;      place, and selecting slot 0 would put "air" in selBlock, which
    ;      place_selected would happily write over the world
    lea  rax, [hotbar]
    mov  eax, [rax + r13*4]
    test eax, eax
    jz   .hb_mouse
    lea  rdx, [hotbarCount]
    cmp  dword [rdx + r13*4], 0
    jle  .hb_mouse
    mov  [selBlock], eax
    mov  [selSlot], r13d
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
    mov  eax, [mousePrev]
    mov  [mousePrev], ebx
    mov  r12d, ebx                  ; M43: current (held) button state
    not  eax
    and  ebx, eax                   ; freshly pressed bits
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
    cmp  dword [selBlock], 22       ; M56: leather tunic -> wear it
    je   .hb_equip
    cmp  dword [selBlock], 19       ; M49/M51: apple or porkchop -> eat
    je   .hb_eat
    cmp  dword [selBlock], 21
    jne  .hb_place
.hb_eat:
    call eat_selected
    jmp  .hb_out
.hb_equip:
    call equip_armor
    test eax, eax
    jz   .hb_out
    lea  rcx, [szToastEquip]
    call toast_show
    jmp  .hb_out
.hb_place:
    call place_selected
.hb_out:
    add  rsp, 48
    pop  r13
    pop  r12
    pop  rbx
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
; add_n - ECX = block type, EDX = how many. Used by the `stock` photo booth
;   and /give.  M95/M96: callers rely on it being all-or-nothing - a matching
;   stack takes all N; otherwise the first add_to_hotbar either opens a slot
;   (then the remaining N-1 stack into it) or fails -> returns 0, which is how
;   /give distinguishes "GAVE BLOCKS" from "GIVE FAILED - BAG FULL".
; ---------------------------------------------------------------------------
add_n:
    push rbx
    push r12
    sub  rsp, 40
    mov  ebx, edx
    mov  r12d, ecx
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
    xor  eax, eax
.an_out:
    add  rsp, 40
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
    cmp  dword [muted], 0
    jne  .sfx_silent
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
    lea  rdx, [mobType]
    mov  dword [rdx + r13*4], 1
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
;   ECX = output id (0..22, indexed into blockNames); builds the string in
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
    cmp  ecx, 22                    ; blockNames bound (ids 0..22)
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
    cmp  dword [selBlock], 15       ; M57: blocks 0..15; items 16..22
    ja   .pl_out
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
; shout. A small generator can rebuild the table if it ever needs restyling.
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
    cmp  eax, 22                    ; table bound: air .. tunic (M56)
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
    ; ---- buttons are a 3-wide grid, four rows deep (12 recipes)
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
    cmp  eax, 16                    ; blockNames bound (blocks 0..15, M57)
    jae  .di_foot_skip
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
; chat_parse_int - RCX = string, returns EAX = value and RCX advanced past it.
;   M80: 32-bit overflow used to wrap modulo 2^32, so "/craft 4294967299"
;   became recipe 3 and "/give 9 4294967297" became count 1. The accumulator
;   now stops on signed overflow (imul/add set OF) and returns CHAT_INT_MAX
;   (0x7FFFFFFF) instead; RCX still advances past every digit so the caller's
;   next parse starts in the right place. Every caller rejects or clamps that
;   sentinel: /give block > 15 or count > GIVEMAX -> bad, /time > 100 -> help,
;   /craft >= NRECIPE -> bad recipe, /tp -> clamped to the map edge.
; ---------------------------------------------------------------------------
CHAT_INT_MAX equ 0x7FFFFFFF
chat_parse_int:
    xor  eax, eax
    xor  r8d, r8d                   ; saw a digit
    xor  r9d, r9d                   ; M80: 1 once the value overflowed
.pi_loop:
    movzx edx, byte [rcx]
    sub  edx, '0'
    cmp  edx, 9
    ja   .pi_done
    inc  rcx
    mov  r8d, 1
    test r9d, r9d
    jnz  .pi_loop                   ; already overflowed: just skip more digits
    imul eax, eax, 10
    jo   .pi_overflow
    add  eax, edx
    jo   .pi_overflow
    jmp  .pi_loop
.pi_overflow:
    mov  r9d, 1
    jmp  .pi_loop
.pi_done:
    test r9d, r9d
    jz   .pi_ret
    mov  eax, CHAT_INT_MAX
.pi_ret:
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
; chat_exec - RCX = command line (starts with '/'). EAX = 1 when handled.
;             Commands are executed locally and their result is echoed as a
;             line, so a typo never looks like a silent no-op.
; ---------------------------------------------------------------------------
chat_exec:
    push rbx
    push r12
    push r13
    push r14
    sub  rsp, 40                   ; M94: r14=z for /tp; entry 8 -> 4 pushes -> 8,
                                   ; sub 40 -> 0 (mod 16), home [rsp..31] free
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
    lea  rcx, [r12+5]               ; past "/give"
    call chat_skip_space
    movzx eax, byte [rcx]
    sub  eax, '0'
    cmp  eax, 9
    ja   .ce_bad_block
    call chat_parse_int
    mov  ebx, eax                   ; block
    call chat_skip_space
    movzx eax, byte [rcx]
    sub  eax, '0'
    cmp  eax, 9
    ja   .ce_bad_block
    call chat_parse_int
    mov  r13d, eax                  ; count
    call chat_skip_space
    cmp  byte [rcx], 0
    jne  .ce_bad_block
    cmp  ebx, 1                     ; M95: block 0 is air, and add_to_hotbar
    jb   .ce_bad_block              ; treats id 0 as "empty slot" (it corrupted
                                    ; an empty slot's count); giveable ids are 1..15
    cmp  ebx, 15                    ; M57: blocks 1..15
    ja   .ce_bad_block
    test r13d, r13d
    jle  .ce_bad_count
    ; ---- an unbounded count is a hang, not a gift: add_n walks the number one
    ;      block at a time, and "/give 9 2147483647" used to freeze the game
    cmp  r13d, GIVEMAX
    ja   .ce_bad_count
    mov  ecx, ebx
    mov  edx, r13d
    call add_n
    test eax, eax
    jz   .ce_give_full              ; M95: full bag must not claim "GAVE BLOCKS"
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
    ; ---- M94: strict whole-argument syntax: "/tp <x> <y> <z>", all three
    ;      must start with a digit and the rest of the line may only be
    ;      spaces.  Previously "/tp", "/tp 60" or "/tp 60 26" teleported the
    ;      missing coordinates to 0, and "/tp 60 26 60x" / an extra argument
    ;      were accepted; now those print "TP NEEDS X Y Z" and leave the
    ;      player where they were.  Out-of-range values are still clamped
    ;      (M35), only the syntax is strict.  Negative numbers are not
    ;      accepted (chat_parse_int reads digits only).
    lea  rcx, [r12+3]               ; M95: past the 3-byte "/tp" (was +4,
                                    ; which skipped the space and made /tp30
                                    ; parse "0 26 30", and bare /tp read past NUL)
    call chat_skip_space
    movzx eax, byte [rcx]
    sub  eax, '0'
    cmp  eax, 9
    ja   .ce_tp_bad
    call chat_parse_int
    mov  ebx, eax                   ; x
    call chat_skip_space
    movzx eax, byte [rcx]
    sub  eax, '0'
    cmp  eax, 9
    ja   .ce_tp_bad
    call chat_parse_int
    mov  r13d, eax                  ; y
    call chat_skip_space
    movzx eax, byte [rcx]
    sub  eax, '0'
    cmp  eax, 9
    ja   .ce_tp_bad
    call chat_parse_int
    mov  r14d, eax                  ; z
    call chat_skip_space
    cmp  byte [rcx], 0
    jne  .ce_tp_bad
    ; ---- M35: keep the teleport inside the map. A position outside is saved
    ;      as-is and the next launch silently ignores it (the loader's badpos
    ;      guard), so the player ends up somewhere they never chose.
    xor  r9d, r9d
    cmp  ebx, r9d
    jge  .tp_x_lo
    xor  ebx, ebx
.tp_x_lo:
    mov  r9d, [wxDim]
    dec  r9d
    cmp  ebx, r9d
    jle  .tp_x_hi
    mov  ebx, r9d
.tp_x_hi:
    cvtsi2ss xmm0, ebx
    addss xmm0, [half]
    movss [pX], xmm0
    movss [pEyeX], xmm0
    xor  r9d, r9d
    cmp  r13d, r9d
    jge  .tp_y_lo
    xor  r13d, r13d
.tp_y_lo:
    mov  r9d, [syDim]
    dec  r9d
    cmp  r13d, r9d
    jle  .tp_y_hi
    mov  r13d, r9d
.tp_y_hi:
    cvtsi2ss xmm0, r13d
    movss [pY], xmm0
    addss xmm0, [one62]
    movss [pEyeY], xmm0
    xor  r9d, r9d
    cmp  r14d, r9d
    jge  .tp_z_lo
    xor  r14d, r14d
.tp_z_lo:
    mov  r9d, [wzDim]
    dec  r9d
    cmp  r14d, r9d
    jle  .tp_z_hi
    mov  r14d, r9d
.tp_z_hi:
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
    call chat_skip_space
    ; ---- the argument must be a non-empty run of digits (0..100) with nothing
    ;      but spaces after it; 0 = midnight, 50 = noon (see the mapping below)
    mov  al, [rcx]
    cmp  al, '0'
    jb   .ce_time_bad
    cmp  al, '9'
    ja   .ce_time_bad
    call chat_parse_int
    call chat_skip_space
    cmp  byte [rcx], 0
    jne  .ce_time_bad
    cmp  eax, 100
    ja   .ce_time_bad
    ; ---- the argument is a percentage of the day starting at midnight:
    ;      0 = midnight, 50 = noon, 100 = midnight again. dayTime runs 0..1
    ;      from midnight-and-a-half, so dayTime = ((v + 75) mod 100) / 100.
    ;      Integer mod + float divide keeps 0/50/100 exact (no 0.01 rounding).
    add  eax, 75
    cmp  eax, 100
    jb   .ce_time_mod
    sub  eax, 100
.ce_time_mod:
    cvtsi2ss xmm0, eax
    divss xmm0, [hundred]
    movss [dayTime], xmm0
    lea  rcx, [szChatTime]
    call chat_add_line
    mov  eax, 1
    jmp  .ce_out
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
    ;                       chat_parse_int M80)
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
    jz   .ce_help
    lea  rcx, [r12+6]               ; past "/craft"
    call chat_skip_space
    mov  al, [rcx]
    test al, al
    jz   .ce_craft_list             ; "/craft" alone -> recipe list
    cmp  al, '0'
    jb   .ce_craft_name
    cmp  al, '9'
    ja   .ce_craft_name
    call chat_parse_int
    ; ---- M99: the numeric form is whole-argument strict like /give, /tp and
    ;      /time: after the digits only spaces may follow.  Before this,
    ;      "/craft 3x", "/craft 3 4" and "/craft 3.5" all crafted recipe 3
    ;      (the trailing bytes were ignored); now they print the bad-recipe
    ;      line and leave the bag alone.  "/craft3" still works by the same
    ;      prefix leniency as "/time50"/"/give9 7".
    call chat_skip_space
    cmp  byte [rcx], 0
    jne  .ce_bad_recipe
    cmp  eax, NRECIPE
    jae  .ce_bad_recipe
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

.ce_help:
    mov  rcx, r12                   ; haystack is what was typed, needle is the
    lea  rdx, [szCmdHelp]           ; command: these two were swapped, so "/h"
    call chat_needle                ; used to match and "/help me" did not
    test eax, eax
    jz   .ce_unknown
    lea  rcx, [szChatHelp]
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
    add  rsp, 40
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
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
;   whole table over whatever the camera sees; a glyph-table check then verifies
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
.not_key:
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
    lea  rdx, [chatBuf]
    mov  byte [rdx], 0
.char_eat:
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
    xor  ecx, ecx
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
szNoMobsArg db "nomobs", 0          ; hide mobs for a clean screenshot
szNoHudArg  db "nohud", 0           ; hide the HUD for a landscape screenshot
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
szDemoInput db "/CRAFT 9", 0
szProbeChat db "HELLO FROM THE OTHER SIDE", 0
szLongrun   db "longrun", 0
szDump      db "dump", 0
dumpMode    dd 0
szMatPath   db "logs\matdump.bin", 0
grabMode    dd 0
photoBreak  dd 0                  ; M90: "break" photo, force a dig at frame 100
photoHit    dd 0                  ; M92: "hit" photo, punch the cow at frame 100
photoNoHud  dd 0                  ; hide the HUD (landscape shots)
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
; ---- M37: twelve recipes. Each has up to two inputs with counts and one output
;      with a count, because MC's stick/pick recipes are 1 -> N and 2 -> 1.
recipeIn   dd 5, 4, 9, 10, 10, 9, 10, 9, 4, 20, 9, 13  ; log/sand/cobble/planks/planks/cobble/planks/cobble/sand/leather/cobble/sandstone
recipeIn2  dd 0, 0, 0, 0, 16, 16, 0, 0, 0, 0, 6, 0      ; second input (0 = none) / stick (16) / leaves (6)
recipeInN  dd 1, 1, 1, 1, 3, 3, 4, 4, 4, 4, 4, 4        ; how many of the first input
recipeIn2N dd 1, 1, 1, 1, 2, 2, 1, 1, 1, 1, 1, 1        ; how many of the second
recipeOut  dd 10, 8, 1, 16, 17, 18, 11, 12, 13, 22, 14, 15 ; planks/glass/stone/stick/wood/stone pick/workbench/bricks/sandstone/tunic/mossy/chiseled
recipeOutN dd 4, 1, 1, 2, 1, 1, 1, 4, 4, 1, 4, 4        ; how many the craft yields
recipeNeedWb dd 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0     ; recipe 5 (stone pick) needs a workbench nearby
invItems   dd 1,2,3,4,5,6,7,8,9,10,11,12,13,14,15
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
align 8
blockNames:
    ; 0..13 blocks (13 sandstone, M53); 14..15 unused block ids; 16..21 items
    dq szBlkAir, szBlkStone, szBlkDirt, szBlkGrass, szBlkSand, szBlkLog
    dq szBlkLeaves, szBlkWater, szBlkGlass, szBlkCobble, szBlkPlanks
    dq szBlkWork, szBlkBrick, szBlkSandstone, szBlkMossy, szBlkChisel
    dq szBlkStick, szBlkWPick, szBlkSPick, szBlkApple, szBlkLeather, szBlkPork
    dq szBlkTunic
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
szCmdHelp   db "/help", 0
szChatGiven db "GAVE BLOCKS", 0
szChatTp    db "TELEPORTED", 0
szChatTime  db "TIME SET", 0
szChatHelp  db "/HELP /GIVE B N /TP X Y Z /TIME 0-100 (0=NIGHT 50=NOON) /CRAFT N/NAME", 0
szChatUnknown db "UNKNOWN COMMAND", 0
szChatBadGive db "GIVE NEEDS BLOCK 1-15 AND COUNT", 0
szChatBadTp   db "TP NEEDS X Y Z", 0
szChatBadFull db "GIVE FAILED - BAG FULL", 0
szChatBadCount db "COUNT 1-384", 0
szChatCraftFail db "CRAFT FAILED - MATERIALS, WORKBENCH OR SPACE", 0
szChatBadRecipe db "CRAFT NEEDS RECIPE 0-11 OR A NAME", 0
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
szProbeTime0   db "/time 0", 0      ; valid: midnight
szProbeTime50  db "/time 50", 0     ; valid: noon
szProbeTime100 db "/time 100", 0    ; valid: midnight again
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
chatOpen    dd 0
chatPrev    dd 0
chatLen     dd 0
wndChars    dd 0                    ; WM_CHARs the window delivered (scripted: 0)
chatRx      dd 0                    ; chat lines that arrived over the wire
chatSent    dd 0                    ; the playtest line went out once
chatBuf     times CHATLEN db 0
cmdTok      times 24 db 0       ; M81: upper-cased "/craft <name>" argument (chatBuf block is .data)
chatLines   times CHATMAX*CHATLEN db 0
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
strStatusFail db 13, 10, "status=FAIL (one or more checks failed; see the fields in this log)", 13, 10, 0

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
thirtySix  dd 36.0
threeTwentyFour dd 324.0
appleRng   dd 1                  ; M45: leaf-drop LCG state (seeded for the selftest)
mouseSens  dd 0.0025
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
probeZHp times 14 resd 1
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
reachSave resd 1
probeSlot resd 1
probeCraft resd 1
probeQuads resd 1
probeOut resd 1
loadOk resd 1
reloadOk resd 1
censusA times 16 resd 1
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
