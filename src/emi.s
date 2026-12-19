# Windows Energy Meter provider. Package power from RAPL_Package0_PKG,
# verified on a 16-core Ryzen 9 9950X3D2 with the standalone probe.
# BEYOND COURSE MATERIAL: SetupAPI enumerates device-interface GUIDs;
# CreateFileW opens a read-only handle, and DeviceIoControl reads counters.
# No AMD SDK, additional driver, or background service. No Sleep in the UI.
.section .rdata,"dr"
.align 4
emiGuid:
    .long 0x45bd8344
    .short 0x7ed6, 0x49cf
    .byte 0xa4,0x40,0xc2,0x76,0xc9,0x33,0xb0,0x53
# Match the actual channel name, not the order of devices in the enumeration.
emiPackageName: .short 82,65,80,76,95,80,97,99,107,97,103,101,48,95,80,75,71,0
.data
.align 8
emiHandle: .quad -1
emiList: .quad -1
emiIndex: .long 0
emiRetry: .long 0
emiHavePrevious: .long 0
emiPackageIndex: .long 0
.bss
.align 8
emiInterfaceData: .zero 32
emiDetail: .zero 8192
version: .short 0
.align 4
metaSize: .long 0
returned: .long 0
channelCount: .long 0
nameOffsets: .zero 1024
nameLengths: .zero 1024
.align 8
metadata: .zero 8192
emiSample: .zero 4096
emiPrevious: .zero 16

# Read-only IOCTL helper: ECX=control code, RDX=output buffer, R8D=size.
frame emi_read, 72
    mov qword ptr [rsp+32], rdx
    mov dword ptr [rsp+40], r8d
    lea rax, [rip+returned]
    mov [rsp+48], rax
    mov qword ptr [rsp+56], 0
    mov edx, ecx
    mov rcx, [rip+emiHandle]
    xor r8d, r8d
    xor r9d, r9d
    call DeviceIoControl
    finish 72

frame emi_close, 40
    mov rcx, [rip+emiHandle]
    cmp rcx, -1
    je emi_closed
    call CloseHandle
emi_closed:
    mov qword ptr [rip+emiHandle], -1
    mov dword ptr [rip+emiHavePrevious], 0
    finish 40

# Enumerate once, close every non-package interface, retain one package
# meter. On a machine without this channel, the UI remains functional.
frame emi_discover, 72
    call emi_close
    lea rcx, [rip+emiGuid]
    xor edx, edx
    xor r8d, r8d
    mov r9d, 0x12 # DIGCF_PRESENT | DIGCF_DEVICEINTERFACE
    call SetupDiGetClassDevsW
    cmp rax, -1
    je emi_discover_end
    mov [rip+emiList], rax
    mov dword ptr [rip+emiIndex], 0
emi_next_device:
    mov dword ptr [rip+emiInterfaceData], 32
    mov rcx, [rip+emiList]
    xor edx, edx
    lea r8, [rip+emiGuid]
    mov r9d, [rip+emiIndex]
    lea rax, [rip+emiInterfaceData]
    mov [rsp+32], rax
    call SetupDiEnumDeviceInterfaces
    test eax, eax
    jz emi_list_cleanup
    mov dword ptr [rip+emiDetail], 8
    mov rcx, [rip+emiList]
    lea rdx, [rip+emiInterfaceData]
    lea r8, [rip+emiDetail]
    mov r9d, 8192
    lea rax, [rip+returned]
    mov [rsp+32], rax
    mov qword ptr [rsp+40], 0
    call SetupDiGetDeviceInterfaceDetailW
    test eax, eax
    jz emi_advance
    lea rcx, [rip+emiDetail+4]
    mov edx, 0x80000000 # GENERIC_READ
    mov r8d, 3 # shared read/write, but our handle is read-only
    xor r9d, r9d
    mov qword ptr [rsp+32], 3 # OPEN_EXISTING
    mov qword ptr [rsp+40], 0
    mov qword ptr [rsp+48], 0
    call CreateFileW
    cmp rax, -1
    je emi_advance
    mov [rip+emiHandle], rax
    call emi_read_metadata
    test eax, eax
    jz emi_skip_device
    call emi_find_package
    cmp eax, -1
    je emi_skip_device
    mov [rip+emiPackageIndex], eax
    jmp emi_list_cleanup
