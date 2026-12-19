# Native HX1500i telemetry provider.
# Verified on target PC using PSU diagnostic v1.1: VID 1B1C/PID 1C1F,
# vendor HID usage page, 65-byte reports, five sensor queries.
# No vendor library, no settings commands. The unsupported optional
# current query is deliberately excluded and AC watts/efficiency not guessed.
.section .rdata,"dr"
psuTarget: .asciz "vid_1b1c&pid_1c1f"
psuStatus0: .asciz "PSU: starting native HID"
psuStatus1: .asciz "PSU: awaiting fresh sample"
psuStatus2: .asciz "PSU: not found or busy; retrying"
psuStatus3: .asciz "PSU: interface layout rejected"
psuStatus4: .asciz "PSU: communication failed; retrying"
psuStatus5: .asciz "PSU: some sensors unavailable"
psuStatus6: .asciz "PSU: stalled; restart Native Telemetry"
.align 8
psuStatusText: .quad psuStatus0,psuStatus1,psuStatus2,psuStatus3,psuStatus4,psuStatus5,psuStatus6
# Command, max valid value scaled to hundredths, local slot.
# Preserve probe's actual verified request order: watts, volts, VRM,
# case, fan. Fixed whitelist (no arbitrary externally supplied command).
psuQueries:
    .long 0xee,200000,1
    .long 0x88,30000,0
    .long 0x8d,15000,2
    .long 0x8e,15000,3
    .long 0x90,1000000,4
.data
.align 8
psuThread: .quad 0
psuStopEvent: .quad 0
psuDevice: .quad 0
psuIOEvent: .quad 0
psuList: .quad 0
psuPreparsed: .quad 0
psuStamp: .quad 0
psuSeq: .long 0
psuStatus: .long 0
psuPoisoned: .long 0
psuIndex: .long 0
psuReturned: .long 0
psuCount: .long 0
psuPrevious: .short 0
.align 4
psuPendingValues: .long -1,-1,-1,-1,-1
psuPublished: .long -1,-1,-1,-1,-1
.bss
.align 8
psuGuid: .zero 16
psuIface: .zero 32
psuDetail: .zero 8192
psuAttributes: .zero 12
psuCaps: .zero 64
.align 8
psuOV: .zero 32
psuOut: .zero 65
psuIn: .zero 65

frame psu_start, 56
    xor ecx,ecx
    mov edx,1
    xor r8d,r8d
    xor r9d,r9d
    call CreateEventW
    test rax,rax
    jz psu_start_fail
    mov [rip+psuStopEvent],rax
    xor ecx,ecx
    xor edx,edx
    lea r8,[rip+psu_worker]
    xor r9d,r9d
    mov qword ptr [rsp+32],0
    mov qword ptr [rsp+40],0
    call CreateThread
    test rax,rax
    jz psu_start_close
    mov [rip+psuThread],rax
    jmp psu_start_done
psu_start_close:
    mov rcx,[rip+psuStopEvent]
    call CloseHandle
    mov qword ptr [rip+psuStopEvent],0
psu_start_fail:
    mov dword ptr [rip+psuStatus],6
psu_start_done:
    finish 56

frame psu_stop, 40
    mov rcx,[rip+psuThread]
    test rcx,rcx
    jz psu_stop_done
    mov rcx,[rip+psuStopEvent]
    call SetEvent
    mov rcx,[rip+psuThread]
    mov edx,5000
    call WaitForSingleObject
    test eax,eax
    jne psu_stop_done # leave static buffers and handles intact on stall
    mov rcx,[rip+psuThread]
    call CloseHandle
    mov qword ptr [rip+psuThread],0
    mov rcx,[rip+psuStopEvent]
    call CloseHandle
    mov qword ptr [rip+psuStopEvent],0
psu_stop_done:
    finish 40

# GUI thread: stable sequence snapshot. The single writer uses two
# locked increments (odd during publication, even when complete).
# No blocking lock on GUI thread. Old data is unavailable after 3.5s.
frame psu_copy_sample, 88
    lea r10,[rip+metrics+28]
    xor ecx,ecx
psu_gui_clear:
    mov dword ptr [r10+rcx*4],-1
    inc ecx
    cmp ecx,5
    jb psu_gui_clear
    mov eax,[rip+psuSeq]
    test eax,1
    jnz psu_gui_done
    mov [rsp+40],eax
    mov rax,[rip+psuStamp]
    mov [rsp+48],rax
    lea r10,[rip+psuPublished]
    xor ecx,ecx
