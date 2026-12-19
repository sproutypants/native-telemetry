# Second column shares existing GDI primitives and the chart history.
# PhysicalDisk(_Total) rates are aggregate; volumes are drive-letter capacity.
.section .rdata,"dr"
storageHeader: .asciz "STORAGE TELEMETRY"
storagePhysical: .asciz "DISK / All physical disks"
storageVolumeHeader: .asciz "VOLUMES / Fixed drives"
storageNoVolume: .asciz "No fixed volumes found"
storageUnavailable: .asciz "Capacity unavailable"
storageFree: .asciz " GiB free"
storageTotal: .asciz " GiB total"
storageMore: .asciz "Additional volumes not shown"
.data
storageLabel: .asciz "A:"
storageNumberBuffer: .zero 48

# ECX whole GiB, RDX suffix. Return combined text in a common buffer.
frame storage_format_capacity,56
    mov [rsp+32],rdx
    call decimal_string
    lea r8,[rip+storageNumberBuffer]
    xor ecx,ecx
storage_copy_number:
    mov dl,[rax+rcx]
    test dl,dl
    jz storage_copy_suffix
    mov [r8+rcx],dl
    inc ecx
    jmp storage_copy_number
storage_copy_suffix:
    add r8,rcx
    mov rdx,[rsp+32]
    xor ecx,ecx
storage_copy_capacity_unit:
    mov al,[rdx+rcx]
    mov [r8+rcx],al
    inc ecx
    test al,al
    jne storage_copy_capacity_unit
    lea rax,[rip+storageNumberBuffer]
    finish 56

# RCX HDC, EDX volume index, R8D top y.
frame draw_storage_volume,104
    mov [rsp+40],rcx
    mov [rsp+48],r8d
    mov eax,edx
    shl eax,4
    lea r10,[rip+storageDisplay+40]
    add r10,rax
    mov [rsp+56],r10
    mov eax,[r10]
    mov byte ptr [rip+storageLabel],al
    style fontHead,GOLD
    mov rcx,[rsp+40]
    mov edx,[rip+panelLeft]
    add edx,28
    mov r8d,[rsp+48]
    lea r9,[rip+storageLabel]
    call text_at
    style fontSmall,MUTED
    mov r10,[rsp+56]
    mov ecx,[r10+4]
    test ecx,ecx
    js storage_volume_na
    lea rdx,[rip+storageFree]
    call storage_format_capacity
    mov rcx,[rsp+40]
    mov r9,rax
    mov edx,[rip+panelLeft]
    add edx,28
    mov r8d,[rsp+48]
    add r8d,28
    call text_at
    mov r10,[rsp+56]
    mov ecx,[r10+8]
    lea rdx,[rip+storageTotal]
    call storage_format_capacity
    mov rcx,[rsp+40]
    mov rdx,rax
    mov r8d,[rsp+48]
    add r8d,28
    mov r9d,[rip+panelRight]
    sub r9d,28
    call draw_right
    # Capacity bar: use whole percent, not a fabricated free-space sample.
    mov eax,[rip+panelLeft]
    add eax,28
    mov [rsp+64],eax
    mov eax,[rsp+48]
    add eax,48
    mov [rsp+68],eax
    mov eax,[rip+panelRight]
    sub eax,28
    mov [rsp+72],eax
    mov eax,[rsp+68]
    add eax,7
    mov [rsp+76],eax
    mov rcx,[rsp+40]
    lea rdx,[rsp+64]
    mov r8,[rip+brushPlot]
    call FillRect
    mov r10,[rsp+56]
    mov eax,[rsp+72]
    sub eax,[rsp+64]
    imul eax,[r10+12]
    xor edx,edx
    mov ecx,100
    div ecx
    test eax,eax
    jz storage_volume_done
    add eax,[rsp+64]
    mov [rsp+72],eax
    mov rcx,[rsp+40]
    lea rdx,[rsp+64]
    mov r8,[rip+brushPSU]
    call FillRect
    jmp storage_volume_done
storage_volume_na:
    mov rcx,[rsp+40]
    mov edx,[rip+panelLeft]
    add edx,28
    mov r8d,[rsp+48]
    add r8d,28
    lea r9,[rip+storageUnavailable]
    call text_at