emi_skip_device:
    call emi_close
emi_advance:
    inc dword ptr [rip+emiIndex]
    jmp emi_next_device
emi_list_cleanup:
    mov rcx, [rip+emiList]
    call SetupDiDestroyDeviceInfoList
    mov qword ptr [rip+emiList], -1
emi_discover_end:
    finish 72

# The four supported, documented EMI IOCTLs. The same metadata parser and
# power calculation as the tested diagnostic are used unchanged below.
frame emi_read_metadata, 40
    mov ecx, 0x224000
    lea rdx, [rip+version]
    mov r8d, 2
    call emi_read
    test eax, eax
    jz emi_bad_metadata
    cmp dword ptr [rip+returned], 2
    jne emi_bad_metadata
    mov ecx, 0x224004
    lea rdx, [rip+metaSize]
    mov r8d, 4
    call emi_read
    test eax, eax
    jz emi_bad_metadata
    cmp dword ptr [rip+returned], 4
    jne emi_bad_metadata
    cmp dword ptr [rip+metaSize], 8192
    ja emi_bad_metadata
    cmp dword ptr [rip+metaSize], 1
    jb emi_bad_metadata
    mov ecx, 0x224008
    lea rdx, [rip+metadata]
    mov r8d, [rip+metaSize]
    call emi_read
    test eax, eax
    jz emi_bad_metadata
    mov eax, [rip+returned]
    cmp eax, [rip+metaSize]
    jne emi_bad_metadata
    call parse_meta
    jmp emi_metadata_done
emi_bad_metadata:
    xor eax, eax
emi_metadata_done:
    finish 40

# COURSE CONCEPT: string equality and arrays. Return matching index or -1.
# Require enough bytes for the full string including its terminator.
# PPM can provide a padded 100-byte name field, not just the string length.
# Exact UTF-16 comparison including null prevents prefix matching.
.text
.globl emi_find_package
emi_find_package:
    xor ecx, ecx
emi_find_next:
    cmp ecx, [rip+channelCount]
    jae emi_not_found
    lea r8, [rip+nameLengths]
    cmp dword ptr [r8+rcx*4], 36
    jb emi_find_advance
    lea r8, [rip+nameOffsets]
    mov eax, [r8+rcx*4]
    lea r8, [rip+metadata]
    add r8, rax
    lea r9, [rip+emiPackageName]
    xor edx, edx
emi_cmp_name:
    mov ax, [r8+rdx]
    cmp ax, [r9+rdx]
    jne emi_find_advance
    add edx, 2
    cmp edx, 36
    jb emi_cmp_name
    mov eax, ecx
    ret
emi_find_advance:
    inc ecx
    jmp emi_find_next
emi_not_found:
    mov eax, -1
    ret

# Sample once per timer tick. Cache the handle and previous package sample.
# First sample is a baseline. No busy wait; no polling the individual cores.
# If the device disappears or permissions fail, mark N/A and retry every
# 10 timer ticks. A reset/invalid delta establishes a fresh baseline.
frame emi_sample, 40
    mov dword ptr [rip+metrics+4], -1
    cmp qword ptr [rip+emiHandle], -1
    jne emi_poll
    cmp dword ptr [rip+emiRetry], 0
    je emi_retry_now
    dec dword ptr [rip+emiRetry]
    jne emi_sample_done
emi_retry_now:
    call emi_discover
    cmp qword ptr [rip+emiHandle], -1
    jne emi_poll
    mov dword ptr [rip+emiRetry], 10
    jmp emi_sample_done
emi_poll:
    mov ecx, 0x22400c # IOCTL_EMI_GET_MEASUREMENT
    lea rdx, [rip+emiSample]
    mov r8d, [rip+channelCount]
    shl r8d, 4
    call emi_read
    test eax, eax
    jz emi_poll_failed
    mov eax, [rip+channelCount]
    shl eax, 4
    cmp [rip+returned], eax
    jne emi_poll_failed
    cmp dword ptr [rip+emiHavePrevious], 0
    je emi_seed
    mov eax, [rip+emiPackageIndex]
    shl eax, 4
    lea rcx, [rip+emiPrevious]
    lea rdx, [rip+emiSample]
    add rdx, rax
    call power_hundredths
    mov [rip+metrics+4], eax
