# COURSE CONCEPTS: contiguous arrays, indexed addresses, loops, integer
# division/remainder. A fixed circular buffer overwrites its oldest sample.
# Only the UI thread writes/reads it. Invalid samples (-1) make chart gaps.
.equ HISTORY_LEN, 60
.equ METRIC_COUNT, 24
.data
.align 4
.globl peakValues
peakValues:
.rept METRIC_COUNT
    .long -1
.endr
.bss
.align 4
historyData: .zero HISTORY_LEN*METRIC_COUNT*4
historyHead: .zero 4
historyCount: .zero 4
.text
.globl history_record
history_record:
    mov eax,[rip+historyHead]
    imul eax,eax,METRIC_COUNT*4
    lea r8,[rip+historyData]
    add r8,rax
    lea rdx,[rip+metrics]
    xor ecx,ecx
history_copy:
    cmp ecx,16
    jb history_read
    cmp ecx,22
    jb history_peak_skip
history_read:
    mov eax,[rdx+rcx*4]
    mov [r8+rcx*4],eax
    # Session high water mark; missing observations never erase a peak.
    lea r9,[rip+peakValues]
    cmp eax,[r9+rcx*4]
    jle history_peak_skip
    mov [r9+rcx*4],eax
history_peak_skip:
    inc ecx
    cmp ecx,METRIC_COUNT
    jb history_copy
    mov eax,[rip+historyHead]
    inc eax
    cmp eax,HISTORY_LEN
    jb history_nowrap
    xor eax,eax
history_nowrap:
    mov [rip+historyHead],eax
    cmp dword ptr [rip+historyCount],HISTORY_LEN
    jae history_record_done
    inc dword ptr [rip+historyCount]
history_record_done:
    ret

# ECX metric, EDX position (0 oldest, 59 newest), EAX signed sample.
.globl history_get
history_get:
    cmp ecx,METRIC_COUNT
    jae history_missing
    cmp ecx,16
    jb history_position
    cmp ecx,22
    jb history_missing
history_position:
    cmp edx,HISTORY_LEN
    jae history_missing
    mov eax,HISTORY_LEN
    sub eax,[rip+historyCount]
    cmp edx,eax
    jb history_missing
    add edx,[rip+historyHead]
    cmp edx,HISTORY_LEN
    jb history_index
    sub edx,HISTORY_LEN
history_index:
    imul edx,edx,METRIC_COUNT
    add edx,ecx
    lea rax,[rip+historyData]
    mov eax,[rax+rdx*4]
    ret
history_missing:
    mov eax,-1
    ret

# ECX metric index, EDX minimum span in whole units, R8 -> [low,high].
# Input is fixed point hundredths. Pad by one whole unit and enforce
# a minimum visible span; no false spikes for tiny idle fluctuations.
frame history_range,72
    mov [rsp+32],ecx
    mov [rsp+36],edx
    mov [rsp+40],r8
    mov dword ptr [rsp+48],0
    mov dword ptr [rsp+52],0x7fffffff
    mov dword ptr [rsp+56],-1
range_next:
    mov ecx,[rsp+32]
    mov edx,[rsp+48]
    call history_get
    test eax,eax
    js range_skip
    cmp eax,[rsp+52]
    jge range_not_min
    mov [rsp+52],eax
range_not_min:
    cmp eax,[rsp+56]
    jle range_skip
    mov [rsp+56],eax
range_skip:
    inc dword ptr [rsp+48]
    cmp dword ptr [rsp+48],HISTORY_LEN
    jb range_next
    mov eax,[rsp+56]
    test eax,eax
    js range_empty
    xor edx,edx
    mov ecx,100
    div ecx
    test edx,edx
    jz range_rounded
    inc eax
range_rounded:
    inc eax
    mov r9d,eax
    mov eax,[rsp+52]
    xor edx,edx
    div ecx
    test eax,eax
    jz range_low_zero
    dec eax
range_low_zero:
    mov r10d,eax
    add eax,[rsp+36]
    cmp r9d,eax
    cmovb r9d,eax
    mov r8,[rsp+40]
    mov [r8],r10d
    mov [r8+4],r9d
    mov eax,1
    jmp range_done
range_empty:
    xor eax,eax
range_done:
    finish 72

# ECX sample (hundredths), EDX low, R8D high (whole units),
# R9D pixel height. Returns distance UP from bottom. 64-bit intermediate.
.globl history_scale
history_scale:
    mov eax,ecx
    imul edx,edx,100
    imul r8d,r8d,100
    sub eax,edx
    sub r8d,edx
    jle scale_zero
    test eax,eax
    jle scale_zero
    cmp eax,r8d
    jae scale_max
    imul rax,r9
    xor edx,edx
    div r8
    ret
scale_max:
    mov eax,r9d
    ret
scale_zero:
    xor eax,eax
    ret
