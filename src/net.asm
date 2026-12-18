; ============================================================================
;  net.asm - M18: a small self-made TCP protocol
;
;  The world is generated deterministically (world_gen takes no seed), so two
;  instances already agree on the terrain. That means the wire only has to
;  carry *changes*: which block was edited, and where the other player is.
;
;  Framing:  u8 type | u16 len | payload (len = payload bytes)
;    1 BLOCK   i32 x, i32 y, i32 z, u8 type
;    2 PLAYER  u32 id, f32 x, f32 y, f32 z, f32 yaw, f32 pitch
;    3 HELLO   u8 version, u8 id
;
;  One socket, non-blocking, polled once per frame. Small messages are sent in
;  one call; a partial send would be dropped rather than queued, which is fine
;  for ~20-byte packets on loopback and a LAN, and is written down here so the
;  next person knows it is a choice and not an oversight.
; ============================================================================
default rel
bits 64

%macro WINAPI 1
    sub  rsp, 32
    call qword [p_%1]
    add  rsp, 32
%endmacro

%define AF_INET     2
%define SOCK_STREAM 1
%define FIONBIO     0x8004667E
%define MSG_NOSIGNAL 0x4000

%define NT_BLOCK  1
%define NT_PLAYER 2
%define NT_HELLO  3
%define NT_CHAT   4
%define B_WOOL    23               ; M105: real block id, shared with the item space

extern p_WSAStartup, p_WSACleanup, p_socket, p_bind, p_listen, p_accept
extern p_connect, p_send, p_recv, p_closesocket, p_ioctlsocket
extern p_inet_addr, p_htons
extern world_set_block, world_rebuild, settle_world
extern netStarted

global net_init, net_shutdown, net_poll
global net_send_block, net_send_player
global netRxMessages, netTxMessages, netConnected, netMode, netPeerX, netPeerY, netPeerZ
global netBlocksApplied, netLastBlock
global netPeerYaw, netPeerPitch, netPeerLive
global netReconnects, netListen
global net_send_chat, netChatBuf, netChatPending

section .text

; ---------------------------------------------------------------------------
; net_init - ECX = mode (1 = listen, 2 = connect), EDX = port, RSI = ip string
;            -> EAX = 1 on success, 0 on failure
; ---------------------------------------------------------------------------
net_init:
    push rbx
    push r12
    push r13
    sub  rsp, 96

    mov  r12d, ecx
    mov  [netMode], ecx
    mov  [rsp+64], edx              ; port
    mov  [rsp+72], rsi              ; ip

    ; ---- WSAStartup(2.2)
    mov  ecx, 0x0202
    lea  rdx, [wsaData]
    WINAPI WSAStartup
    test eax, eax
    jnz  .ni_fail

    ; ---- socket(AF_INET, SOCK_STREAM, 0)
    mov  ecx, AF_INET
    mov  edx, SOCK_STREAM
    xor  r8d, r8d
    WINAPI socket
    cmp  rax, -1
    je   .ni_cleanup
    mov  [netSock], rax

    ; ---- build sockaddr_in in netAddr, not on the stack: a dropped client
    ;      has to be able to dial the same address again from net_client_retry
    mov  word [netAddr], AF_INET
    mov  ecx, [rsp+64]
    call net_htons_local
    mov  [netAddr+2], ax
    cmp  r12d, 2
    jne  .ni_local
    ; client: inet_addr(ip)
    mov  rcx, [rsp+72]
    test rcx, rcx
    jz   .ni_local
    WINAPI inet_addr
    mov  [netAddr+4], eax
    jmp  .ni_kind
.ni_local:
    mov  dword [netAddr+4], 0       ; INADDR_ANY for the listening side
.ni_kind:

    cmp  r12d, 1
    je   .ni_server
    cmp  r12d, 2
    je   .ni_client
    jmp  .ni_cleanup

.ni_server:
    mov  rcx, [netSock]
    lea  rdx, [netAddr]
    mov  r8d, 16
    WINAPI bind
    test eax, eax
    jnz  .ni_cleanup
    mov  rcx, [netSock]
    mov  edx, 4                     ; backlog
    WINAPI listen
    test eax, eax
    jnz  .ni_cleanup
    ; non-blocking so accept can be polled from the frame loop
    mov  dword [rsp+80], 1
    mov  rcx, [netSock]
    mov  edx, FIONBIO
    lea  r8, [rsp+80]
    WINAPI ioctlsocket
    mov  eax, 1
    jmp  .ni_out

