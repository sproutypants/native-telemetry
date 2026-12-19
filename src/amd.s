# AMD CPU temperature provider.
# All code is x64 Assembly. AMD's existing installed SDK owns hardware access.
# Version-specific Win64 C++ ABI is NOT part of the MIPS course.
# Verified by the v4 probe on the user's CPU and static inspection of exact DLLs.
# One background worker owns the SDK, PMTable, and allocation cleanup.
# Integer temperature/clock snapshots cross threads using a sequence counter.
.section .rdata,"dr"
amdDir: .short 67,58,92,80,114,111,103,114,97,109,32,70,105,108,101,115,92,65,77,68,92,82,121,122,101,110,77,97,115,116,101,114,83,68,75,92,98,105,110,0
amdDevicePath: .short 67,58,92,80,114,111,103,114,97,109,32,70,105,108,101,115,92,65,77,68,92,82,121,122,101,110,77,97,115,116,101,114,83,68,75,92,98,105,110,92,68,101,118,105,99,101,46,100,108,108,0
amdPlatformPath: .short 67,58,92,80,114,111,103,114,97,109,32,70,105,108,101,115,92,65,77,68,92,82,121,122,101,110,77,97,115,116,101,114,83,68,75,92,98,105,110,92,80,108,97,116,102,111,114,109,46,100,108,108,0
amdCRTName: .short 117,99,114,116,98,97,115,101,46,100,108,108,0
amdSHA: .short 83,72,65,50,53,54,0
amdDeviceHash: .byte 0x9f,0xca,0x84,0x35,0xfc,0xf2,0x54,0xee,0xb,0xa9,0x7e,0xc2,0xa0,0x88,0x1c,0x54,0x11,0x50,0x32,0x4,0x93,0xe3,0xab,0xf6,0x4e,0x95,0xa1,0xf7,0x50,0x7,0x80,0x61
amdPlatformHash: .byte 0x39,0x25,0x3c,0xd1,0x8c,0x97,0x20,0x72,0xeb,0x23,0x75,0x3d,0x1f,0x3,0xac,0xd9,0x6f,0x78,0xa5,0xae,0x34,0xdd,0x51,0x5,0x96,0x94,0x54,0x28,0xc6,0x0,0xc,0x62
amdGetPlatform: .asciz "GetPlatform"
amdSetCallback: .asciz "?SetErrorReportFunc@@YAXP6AXHQEBDPEAD@Z@Z"
amdFreeName: .asciz "free"
amdStatus0: .asciz "CPU temp: starting AMD SDK"
amdStatus1: .asciz "CPU temp: awaiting next sample"
amdStatus2: .asciz "CPU temp: run as administrator"
amdStatus3: .asciz "CPU temp: SDK missing or version mismatch"
amdStatus4: .asciz "CPU temp: SDK initialization failed"
amdStatus5: .asciz "CPU temp: sensor unavailable"
amdStatus6: .asciz "CPU temp: SDK layout rejected"
.align 8
amdStatusText: .quad amdStatus0,amdStatus1,amdStatus2,amdStatus3,amdStatus4,amdStatus5,amdStatus6
amdMax: .double 150.0
amdHundred: .double 100.0
amdHalf: .double 0.5
amdMaxMHz: .double 10000.0
# Vector begin/end/capacity offsets and element sizes: verified from
# the supplied PMTable declaration and Platform.dll destructor.
amdVectorOffsets: .long 0x170,0x100,0xe8
amdVectorWidths: .long 20,4,8
.data
.align 8
amdThread: .quad 0
amdEvent: .quad 0
amdCookie: .quad 0
amdDevice: .quad 0
amdPlatformDLL: .quad 0
amdPlatform: .quad 0
amdCPU: .quad 0
amdCallback: .quad 0
amdFree: .quad 0
amdDeviceFile: .quad 0
amdPlatformFile: .quad 0
amdStamp: .quad 0
amdTemperature: .long -1
amdClock: .long -1
amdPendingClock: .long -1
amdSequence: .long 0
amdStatus: .long 0
amdInitialized: .long 0
amdFamily: .long 0
amdOSVersion: .zero 284
.align 8
amdWKSTA: .quad 0
amdHashOut: .zero 32
.bss
.align 16
amdPMTable: .zero 0x188
amdPMGuard: .zero 64
.align 16
amdPMReserve: .zero 4096
.align 8
amdFreqCopy: .zero 2048 # bounded copy of at most 256 doubles

