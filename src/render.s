# BEYOND COURSE MATERIAL: Windows GDI draws pixels and text. No UI
# framework. The metric layout uses the same indexed-table idea as Mod 14.
.section .rdata,"dr"
fontName: .asciz "Segoe UI"
monoName: .asciz "Consolas"
headerCPU: .asciz "CPU"
headerGPU: .asciz "GPU / NVIDIA"
headerPSU: .asciz "PSU / Corsair HX1500i"
headerRAM: .asciz "RAM / Physical memory"
footer: .asciz "60 samples  |  1s refresh  |  Peaks since launch"
missing: .asciz "N/A"
label0: .asciz "Temperature"
label1: .asciz "Package power"
label2: .asciz "Utilization"
label3: .asciz "Temperature"
label4: .asciz "Board power"
label5: .asciz "Utilization"
label6: .asciz "VRAM used"
label7: .asciz "AC input voltage"
label8: .asciz "DC output power"
label9: .asciz "VRM temperature"
label10: .asciz "Case temperature"
label11: .asciz "Fan speed"
label12: .asciz "Used memory"
label13: .asciz "Available"
label14: .asciz "Usable capacity"
label15: .asciz "Utilization"
label16: .asciz "Configured DDR5 rate"
label17: .asciz "Nominal DRAM clock"
label18: .asciz "Fastest core clock"
label19: .asciz "Graphics clock"
label20: .asciz "Memory clock"
label21: .asciz "Fan target"
unitC: .byte 32,176,67,0 # degree symbol in Windows-1252
unitW: .asciz " W"
unitV: .asciz " V"
unitPct: .asciz " %"
unitRPM: .asciz " RPM"
unitGiB: .asciz " GiB"
unitMT: .asciz " MT/s"
unitMHz: .asciz " MHz"
label22: .asciz "Read bandwidth"
label23: .asciz "Write bandwidth"
label24: .asciz "Read IOPS"
label25: .asciz "Write IOPS"
label26: .asciz "Read latency"
label27: .asciz "Write latency"
label28: .asciz "Avg. queue depth"
unitMiBs: .asciz " MiB/s"
unitMs: .asciz " ms"
unitNone: .asciz ""
.align 8
# Each row: label pointer, unit pointer. Two 64-bit addresses = 16 bytes.
rowTable:
    .quad label0,unitC,label1,unitW,label2,unitPct
    .quad label3,unitC,label4,unitW,label5,unitPct,label6,unitPct
    .quad label7,unitV,label8,unitW,label9,unitC,label10,unitC,label11,unitRPM
    .quad label12,unitGiB,label13,unitGiB,label14,unitGiB,label15,unitPct,label16,unitMT,label17,unitMHz
    .quad label18,unitMHz,label19,unitMHz,label20,unitMHz,label21,unitPct
    .quad label22,unitMiBs,label23,unitMiBs,label24,unitNone,label25,unitNone
    .quad label26,unitMs,label27,unitMs,label28,unitNone
.data
.align 8
paintStruct: .zero 72
clientRect: .zero 16
nameRect: .zero 16
valueBuffer: .zero 48

frame make_font, 120
    mov [rsp+104], r8 # font face
    neg ecx
    mov [rsp+32], edx # weight, fifth parameter
    xor edx, edx # width
    xor r8d, r8d # escapement
    xor r9d, r9d # orientation
    mov qword ptr [rsp+40], 0 # italic
    mov qword ptr [rsp+48], 0 # underline
    mov qword ptr [rsp+56], 0 # strikeout
    mov qword ptr [rsp+64], 1 # DEFAULT_CHARSET
    mov qword ptr [rsp+72], 0 # output precision
    mov qword ptr [rsp+80], 0 # clipping precision
    mov qword ptr [rsp+88], 5 # CLEARTYPE_QUALITY
    mov qword ptr [rsp+96], 0 # pitch and family
    call CreateFontA
    finish 120

# Input: RCX = HDC, EDX = x, R8D = y, R9 = null-terminated text.
# COURSE CONCEPT: walk a null-terminated string one byte at a time.
frame text_at, 40
    xor eax, eax
text_len_loop:
    cmp byte ptr [r9+rax], 0
    je text_len_done
    inc eax
    jmp text_len_loop
text_len_done:
    mov [rsp+32], eax
    call TextOutA
    finish 40

# Input ECX = metric index. Return RAX = value + unit string.
frame format_metric, 40
    lea rax,[rip+metrics]
    mov edx,[rax+rcx*4]
    call format_value
    finish 40

# ECX metric index, EDX raw value. Used by live and historical peak labels.
frame format_value, 56
    mov [rsp+40],ecx
    mov ecx,edx
    cmp ecx, -1
    jne format_number
    lea rax, [rip+missing]
    jmp format_done
format_number:
    # CPU slots 0,1, GPU slots 3,4 and PSU slots 7..10 are fixed point.
    mov eax,[rsp+40]
    cmp eax,1
    jbe format_fraction
    cmp eax,3
    je format_fraction
    cmp eax,4
    je format_fraction
    cmp eax,7
    jb format_integer
    cmp eax,10
    jbe format_fraction
    cmp eax,11
    je format_integer
    cmp eax,22
    jb format_old_clock
    cmp eax,24
    jb format_fraction
    cmp eax,25
    ja format_fraction
    jmp format_integer
format_old_clock:
    cmp eax,18
    jae format_integer
    cmp eax,16
    jne format_fraction
    jmp format_integer