storage_volume_done:
    finish 104

frame draw_storage_dashboard,120
    mov [rsp+40],rcx
    mov eax,[rip+panelRight]
    mov [rip+panelLeft],eax
    mov eax,[rip+clientRect+8]
    mov [rip+panelRight],eax
    style fontSmall,MUTED
    mov edx,[rip+panelLeft]
    add edx,16
    mov rcx,[rsp+40]
    mov r8d,14
    lea r9,[rip+storageHeader]
    call text_at
    panel 38,366,brushPSU
    style fontHead,GOLD
    mov rcx,[rsp+40]
    mov edx,[rip+panelLeft]
    add edx,28
    mov r8d,51
    lea r9,[rip+storagePhysical]
    call text_at
    mov eax,[rip+panelRight]
    add eax,[rip+panelLeft]
    shr eax,1
    mov [rsp+64],eax
    mov rcx,[rsp+40]
    mov edx,22
    mov r8d,[rip+panelLeft]
    add r8d,28
    lea r9d,[rax-6]
    mov dword ptr [rsp+32],86
    call draw_hero
    mov rcx,[rsp+40]
    mov edx,23
    mov r8d,[rsp+64]
    add r8d,6
    mov r9d,[rip+panelRight]
    sub r9d,28
    mov dword ptr [rsp+32],86
    call draw_hero
    mov eax,[rip+panelLeft]
    add eax,28
    mov [rsp+48],eax
    mov dword ptr [rsp+52],140
    mov eax,[rsp+64]
    sub eax,6
    mov [rsp+56],eax
    mov dword ptr [rsp+60],208
    chart 22,10
    mov eax,[rsp+64]
    add eax,6
    mov [rsp+48],eax
    mov eax,[rip+panelRight]
    sub eax,28
    mov [rsp+56],eax
    chart 23,10
    row 24,222
    row 25,246
    row 26,270
    row 27,294
    row 28,318
    # Volume panel sizes itself to the returned volume count.
    mov eax,[rip+storageDisplay+28]
    test eax,eax
    jle storage_panel_empty
    imul eax,eax,76
    add eax,448
    cmp dword ptr [rip+storageDisplay+32],0
    je storage_panel_size
    add eax,24
    jmp storage_panel_size
storage_panel_empty:
    mov eax,464
storage_panel_size:
    mov [rsp+72],eax
    mov rcx,[rsp+40]
    mov edx,378
    mov r8d,eax
    mov r9,[rip+brushPSU]
    call draw_panel
    style fontHead,GOLD
    mov rcx,[rsp+40]
    mov edx,[rip+panelLeft]
    add edx,28
    mov r8d,391
    lea r9,[rip+storageVolumeHeader]
    call text_at
    cmp dword ptr [rip+storageDisplay+28],0
    jg storage_volume_list
    style fontSmall,MUTED
    lea r9,[rip+storageNoVolume]
    cmp dword ptr [rip+storageDisplay+28],0
    je storage_volume_message
    lea r9,[rip+storageUnavailable]
storage_volume_message:
    mov rcx,[rsp+40]
    mov edx,[rip+panelLeft]
    add edx,28
    mov r8d,425
    call text_at
    jmp storage_dash_done
storage_volume_list:
    mov dword ptr [rsp+76],0
storage_draw_next:
    mov edx,[rsp+76]
    imul r8d,edx,76
    add r8d,425
    mov rcx,[rsp+40]
    call draw_storage_volume
    inc dword ptr [rsp+76]
    mov eax,[rsp+76]
    cmp eax,[rip+storageDisplay+28]
    jb storage_draw_next
    cmp dword ptr [rip+storageDisplay+32],0
    je storage_dash_done
    style fontSmall,MUTED
    mov rcx,[rsp+40]
    mov edx,[rip+panelLeft]
    add edx,28
    mov r8d,[rsp+72]
    sub r8d,26
    lea r9,[rip+storageMore]
    call text_at
storage_dash_done:
    mov rcx,[rsp+40]
    mov edx,[rsp+72]
    add edx,12
    call draw_nvme_dashboard
    finish 120

.include "src/nvme_dashboard.s"