# GUI thread: create one stop event and worker. No driver install, no UAC
# bypass. If not elevated, all native Windows metrics still work.
frame amd_start, 56
    call IsUserAnAdmin
    test eax,eax
    jnz amd_start_event
    mov dword ptr [rip+amdStatus],2
    jmp amd_start_done
amd_start_event:
    xor ecx,ecx
    mov edx,1 # manual reset
    xor r8d,r8d
    xor r9d,r9d
    call CreateEventW
    test rax,rax
    jz amd_start_failed
    mov [rip+amdEvent],rax
    xor ecx,ecx
    xor edx,edx # default stack
    lea r8,[rip+amd_worker]
    xor r9d,r9d
    mov qword ptr [rsp+32],0
    mov qword ptr [rsp+40],0
    call CreateThread
    test rax,rax
    jz amd_start_close
    mov [rip+amdThread],rax
    jmp amd_start_done
amd_start_close:
    mov rcx,[rip+amdEvent]
    call CloseHandle
    mov qword ptr [rip+amdEvent],0
amd_start_failed:
    mov dword ptr [rip+amdStatus],4
amd_start_done:
    finish 56

# GUI thread: signal the SDK owner, allow normal UnInit and cleanup.
# If a vendor driver stalls, do not wait forever or forcibly unload DLLs.
frame amd_stop, 40
    mov rcx,[rip+amdThread]
    test rcx,rcx
    jz amd_stop_done
    mov rcx,[rip+amdEvent]
    call SetEvent
    mov rcx,[rip+amdThread]
    mov edx,5000
    call WaitForSingleObject
    test eax,eax # WAIT_OBJECT_0
    jne amd_stop_done # OS process exit handles remaining resources
    mov rcx,[rip+amdThread]
    call CloseHandle
    mov qword ptr [rip+amdThread],0
    mov rcx,[rip+amdEvent]
    call CloseHandle
    mov qword ptr [rip+amdEvent],0
amd_stop_done:
    finish 40

# GUI thread: age check keeps stale readings from looking live.
frame amd_copy_sample, 72
    mov dword ptr [rip+metrics],-1
    mov dword ptr [rip+metrics+72],-1
    mov eax,[rip+amdSequence]
    test eax,1
    jnz amd_copy_done
    mov [rsp+32],eax
    mov rax,[rip+amdStamp]
    mov [rsp+40],rax
    mov eax,[rip+amdTemperature]
    mov [rsp+48],eax
    mov eax,[rip+amdClock]
    mov [rsp+52],eax
    mov eax,[rip+amdSequence]
    cmp eax,[rsp+32]
    jne amd_copy_done
    call GetTickCount64
    sub rax,[rsp+40]
    cmp rax,3500
    ja amd_copy_done
    mov eax,[rsp+48]
    mov [rip+metrics],eax
    mov eax,[rsp+52]
    mov [rip+metrics+72],eax
amd_copy_done:
    finish 72

# Worker thread. SDK calls never run in the window message handler.
frame amd_worker, 56
    call amd_init
    test eax,eax
    jnz amd_worker_cleanup