psu_gui_capture:
    mov eax,[r10+rcx*4]
    mov [rsp+56+rcx*4],eax
    inc ecx
    cmp ecx,5
    jb psu_gui_capture
    mov eax,[rip+psuSeq]
    cmp eax,[rsp+40]
    jne psu_gui_done
    call GetTickCount64
    sub rax,[rsp+48]
    cmp rax,3500
    ja psu_gui_done
    lea r10,[rip+metrics+28]
    xor ecx,ecx
psu_gui_use:
    mov eax,[rsp+56+rcx*4]
    mov [r10+rcx*4],eax
    inc ecx
    cmp ecx,5
    jb psu_gui_use
psu_gui_done:
    finish 88

# Worker-only temporary array. Publish once as a complete coherent set.
frame psu_publish, 40
    call GetTickCount64
    lock inc dword ptr [rip+psuSeq]
    mov [rip+psuStamp],rax
    lea r10,[rip+psuPendingValues]
    lea r11,[rip+psuPublished]
    xor ecx,ecx
psu_pub_loop:
    mov eax,[r10+rcx*4]
    mov [r11+rcx*4],eax
    inc ecx
    cmp ecx,5
    jb psu_pub_loop
    lock inc dword ptr [rip+psuSeq]
    finish 40

.text
psu_clear_pending:
    lea r10,[rip+psuPendingValues]
    xor ecx,ecx
psu_clear_loop:
    mov dword ptr [r10+rcx*4],-1
    inc ecx
    cmp ecx,5
    jb psu_clear_loop
    ret

# All HID operations run outside the GUI thread.
frame psu_worker, 72
psu_worker_open:
    mov rcx,[rip+psuStopEvent]
    xor edx,edx
    call WaitForSingleObject
    cmp eax,258
    jne psu_worker_exit
    call psu_open
    test eax,eax
    jz psu_worker_retry
    mov ecx,0xfe # verified handshake only
    call psu_exchange
    test eax,eax
    js psu_worker_transport
psu_worker_poll:
    call psu_clear_pending
    mov dword ptr [rsp+56],0 # index
    mov dword ptr [rsp+60],0 # valid count
psu_worker_query:
    mov rcx,[rip+psuStopEvent]
    xor edx,edx
    call WaitForSingleObject
    cmp eax,258
    jne psu_worker_exit
    mov eax,[rsp+56]
    imul eax,12
    lea r10,[rip+psuQueries]
    add r10,rax
    mov [rsp+64],r10
    mov ecx,[r10]
    call psu_exchange
    cmp eax,-2
    je psu_worker_transport
    cmp eax,-1
    je psu_worker_next
    mov ecx,eax
    call psu_decode_linear11
    test rax,rax
    js psu_worker_next
    mov r10,[rsp+64]
    mov edx,[r10+4]
    cmp rax,rdx
    ja psu_worker_next
    cmp dword ptr [r10],0x90
    jne psu_worker_store
    xor edx,edx
    mov ecx,100
    div ecx # RPM is a whole number; other metrics use hundredths
psu_worker_store:
    mov edx,[r10+8]
    lea r10,[rip+psuPendingValues]
    mov [r10+rdx*4],eax
    inc dword ptr [rsp+60]
psu_worker_next:
    inc dword ptr [rsp+56]
    cmp dword ptr [rsp+56],5
    jb psu_worker_query
    call psu_publish
    mov dword ptr [rip+psuStatus],1
    cmp dword ptr [rsp+60],5
    je psu_worker_wait
    mov dword ptr [rip+psuStatus],5
psu_worker_wait:
    mov rcx,[rip+psuStopEvent]
    mov edx,1000
    call WaitForSingleObject
    cmp eax,258
    je psu_worker_poll
    jmp psu_worker_exit
psu_worker_transport:
    mov dword ptr [rip+psuStatus],4
    cmp dword ptr [rip+psuPoisoned],0
    je psu_worker_retry
    mov dword ptr [rip+psuStatus],6
    jmp psu_worker_exit