.ni_client:
    mov  rcx, [netSock]
    lea  rdx, [netAddr]
    mov  r8d, 16
    WINAPI connect
    test eax, eax
    jnz  .ni_cleanup
    mov  dword [netConnected], 1
    mov  dword [rsp+80], 1
    mov  rcx, [netSock]
    mov  edx, FIONBIO
    lea  r8, [rsp+80]
    WINAPI ioctlsocket
    ; ---- announce ourselves
    mov  ecx, NT_HELLO
    call net_send_hello
    mov  eax, 1
    jmp  .ni_out

.ni_cleanup:
    mov  rcx, [netSock]
    cmp  rcx, -1
    je   .ni_fail
    test rcx, rcx
    jz   .ni_fail
    WINAPI closesocket
.ni_fail:
    xor  eax, eax
.ni_out:
    add  rsp, 96
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; net_htons_local - ECX = port -> AX = big-endian port
; ---------------------------------------------------------------------------
net_htons_local:
    mov  eax, ecx
    xchg al, ah
    and  eax, 0xFFFF
    ret

; ---------------------------------------------------------------------------
; net_shutdown - close everything
; ---------------------------------------------------------------------------
net_shutdown:
    sub  rsp, 40
    mov  rcx, [netSock]
    test rcx, rcx
    jz   .ns_listen
    WINAPI closesocket
.ns_listen:
    ; ---- the listener used to be written and never read, so it leaked
    mov  rcx, [netListen]
    test rcx, rcx
    jz   .ns_cleanup
    WINAPI closesocket
.ns_cleanup:
    mov  qword [netSock], 0
    mov  qword [netListen], 0
    mov  dword [netConnected], 0
    WINAPI WSACleanup
    add  rsp, 40
    ret

; ---------------------------------------------------------------------------
; net_client_retry - drop whatever is left of the old connection and dial the
;   address saved by net_init again. Called from net_poll on a timer, so a
;   client that started before the server did still ends up connected.
; ---------------------------------------------------------------------------
net_client_retry:
    push rbx
    sub  rsp, 32                    ; 8 + 32 keeps rsp 16-aligned for the calls
    mov  rcx, [netSock]
    test rcx, rcx
    jz   .nr_socket
    WINAPI closesocket
.nr_socket:
    mov  qword [netSock], 0
    mov  ecx, AF_INET
    mov  edx, SOCK_STREAM
    xor  r8d, r8d
    WINAPI socket
    cmp  rax, -1
    je   .nr_out
    mov  [netSock], rax
    mov  rcx, rax
    lea  rdx, [netAddr]
    mov  r8d, 16
    WINAPI connect
    test eax, eax
    jnz  .nr_failed
    mov  dword [netConnected], 1
    ; ---- M36 review: netStarted is the "we are online" bit the frame loop
    ;      uses to send positions and block edits. It is set once from net_init,
    ;      which is 0 when the first connect failed; without setting it here a
    ;      client that only got online through a retry never sent anything.
    mov  dword [netStarted], 1
    mov  dword [rsp+32], 1
    mov  rcx, [netSock]
    mov  edx, FIONBIO
    lea  r8, [rsp+32]
    WINAPI ioctlsocket
    mov  ecx, NT_HELLO
    call net_send_hello
    inc  dword [netReconnects]
    mov  dword [netRetryTimer], 0
    jmp  .nr_out
.nr_failed:
    mov  rcx, [netSock]
    WINAPI closesocket
    mov  qword [netSock], 0
.nr_out:
    add  rsp, 32
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; net_send_hello - ECX = type (kept for symmetry; sends the HELLO body)
; ---------------------------------------------------------------------------
net_send_hello:
    push rbx
    sub  rsp, 48
    mov  dword [txBuf+0], 0         ; patched below: type in low byte
    mov  byte [txBuf+0], NT_HELLO
    mov  word [txBuf+1], 2
    mov  byte [txBuf+3], 1          ; protocol version
    mov  byte [txBuf+4], 0          ; our id
    mov  rcx, [netSock]
    lea  rdx, [txBuf]
    mov  r8d, 5
    xor  r9d, r9d
    WINAPI send
    inc  dword [netTxMessages]
    add  rsp, 48
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; net_send_chat - RCX = NUL-terminated text. The frame carries a u8 length and
;                 the bytes, capped at 96 so it fits one send.
; ---------------------------------------------------------------------------
net_send_chat:
    push rbx
    sub  rsp, 32
    cmp  dword [netConnected], 0
    je   .nc_out
    xor  ebx, ebx
