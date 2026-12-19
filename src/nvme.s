# Native read-only NVMe SMART provider via SetupAPI and Windows storage IOCTLs.
# No vendor service, kernel driver installation, writes or raw command passthrough.
# Runs on the existing storage worker once per five samples.
.equ NVME_MAX,3
.equ NVME_RECORD,96
.equ NVME_SNAPSHOT,8+NVME_MAX*NVME_RECORD
.equ NVME_PROTOCOL_QUERY_SIZE,560
.section .rdata,"dr"
.align 4
nvmeDiskGuid:
    .long 0x53f56307
    .short 0xb6bf,0x11d0
    .byte 0x94,0xf2,0x00,0xa0,0xc9,0x1e,0xfb,0x8b
nvmeFallback: .asciz "NVMe drive"
.data
.align 8
nvmeList: .quad -1
nvmeHandle: .quad -1
nvmeIndex: .long 0
nvmeDelay: .long 0
nvmeSequence: .long 0
.align 8
nvmeStamp: .quad 0
.globl nvmePending
nvmePending: .zero NVME_SNAPSHOT
nvmePublished: .zero NVME_SNAPSHOT
.globl nvmeDisplay
nvmeDisplay: .long -1,0
    .zero NVME_MAX*NVME_RECORD
.bss
.align 8
nvmeInterface: .zero 32
nvmeDetail: .zero 8192
nvmeReturned: .zero 4
nvmeProperty: .zero 12
nvmeDescriptor: .zero 4096
nvmeProtocol: .zero NVME_PROTOCOL_QUERY_SIZE
nvmeDevNumber: .zero 12

# Zero query access where the class driver permits it, otherwise read only.
# ECX desired access. The enumerated path is the only device opened.
frame nvme_open,72
    mov edx,ecx
    lea rcx,[rip+nvmeDetail+4]
    mov r8d,3 # FILE_SHARE_READ | FILE_SHARE_WRITE
    xor r9d,r9d
    mov qword ptr [rsp+32],3 # OPEN_EXISTING
    mov qword ptr [rsp+40],0
    mov qword ptr [rsp+48],0
    call CreateFileW
    mov [rip+nvmeHandle],rax
    finish 72

frame nvme_close,40
    mov rcx,[rip+nvmeHandle]
    cmp rcx,-1
    je nvme_closed
    call CloseHandle
    mov qword ptr [rip+nvmeHandle],-1
nvme_closed:
    finish 40

# ECX IOCTL, RDX input, R8D input size, R9 output.
# fifth argument: output size. No asynchronous buffer lifetime here.
frame nvme_ioctl,72
    mov [rsp+32],r9
    mov eax,[rsp+112]
    mov [rsp+40],eax
    lea rax,[rip+nvmeReturned]
    mov [rsp+48],rax
    mov qword ptr [rsp+56],0
    mov r9d,r8d
    mov r8,rdx
    mov edx,ecx
    mov rcx,[rip+nvmeHandle]
    mov dword ptr [rip+nvmeReturned],0
    call DeviceIoControl
    finish 72

frame nvme_device_descriptor,40
    mov ecx,0x2d1400 # IOCTL_STORAGE_QUERY_PROPERTY (FILE_ANY_ACCESS)
    lea rdx,[rip+nvmeProperty]
    mov r8d,12
    lea r9,[rip+nvmeDescriptor]
    mov dword ptr [rsp+32],4096
    call nvme_ioctl
    test eax,eax
    jz nvme_device_bad
    cmp dword ptr [rip+nvmeReturned],36
    jb nvme_device_bad
    cmp dword ptr [rip+nvmeReturned],4096
    ja nvme_device_bad
    mov eax,[rip+nvmeDescriptor+4]
    cmp eax,36
    jb nvme_device_bad
    cmp eax,[rip+nvmeReturned]
    ja nvme_device_bad
    cmp dword ptr [rip+nvmeDescriptor+28],17 # BusTypeNvme
    jne nvme_device_other
    mov eax,1
    jmp nvme_device_done
nvme_device_other:
    xor eax,eax
    jmp nvme_device_done
nvme_device_bad:
    mov eax,-1
nvme_device_done:
    finish 40