emi_seed:
    mov eax, [rip+emiPackageIndex]
    shl eax, 4
    lea rdx, [rip+emiSample]
    add rdx, rax
    mov rax, [rdx]
    mov [rip+emiPrevious], rax
    mov rax, [rdx+8]
    mov [rip+emiPrevious+8], rax
    mov dword ptr [rip+emiHavePrevious], 1
    jmp emi_sample_done
emi_poll_failed:
    call emi_close
    mov dword ptr [rip+emiRetry], 10
emi_sample_done:
    finish 40
# COURSE CONCEPT: structure offsets and indexed arrays.
# EMI_NAME_MAX=16 UTF-16 code units. V1 single name at offset 72.
# V2 channel count at 66; first channel at 68. Each variable-length
# channel contains unit (4), name-length (2), then UTF-16 name bytes.
# For a multi-channel V2 layout, only accept a fully validated packed
# channel list; other layouts are reported as unsupported for review.
# All accepted units must equal EmiMeasurementUnitPicowattHours (0).
.text
.globl parse_meta
parse_meta:
    lea r10, [rip+metadata]
    mov r11d, [rip+metaSize]
    movzx eax, word ptr [rip+version]
    cmp eax, 1
    je parse_v1
    cmp eax, 2
    jne parse_fail
    cmp r11d, 76
    jb parse_fail
    movzx eax, word ptr [r10+66]
    test eax, eax
    jz parse_fail
    cmp eax, 256
    ja parse_fail
    mov [rip+channelCount], eax
    mov edx, 68
    xor ecx, ecx
parse_v2_loop:
    lea eax, [rdx+6]
    cmp eax, r11d
    ja parse_fail
    cmp dword ptr [r10+rdx], 0
    jne parse_fail
    movzx r8d, word ptr [r10+rdx+4]
    mov edx, eax
    jmp parse_name
parse_v1:
    cmp r11d, 74
    jb parse_fail
    cmp dword ptr [r10], 0
    jne parse_fail
    mov dword ptr [rip+channelCount], 1
    movzx r8d, word ptr [r10+70]
    mov edx, 72
    xor ecx, ecx
parse_name:
    cmp r8d, 2
    jb parse_fail
    test r8d, 1
    jnz parse_fail
    lea eax, [rdx+r8]
    cmp eax, r11d
    ja parse_fail
    cmp word ptr [r10+rax-2], 0
    jne parse_fail
    lea r9, [rip+nameOffsets]
    mov [r9+rcx*4], edx
    lea r9, [rip+nameLengths]
    mov [r9+rcx*4], r8d
    inc ecx
    cmp ecx, [rip+channelCount]
    je parse_done
    mov edx, eax
    jmp parse_v2_loop
parse_done:
    mov eax, 1
    ret
parse_fail:
    xor eax, eax
    ret

# RCX = earlier sample, RDX = later sample. Return RAX = hundredths of W.
# Energy pWh, time 100 ns: W = dE * 0.036 / dT.
# Hundredths of W = dE * 18 / (dT * 5).
# COURSE CONCEPT: unsigned subtraction, multiplication, division, HI/LO.
# x64 MUL yields RDX:RAX (128 bits); DIV divides that pair by a 64-bit divisor.
# Reject counter resets, zero elapsed time, and overflow instead of fabricating data.
.globl power_hundredths
power_hundredths:
    mov rax, [rdx]
    sub rax, [rcx]
    jb power_invalid
    mov r8, [rdx+8]
    sub r8, [rcx+8]
    jbe power_invalid
    mov r9, 0x3333333333333333 # floor(UINT64_MAX / 5)
    cmp r8, r9
    ja power_invalid
    lea r8, [r8+r8*4]
    mov ecx, 18
    mul rcx
    cmp rdx, r8
    jae power_invalid
    div r8
    cmp rax, 2147483647
    ja power_invalid
    ret
power_invalid:
    mov rax, -1
    ret