.nc_copy:
    mov  al, [rcx + rbx]
    test al, al
    jz   .nc_done
    cmp  ebx, 95
    jge  .nc_done
    lea  rdx, [txBuf]               ; RIP-relative cannot take an index register
    mov  [rdx+4+rbx], al
    inc  ebx
    jmp  .nc_copy
.nc_done:
    mov  byte [txBuf+0], NT_CHAT
    mov  eax, ebx
    inc  eax
    mov  word [txBuf+1], ax         ; length including the length byte itself
    mov  byte [txBuf+3], bl
    lea  rdx, [txBuf]
    mov  r8d, ebx
    add  r8d, 4
    mov  rcx, [netSock]
    xor  r9d, r9d
    WINAPI send
    inc  dword [netTxMessages]
.nc_out:
    add  rsp, 32
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; net_send_block - ECX/EDX/R8D = x/y/z, R9D = block type
; ---------------------------------------------------------------------------
net_send_block:
    push rbx
    sub  rsp, 48
    cmp  dword [netConnected], 0
    je   .nb_out
    mov  [rsp+16], ecx
    mov  [rsp+20], edx
    mov  [rsp+24], r8d
    mov  [rsp+28], r9d
    mov  byte [txBuf+0], NT_BLOCK
    mov  word [txBuf+1], 13
    mov  eax, [rsp+16]
    mov  [txBuf+3], eax
    mov  eax, [rsp+20]
    mov  [txBuf+7], eax
    mov  eax, [rsp+24]
    mov  [txBuf+11], eax
    mov  eax, [rsp+28]
    mov  [txBuf+15], al
    mov  rcx, [netSock]
    lea  rdx, [txBuf]
    mov  r8d, 16
    xor  r9d, r9d
    WINAPI send
    inc  dword [netTxMessages]
.nb_out:
    add  rsp, 48
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; net_send_player - XMM0..XMM4 = x, y, z, yaw, pitch
; ---------------------------------------------------------------------------
net_send_player:
    push rbx
    sub  rsp, 80
    cmp  dword [netConnected], 0
    je   .np_out
    movss [rsp+16], xmm0
    movss [rsp+20], xmm1
    movss [rsp+24], xmm2
    movss [rsp+28], xmm3
    movss [rsp+32], xmm4
    mov  byte [txBuf+0], NT_PLAYER
    mov  word [txBuf+1], 24          ; id + 5 floats, not 21: the old count cut
                                     ; the pitch off and made every reader read
                                     ; four bytes past the declared payload
    mov  dword [txBuf+3], 0         ; id 0 for now
    mov  eax, [rsp+16]
    mov  [txBuf+7], eax
    mov  eax, [rsp+20]
    mov  [txBuf+11], eax
    mov  eax, [rsp+24]
    mov  [txBuf+15], eax
    mov  eax, [rsp+28]
    mov  [txBuf+19], eax
    mov  eax, [rsp+32]
    mov  [txBuf+23], eax
    mov  rcx, [netSock]
    lea  rdx, [txBuf]
    mov  r8d, 27
    xor  r9d, r9d
    WINAPI send
    inc  dword [netTxMessages]
.np_out:
    add  rsp, 80
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; net_apply_block - ECX/EDX/R8D = x/y/z, R9D = type: write it and rebuild
; ---------------------------------------------------------------------------
net_apply_block:
    push rbx
    sub  rsp, 48
    ; ---- M36 review: never store or echo a block id the tables cannot index
    ; ---- M105: accept real blocks 0..15 and wool 23; item ids 16..22 and
    ;      24+ are not blocks and become air.
    cmp  r9d, 15
    jbe  .nab_id_ok
    cmp  r9d, B_WOOL
    je   .nab_id_ok
    xor  r9d, r9d
.nab_id_ok:
    inc  dword [netBlocksApplied]
    ; ---- remember the last edit so the log can prove the round trip
    mov  [netLastBlock+0], ecx
    mov  [netLastBlock+4], edx
    mov  [netLastBlock+8], r8d
    mov  [netLastBlock+12], r9d
    call world_set_block
    ; ---- settle, exactly like a local edit does, or sand under a dug block
    ;      falls on one machine and stays up on the other
    call settle_world
    call world_rebuild
    add  rsp, 48
    pop  rbx
    ret

; ---------------------------------------------------------------------------
; net_poll - one frame's worth of network work: accept (server), read, parse
; ---------------------------------------------------------------------------
net_poll:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 48

    cmp  dword [netMode], 0
    je   .np_done

    ; ---- client: if there is no connection, try again every 120 frames
    cmp  dword [netMode], 2
    jne  .np_accept
    cmp  dword [netConnected], 0
    jne  .np_read
    inc  dword [netRetryTimer]
    cmp  dword [netRetryTimer], 120
    jb   .np_done
    mov  dword [netRetryTimer], 0
    call net_client_retry
    jmp  .np_done