psu_worker_retry:
    # No stale values from a broken session. Wait ten seconds between
    # discovery/transport failures; restart the handshake on reconnect.
    call psu_close
    call psu_clear_pending
    call psu_publish
    mov rcx,[rip+psuStopEvent]
    mov edx,10000
    call WaitForSingleObject
    cmp eax,258
    je psu_worker_open
psu_worker_exit:
    call psu_clear_pending
    call psu_publish
    call psu_close
    xor eax,eax
    finish 72

# Verify target path, exact physical identity and vendor report layout.
# Only the actual HX1500i interface is opened for request/response.
frame psu_open, 72
    mov dword ptr [rip+psuIndex],0
    mov dword ptr [rip+psuStatus],2
    mov word ptr [rip+psuPrevious],0
    lea rcx,[rip+psuGuid]
    call HidD_GetHidGuid
    lea rcx,[rip+psuGuid]
    xor edx,edx
    xor r8d,r8d
    mov r9d,0x12 # DIGCF_PRESENT|DIGCF_DEVICEINTERFACE
    call SetupDiGetClassDevsW
    cmp rax,-1
    je psu_open_fail
    mov [rip+psuList],rax
psu_enum:
    mov dword ptr [rip+psuIface],32
    mov rcx,[rip+psuList]
    xor edx,edx
    lea r8,[rip+psuGuid]
    mov r9d,[rip+psuIndex]
    lea rax,[rip+psuIface]
    mov [rsp+32],rax
    call SetupDiEnumDeviceInterfaces
    test eax,eax
    jz psu_open_fail
    mov dword ptr [rip+psuDetail],8
    mov rcx,[rip+psuList]
    lea rdx,[rip+psuIface]
    lea r8,[rip+psuDetail]
    mov r9d,8192
    lea rax,[rip+psuReturned]
    mov [rsp+32],rax
    mov qword ptr [rsp+40],0
    call SetupDiGetDeviceInterfaceDetailW
    test eax,eax
    jz psu_enum_next
    lea rcx,[rip+psuDetail+4]
    mov edx,4094
    call psu_matches_target
    test eax,eax
    jz psu_enum_next
    lea rcx,[rip+psuDetail+4]
    mov edx,0xc0000000 # query output + input only
    xor r8d,r8d # exclusive, no competing clients
    xor r9d,r9d
    mov qword ptr [rsp+32],3
    mov qword ptr [rsp+40],0x40000000
    mov qword ptr [rsp+48],0
    call CreateFileW
    cmp rax,-1
    je psu_enum_next
    mov [rip+psuDevice],rax
    mov dword ptr [rip+psuAttributes],12
    mov rcx,rax
    lea rdx,[rip+psuAttributes]
    call HidD_GetAttributes
    test al,al
    jz psu_bad_layout
    cmp word ptr [rip+psuAttributes+4],0x1b1c
    jne psu_bad_layout
    cmp word ptr [rip+psuAttributes+6],0x1c1f
    jne psu_bad_layout
    mov rcx,[rip+psuDevice]
    lea rdx,[rip+psuPreparsed]
    call HidD_GetPreparsedData
    test al,al
    jz psu_bad_layout
    mov rcx,[rip+psuPreparsed]
    lea rdx,[rip+psuCaps]
    call HidP_GetCaps
    mov [rsp+56],eax
    mov rcx,[rip+psuPreparsed]
    call HidD_FreePreparsedData
    mov qword ptr [rip+psuPreparsed],0
    cmp dword ptr [rsp+56],0x110000
    jne psu_bad_layout
    cmp word ptr [rip+psuCaps+2],0xff00
    jne psu_bad_layout # exact verified vendor usage page
    cmp word ptr [rip+psuCaps+4],65
    jne psu_bad_layout
    cmp word ptr [rip+psuCaps+6],65
    jne psu_bad_layout
    xor ecx,ecx
    mov edx,1
    xor r8d,r8d
    xor r9d,r9d
    call CreateEventW
    test rax,rax
    jz psu_bad_layout
    mov [rip+psuIOEvent],rax
    mov rcx,[rip+psuDevice]
    call HidD_FlushQueue
    test al,al
    jz psu_bad_layout
    call psu_close_list
    mov eax,1
    jmp psu_open_done
psu_bad_layout:
    mov dword ptr [rip+psuStatus],3
    call psu_close_candidate
psu_enum_next:
    inc dword ptr [rip+psuIndex]
    jmp psu_enum
psu_open_fail:
    call psu_close_list
    xor eax,eax
