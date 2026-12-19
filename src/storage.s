# Storage: Windows PDH physical disk totals and fixed logical volume capacity.
# BEYOND COURSE MATERIAL: PDH is a native Windows system DLL, not a runtime
# dependency. English counter paths work on localized Windows installations.
# No raw disk access, administrator privileges, SMART passthrough or writes.
# Worker owns all OS queries; GUI consumes a sequence-checked snapshot.
.equ STORAGE_METRICS,7
.equ STORAGE_VOLUMES,8
.equ STORAGE_SNAPSHOT,168 # 7 metrics + count + extra count + padding + 8 records
.section .rdata,"dr"
storageCounter0: .asciz "\\PhysicalDisk(_Total)\\Disk Read Bytes/sec"
storageCounter1: .asciz "\\PhysicalDisk(_Total)\\Disk Write Bytes/sec"
storageCounter2: .asciz "\\PhysicalDisk(_Total)\\Disk Reads/sec"
storageCounter3: .asciz "\\PhysicalDisk(_Total)\\Disk Writes/sec"
storageCounter4: .asciz "\\PhysicalDisk(_Total)\\Avg. Disk sec/Read"
storageCounter5: .asciz "\\PhysicalDisk(_Total)\\Avg. Disk sec/Write"
storageCounter6: .asciz "\\PhysicalDisk(_Total)\\Avg. Disk Queue Length"
.align 8
storageCounters: .quad storageCounter0,storageCounter1,storageCounter2,storageCounter3,storageCounter4,storageCounter5,storageCounter6
# raw double -> integer / fixed point: bytes/sec to hundredths MiB/s,
# operations/sec to whole IOPS; seconds to hundredths ms; queue hundredths.
storageFactors: .double 0.000095367431640625,0.000095367431640625,1.0,1.0,100000.0,100000.0,100.0
storageMax: .double 2147480000.0
storageHalf: .double 0.5
.data
.align 8
storageThread: .quad 0
storageEvent: .quad 0
storageQuery: .quad 0
storageHandles: .zero 56
storageSequence: .long 0
storageWarm: .long 0
.align 8
storageStamp: .quad 0
.globl storagePending
storagePending: .zero STORAGE_SNAPSHOT
storagePublished: .zero STORAGE_SNAPSHOT
.globl storageDisplay
storageDisplay:
    .long -1,-1,-1,-1,-1,-1,-1,-1,0,0
    .zero 128
storageRoot: .asciz "A:\\"
.align 8
storageCapacity: .zero 24
storageValue: .zero 16

frame storage_start,56
    xor ecx,ecx
    mov edx,1
    xor r8d,r8d
    xor r9d,r9d
    call CreateEventW
    test rax,rax
    jz storage_start_done
    mov [rip+storageEvent],rax
    xor ecx,ecx
    xor edx,edx
    lea r8,[rip+storage_worker]
    xor r9d,r9d
    mov qword ptr [rsp+32],0
    mov qword ptr [rsp+40],0
    call CreateThread
    mov [rip+storageThread],rax
    test rax,rax
    jnz storage_start_done
    mov rcx,[rip+storageEvent]
    call CloseHandle
    mov qword ptr [rip+storageEvent],0
storage_start_done:
    finish 56

frame storage_stop,40
    cmp qword ptr [rip+storageThread],0
    je storage_stop_done
    mov rcx,[rip+storageEvent]
    call SetEvent
    mov rcx,[rip+storageThread]
    mov edx,5000
    call WaitForSingleObject
    test eax,eax
    jne storage_stop_done
    mov rcx,[rip+storageThread]
    call CloseHandle
    mov qword ptr [rip+storageThread],0
    mov rcx,[rip+storageEvent]
    call CloseHandle
    mov qword ptr [rip+storageEvent],0
storage_stop_done:
    finish 40

frame storage_close,40
    mov rcx,[rip+storageQuery]
    test rcx,rcx
    jz storage_close_done
    call PdhCloseQuery
    mov qword ptr [rip+storageQuery],0
storage_close_done:
    mov dword ptr [rip+storageWarm],0
    lea r10,[rip+storageHandles]
    xor eax,eax
storage_close_loop:
    mov qword ptr [r10+rax*8],0
    inc eax
    cmp eax,STORAGE_METRICS
    jb storage_close_loop
    finish 40