amd_worker_loop:
    mov rcx,[rip+amdEvent]
    xor edx,edx
    call WaitForSingleObject
    cmp eax,258 # WAIT_TIMEOUT: not stopping
    jne amd_worker_cleanup
    call amd_read
    cmp eax,-2 # fatal ABI/ownership failure
    je amd_worker_fatal
    mov [rsp+40],eax
    call GetTickCount64
    lock inc dword ptr [rip+amdSequence]
    mov [rip+amdStamp],rax
    mov eax,[rip+amdPendingClock]
    mov [rip+amdClock],eax
    mov eax,[rsp+40]
    mov [rip+amdTemperature],eax
    lock inc dword ptr [rip+amdSequence]
    test eax,eax
    js amd_worker_missing
    mov dword ptr [rip+amdStatus],1
    jmp amd_worker_wait
amd_worker_missing:
    mov dword ptr [rip+amdStatus],5
amd_worker_wait:
    mov rcx,[rip+amdEvent]
    mov edx,1000
    call WaitForSingleObject
    cmp eax,258
    je amd_worker_loop
    jmp amd_worker_cleanup
amd_worker_fatal:
    mov dword ptr [rip+amdStatus],6
amd_worker_cleanup:
    lock inc dword ptr [rip+amdSequence]
    mov dword ptr [rip+amdTemperature],-1
    mov dword ptr [rip+amdClock],-1
    lock inc dword ptr [rip+amdSequence]
    call amd_cleanup
    xor eax,eax
    finish 56

# Hash exact SDK file BEFORE loading it. Return a locked read handle on
# success, or zero. Keep both files open without write/delete sharing
# until after LoadLibraryExW, preventing replacement during the check.
# ECX=wide absolute filename, RDX=32-byte expected SHA-256 digest.
# Win32 read-only file mapping + CNG hash API, outside the course scope.
frame amd_check_file, 136
    mov [rsp+88],rdx
    mov qword ptr [rsp+64],0 # file
    mov qword ptr [rsp+72],0 # mapping
    mov qword ptr [rsp+80],0 # view
    mov dword ptr [rsp+112],0 # matched
    mov edx,0x80000000 # GENERIC_READ
    mov r8d,1 # FILE_SHARE_READ
    xor r9d,r9d
    mov qword ptr [rsp+32],3 # OPEN_EXISTING
    mov qword ptr [rsp+40],0x80
    mov qword ptr [rsp+48],0
    call CreateFileW
    cmp rax,-1
    je amd_check_fail
    mov [rsp+64],rax
    mov rcx,rax
    lea rdx,[rsp+96] # LARGE_INTEGER size
    call GetFileSizeEx
    test eax,eax
    jz amd_check_cleanup
    cmp qword ptr [rsp+96],0
    jle amd_check_cleanup
    cmp qword ptr [rsp+96],0x1000000 # 16 MiB maximum
    ja amd_check_cleanup
    mov rcx,[rsp+64]
    xor edx,edx
    mov r8d,2 # PAGE_READONLY
    xor r9d,r9d
    mov qword ptr [rsp+32],0
    mov qword ptr [rsp+40],0
    call CreateFileMappingW
    test rax,rax
    jz amd_check_cleanup
    mov [rsp+72],rax
    mov rcx,rax
    mov edx,4 # FILE_MAP_READ
    xor r8d,r8d
    xor r9d,r9d
    mov qword ptr [rsp+32],0 # whole file
    call MapViewOfFile
    test rax,rax
    jz amd_check_cleanup
    mov [rsp+80],rax
    mov r9,rax
    lea rcx,[rip+amdSHA]
    xor edx,edx
    xor r8d,r8d
    mov eax,[rsp+96]
    mov [rsp+32],eax
    lea rax,[rip+amdHashOut]
    mov [rsp+40],rax
    mov dword ptr [rsp+104],32
    lea rax,[rsp+104]
    mov [rsp+48],rax
    call CryptHashCertificate2
    test eax,eax
    jz amd_check_cleanup
    cmp dword ptr [rsp+104],32
    jne amd_check_cleanup
    lea r10,[rip+amdHashOut]
    mov r11,[rsp+88]
    xor ecx,ecx