psu_open_done:
    finish 72

frame psu_close_list, 40
    mov rcx,[rip+psuList]
    test rcx,rcx
    jz psu_close_list_done
    call SetupDiDestroyDeviceInfoList
    mov qword ptr [rip+psuList],0
psu_close_list_done:
    finish 40

frame psu_close_candidate, 40
    # If cancellation cannot be confirmed, retain resources and static
    # buffers until process exit. Never reacquire or overwrite that session.
    cmp dword ptr [rip+psuPoisoned],0
    jne psu_close_candidate_done
    mov rcx,[rip+psuIOEvent]
    test rcx,rcx
    jz psu_close_device
    call CloseHandle
    mov qword ptr [rip+psuIOEvent],0
psu_close_device:
    mov rcx,[rip+psuDevice]
    test rcx,rcx
    jz psu_close_candidate_done
    call CloseHandle
    mov qword ptr [rip+psuDevice],0
psu_close_candidate_done:
    finish 40

frame psu_close, 40
    call psu_close_candidate
    call psu_close_list
    finish 40

# RCX=UTF16 path, EDX=maximum characters. Bounded case-insensitive comparison
# at a path separator. Exact VID/PID including a following delimiter.
# COURSE CONCEPT: pointer traversal, bitwise operations, loops.
.text
.globl psu_matches_target
psu_matches_target:
    xor r8d,r8d
psu_target_outer:
    cmp r8d,edx
    jae psu_target_no
    movzx eax,word ptr [rcx+r8*2]
    test eax,eax
    jz psu_target_no
    cmp eax,35 # '#'
    jne psu_target_advance
    lea r9d,[r8d+1]
    xor r10d,r10d
psu_target_inner:
    cmp r9d,edx
    jae psu_target_no
    lea r11,[rip+psuTarget]
    movzx eax,byte ptr [r11+r10]
    test eax,eax
    jz psu_target_delimiter
    movzx r11d,word ptr [rcx+r9*2]
    cmp r11d,65
    jb psu_target_cmp
    cmp r11d,90
    ja psu_target_cmp
    or r11d,32
psu_target_cmp:
    cmp eax,r11d
    jne psu_target_advance
    inc r9d
    inc r10d
    jmp psu_target_inner
psu_target_delimiter:
    movzx eax,word ptr [rcx+r9*2]
    cmp eax,35
    je psu_target_yes
    cmp eax,38
    je psu_target_yes
psu_target_advance:
    inc r8d
    jmp psu_target_outer
psu_target_yes:
    mov eax,1
    ret
psu_target_no:
    xor eax,eax
    ret


# Signed PMBus LINEAR11: upper five bits signed exponent, lower eleven
# signed mantissa. Return signed 64-bit hundredths of unit.
# COURSE CONCEPT: shifts, sign extension, multiply, variable shift.
# Calculations fit signed 64 bits for the complete 16-bit input domain.
.text
.globl psu_decode_linear11
psu_decode_linear11:
    movsx eax,cx
    sar eax,11
    mov edx,ecx
    shl edx,21
    sar edx,21
    movsxd rdx,edx
    imul rdx,rdx,100
    mov ecx,eax
    mov rax,rdx
    test ecx,ecx
    js psu_decode_fraction
    shl rax,cl
    ret
psu_decode_fraction:
    neg ecx
    sar rax,cl
    ret


# One query/response. Read-only protocol whitelist deliberately omits
# unsupported input current and ALL configuration/tuning commands.
# -1 = unsupported, -2 = failed transport, otherwise raw LINEAR11.
frame psu_exchange, 72
    mov [rsp+56],ecx
    cmp ecx,0xfe
    je psu_req_make
    cmp ecx,0xee
    je psu_req_make
    cmp ecx,0x88
    je psu_req_make
    cmp ecx,0x8d
    je psu_req_make
    cmp ecx,0x8e
    je psu_req_make
    cmp ecx,0x90
    jne psu_req_unsupported
psu_req_make:
    mov rcx,[rip+psuDevice]
    call HidD_FlushQueue
    test al,al
    jz psu_req_transport
    mov dword ptr [rsp+60],0
    lea r10,[rip+psuOut]
    lea r11,[rip+psuIn]
    xor eax,eax