frame storage_open,56
    xor ecx,ecx
    xor edx,edx
    lea r8,[rip+storageQuery]
    call PdhOpenQueryA
    test eax,eax
    jnz storage_open_failed
    mov dword ptr [rsp+32],0
storage_add_counter:
    mov eax,[rsp+32]
    lea r10,[rip+storageCounters]
    mov rdx,[r10+rax*8]
    lea r9,[rip+storageHandles]
    lea r9,[r9+rax*8]
    mov rcx,[rip+storageQuery]
    xor r8d,r8d
    call PdhAddEnglishCounterA
    test eax,eax
    jz storage_added
    mov eax,[rsp+32]
    lea r10,[rip+storageHandles]
    mov qword ptr [r10+rax*8],0
storage_added:
    inc dword ptr [rsp+32]
    cmp dword ptr [rsp+32],STORAGE_METRICS
    jb storage_add_counter
    jmp storage_open_done
storage_open_failed:
    mov qword ptr [rip+storageQuery],0
storage_open_done:
    finish 56

# ECX counter index, XMM1 raw double. Reject negative, NaN and overflow
# before publishing fixed-point integers; a successful idle sample is zero.
.globl storage_convert
storage_convert:
    cmp ecx,STORAGE_METRICS
    jae storage_convert_bad
    xorpd xmm0,xmm0
    ucomisd xmm1,xmm0
    jb storage_convert_bad
    lea rax,[rip+storageFactors]
    mulsd xmm1,[rax+rcx*8]
    ucomisd xmm1,[rip+storageMax]
    ja storage_convert_bad
    addsd xmm1,[rip+storageHalf]
    cvttsd2si eax,xmm1
    ret
storage_convert_bad:
    mov eax,-1
    ret

frame storage_poll_counters,56
    lea r10,[rip+storagePending]
    xor ecx,ecx
storage_clear_metrics:
    mov dword ptr [r10+rcx*4],-1
    inc ecx
    cmp ecx,STORAGE_METRICS
    jb storage_clear_metrics
    cmp qword ptr [rip+storageQuery],0
    jne storage_collect
    call storage_open
    cmp qword ptr [rip+storageQuery],0
    je storage_counters_done
storage_collect:
    mov rcx,[rip+storageQuery]
    call PdhCollectQueryData
    test eax,eax
    jz storage_collected
    call storage_close
    jmp storage_counters_done
storage_collected:
    cmp dword ptr [rip+storageWarm],0
    jne storage_format_begin
    mov dword ptr [rip+storageWarm],1
    jmp storage_counters_done
storage_format_begin:
    mov dword ptr [rsp+32],0
storage_format_next:
    mov eax,[rsp+32]
    lea r10,[rip+storageHandles]
    mov rcx,[r10+rax*8]
    test rcx,rcx
    jz storage_format_skip
    mov edx,0x1200 # PDH_FMT_DOUBLE | PDH_FMT_NOSCALE
    xor r8d,r8d
    lea r9,[rip+storageValue]
    call PdhGetFormattedCounterValue
    test eax,eax
    jnz storage_format_skip
    cmp dword ptr [rip+storageValue],1 # VALID_DATA or NEW_DATA
    ja storage_format_skip
    mov ecx,[rsp+32]
    movsd xmm1,[rip+storageValue+8]
    call storage_convert
    lea r10,[rip+storagePending]
    mov ecx,[rsp+32]
    mov [r10+rcx*4],eax
storage_format_skip:
    inc dword ptr [rsp+32]
    cmp dword ptr [rsp+32],STORAGE_METRICS
    jb storage_format_next
storage_counters_done:
    finish 56

# Fixed drive letters only; no network/removable media. Capacity and free
# space use the caller-visible pair (disk quotas can affect both).
# Record: letter, free GiB, total GiB, percent used. Up to eight visible.
frame storage_poll_volumes,72
    mov dword ptr [rip+storagePending+28],-1
    mov dword ptr [rip+storagePending+32],0
    call GetLogicalDrives
    test eax,eax
    jz storage_volumes_done
    mov [rsp+32],eax
    mov dword ptr [rsp+40],0
    mov dword ptr [rip+storagePending+28],0
