# NVIDIA NVML: documented C ABI, invoked directly in Win64 Assembly.
# No C/C++ intermediary, CUDA installation, subprocess, or new driver.
# The optional device name is read once per successful open, not polled.
# Only the worker thread touches NVML. No setters are resolved.
# System32 lookup only (current Windows DCH drivers); no unsafe DLL search.
.section .rdata,"dr"
nvmlName: .short 110,118,109,108,46,100,108,108,0
nvInitName: .asciz "nvmlInit_v2"
nvShutdownName: .asciz "nvmlShutdown"
nvHandleName: .asciz "nvmlDeviceGetHandleByIndex_v2"
nvTempName: .asciz "nvmlDeviceGetTemperature"
nvPowerName: .asciz "nvmlDeviceGetPowerUsage"
nvUtilName: .asciz "nvmlDeviceGetUtilizationRates"
nvMemoryName: .asciz "nvmlDeviceGetMemoryInfo"
nvModelName: .asciz "nvmlDeviceGetName"
nvClockName: .asciz "nvmlDeviceGetClockInfo"
nvFanName: .asciz "nvmlDeviceGetFanSpeed"
.align 8
nvNames: .quad nvInitName,nvShutdownName,nvHandleName,nvTempName,nvPowerName,nvUtilName,nvMemoryName,nvModelName,nvClockName,nvFanName
gpuStatus0: .asciz "GPU: starting NVIDIA NVML"
gpuStatus1: .asciz "GPU: waiting for sample"
gpuStatus2: .asciz "GPU: NVML missing or incompatible"
gpuStatus3: .asciz "GPU: device unavailable; retrying"
gpuStatus4: .asciz "GPU: some NVML sensors unavailable"
gpuStatus5: .asciz "GPU: NVML query failed; retrying"
gpuStatus6: .asciz "GPU: worker unavailable"
.align 8
gpuStatusText: .quad gpuStatus0,gpuStatus1,gpuStatus2,gpuStatus3,gpuStatus4,gpuStatus5,gpuStatus6
.data
.align 8
gpuThread: .quad 0
gpuEvent: .quad 0
gpuModule: .quad 0
gpuHandle: .quad 0
nvFuncs:
nvInit: .quad 0
nvShutdown: .quad 0
nvHandle: .quad 0
nvTemp: .quad 0
nvPower: .quad 0
nvUtil: .quad 0
nvMemory: .quad 0
nvModel: .quad 0
nvClock: .quad 0
nvFan: .quad 0
gpuInitialized: .long 0
gpuStatus: .long 0
gpuSequence: .long 0
.align 8
gpuStamp: .quad 0
gpuPending: .long -1,-1,-1,-1,-1,-1,-1,-1
gpuPublished: .long -1,-1,-1,-1,-1,-1,-1,-1
# NVML_DEVICE_NAME_V2_BUFFER_SIZE includes the NUL terminator.
.align 8
gpuPendingName: .zero 96
gpuPublishedName: .zero 96
# Only the GUI thread reads or changes this display label.
gpuModelLabel: .ascii "GPU / "
gpuModelText: .zero 96

frame gpu_start,56
    xor ecx,ecx
    mov edx,1
    xor r8d,r8d
    xor r9d,r9d
    call CreateEventW
    test rax,rax
    jz gpu_start_fail
    mov [rip+gpuEvent],rax
    xor ecx,ecx
    xor edx,edx
    lea r8,[rip+gpu_worker]
    xor r9d,r9d
    mov qword ptr [rsp+32],0
    mov qword ptr [rsp+40],0
    call CreateThread
    test rax,rax
    jz gpu_start_close
    mov [rip+gpuThread],rax
    jmp gpu_start_done
gpu_start_close:
    mov rcx,[rip+gpuEvent]
    call CloseHandle
    mov qword ptr [rip+gpuEvent],0
gpu_start_fail:
    mov dword ptr [rip+gpuStatus],6
gpu_start_done:
    finish 56

frame gpu_stop,40
    cmp qword ptr [rip+gpuThread],0
    je gpu_stop_done
    mov rcx,[rip+gpuEvent]
    call SetEvent
    mov rcx,[rip+gpuThread]
    mov edx,5000
    call WaitForSingleObject
    test eax,eax
    jne gpu_stop_done # never unload a driver DLL while a call is blocked
    mov rcx,[rip+gpuThread]
    call CloseHandle
    mov qword ptr [rip+gpuThread],0
    mov rcx,[rip+gpuEvent]
    call CloseHandle
    mov qword ptr [rip+gpuEvent],0
gpu_stop_done:
    finish 40