amd_hash_compare:
    mov al,[r10+rcx]
    cmp al,[r11+rcx]
    jne amd_check_cleanup
    inc ecx
    cmp ecx,32
    jb amd_hash_compare
    mov dword ptr [rsp+112],1
amd_check_cleanup:
    mov rcx,[rsp+80]
    test rcx,rcx
    jz amd_check_mapping
    call UnmapViewOfFile
amd_check_mapping:
    mov rcx,[rsp+72]
    test rcx,rcx
    jz amd_check_handle
    call CloseHandle
amd_check_handle:
    mov rcx,[rsp+64]
    cmp dword ptr [rsp+112],1
    je amd_check_success
    call CloseHandle
amd_check_fail:
    xor eax,eax
    jmp amd_check_done
amd_check_success:
    mov rax,rcx
amd_check_done:
    finish 136

# Same benign OS checks as the working v4 probe, without diagnostic chatter.
frame amd_os_checks, 40
    mov dword ptr [rip+amdOSVersion],276
    lea rcx,[rip+amdOSVersion]
    call GetVersionExW
    lea r10,[rip+amdOSVersion]
    mov dword ptr [r10],284
    mov byte ptr [r10+282],1
    xor ecx,ecx
    mov edx,0x80
    mov r8d,1
    call VerSetConditionMask
    lea rcx,[rip+amdOSVersion]
    mov edx,0x80
    mov r8,rax
    call VerifyVersionInfoW
    xor ecx,ecx
    mov edx,100
    lea r8,[rip+amdWKSTA]
    call NetWkstaGetInfo
    test eax,eax
    jnz amd_os_done
    mov rcx,[rip+amdWKSTA]
    test rcx,rcx
    jz amd_os_done
    call NetApiBufferFree
amd_os_done:
    finish 40

# Read-only SDK initialization; keep exactly the successful v4 method slots.
frame amd_init, 56
    call amd_os_checks
    lea rcx,[rip+amdDevicePath]
    lea rdx,[rip+amdDeviceHash]
    call amd_check_file
    test rax,rax
    jz amd_init_version_fail
    mov [rip+amdDeviceFile],rax
    lea rcx,[rip+amdPlatformPath]
    lea rdx,[rip+amdPlatformHash]
    call amd_check_file
    test rax,rax
    jz amd_init_version_fail
    mov [rip+amdPlatformFile],rax
    mov ecx,0xc00
    call SetDefaultDllDirectories
    test eax,eax
    jz amd_init_fail
    lea rcx,[rip+amdDir]
    call AddDllDirectory
    test rax,rax
    jz amd_init_fail
    mov [rip+amdCookie],rax
    lea rcx,[rip+amdDevicePath]
    xor edx,edx
    mov r8d,0xd00
    call LoadLibraryExW
    test rax,rax
    jz amd_init_fail
    mov [rip+amdDevice],rax
    lea rcx,[rip+amdPlatformPath]
    xor edx,edx
    mov r8d,0xd00
    call LoadLibraryExW
    test rax,rax
    jz amd_init_fail
    mov [rip+amdPlatformDLL],rax
    call amd_unlock_files
    # Both vendors' binaries import the same UCRT free. AMD's own
    # PMTable destructor leads to Platform.dll IAT RVA 0x9180.
    # Cross-check the resolved free against both verified IATs; do not
    # link a new CRT, or guess an allocator.
    lea rcx,[rip+amdCRTName]
    call GetModuleHandleW
    test rax,rax
    jz amd_init_version_fail
    mov rcx,rax
    lea rdx,[rip+amdFreeName]
    call GetProcAddress
    test rax,rax
    jz amd_init_version_fail
    mov r10,[rip+amdPlatformDLL]
    cmp rax,[r10+0x9180]
    jne amd_init_version_fail
    mov r10,[rip+amdDevice]
    cmp rax,[r10+0xda308]
    jne amd_init_version_fail
    mov [rip+amdFree],rax
    mov rcx,[rip+amdDevice]
    lea rdx,[rip+amdSetCallback]
    call GetProcAddress
    test rax,rax
    jz amd_init_fail
    mov [rip+amdCallback],rax
    lea rcx,[rip+amd_noop_callback]
    call rax
    mov rcx,[rip+amdPlatformDLL]
    lea rdx,[rip+amdGetPlatform]
    call GetProcAddress
    test rax,rax
    jz amd_init_fail
    call rax
    test rax,rax
    jz amd_init_fail
    mov [rip+amdPlatform],rax
    mov rcx,rax
    mov rax,[rcx]
    xor edx,edx
    xor r8d,r8d
    call qword ptr [rax]
    test al,al
    jz amd_init_fail
    mov dword ptr [rip+amdInitialized],1
    mov rcx,[rip+amdPlatform]
    mov rax,[rcx]
    call qword ptr [rax+16]
    test rax,rax
    jz amd_init_fail
    mov rcx,rax
    mov rax,[rcx]
    xor edx,edx
    xor r8d,r8d
    call qword ptr [rax+24]
    test rax,rax
    jz amd_init_fail
    mov [rip+amdCPU],rax
    mov rcx,rax
    mov rax,[rcx]
    lea rdx,[rip+amdFamily]
    call qword ptr [rax+176]
    test eax,eax
    jnz amd_init_fail
    cmp dword ptr [rip+amdFamily],15
    jne amd_init_version_fail
    xor eax,eax
    jmp amd_init_done