# RCX record. Name is ASCII per STORAGE_DEVICE_DESCRIPTOR.
# Validate the returned string bounds; never expose serial numbers.
frame nvme_device_name,56
    mov [rsp+40],rcx
    lea r8,[rip+nvmeFallback]
    mov eax,[rip+nvmeDescriptor+16] # ProductIdOffset
    cmp eax,36
    jb nvme_name_copy
    mov edx,[rip+nvmeDescriptor+4]
    cmp eax,edx
    jae nvme_name_copy
    sub edx,eax
    lea r10,[rip+nvmeDescriptor]
    lea r10,[r10+rax]
    xor eax,eax
nvme_name_bound:
    cmp eax,edx
    jae nvme_name_copy
    cmp byte ptr [r10+rax],0
    je nvme_name_valid
    inc eax
    jmp nvme_name_bound
nvme_name_valid:
    test eax,eax
    jz nvme_name_copy
    mov r8,r10
nvme_name_copy:
    mov rcx,[rsp+40]
    add rcx,32
    xor edx,edx
nvme_name_next:
    mov al,[r8+rdx]
    test al,al
    jz nvme_name_end
    cmp al,32
    jb nvme_name_clean
    cmp al,126
    jbe nvme_name_write
nvme_name_clean:
    mov al,32
nvme_name_write:
    mov [rcx+rdx],al
    inc edx
    cmp edx,63
    jb nvme_name_next
nvme_name_end:
    mov byte ptr [rcx+rdx],0
    # Stable physical device number, not enumeration ordinal.
    mov ecx,0x2d1080 # IOCTL_STORAGE_GET_DEVICE_NUMBER
    xor edx,edx
    xor r8d,r8d
    lea r9,[rip+nvmeDevNumber]
    mov dword ptr [rsp+32],12
    call nvme_ioctl
    test eax,eax
    jz nvme_name_done
    cmp dword ptr [rip+nvmeReturned],12
    jb nvme_name_done
    mov eax,[rip+nvmeDevNumber+4]
    test eax,eax
    js nvme_name_done
    mov rcx,[rsp+40]
    mov [rcx],eax
nvme_name_done:
    finish 56

# RCX descriptor, EDX bytes returned, R8 record. Return 1 when the
# full 512-byte health page is valid. Unknown/counter overflow stays N/A.
.globl nvme_parse_health
nvme_parse_health:
    cmp edx,48
    jb nvme_parse_bad
    cmp dword ptr [rcx],48 # descriptor Version
    jne nvme_parse_bad
    cmp dword ptr [rcx+4],48 # descriptor Size
    jb nvme_parse_bad
    cmp [rcx+4],edx
    ja nvme_parse_bad
    cmp dword ptr [rcx+8],3 # ProtocolTypeNvme
    jne nvme_parse_bad
    cmp dword ptr [rcx+12],2 # NVMeDataTypeLogPage
    jne nvme_parse_bad
    cmp dword ptr [rcx+28],512
    jb nvme_parse_bad
    mov eax,[rcx+24] # offset relative to protocol data at +8
    cmp eax,40
    jb nvme_parse_bad
    sub edx,8
    cmp eax,edx
    ja nvme_parse_bad
    sub edx,eax
    cmp edx,512
    jb nvme_parse_bad
    cmp [rcx+28],edx
    ja nvme_parse_bad
    lea r10,[rcx+rax+8]
    # Temperature is whole Kelvin. 0 or UINT16_MAX is unavailable.
    movzx eax,word ptr [r10+1]
    cmp eax,273
    jb nvme_temp_missing
    cmp eax,473
    ja nvme_temp_missing
    sub eax,273
    mov [r8+4],eax
nvme_temp_missing:
    movzx eax,byte ptr [r10+5] # percentage used; may exceed 100
    mov [r8+8],eax
    movzx eax,byte ptr [r10+3] # available spare
    cmp eax,100
    ja nvme_spare_missing
    mov [r8+12],eax
nvme_spare_missing:
    movzx eax,byte ptr [r10] # critical warning bits
    mov [r8+16],eax
    # SMART counters are unsigned 128-bit little endian. Reject out-of-range
    # values rather than truncating them into signed display integers.
    cmp qword ptr [r10+136],0
    jne nvme_hours_missing
    mov rax,[r10+128]
    cmp rax,0x7fffffff
    ja nvme_hours_missing
    mov [r8+20],eax