.np_accept:
    ; ---- server: take one pending connection
    cmp  dword [netMode], 1
    jne  .np_read
    cmp  dword [netConnected], 0
    jne  .np_read
    mov  rcx, [netSock]
    xor  edx, edx
    xor  r8d, r8d
    WINAPI accept
    cmp  rax, -1
    je   .np_read
    test rax, rax
    jz   .np_read
    mov  r14, [netSock]             ; keep the listener
    mov  [netSock], rax             ; talk on the accepted socket
    mov  [netListen], r14
    mov  dword [netConnected], 1
    mov  dword [rsp+32], 1
    mov  rcx, [netSock]
    mov  edx, FIONBIO
    lea  r8, [rsp+32]
    WINAPI ioctlsocket

.np_read:
    cmp  dword [netConnected], 0
    je   .np_done
    ; ---- keepalive: a peer that has not sent anything for three seconds is
    ;      gone. recv returning -1 for a reset socket is indistinguishable from
    ;      "would block" without WSAGetLastError, and a half-open connection
    ;      never returns 0 at all.
    inc  dword [netIdleTimer]
    cmp  dword [netIdleTimer], 180
    jae  .np_peer_gone
    ; ---- recv into the tail of rxBuf
    ; ---- never read into a buffer that is already full, and never trust the
    ;      frame length: a peer sending len=0xFFFF would otherwise walk rxLen
    ;      past the end of rxBuf one recv at a time
    mov  eax, [rxLen]
    cmp  eax, 3900
    jae  .np_parse
    mov  rcx, [netSock]
    lea  rdx, [rxBuf]
    mov  eax, [rxLen]
    add  rdx, rax
    mov  r8d, 2048
    xor  r9d, r9d
    WINAPI recv
    movsxd rax, eax                  ; recv returns int: -1 must stay negative
    test eax, eax
    js   .np_parse                   ; would block / error
    jz   .np_peer_gone               ; 0 = the peer closed the connection
    add  [rxLen], eax
    mov  dword [netIdleTimer], 0
    inc  dword [netRxMessages]
    jmp  .np_parse
.np_peer_gone:
    mov  dword [netConnected], 0
    mov  dword [netPeerLive], 0
    mov  dword [netIdleTimer], 0
    ; ---- the accepted socket is dead; close it and put the listener back where
    ;      accept() looks, or a server would only ever serve one client
    mov  rcx, [netSock]
    test rcx, rcx
    jz   .np_pg_listen
    WINAPI closesocket
.np_pg_listen:
    mov  qword [netSock], 0
    mov  rax, [netListen]
    test rax, rax
    jz   .np_parse
    mov  [netSock], rax
    mov  qword [netListen], 0
    inc  dword [netReconnects]
    jmp  .np_parse

.np_parse:
    ; ---- walk complete frames in rxBuf
    xor  r13d, r13d                  ; consumed
.np_frame:
    mov  eax, [rxLen]
    sub  eax, r13d
    cmp  eax, 3
    jl   .np_compact
    lea  rbx, [rxBuf]
    add  rbx, r13
    movzx edx, byte [rbx]            ; type
    movzx ecx, word [rbx+1]          ; payload length
    ; ---- the declared length has to match the type, or a 2-byte "PLAYER"
    ;      frame would make the reader pull 24 bytes out of the following data
    cmp  edx, NT_BLOCK
    jne  .np_len_player
    cmp  ecx, 13
    jne  .np_len_bad
    jmp  .np_len_ok
.np_len_player:
    cmp  edx, NT_PLAYER
    jne  .np_len_hello
    cmp  ecx, 24
    jne  .np_len_bad
    jmp  .np_len_ok
.np_len_hello:
    cmp  edx, NT_HELLO
    jne  .np_len_chat
    cmp  ecx, 2
    jne  .np_len_bad
    jmp  .np_len_ok
.np_len_chat:
    cmp  edx, NT_CHAT
    jne  .np_len_bad
    cmp  ecx, 1
    jb   .np_len_bad
    cmp  ecx, 96
    ja   .np_len_bad
    jmp  .np_len_ok
.np_len_bad:
    add  ecx, 3                     ; drop this frame and carry on
    jmp  .np_len_skip