amd_init_version_fail:
    mov dword ptr [rip+amdStatus],3
    mov eax,1
    jmp amd_init_done
amd_init_fail:
    mov dword ptr [rip+amdStatus],4
    mov eax,1
amd_init_done:
    finish 56

.text
amd_noop_callback:
    ret # preserve last error, no formatting, no SDK-owned vararg access

frame amd_unlock_files, 40
    mov rcx,[rip+amdPlatformFile]
    test rcx,rcx
    jz amd_unlock_device
    call CloseHandle
    mov qword ptr [rip+amdPlatformFile],0
amd_unlock_device:
    mov rcx,[rip+amdDeviceFile]
    test rcx,rcx
    jz amd_unlock_done
    call CloseHandle
    mov qword ptr [rip+amdDeviceFile],0
amd_unlock_done:
    finish 40

frame amd_cleanup, 40
    cmp dword ptr [rip+amdInitialized],0
    je amd_unregister
    mov rcx,[rip+amdPlatform]
    mov rax,[rcx]
    call qword ptr [rax+8]
    mov dword ptr [rip+amdInitialized],0
amd_unregister:
    mov rax,[rip+amdCallback]
    test rax,rax
    jz amd_unload_platform
    xor ecx,ecx
    call rax
    mov qword ptr [rip+amdCallback],0
amd_unload_platform:
    mov rcx,[rip+amdPlatformDLL]
    test rcx,rcx
    jz amd_unload_device
    call FreeLibrary
    mov qword ptr [rip+amdPlatformDLL],0
amd_unload_device:
    mov rcx,[rip+amdDevice]
    test rcx,rcx
    jz amd_remove_dir
    call FreeLibrary
    mov qword ptr [rip+amdDevice],0
amd_remove_dir:
    mov rcx,[rip+amdCookie]
    test rcx,rcx
    jz amd_cleanup_files
    call RemoveDllDirectory
    mov qword ptr [rip+amdCookie],0
amd_cleanup_files:
    call amd_unlock_files
    finish 40

# COURSE CONCEPT: array initialization, indexed loads and stores, loops.
# Release MSVC PMTable is 0x188 bytes: zero empty vectors, eleven -1.0
# double defaults, a 64-byte canary. SDK owns frequency-array pointers
# (0xd0,0xd8,0xe0). Caller owns ONLY the three std::vector buffers.
# Return signed hundredths of Celsius, -1 unavailable, -2 fatal mismatch.
frame amd_read, 56
    mov dword ptr [rip+amdPendingClock],-1
    lea r10,[rip+amdPMTable]
    xor eax,eax
    xor ecx,ecx