format_fraction:
    mov eax, ecx
    xor edx, edx
    mov ecx, 100
    div ecx
    mov [rsp+44], edx
    mov ecx, eax
format_integer:
    call decimal_string
    lea rdx, [rip+valueBuffer]
    xor ecx, ecx
copy_number:
    mov r8b, [rax+rcx]
    test r8b, r8b
    je maybe_fraction
    mov [rdx+rcx], r8b
    inc ecx
    jmp copy_number
maybe_fraction:
    mov eax,[rsp+40]
    cmp eax,1
    jbe append_fraction
    cmp eax,4
    je append_fraction
    # NVML temperature comes in whole degrees; display no invented precision.
    cmp eax,7
    jb append_unit
    cmp eax,10
    jbe append_fraction
    cmp eax,11
    je append_unit
    cmp eax,22
    jb fraction_old_clock
    cmp eax,24
    jb append_fraction
    cmp eax,25
    ja append_fraction
    jmp append_unit
fraction_old_clock:
    cmp eax,18
    jae append_unit
    cmp eax,16
    je append_unit
append_fraction:
    mov byte ptr [rdx+rcx], 46 # decimal point
    inc ecx
    mov r10, rdx
    mov eax, [rsp+44]
    xor edx, edx
    mov r8d, 10
    div r8d
    add al, 48
    add dl, 48
    mov [r10+rcx], al
    mov [r10+rcx+1], dl
    add ecx, 2
    mov rdx, r10
append_unit:
    add rdx, rcx
    mov eax, [rsp+40]
    shl rax, 4
    lea r8, [rip+rowTable]
    mov r8, [r8+rax+8]
    xor ecx, ecx
copy_unit:
    mov al, [r8+rcx]
    mov [rdx+rcx], al
    inc ecx
    test al, al
    jne copy_unit
    lea rax, [rip+valueBuffer]
format_done:
    finish 56

# Paint into a compatible bitmap, then copy to the display once.
# If buffer allocation fails, paint directly. Every GDI allocation is freed.
frame render_window, 168
    mov [rsp+88], rcx # HWND
    lea rdx, [rip+paintStruct]
    call BeginPaint
    mov [rsp+96], rax # display DC
    mov [rsp+104], rax # target DC (direct fallback)
    mov qword ptr [rsp+112], 0 # memory DC
    mov qword ptr [rsp+120], 0 # bitmap
    mov qword ptr [rsp+128], 0 # original bitmap
    test rax, rax
    jz paint_finish
    mov rcx, [rsp+88]
    lea rdx, [rip+clientRect]
    call GetClientRect
    test eax, eax
    jz paint_finish
    cmp dword ptr [rip+clientRect+8], 0
    jle paint_finish
    cmp dword ptr [rip+clientRect+12], 0
    jle paint_finish
    mov rcx, [rsp+96]
    call CreateCompatibleDC
    mov [rsp+112], rax
    test rax, rax
    jz paint_content
    mov rcx, [rsp+96]
    mov edx, [rip+clientRect+8]
    mov r8d, [rip+clientRect+12]
    call CreateCompatibleBitmap
    mov [rsp+120], rax
    test rax, rax
    jz paint_content
    mov rcx, [rsp+112]
    mov rdx, rax
    call SelectObject
    test rax, rax
    jz paint_content
    cmp rax, -1
    je paint_content
    mov [rsp+128], rax
    mov rax, [rsp+112]
    mov [rsp+104], rax
paint_content:
    mov rcx, [rsp+104]
    lea rdx, [rip+clientRect]
    mov r8, [rip+brush]
    call FillRect
    mov rcx, [rsp+104]
    mov edx, 1 # TRANSPARENT
    call SetBkMode
    mov rcx, [rsp+104]
    mov edx, 0 # TA_LEFT | TA_TOP
    call SetTextAlign
    mov rcx,[rsp+104]
    xor edx,edx
    mov r8d,36 # native dark control strip above the dashboard
    xor r9d,r9d
    call SetViewportOrgEx
    mov rcx, [rsp+104]
    call draw_dashboard
    mov rcx,[rsp+104]
    xor edx,edx
    xor r8d,r8d
    xor r9d,r9d
    call SetViewportOrgEx
    # Restore stock font before cleanup. Stock object isn't ours to delete.
    mov ecx, 13 # SYSTEM_FONT
    call GetStockObject
    mov rcx, [rsp+104]
    mov rdx, rax
    call SelectObject
    cmp qword ptr [rsp+128], 0
    je paint_finish
    mov rcx, [rsp+96]
    xor edx, edx
    xor r8d, r8d
    mov r9d, [rip+clientRect+8]
    mov eax, [rip+clientRect+12]
    mov [rsp+32], eax
    mov rax, [rsp+112]
    mov [rsp+40], rax
    mov qword ptr [rsp+48], 0
    mov qword ptr [rsp+56], 0
    mov qword ptr [rsp+64], 0x00cc0020 # SRCCOPY
    call BitBlt
    mov rcx, [rsp+112]
    mov rdx, [rsp+128]
    call SelectObject
paint_finish:
    mov rcx, [rsp+120]
    test rcx, rcx
    jz no_bitmap
    call DeleteObject
no_bitmap:
    mov rcx, [rsp+112]
    test rcx, rcx
    jz no_dc
    call DeleteDC
no_dc:
    mov rcx, [rsp+88]
    lea rdx, [rip+paintStruct]
    call EndPaint
    finish 168

.include "src/dashboard.s"