nvme_hours_missing:
    cmp qword ptr [r10+152],0
    jne nvme_shutdown_missing
    mov rax,[r10+144]
    cmp rax,0x7fffffff
    ja nvme_shutdown_missing
    mov [r8+24],eax
nvme_shutdown_missing:
    cmp qword ptr [r10+168],0
    jne nvme_media_missing
    mov rax,[r10+160]
    cmp rax,0x7fffffff
    ja nvme_media_missing
    mov [r8+28],eax
nvme_media_missing:
    mov eax,1
    ret
nvme_parse_bad:
    xor eax,eax
    ret

# RCX record, EDX property ID (namespace first, then controller).
frame nvme_query_health,56
    mov [rsp+40],rcx
    mov [rsp+48],edx
    lea r10,[rip+nvmeProtocol]
    xor eax,eax
    xor ecx,ecx
nvme_zero_query:
    mov [r10+rcx*8],rax
    inc ecx
    cmp ecx,NVME_PROTOCOL_QUERY_SIZE/8
    jb nvme_zero_query
    mov eax,[rsp+48]
    mov [r10],eax
    mov dword ptr [r10+8],3 # ProtocolTypeNvme
    mov dword ptr [r10+12],2 # NVMeDataTypeLogPage
    mov dword ptr [r10+16],2 # SMART / Health Information log page
    mov dword ptr [r10+24],40
    mov dword ptr [r10+28],512
    mov dword ptr [r10+44],1 # retain asynchronous events (do not acknowledge)
    mov ecx,0x2d1400
    lea rdx,[rip+nvmeProtocol]
    mov r8d,NVME_PROTOCOL_QUERY_SIZE
    mov r9,rdx
    mov dword ptr [rsp+32],NVME_PROTOCOL_QUERY_SIZE
    call nvme_ioctl
    test eax,eax
    jz nvme_query_done
    mov edx,[rip+nvmeReturned]
    cmp edx,NVME_PROTOCOL_QUERY_SIZE
    ja nvme_query_failed
    lea rcx,[rip+nvmeProtocol]
    mov r8,[rsp+40]
    call nvme_parse_health
    jmp nvme_query_done
nvme_query_failed:
    xor eax,eax
nvme_query_done:
    finish 56

frame nvme_read_health,40
    mov [rsp+32],rcx
    mov edx,50 # StorageDeviceProtocolSpecificProperty
    call nvme_query_health
    test eax,eax
    jnz nvme_read_done
    mov rcx,[rsp+32]
    mov edx,49 # StorageAdapterProtocolSpecificProperty
    call nvme_query_health
nvme_read_done:
    finish 40

frame nvme_poll,88
    mov dword ptr [rip+nvmePending],-1
    mov dword ptr [rip+nvmePending+4],0
    lea rcx,[rip+nvmeDiskGuid]
    xor edx,edx
    xor r8d,r8d
    mov r9d,0x12 # DIGCF_PRESENT | DIGCF_DEVICEINTERFACE
    call SetupDiGetClassDevsW
    cmp rax,-1
    je nvme_poll_done
    mov [rip+nvmeList],rax
    mov dword ptr [rip+nvmeIndex],0
    mov dword ptr [rip+nvmePending],0
nvme_next:
    mov dword ptr [rip+nvmeInterface],32
    mov rcx,[rip+nvmeList]
    xor edx,edx
    lea r8,[rip+nvmeDiskGuid]
    mov r9d,[rip+nvmeIndex]
    lea rax,[rip+nvmeInterface]
    mov [rsp+32],rax
    call SetupDiEnumDeviceInterfaces
    test eax,eax
    jz nvme_poll_cleanup
    mov dword ptr [rip+nvmeDetail],8
    mov rcx,[rip+nvmeList]
    lea rdx,[rip+nvmeInterface]
    lea r8,[rip+nvmeDetail]
    mov r9d,8192
    lea rax,[rip+nvmeReturned]
    mov [rsp+32],rax
    mov qword ptr [rsp+40],0
    call SetupDiGetDeviceInterfaceDetailW
    test eax,eax
    jz nvme_advance
    mov dword ptr [rsp+48],0
    xor ecx,ecx
    call nvme_open
    cmp rax,-1
    je nvme_open_read
    call nvme_device_descriptor
    cmp eax,-1
    jne nvme_check_type