# Resolve required init/shutdown/handle functions, optional sensor getters.
# Each independent missing getter remains unavailable.
frame gpu_open,56
    call gpu_clear_name
    mov dword ptr [rip+gpuStatus],2
    lea rcx,[rip+nvmlName]
    xor edx,edx
    mov r8d,0x800 # LOAD_LIBRARY_SEARCH_SYSTEM32
    call LoadLibraryExW
    mov [rip+gpuModule],rax
    test rax,rax
    jz gpu_open_fail
    mov dword ptr [rsp+32],0
gpu_resolve:
    mov rcx,[rip+gpuModule]
    mov eax,[rsp+32]
    lea rdx,[rip+nvNames]
    mov rdx,[rdx+rax*8]
    call GetProcAddress
    mov ecx,[rsp+32]
    lea r10,[rip+nvFuncs]
    mov [r10+rcx*8],rax
    cmp ecx,3
    jae gpu_resolve_next
    test rax,rax
    jz gpu_open_cleanup
gpu_resolve_next:
    inc dword ptr [rsp+32]
    cmp dword ptr [rsp+32],10
    jb gpu_resolve
    mov dword ptr [rip+gpuStatus],3
    call qword ptr [rip+nvInit]
    test eax,eax
    jne gpu_open_cleanup
    mov dword ptr [rip+gpuInitialized],1
    xor ecx,ecx # NVML device index 0; this desktop has one NVIDIA GPU
    lea rdx,[rip+gpuHandle]
    call qword ptr [rip+nvHandle]
    test eax,eax
    jne gpu_open_cleanup
    cmp qword ptr [rip+gpuHandle],0
    je gpu_open_cleanup
    call gpu_read_name # optional; failures do not prevent telemetry
    mov dword ptr [rip+gpuStatus],1
    mov eax,1
    jmp gpu_open_done
gpu_open_cleanup:
    call gpu_close
gpu_open_fail:
    xor eax,eax
gpu_open_done:
    finish 56

frame gpu_close,40
    cmp dword ptr [rip+gpuInitialized],0
    je gpu_unload
    call qword ptr [rip+nvShutdown]
    mov dword ptr [rip+gpuInitialized],0
gpu_unload:
    mov rcx,[rip+gpuModule]
    test rcx,rcx
    jz gpu_clear_funcs
    call FreeLibrary
gpu_clear_funcs:
    mov qword ptr [rip+gpuModule],0
    mov qword ptr [rip+gpuHandle],0
    lea r10,[rip+nvFuncs]
    xor ecx,ecx
gpu_clear_loop:
    mov qword ptr [r10+rcx*8],0
    inc ecx
    cmp ecx,10
    jb gpu_clear_loop
    call gpu_clear_name
    finish 40

# Query the name with the documented 96-byte bound. Reject missing NUL,
# empty names or control/non-ASCII bytes. A name failure is independent
# of the numeric getters; the UI uses a neutral fallback heading.
frame gpu_read_name,40
    cmp qword ptr [rip+nvModel],0
    je gpu_name_fail
    mov rcx,[rip+gpuHandle]
    lea rdx,[rip+gpuPendingName]
    mov r8d,96
    call qword ptr [rip+nvModel]
    test eax,eax
    jne gpu_name_fail
    lea r10,[rip+gpuPendingName]
    xor ecx,ecx
gpu_name_check:
    cmp ecx,96
    jae gpu_name_fail
    mov al,[r10+rcx]
    test al,al
    jz gpu_name_terminated
    cmp al,32
    jb gpu_name_fail
    cmp al,126
    ja gpu_name_fail
    inc ecx
    jmp gpu_name_check
gpu_name_terminated:
    test ecx,ecx
    jz gpu_name_fail
    jmp gpu_name_done
gpu_name_fail:
    call gpu_clear_name
gpu_name_done:
    finish 40

.text
gpu_clear_name:
    lea r10,[rip+gpuPendingName]
    xor ecx,ecx
gpu_name_clear_loop:
    mov qword ptr [r10+rcx*8],0
    inc ecx
    cmp ecx,12
    jb gpu_name_clear_loop
    ret

# Course concepts: integer division, arrays, branches, procedure calls.
# Four metrics: temperature hundredths (whole degrees from NVML),
# power hundredths of watts, GPU busy percent, VRAM allocated percent.
# Never substitute memory controller busy percentage for VRAM allocation.
# Return count of valid original four fields; -1 for NVML_ERROR_GPU_IS_LOST.
frame gpu_poll,104
    call gpu_clear_pending
    mov dword ptr [rsp+32],0
    cmp qword ptr [rip+nvTemp],0
    je gpu_power
    mov rcx,[rip+gpuHandle]
    xor edx,edx # NVML_TEMPERATURE_GPU
    lea r8,[rsp+40]
    mov dword ptr [rsp+40],-1
    call qword ptr [rip+nvTemp]
    cmp eax,15 # NVML_ERROR_GPU_IS_LOST
    je gpu_lost
    test eax,eax
    jne gpu_power
    mov eax,[rsp+40]
    cmp eax,150
    ja gpu_power
    imul eax,eax,100
    mov [rip+gpuPending],eax
    inc dword ptr [rsp+32]