psu_req_clear:
    mov byte ptr [r10+rax],0
    mov byte ptr [r11+rax],0
    inc eax
    cmp eax,65
    jb psu_req_clear
    mov eax,[rsp+56]
    mov byte ptr [r10+1],3
    mov [r10+2],al
    cmp eax,0xfe
    jne psu_req_write
    mov byte ptr [r10+1],0xfe
    mov byte ptr [r10+2],3
psu_req_write:
    lea rcx,[rip+psuOut]
    mov edx,1
    call psu_report_io
    test eax,eax
    jz psu_req_transport
psu_req_read:
    lea rcx,[rip+psuIn]
    xor edx,edx
    call psu_report_io
    test eax,eax
    jz psu_req_transport
    cmp byte ptr [rip+psuIn],0
    jne psu_req_transport
    movzx eax,word ptr [rip+psuIn+1]
    cmp ax,[rip+psuOut+1]
    je psu_req_ok
    cmp ax,[rip+psuPrevious]
    jne psu_req_check
    test ax,ax
    jz psu_req_transport
    inc dword ptr [rsp+60]
    cmp dword ptr [rsp+60],2
    jbe psu_req_read
    jmp psu_req_transport
psu_req_check:
    cmp dword ptr [rsp+56],0xfe
    je psu_req_transport
    cmp ax,3 # ordinary unsupported response
    jne psu_req_transport
psu_req_unsupported:
    mov eax,-1
    jmp psu_req_done
psu_req_transport:
    mov eax,-2
    jmp psu_req_done
psu_req_ok:
    mov [rip+psuPrevious],ax
    movzx eax,word ptr [rip+psuIn+3]
psu_req_done:
    finish 72

# Windows native overlapped report transfer, one second completion limit.
# Cancellation is confirmed before reusing a buffer. If cancellation
# itself stalls, mark provider poisoned so it never touches that buffer
# again. All buffers are static and survive until process termination.
frame psu_report_io, 72
    mov [rsp+56],rcx
    mov [rsp+64],edx
    cmp dword ptr [rip+psuPoisoned],0
    jne psu_io_fail
    mov rcx,[rip+psuIOEvent]
    call ResetEvent
    test eax,eax
    jz psu_io_fail
    lea r10,[rip+psuOV]
    xor eax,eax
    mov [r10],rax
    mov [r10+8],rax
    mov [r10+16],rax
    mov rax,[rip+psuIOEvent]
    mov [r10+24],rax
    mov dword ptr [rip+psuCount],0
    mov rcx,[rip+psuDevice]
    mov rdx,[rsp+56]
    mov r8d,65
    lea r9,[rip+psuCount]
    lea rax,[rip+psuOV]
    mov [rsp+32],rax
    cmp dword ptr [rsp+64],0
    je psu_io_read
    call WriteFile
    jmp psu_io_begin
psu_io_read:
    call ReadFile
psu_io_begin:
    test eax,eax
    jnz psu_io_count
    call GetLastError
    cmp eax,997
    jne psu_io_fail
    mov rcx,[rip+psuDevice]
    lea rdx,[rip+psuOV]
    lea r8,[rip+psuCount]
    mov r9d,1000
    mov qword ptr [rsp+32],0
    call GetOverlappedResultEx
    test eax,eax
    jnz psu_io_count
    mov rcx,[rip+psuDevice]
    lea rdx,[rip+psuOV]
    call CancelIoEx
    mov rcx,[rip+psuDevice]
    lea rdx,[rip+psuOV]
    lea r8,[rip+psuCount]
    mov r9d,1000
    mov qword ptr [rsp+32],0
    call GetOverlappedResultEx
    test eax,eax
    jnz psu_io_fail # completed after timeout; discard the sample
    call GetLastError
    cmp eax,258
    je psu_io_poison
    cmp eax,996
    je psu_io_poison
    cmp qword ptr [rip+psuOV],0x103 # STATUS_PENDING (HasOverlappedIoCompleted)
    je psu_io_poison
    jmp psu_io_fail # e.g. ERROR_OPERATION_ABORTED: completed
psu_io_poison:
    mov dword ptr [rip+psuPoisoned],1
    jmp psu_io_fail
psu_io_count:
    cmp dword ptr [rip+psuCount],65
    jne psu_io_fail
    mov eax,1
    jmp psu_io_done
psu_io_fail:
    xor eax,eax
psu_io_done:
    finish 72