amd_pm_clear:
    mov [r10+rcx*8],rax
    inc ecx
    cmp ecx,49
    jb amd_pm_clear
    mov rax,0xbff0000000000000
    mov ecx,0x118
amd_pm_defaults:
    mov [r10+rcx],rax
    add ecx,8
    cmp ecx,0x170
    jb amd_pm_defaults
    lea r10,[rip+amdPMGuard]
    mov rax,0x5aa55aa55aa55aa5
    xor ecx,ecx
amd_pm_fill:
    mov [r10+rcx*8],rax
    inc ecx
    cmp ecx,8
    jb amd_pm_fill
    mov rcx,[rip+amdCPU]
    mov rax,[rcx]
    lea rdx,[rip+amdPMTable]
    call qword ptr [rax+0x268]
    mov [rsp+40],eax
    lea r10,[rip+amdPMGuard]
    mov rax,0x5aa55aa55aa55aa5
    xor ecx,ecx
amd_pm_guard:
    cmp [r10+rcx*8],rax
    jne amd_pm_fatal
    inc ecx
    cmp ecx,8
    jb amd_pm_guard
    mov dword ptr [rsp+44],-1
    cmp dword ptr [rsp+40],0
    jne amd_pm_release
    call amd_read_clock
    mov [rip+amdPendingClock],eax
    movsd xmm0,[rip+amdPMTable+0x130]
    xorpd xmm1,xmm1
    ucomisd xmm0,xmm1
    jp amd_pm_release
    jb amd_pm_release
    ucomisd xmm0,[rip+amdMax]
    ja amd_pm_release
    # IEEE-754 double to integer hundredths. No printf, no float runtime.
    mulsd xmm0,[rip+amdHundred]
    addsd xmm0,[rip+amdHalf]
    cvttsd2si eax,xmm0
    mov [rsp+44],eax
amd_pm_release:
    # Even a failed getter can have constructed vector storage.
    call amd_release_vectors
    test eax,eax
    jnz amd_pm_fatal
    mov eax,[rsp+44]
    jmp amd_pm_done
amd_pm_fatal:
    mov dword ptr [rip+amdPendingClock],-1
    mov eax,-2
amd_pm_done:
    finish 56

# SDK EffectiveFreqData.uLength (0xc8) and dCurrentFreq (0xd8).
# The supplied CLI labels these values MHz. Find the fastest reported core,
# not an average or the advertised boost ceiling. Never free SDK pointers.
# Bound the copy to 256 doubles; ReadProcessMemory rejects unreadable spans.
# COURSE: indexed array traversal and maximum search. Windows API/SSE2
# are beyond the class material.
frame amd_read_clock, 72
    mov eax,[rip+amdPMTable+0xc8]
    test eax,eax
    jz amd_clock_missing
    cmp eax,256
    ja amd_clock_missing
    mov [rsp+48],eax
    mov rdx,[rip+amdPMTable+0xd8]
    test rdx,rdx
    jz amd_clock_missing
    mov ecx,eax
    shl rcx,3
    mov [rsp+56],rcx
    mov r9,rcx
    mov rcx,-1 # current process pseudo handle
    lea r8,[rip+amdFreqCopy]
    lea rax,[rsp+40]
    mov [rsp+32],rax
    mov qword ptr [rsp+40],0
    call ReadProcessMemory
    test eax,eax
    jz amd_clock_missing
    mov rax,[rsp+40]
    cmp rax,[rsp+56]
    jne amd_clock_missing
    xor ecx,ecx
    mov eax,-1
    lea r10,[rip+amdFreqCopy]
    xorpd xmm1,xmm1
amd_clock_loop:
    movsd xmm0,[r10+rcx*8]
    ucomisd xmm0,xmm1
    jbe amd_clock_next # skip zero, negatives and NaN
    ucomisd xmm0,[rip+amdMaxMHz]
    ja amd_clock_next
    addsd xmm0,[rip+amdHalf]
    cvttsd2si edx,xmm0
    cmp edx,eax
    cmovg eax,edx