storage_volume_next:
    mov ecx,[rsp+40]
    bt dword ptr [rsp+32],ecx
    jnc storage_volume_skip
    lea eax,[rcx+65]
    mov byte ptr [rip+storageRoot],al
    lea rcx,[rip+storageRoot]
    call GetDriveTypeA
    cmp eax,3 # DRIVE_FIXED
    jne storage_volume_skip
    mov eax,[rip+storagePending+28]
    cmp eax,STORAGE_VOLUMES
    jb storage_volume_record
    inc dword ptr [rip+storagePending+32]
    jmp storage_volume_skip
storage_volume_record:
    shl eax,4
    lea r10,[rip+storagePending+40]
    add r10,rax
    mov [rsp+48],r10
    movzx eax,byte ptr [rip+storageRoot]
    mov [r10],eax
    mov dword ptr [r10+4],-1
    mov dword ptr [r10+8],-1
    mov dword ptr [r10+12],-1
    inc dword ptr [rip+storagePending+28]
    lea rcx,[rip+storageRoot]
    lea rdx,[rip+storageCapacity]
    lea r8,[rip+storageCapacity+8]
    lea r9,[rip+storageCapacity+16]
    call GetDiskFreeSpaceExA
    test eax,eax
    jz storage_volume_skip
    mov rax,[rip+storageCapacity+8]
    test rax,rax
    jz storage_volume_skip
    mov rdx,[rip+storageCapacity]
    cmp rdx,rax
    ja storage_volume_skip
    mov r10,[rsp+48]
    mov rcx,rax
    shr rax,30
    cmp rax,0x7fffffff
    ja storage_volume_skip
    mov [r10+8],eax
    mov rax,rdx
    shr rax,30
    mov [r10+4],eax
    mov rax,rcx
    sub rax,rdx
    mov r8d,100
    mul r8
    div rcx
    mov [r10+12],eax
storage_volume_skip:
    inc dword ptr [rsp+40]
    cmp dword ptr [rsp+40],26
    jb storage_volume_next
storage_volumes_done:
    finish 72

frame storage_publish,40
    call GetTickCount64
    lock inc dword ptr [rip+storageSequence]
    mov [rip+storageStamp],rax
    lea r8,[rip+storagePending]
    lea r9,[rip+storagePublished]
    xor ecx,ecx
storage_publish_next:
    mov rax,[r8+rcx*8]
    mov [r9+rcx*8],rax
    inc ecx
    cmp ecx,STORAGE_SNAPSHOT/8
    jb storage_publish_next
    lock inc dword ptr [rip+storageSequence]
    finish 40

frame storage_copy_sample,232
    lea r10,[rip+metrics+88]
    xor ecx,ecx
storage_clear_display:
    mov dword ptr [r10+rcx*4],-1
    inc ecx
    cmp ecx,STORAGE_METRICS
    jb storage_clear_display
    mov dword ptr [rip+storageDisplay+28],-1
    mov eax,[rip+storageSequence]
    test eax,1
    jnz storage_copy_done
    mov [rsp+32],eax
    mov rax,[rip+storageStamp]
    test rax,rax
    jz storage_copy_done
    mov [rsp+40],rax
    lea r10,[rip+storagePublished]
    xor ecx,ecx
storage_capture:
    mov rax,[r10+rcx*8]
    mov [rsp+48+rcx*8],rax
    inc ecx
    cmp ecx,STORAGE_SNAPSHOT/8
    jb storage_capture
    mov eax,[rip+storageSequence]
    cmp eax,[rsp+32]
    jne storage_copy_done
    call GetTickCount64
    sub rax,[rsp+40]
    cmp rax,3500
    ja storage_copy_done
    lea r10,[rip+storageDisplay]
    xor ecx,ecx
storage_snapshot_copy:
    mov rax,[rsp+48+rcx*8]
    mov [r10+rcx*8],rax
    inc ecx
    cmp ecx,STORAGE_SNAPSHOT/8
    jb storage_snapshot_copy
    lea r10,[rip+metrics+88]
    xor ecx,ecx
storage_metrics_copy:
    mov eax,[rsp+48+rcx*4]
    mov [r10+rcx*4],eax
    inc ecx
    cmp ecx,STORAGE_METRICS
    jb storage_metrics_copy
storage_copy_done:
    finish 232

frame storage_worker,40
storage_worker_next:
    call storage_poll_counters
    call storage_poll_volumes
    call storage_publish
    call nvme_tick
    mov rcx,[rip+storageEvent]
    mov edx,1000
    call WaitForSingleObject
    cmp eax,258
    je storage_worker_next
    call storage_close
    xor eax,eax
    finish 40