nvme_open_read:
    call nvme_close
    mov dword ptr [rsp+48],1
    mov ecx,0x80000000 # GENERIC_READ, never GENERIC_WRITE
    call nvme_open
    cmp rax,-1
    je nvme_advance
    call nvme_device_descriptor
nvme_check_type:
    cmp eax,1
    jne nvme_close_advance
    mov eax,[rip+nvmePending]
    cmp eax,NVME_MAX
    jb nvme_record
    inc dword ptr [rip+nvmePending+4]
    jmp nvme_close_advance
nvme_record:
    imul eax,eax,NVME_RECORD
    lea rcx,[rip+nvmePending+8]
    add rcx,rax
    mov [rsp+56],rcx
    xor eax,eax
nvme_record_clear:
    mov dword ptr [rcx+rax*4],-1
    inc eax
    cmp eax,8
    jb nvme_record_clear
    inc dword ptr [rip+nvmePending]
    call nvme_device_name
    mov rcx,[rsp+56]
    call nvme_read_health
    test eax,eax
    jnz nvme_close_advance
    cmp dword ptr [rsp+48],0
    jne nvme_close_advance
    call nvme_close
    mov ecx,0x80000000
    call nvme_open
    cmp rax,-1
    je nvme_advance
    mov rcx,[rsp+56]
    call nvme_read_health
nvme_close_advance:
    call nvme_close
nvme_advance:
    inc dword ptr [rip+nvmeIndex]
    cmp dword ptr [rip+nvmeIndex],64
    jb nvme_next
nvme_poll_cleanup:
    mov rcx,[rip+nvmeList]
    call SetupDiDestroyDeviceInfoList
    mov qword ptr [rip+nvmeList],-1
nvme_poll_done:
    finish 88

frame nvme_publish,40
    call GetTickCount64
    lock inc dword ptr [rip+nvmeSequence]
    mov [rip+nvmeStamp],rax
    lea r8,[rip+nvmePending]
    lea r9,[rip+nvmePublished]
    xor ecx,ecx
nvme_publish_next:
    mov rax,[r8+rcx*8]
    mov [r9+rcx*8],rax
    inc ecx
    cmp ecx,NVME_SNAPSHOT/8
    jb nvme_publish_next
    lock inc dword ptr [rip+nvmeSequence]
    finish 40

frame nvme_tick,40
    cmp dword ptr [rip+nvmeDelay],0
    je nvme_tick_now
    dec dword ptr [rip+nvmeDelay]
    jmp nvme_tick_done
nvme_tick_now:
    call nvme_poll
    call nvme_publish
    mov dword ptr [rip+nvmeDelay],4
nvme_tick_done:
    finish 40

frame nvme_copy_sample,360
    mov dword ptr [rip+nvmeDisplay],-1
    mov eax,[rip+nvmeSequence]
    test eax,1
    jnz nvme_copy_done
    mov [rsp+32],eax
    mov rax,[rip+nvmeStamp]
    test rax,rax
    jz nvme_copy_done
    mov [rsp+40],rax
    lea r10,[rip+nvmePublished]
    xor ecx,ecx
nvme_capture:
    mov rax,[r10+rcx*8]
    mov [rsp+48+rcx*8],rax
    inc ecx
    cmp ecx,NVME_SNAPSHOT/8
    jb nvme_capture
    mov eax,[rip+nvmeSequence]
    cmp eax,[rsp+32]
    jne nvme_copy_done
    call GetTickCount64
    sub rax,[rsp+40]
    cmp rax,15000
    ja nvme_copy_done
    lea r10,[rip+nvmeDisplay]
    xor ecx,ecx
nvme_snapshot_copy:
    mov rax,[rsp+48+rcx*8]
    mov [r10+rcx*8],rax
    inc ecx
    cmp ecx,NVME_SNAPSHOT/8
    jb nvme_snapshot_copy
nvme_copy_done:
    finish 360