gpu_power:
    cmp qword ptr [rip+nvPower],0
    je gpu_util
    mov rcx,[rip+gpuHandle]
    lea rdx,[rsp+40]
    mov dword ptr [rsp+40],-1
    call qword ptr [rip+nvPower]
    cmp eax,15
    je gpu_lost
    test eax,eax
    jne gpu_util
    mov eax,[rsp+40]
    cmp eax,3000000 # sanity limit, 3 kW
    ja gpu_util
    xor edx,edx
    mov ecx,10 # milliwatts -> hundredths of watts
    div ecx
    mov [rip+gpuPending+4],eax
    inc dword ptr [rsp+32]
gpu_util:
    cmp qword ptr [rip+nvUtil],0
    je gpu_memory
    mov rcx,[rip+gpuHandle]
    lea rdx,[rsp+48] # nvmlUtilization_t: two unsigned 32-bit fields
    mov qword ptr [rsp+48],-1
    call qword ptr [rip+nvUtil]
    cmp eax,15
    je gpu_lost
    test eax,eax
    jne gpu_memory
    mov eax,[rsp+48] # gpu field, not memory activity
    cmp eax,100
    ja gpu_memory
    mov [rip+gpuPending+8],eax
    inc dword ptr [rsp+32]
gpu_memory:
    cmp qword ptr [rip+nvMemory],0
    je gpu_extra
    mov rcx,[rip+gpuHandle]
    lea rdx,[rsp+56] # nvmlMemory_t v1: total/free/used, 3 uint64_t
    mov qword ptr [rsp+56],0
    mov qword ptr [rsp+64],-1
    mov qword ptr [rsp+72],-1
    call qword ptr [rip+nvMemory]
    cmp eax,15
    je gpu_lost
    test eax,eax
    jne gpu_extra
    mov rcx,[rsp+56] # total bytes
    test rcx,rcx
    jz gpu_extra
    mov rax,[rsp+72] # used bytes (includes reserved)
    cmp rax,rcx
    ja gpu_extra
    mov edx,100
    mul rdx # RDX:RAX 128-bit product; DIV cannot overflow because used <= total
    div rcx
    mov [rip+gpuPending+12],eax
    inc dword ptr [rsp+32]
gpu_extra:
    # Optional current graphics and memory clock domains, both in MHz.
    # Preserve the existing four-sensor health/reconnect decision.
    cmp qword ptr [rip+nvClock],0
    je gpu_fan
    mov rcx,[rip+gpuHandle]
    xor edx,edx # NVML_CLOCK_GRAPHICS
    lea r8,[rsp+40]
    mov dword ptr [rsp+40],-1
    call qword ptr [rip+nvClock]
    cmp eax,15
    je gpu_lost
    test eax,eax
    jne gpu_memclock
    mov eax,[rsp+40]
    cmp eax,20000
    ja gpu_memclock
    mov [rip+gpuPending+16],eax
gpu_memclock:
    mov rcx,[rip+gpuHandle]
    mov edx,2 # NVML_CLOCK_MEM
    lea r8,[rsp+40]
    mov dword ptr [rsp+40],-1
    call qword ptr [rip+nvClock]
    cmp eax,15
    je gpu_lost
    test eax,eax
    jne gpu_fan
    mov eax,[rsp+40]
    cmp eax,20000
    ja gpu_fan
    mov [rip+gpuPending+20],eax
gpu_fan:
    cmp qword ptr [rip+nvFan],0
    je gpu_poll_done
    mov rcx,[rip+gpuHandle]
    lea rdx,[rsp+40]
    mov dword ptr [rsp+40],-1
    call qword ptr [rip+nvFan]
    cmp eax,15
    je gpu_lost
    test eax,eax
    jne gpu_poll_done
    mov eax,[rsp+40]
    # NVML reports intended speed; some products can exceed 100%.
    cmp eax,200
    ja gpu_poll_done
    mov [rip+gpuPending+24],eax
gpu_poll_done:
    mov eax,[rsp+32]
    jmp gpu_poll_return
gpu_lost:
    call gpu_clear_pending
    call gpu_clear_name
    mov eax,-1
gpu_poll_return:
    finish 104