amd_clock_next:
    inc ecx
    cmp ecx,[rsp+48]
    jb amd_clock_loop
    jmp amd_clock_done
amd_clock_missing:
    mov eax,-1
amd_clock_done:
    finish 72

# Verified Platform.dll destructor:
# Pstate, uint32, VDDG vectors are freed in that order; for capacities
# below 4096 bytes, it passes vector.begin straight to the shared UCRT free.
# Restrict to these small buffers (expected for this 2-CCD CPU); larger or
# inconsistent buffers stop the sensor permanently rather than guessing
# the aligned-allocation metadata or risking an invalid free. The OS can
# reclaim the single rejected sample on process exit.
#
# Validate all three ranges BEFORE releasing any. Each nonempty capacity
# must be element aligned, with begin <= end <= capacity, and no overlap.
# The SDK DLL hashes and allocator import addresses were verified at init.
# This is careful version-specific ABI handling, not a general C++ ABI.
frame amd_release_vectors, 104
    mov dword ptr [rsp+40],0 # vector index
amd_vector_validate:
    mov ecx,[rsp+40]
    lea r10,[rip+amdVectorOffsets]
    mov r11d,[r10+rcx*4]
    lea r10,[rip+amdPMTable]
    add r10,r11
    mov r8,[r10] # begin
    mov r9,[r10+8] # end
    mov r11,[r10+16] # capacity
    test r8,r8
    jnz amd_vector_nonzero
    or r9,r11
    jnz amd_vector_invalid
    jmp amd_vector_store
amd_vector_nonzero:
    test r8,0xf # x64 UCRT malloc alignment
    jnz amd_vector_invalid
    cmp r9,r8
    jb amd_vector_invalid
    cmp r11,r9
    jb amd_vector_invalid
    mov rax,r11
    sub rax,r8
    test rax,rax
    jz amd_vector_invalid
    cmp rax,4096
    jae amd_vector_invalid
    lea r10,[rip+amdVectorWidths]
    mov r10d,[r10+rcx*4]
    xor edx,edx
    div r10
    test edx,edx
    jnz amd_vector_invalid
    mov rax,r9
    sub rax,r8
    xor edx,edx
    div r10
    test edx,edx
    jnz amd_vector_invalid
    # Reject overlaps with any previously checked allocation.
    xor edx,edx
amd_vector_overlap:
    cmp edx,ecx
    jae amd_vector_store
    mov rax,[rsp+48+rdx*8]
    test rax,rax
    jz amd_vector_next_range
    cmp rax,r11
    jae amd_vector_next_range
    cmp r8,[rsp+72+rdx*8]
    jb amd_vector_invalid
amd_vector_next_range:
    inc edx
    jmp amd_vector_overlap
amd_vector_store:
    mov [rsp+48+rcx*8],r8
    mov [rsp+72+rcx*8],r11
    inc dword ptr [rsp+40]
    cmp dword ptr [rsp+40],3
    jb amd_vector_validate
    mov dword ptr [rsp+40],0
amd_vector_free_loop:
    mov eax,[rsp+40]
    mov rcx,[rsp+48+rax*8]
    test rcx,rcx
    jz amd_vector_next
    call qword ptr [rip+amdFree]
amd_vector_next:
    mov eax,[rsp+40]
    lea r10,[rip+amdVectorOffsets]
    mov eax,[r10+rax*4]
    lea r10,[rip+amdPMTable]
    add r10,rax
    mov qword ptr [r10],0
    mov qword ptr [r10+8],0
    mov qword ptr [r10+16],0
    inc dword ptr [rsp+40]
    cmp dword ptr [rsp+40],3
    jb amd_vector_free_loop
    xor eax,eax
    jmp amd_vector_done
amd_vector_invalid:
    mov eax,1
amd_vector_done:
    finish 104
