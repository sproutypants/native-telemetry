# CPU provider. Pure x86-64 Assembly, read-only.
# Course concepts: registers, arrays, loops, subprograms, unsigned integer
# arithmetic, and preserving saved registers (CSCI 39 Modules 7 and 14).
.section .rdata,"dr"
cpuFallback: .asciz "CPU / Model unavailable"
.data
.align 8
cpuBrand: .zero 49
cpuName: .quad 0
cpuPrevious: .zero 24 # idle, kernel, user, 64-bit Windows time counters
cpuCurrent: .zero 24
cpuHasPrevious: .long 0

# ARCHITECTURE DIFFERENCE: CPUID reports information directly from x86 hardware.
# Windows x64 requires preserving RBX across calls, similar to MIPS saved regs.
.text
.globl cpu_identify
.seh_proc cpu_identify
cpu_identify:
    push rbx
    .seh_pushreg rbx
    .seh_endprologue
    lea r10, [rip+cpuFallback]
    mov [rip+cpuName], r10
    mov eax, 0x80000000
    xor ecx, ecx
    cpuid
    cmp eax, 0x80000004
    jb identify_done
    lea r8, [rip+cpuBrand]
    mov r9d, 0x80000002
brand_loop:
    mov eax, r9d
    xor ecx, ecx
    cpuid
    mov [r8], eax
    mov [r8+4], ebx
    mov [r8+8], ecx
    mov [r8+12], edx
    add r8, 16
    inc r9d
    cmp r9d, 0x80000004
    jbe brand_loop
    # The three leaves supply 48 bytes. Ensure termination and trim spaces.
    mov byte ptr [r8], 0
    lea r10, [rip+cpuBrand]
trim_brand:
    cmp byte ptr [r10], 32
    jne brand_ready
    inc r10
    jmp trim_brand
brand_ready:
    cmp byte ptr [r10], 0
    je identify_done
    # Walk to the terminator, then remove trailing padding spaces.
    mov r11, r10
find_brand_end:
    cmp byte ptr [r11], 0
    je trim_brand_end
    inc r11
    jmp find_brand_end
trim_brand_end:
    cmp r11, r10
    jbe brand_done
    cmp byte ptr [r11-1], 32
    jne brand_done
    dec r11
    mov byte ptr [r11], 0
    jmp trim_brand_end
brand_done:
    mov [rip+cpuName], r10
identify_done:
    pop rbx
    ret
    .seh_endproc

# COURSE CONCEPT: pass arguments, load arrays, conditional branches, division.
# Input RCX = previous sample address; RDX = new sample address.
# Return EAX = integer busy percent, or -1 for invalid/nonadvancing samples.
# Windows kernel time includes idle time; do NOT add idle again.
# Implement our own calculation rather than call a utilization library.
.text
.globl cpu_percent
cpu_percent:
    mov r8, [rdx]           # delta idle
    sub r8, [rcx]
    jc invalid_percent
    mov r9, [rdx+8]         # delta kernel (includes idle)
    sub r9, [rcx+8]
    jc invalid_percent
    cmp r8, r9
    ja invalid_percent
    mov r10, [rdx+16]       # delta user
    sub r10, [rcx+16]
    jc invalid_percent
    add r9, r10            # total = delta kernel + delta user
    jc invalid_percent
    test r9, r9
    jz invalid_percent
    cmp r8, r9
    ja invalid_percent
    mov rax, r9
    sub rax, r8            # busy = total - idle
    mov ecx, 100
    mul rcx                # RDX:RAX = busy * 100; full width avoids overflow
    div r9                 # RAX = percent, rounded down
    ret
invalid_percent:
    mov eax, -1
    ret

# BEYOND COURSE MATERIAL: Win32 accounting exposes cumulative FILETIME
# counters. The OS already tracks scheduling; raw CPU instructions cannot
# infer an accurate system-wide busy time for all logical processors.
frame cpu_sample, 40
    mov dword ptr [rip+metrics+8], -1
    lea rcx, [rip+cpuCurrent]
    lea rdx, [rip+cpuCurrent+8]
    lea r8, [rip+cpuCurrent+16]
    call GetSystemTimes
    test eax, eax
    jz sample_failed
    cmp dword ptr [rip+cpuHasPrevious], 0
    je seed_sample
    lea rcx, [rip+cpuPrevious]
    lea rdx, [rip+cpuCurrent]
    call cpu_percent
    mov [rip+metrics+8], eax
seed_sample:
    lea r8, [rip+cpuCurrent]
    lea r9, [rip+cpuPrevious]
    xor ecx, ecx
copy_sample:
    mov rax, [r8+rcx*8]
    mov [r9+rcx*8], rax
    inc ecx
    cmp ecx, 3
    jb copy_sample
    mov dword ptr [rip+cpuHasPrevious], 1
    jmp sample_done
sample_failed:
    mov dword ptr [rip+cpuHasPrevious], 0
sample_done:
    finish 40
