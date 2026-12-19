# Read-only NVMe health cards; no fake readings when the log is unavailable.
.section .rdata,"dr"
nvmeHeading: .asciz "NVMe / SMART health"
nvmeUnavailable: .asciz "NVMe telemetry unavailable"
nvmeNoDevices: .asciz "No accessible NVMe drives"
nvmeMore: .asciz "Additional NVMe devices not shown"
nvmeDiskId: .asciz "Disk number"
nvmeTemperature: .asciz "Temperature"
nvmeWear: .asciz "Lifetime used"
nvmeSpare: .asciz "Available spare"
nvmeWarning: .asciz "Critical warning mask"
nvmeHours: .asciz "Power-on hours"
nvmeShutdown: .asciz "Unsafe shutdowns"
nvmeMedia: .asciz "Media errors"
nvmeSaturated: .asciz "255+ %"
nvmeRowTable:
    .quad nvmeDiskId,unitNone,nvmeTemperature,unitC,nvmeWear,unitPct,nvmeSpare,unitPct
    .quad nvmeWarning,unitNone,nvmeHours,unitNone,nvmeShutdown,unitNone,nvmeMedia,unitNone

# RCX HDC, RDX record, R8D row index, R9D y.
frame draw_nvme_row,88
    mov [rsp+40],rcx
    mov [rsp+48],rdx
    mov [rsp+56],r8d
    mov [rsp+60],r9d
    style fontBody,MUTED
    mov eax,[rsp+56]
    shl eax,4
    lea r10,[rip+nvmeRowTable]
    mov r9,[r10+rax]
    mov rcx,[rsp+40]
    mov edx,[rip+panelLeft]
    add edx,28
    mov r8d,[rsp+60]
    call text_at
    mov eax,[rsp+56]
    mov r10,[rsp+48]
    mov ecx,[r10+rax*4]
    mov [rsp+64],ecx
    mov r8d,TEXT
    test ecx,ecx
    jns nvme_row_valid
    mov r8d,MUTED
    jmp nvme_row_style
nvme_row_valid:
    cmp eax,4
    jne nvme_row_style
    test ecx,ecx
    jz nvme_row_style
    mov r8d,0x00615aff # visible warning, COLORREF
nvme_row_style:
    mov rcx,[rsp+40]
    mov rdx,[rip+fontValue]
    call ui_style
    mov ecx,[rsp+64]
    test ecx,ecx
    jns nvme_row_check_wear
    lea rax,[rip+missing]
    jmp nvme_row_draw
nvme_row_check_wear:
    mov eax,[rsp+56]
    cmp eax,2
    jne nvme_row_value
    cmp ecx,255
    jne nvme_row_value
    lea rax,[rip+nvmeSaturated]
    jmp nvme_row_draw
nvme_row_value:
    shl eax,4
    lea rdx,[rip+nvmeRowTable]
    mov rdx,[rdx+rax+8]
    call storage_format_capacity
nvme_row_draw:
    mov rcx,[rsp+40]
    mov rdx,rax
    mov r8d,[rsp+60]
    mov r9d,[rip+panelRight]
    sub r9d,28
    call draw_right
    finish 88

# RCX HDC, EDX top, R8 record.
frame draw_nvme_card,104
    mov [rsp+40],rcx
    mov [rsp+48],edx
    mov [rsp+56],r8
    lea r8d,[rdx+252]
    mov r9,[rip+brushPSU]
    call draw_panel
    style fontHead,GOLD
    mov rcx,[rsp+40]
    mov edx,[rip+panelLeft]
    add edx,28
    mov r8d,[rsp+48]
    add r8d,12
    lea r9,[rip+nvmeHeading]
    call text_at
    style fontSmall,MUTED
    mov eax,[rip+panelLeft]
    add eax,28
    mov [rsp+64],eax
    mov eax,[rsp+48]
    add eax,39
    mov [rsp+68],eax
    mov eax,[rip+panelRight]
    sub eax,28
    mov [rsp+72],eax
    mov eax,[rsp+48]
    add eax,62
    mov [rsp+76],eax
    mov rcx,[rsp+40]
    mov rdx,[rsp+56]
    add rdx,32
    mov r8d,-1
    lea r9,[rsp+64]
    mov dword ptr [rsp+32],0x8820 # single line with ellipsis
    call DrawTextA
    mov dword ptr [rsp+80],0
nvme_draw_field:
    mov rcx,[rsp+40]
    mov rdx,[rsp+56]
    mov r8d,[rsp+80]
    imul r9d,r8d,22
    add r9d,[rsp+48]
    add r9d,65
    call draw_nvme_row
    inc dword ptr [rsp+80]
    cmp dword ptr [rsp+80],8
    jb nvme_draw_field
    finish 104

# RCX HDC, EDX top. Never draw beyond the actual logical client area.
frame draw_nvme_dashboard,88
    mov [rsp+40],rcx
    mov [rsp+48],edx
    mov eax,[rip+clientRect+12]
    sub eax,42 # control-strip viewport offset and margin
    mov [rsp+52],eax
    mov dword ptr [rsp+56],0
    cmp dword ptr [rip+nvmeDisplay],0
    jg nvme_card_next
    lea eax,[rdx+74]
    cmp eax,[rsp+52]
    ja nvme_dash_done
    mov r8d,eax
    mov r9,[rip+brushPSU]
    call draw_panel
    style fontHead,GOLD
    mov rcx,[rsp+40]
    mov edx,[rip+panelLeft]
    add edx,28
    mov r8d,[rsp+48]
    add r8d,12
    lea r9,[rip+nvmeHeading]
    call text_at
    style fontSmall,MUTED
    mov rcx,[rsp+40]
    mov edx,[rip+panelLeft]
    add edx,28
    mov r8d,[rsp+48]
    add r8d,42
    lea r9,[rip+nvmeUnavailable]
    cmp dword ptr [rip+nvmeDisplay],0
    jne nvme_empty_text
    lea r9,[rip+nvmeNoDevices]
nvme_empty_text:
    call text_at
    jmp nvme_dash_done
nvme_card_next:
    mov edx,[rsp+48]
    lea eax,[rdx+252]
    cmp eax,[rsp+52]
    ja nvme_more_text
    mov eax,[rsp+56]
    imul eax,eax,96
    lea r8,[rip+nvmeDisplay+8]
    add r8,rax
    mov rcx,[rsp+40]
    call draw_nvme_card
    add dword ptr [rsp+48],264
    inc dword ptr [rsp+56]
    mov eax,[rsp+56]
    cmp eax,[rip+nvmeDisplay]
    jb nvme_card_next
    cmp dword ptr [rip+nvmeDisplay+4],0
    je nvme_dash_done
nvme_more_text:
    mov eax,[rsp+48]
    add eax,20
    cmp eax,[rsp+52]
    ja nvme_dash_done
    style fontSmall,MUTED
    mov rcx,[rsp+40]
    mov edx,[rip+panelLeft]
    add edx,28
    mov r8d,[rsp+48]
    lea r9,[rip+nvmeMore]
    call text_at
nvme_dash_done:
    finish 88