.np_len_ok:
    add  ecx, 3
    cmp  eax, ecx
    jl   .np_compact                 ; incomplete frame
    ; ---- dispatch
    cmp  edx, NT_BLOCK
    jne  .np_skip
    mov  eax, [rbx+3]
    mov  [rsp+0], eax
    mov  eax, [rbx+7]
    mov  [rsp+4], eax
    mov  eax, [rbx+11]
    mov  [rsp+8], eax
    movzx eax, byte [rbx+15]
    mov  [rsp+12], eax
    mov  ecx, [rsp+0]
    mov  edx, [rsp+4]
    mov  r8d, [rsp+8]
    mov  r9d, [rsp+12]
    call net_apply_block
    jmp  .np_skip
.np_skip:
    cmp  byte [rbx], NT_CHAT
    jne  .np_chk_player
    ; ---- one line per poll: the buffer is a single line, and the game loop
    ;      drains it once a frame, so a second CHAT in the same recv would have
    ;      silently replaced the first
    cmp  dword [netChatPending], 0
    jne  .np_len_skip
    ; ---- copy the text out and let the game loop add the line: net.asm does
    ;      not know what a scrollback is
    ; ---- the text-length byte is the sender's claim; only the frame length was
    ;      validated (1..96). Clamping to the payload keeps a hostile 255 out of
    ;      a 96-byte buffer, where it would have written into rxBuf next door.
    movzx ecx, byte [rbx+3]
    movzx eax, word [rbx+1]
    dec   eax
    cmp   ecx, eax
    jbe   .nc_len_ok
    mov   ecx, eax
.nc_len_ok:
    cmp   ecx, 95
    jbe   .nc_len_ok2
    mov   ecx, 95
.nc_len_ok2:
    xor  edx, edx
.nc_line:
    cmp  edx, ecx
    jge  .nc_line_done
    mov  al, [rbx+4+rdx]
    test al, al
    jz   .nc_line_done
    lea  rax, [netChatBuf]
    mov  [rax+rdx], al
    inc  edx
    jmp  .nc_line
.nc_line_done:
    lea  rax, [netChatBuf]
    mov  byte [rax + rdx], 0
    mov  dword [netChatPending], 1
    jmp  .np_len_skip
.np_chk_player:
    cmp  byte [rbx], NT_PLAYER
    jne  .np_advance
    mov  eax, [rbx+7]
    mov  [netPeerX], eax
    mov  eax, [rbx+11]
    mov  [netPeerY], eax
    mov  eax, [rbx+15]
    mov  [netPeerZ], eax
    mov  eax, [rbx+19]
    mov  [netPeerYaw], eax
    mov  eax, [rbx+23]
    mov  [netPeerPitch], eax
    mov  dword [netPeerLive], 1
.np_len_skip:
    movzx eax, word [rbx+1]
    add  eax, 3
    add  r13d, eax
    jmp  .np_frame

.np_advance:
    ; ---- re-read the frame length from the buffer: ecx is caller-saved and
    ;      net_apply_block -> world_set_block/world_rebuild definitely clobbers
    ;      it, which used to make the parser jump into the middle of the next
    ;      frame after the first block edit
    movzx eax, word [rbx+1]
    add  eax, 3
    add  r13d, eax
    jmp  .np_frame

.np_compact:
    ; ---- shift the leftovers down
    mov  eax, [rxLen]
    sub  eax, r13d
    jle  .np_cleared
    lea  rsi, [rxBuf]
    add  rsi, r13
    lea  rdi, [rxBuf]
    mov  ecx, eax
    rep  movsb
    mov  [rxLen], eax
    jmp  .np_done
.np_cleared:
    mov  dword [rxLen], 0

.np_done:
    add  rsp, 48
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

section .data
txBuf        times 256 db 0
netMode      dd 0
netConnected dd 0
netRxMessages dd 0
netBlocksApplied dd 0
netLastBlock dd 0,0,0,0
netTxMessages dd 0
netPeerX     dd 0.0
netPeerY     dd 0.0
netPeerZ     dd 0.0
netPeerYaw   dd 0.0
netPeerPitch dd 0.0
netPeerLive  dd 0
netReconnects dd 0
netRetryTimer dd 0
netChatPending dd 0
netIdleTimer  dd 0
align 4
netAddr      times 16 db 0

section .bss
align 8
; sizeof(WSADATA) is 408: reserving 64 let WSAStartup scribble over txBuf
wsaData   resb 512
netSock   resq 1
netListen resq 1
netChatBuf resb 96
rxBuf     resb 4096
rxLen     resd 1