.text
gpu_clear_pending:
    mov qword ptr [rip+gpuPending],-1
    mov qword ptr [rip+gpuPending+8],-1
    mov qword ptr [rip+gpuPending+16],-1
    mov qword ptr [rip+gpuPending+24],-1
    ret

# Sequence lock: aligned data, x64 ordering, single writer. GUI copies
# once per refresh and never waits for NVML.
frame gpu_publish,40
    call GetTickCount64
    lock inc dword ptr [rip+gpuSequence]
    mov [rip+gpuStamp],rax
    mov rax,[rip+gpuPending]
    mov [rip+gpuPublished],rax
    mov rax,[rip+gpuPending+8]
    mov [rip+gpuPublished+8],rax
    mov rax,[rip+gpuPending+16]
    mov [rip+gpuPublished+16],rax
    mov eax,[rip+gpuPending+24]
    mov [rip+gpuPublished+24],eax
    lea r10,[rip+gpuPendingName]
    lea r11,[rip+gpuPublishedName]
    xor ecx,ecx
gpu_pub_name:
    mov rax,[r10+rcx*8]
    mov [r11+rcx*8],rax
    inc ecx
    cmp ecx,12
    jb gpu_pub_name
    lock inc dword ptr [rip+gpuSequence]
    finish 40

frame gpu_copy_sample,184
    mov byte ptr [rip+gpuModelText],0
    mov qword ptr [rip+metrics+12],-1
    mov qword ptr [rip+metrics+20],-1
    mov qword ptr [rip+metrics+76],-1
    mov dword ptr [rip+metrics+84],-1
    mov eax,[rip+gpuSequence]
    test eax,1
    jnz gpu_copy_done
    mov [rsp+32],eax
    mov rax,[rip+gpuStamp]
    mov [rsp+40],rax
    mov rax,[rip+gpuPublished]
    mov [rsp+48],rax
    mov rax,[rip+gpuPublished+8]
    mov [rsp+56],rax
    mov rax,[rip+gpuPublished+16]
    mov [rsp+160],rax
    mov eax,[rip+gpuPublished+24]
    mov [rsp+168],eax
    lea r10,[rip+gpuPublishedName]
    xor ecx,ecx
gpu_capture_name:
    mov rax,[r10+rcx*8]
    mov [rsp+64+rcx*8],rax
    inc ecx
    cmp ecx,12
    jb gpu_capture_name
    mov eax,[rip+gpuSequence]
    cmp eax,[rsp+32]
    jne gpu_copy_done
    call GetTickCount64
    sub rax,[rsp+40]
    cmp rax,3500
    ja gpu_copy_done
    mov rax,[rsp+48]
    mov [rip+metrics+12],rax
    mov rax,[rsp+56]
    mov [rip+metrics+20],rax
    mov rax,[rsp+160]
    mov [rip+metrics+76],rax
    mov eax,[rsp+168]
    mov [rip+metrics+84],eax
    lea r10,[rip+gpuModelText]
    xor ecx,ecx
gpu_copy_name:
    mov rax,[rsp+64+rcx*8]
    mov [r10+rcx*8],rax
    inc ecx
    cmp ecx,12
    jb gpu_copy_name
gpu_copy_done:
    finish 184

frame gpu_worker,56
gpu_worker_open:
    mov rcx,[rip+gpuEvent]
    xor edx,edx
    call WaitForSingleObject
    cmp eax,258
    jne gpu_worker_exit
    call gpu_open
    test eax,eax
    jz gpu_worker_retry
gpu_worker_poll:
    mov rcx,[rip+gpuEvent]
    xor edx,edx
    call WaitForSingleObject
    cmp eax,258
    jne gpu_worker_exit
    call gpu_poll
    mov [rsp+32],eax
    call gpu_publish
    cmp dword ptr [rsp+32],0
    jle gpu_worker_failed
    mov dword ptr [rip+gpuStatus],1
    cmp dword ptr [rsp+32],4
    je gpu_worker_wait
    mov dword ptr [rip+gpuStatus],4
gpu_worker_wait:
    mov rcx,[rip+gpuEvent]
    mov edx,1000
    call WaitForSingleObject
    cmp eax,258
    je gpu_worker_poll
    jmp gpu_worker_exit
gpu_worker_failed:
    mov dword ptr [rip+gpuStatus],5
    call gpu_close
gpu_worker_retry:
    call gpu_clear_pending
    call gpu_publish
    mov rcx,[rip+gpuEvent]
    mov edx,10000
    call WaitForSingleObject
    cmp eax,258
    je gpu_worker_open
gpu_worker_exit:
    call gpu_close
    call gpu_clear_pending
    call gpu_publish
    xor eax,eax
    finish 56
