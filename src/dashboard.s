# BEYOND COURSE MATERIAL: GDI objects and native Windows drawing.
# The dashboard is deliberately separated from the sensor providers.
.section .rdata,"dr"
systemHeader: .asciz "SYSTEM TELEMETRY"
historyWaiting: .asciz "Waiting for samples"
liveSuffix: .asciz "/20 LIVE"
peakLabel: .asciz "Peak: "
ramStatusText: .asciz "RAM: physical memory sample unavailable"
captionDark: .long 1
captionBg: .long BG
captionFg: .long TEXT
.align 4
brushColors: .long BG,CARD,BORDER,PLOT,TEAL,BLUE,GOLD,VIOLET
penColors: .long TEAL,BLUE,GOLD,VIOLET
fontSizes: .long 17,21,13,18,26
fontWeights: .long 400,600,400,500,600
.data
.align 8
panelLeft: .long 0
panelRight: .long 0
.align 8
uiObjects:
fontBody: .quad 0
fontHead: .quad 0
fontSmall: .quad 0
fontValue: .quad 0
fontHero: .quad 0
brush: .quad 0
brushCard: .quad 0
brushBorder: .quad 0
brushPlot: .quad 0
brushCPU: .quad 0
brushGPU: .quad 0
brushPSU: .quad 0
brushRAM: .quad 0
penCPU: .quad 0
penGPU: .quad 0
penPSU: .quad 0
penRAM: .quad 0

# Object array lets both startup and shutdown use small indexed loops.
frame ui_init,56
    mov dword ptr [rsp+32],0
ui_fonts:
    mov eax,[rsp+32]
    lea r10,[rip+fontSizes]
    mov ecx,[r10+rax*4]
    lea r10,[rip+fontWeights]
    mov edx,[r10+rax*4]
    lea r8,[rip+fontName]
    cmp eax,3
    jb ui_font_call
    lea r8,[rip+monoName]
ui_font_call:
    call make_font
    test rax,rax
    jz ui_init_fail
    lea r10,[rip+uiObjects]
    mov ecx,[rsp+32]
    mov [r10+rcx*8],rax
    inc dword ptr [rsp+32]
    cmp dword ptr [rsp+32],5
    jb ui_fonts
    mov dword ptr [rsp+32],0
ui_brushes:
    mov eax,[rsp+32]
    lea r10,[rip+brushColors]
    mov ecx,[r10+rax*4]
    call CreateSolidBrush
    test rax,rax
    jz ui_init_fail
    lea r10,[rip+brush]
    mov ecx,[rsp+32]
    mov [r10+rcx*8],rax
    inc dword ptr [rsp+32]
    cmp dword ptr [rsp+32],8
    jb ui_brushes
    mov dword ptr [rsp+32],0
ui_pens:
    mov eax,[rsp+32]
    lea r10,[rip+penColors]
    mov r8d,[r10+rax*4]
    xor ecx,ecx # PS_SOLID
    mov edx,2
    call CreatePen
    test rax,rax
    jz ui_init_fail
    lea r10,[rip+penCPU]
    mov ecx,[rsp+32]
    mov [r10+rcx*8],rax
    inc dword ptr [rsp+32]
    cmp dword ptr [rsp+32],4
    jb ui_pens
    mov eax,1
    jmp ui_init_done
ui_init_fail:
    xor eax,eax
ui_init_done:
    finish 56

frame cleanup_gdi,40
    mov dword ptr [rsp+32],0
ui_delete_next:
    lea r10,[rip+uiObjects]
    mov eax,[rsp+32]
    mov rcx,[r10+rax*8]
    test rcx,rcx
    jz ui_deleted
    call DeleteObject
    lea r10,[rip+uiObjects]
    mov eax,[rsp+32]
    mov qword ptr [r10+rax*8],0
ui_deleted:
    inc dword ptr [rsp+32]
    cmp dword ptr [rsp+32],17
    jb ui_delete_next
    finish 40

# Supported DWM attributes. Ignore rejection on older Windows versions.
frame dark_caption,40
    mov rcx,[rip+window]
    mov edx,20
    lea r8,[rip+captionDark]
    mov r9d,4
    call DwmSetWindowAttribute
    mov rcx,[rip+window]
    mov edx,35
    lea r8,[rip+captionBg]
    mov r9d,4
    call DwmSetWindowAttribute
    mov rcx,[rip+window]
    mov edx,36
    lea r8,[rip+captionFg]
    mov r9d,4
    call DwmSetWindowAttribute
    finish 40

# HDC, font handle, text color.
frame ui_style,56
    mov [rsp+32],rcx
    mov [rsp+40],r8d
    call SelectObject
    mov rcx,[rsp+32]
    mov edx,[rsp+40]
    call SetTextColor
    finish 56

# HDC, top, bottom, accent brush. Fill border, inset and accent strip.
frame draw_panel,88
    mov [rsp+32],rcx
    mov [rsp+40],r9
    mov eax,[rip+panelLeft]
    add eax,12
    mov [rsp+48],eax
    mov [rsp+52],edx
    mov eax,[rip+panelRight]
    sub eax,12
    mov [rsp+56],eax
    mov [rsp+60],r8d
    lea rdx,[rsp+48]
    mov r8,[rip+brushBorder]
    call FillRect
    inc dword ptr [rsp+48]
    inc dword ptr [rsp+52]
    dec dword ptr [rsp+56]
    dec dword ptr [rsp+60]
    mov rcx,[rsp+32]
    lea rdx,[rsp+48]
    mov r8,[rip+brushCard]
    call FillRect
    mov eax,[rip+panelLeft]
    add eax,16
    mov [rsp+56],eax
    mov rcx,[rsp+32]
    lea rdx,[rsp+48]
    mov r8,[rsp+40]
    call FillRect
    finish 88

# HDC, text pointer, top y, right x. Right aligned text with clipping.
frame draw_right,72
    mov eax,r9d
    sub eax,162
    mov [rsp+40],eax
    mov [rsp+44],r8d
    mov [rsp+48],r9d
    add r8d,32
    mov [rsp+52],r8d
    mov r8d,-1
    lea r9,[rsp+40]
    mov dword ptr [rsp+32],0x8022
    call DrawTextA
    finish 72

# HDC, metric index, y. Render a common label and right aligned reading.
frame draw_row,72
    mov [rsp+32],rcx
    mov [rsp+40],edx
    mov [rsp+44],r8d
    mov rdx,[rip+fontBody]
    mov r8d,MUTED
    call ui_style
    mov eax,[rsp+40]
    shl eax,4
    lea r10,[rip+rowTable]
    mov r9,[r10+rax]
    mov rcx,[rsp+32]
    mov edx,[rip+panelLeft]
    add edx,28
    mov r8d,[rsp+44]
    call text_at
    mov rcx,[rsp+32]
    mov rdx,[rip+fontValue]
    mov r8d,TEXT
    mov eax,[rsp+40]
    lea r10,[rip+metrics]
    cmp dword ptr [r10+rax*4],-1
    jne row_style
    mov r8d,MUTED
row_style:
    call ui_style
    mov ecx,[rsp+40]
    call format_metric
    mov rcx,[rsp+32]
    mov rdx,rax
    mov r8d,[rsp+44]
    mov r9d,[rip+panelRight]
    sub r9d,28
    call draw_right
    finish 72

# HDC, metric index, left x, top y. Session high, kept independently
# of current or rolling history. Small text fits the two chart columns.
frame draw_peak, 72
    mov [rsp+32],rcx
    mov [rsp+40],edx
    mov [rsp+44],r8d
    mov [rsp+48],r9d
    mov rdx,[rip+fontSmall]
    mov r8d,MUTED
    call ui_style
    mov ecx,[rsp+40]
    lea rax,[rip+peakValues]
    mov edx,[rax+rcx*4]
    call format_value
    # Prefix is drawn separately to keep the existing formatter reusable.
    mov [rsp+56],rax
    mov rcx,[rsp+32]
    mov edx,[rsp+44]
    mov r8d,[rsp+48]
    lea r9,[rip+peakLabel]
    call text_at
    mov rcx,[rsp+32]
    mov edx,[rsp+44]
    add edx,37
    mov r8d,[rsp+48]
    mov r9,[rsp+56]
    call text_at
    finish 72

# HDC, metric index, x, right edge, top (fifth argument).
# Large temperature/power value in the appropriate section color.
frame draw_hero,72
    mov [rsp+32],rcx
    mov [rsp+40],edx
    mov [rsp+44],r8d
    mov [rsp+48],r9d
    mov eax,[rsp+112] # incoming fifth argument, beyond return + shadow
    mov [rsp+52],eax
    mov rdx,[rip+fontBody]
    mov r8d,MUTED
    call ui_style
    mov eax,[rsp+40]
    shl eax,4
    lea r10,[rip+rowTable]
    mov r9,[r10+rax]
    mov rcx,[rsp+32]
    mov edx,[rsp+44]
    mov r8d,[rsp+52]
    call text_at
    mov rcx,[rsp+32]
    mov rdx,[rip+fontHero]
    mov r8d,TEAL
    mov eax,[rsp+40]
    cmp eax,3
    jb hero_color
    mov r8d,BLUE
    cmp eax,22
    jb hero_color
    mov r8d,GOLD
hero_color:
    lea r10,[rip+metrics]
    cmp dword ptr [r10+rax*4],-1
    jne hero_style
    mov r8d,MUTED
hero_style:
    call ui_style
    mov ecx,[rsp+40]
    call format_metric
    mov r9,rax
    mov rcx,[rsp+32]
    mov edx,[rsp+44]
    mov r8d,[rsp+52]
    add r8d,19
    call text_at
    finish 72

# Draw one graph. RCX=HDC, EDX=metric, R8=RECT*, R9D=min span.
# All chronological data comes from the ring, not simulated samples.
# Label the actual per-chart scale; draw gaps for unavailable samples.
frame draw_chart,168
    mov [rsp+40],rcx
    mov [rsp+48],edx
    mov [rsp+52],r9d
    mov eax,[r8]
    mov [rsp+56],eax
    mov eax,[r8+4]
    mov [rsp+60],eax
    mov eax,[r8+8]
    mov [rsp+64],eax
    mov eax,[r8+12]
    mov [rsp+68],eax
    lea rdx,[rsp+56]
    mov r8,[rip+brushPlot]
    call FillRect
    mov ecx,[rsp+48]
    mov edx,[rsp+52]
    lea r8,[rsp+72]
    call history_range
    mov [rsp+80],eax
    mov rcx,[rsp+40]
    mov rdx,[rip+fontSmall]
    mov r8d,MUTED
    call ui_style
    cmp dword ptr [rsp+80],0
    jne chart_axis
    mov rcx,[rsp+40]
    mov edx,[rsp+56]
    add edx,6
    mov r8d,[rsp+60]
    add r8d,22
    lea r9,[rip+historyWaiting]
    call text_at
    jmp chart_done
chart_axis:
    # Axis labels in whole units; the matching hero value supplies units.
    mov ecx,[rsp+76]
    call decimal_string
    mov r9,rax
    mov rcx,[rsp+40]
    mov edx,[rsp+56]
    add edx,3
    mov r8d,[rsp+60]
    add r8d,1
    call text_at
    mov ecx,[rsp+72]
    call decimal_string
    mov r9,rax
    mov rcx,[rsp+40]
    mov edx,[rsp+56]
    add edx,3
    mov r8d,[rsp+68]
    sub r8d,15
    call text_at
    # Plot geometry (left,top,right,bottom) and 3 one-pixel grid lines.
    mov eax,[rsp+56]
    add eax,37
    mov [rsp+84],eax
    mov [rsp+112],eax
    mov eax,[rsp+64]
    sub eax,5
    mov [rsp+88],eax
    inc eax
    mov [rsp+120],eax
    mov eax,[rsp+60]
    add eax,7
    mov [rsp+92],eax
    mov eax,[rsp+68]
    sub eax,8
    mov [rsp+96],eax
    mov dword ptr [rsp+100],0
chart_grid:
    mov eax,[rsp+96]
    sub eax,[rsp+92]
    imul eax,[rsp+100]
    shr eax,1
    add eax,[rsp+92]
    mov [rsp+116],eax
    inc eax
    mov [rsp+124],eax
    mov rcx,[rsp+40]
    lea rdx,[rsp+112]
    mov r8,[rip+brushBorder]
    call FillRect
    inc dword ptr [rsp+100]
    cmp dword ptr [rsp+100],3
    jb chart_grid
    mov rcx,[rsp+40]
    mov rdx,[rip+penCPU]
    cmp dword ptr [rsp+48],3
    jb chart_pen
    mov rdx,[rip+penGPU]
    cmp dword ptr [rsp+48],8
    jb chart_pen
    mov rdx,[rip+penPSU]
    cmp dword ptr [rsp+48],12
    jb chart_pen
    mov rdx,[rip+penRAM]
    cmp dword ptr [rsp+48],22
    jb chart_pen
    mov rdx,[rip+penPSU]
chart_pen:
    call SelectObject
    mov [rsp+128],rax
    test rax,rax
    jz chart_done
    cmp rax,-1
    je chart_done
    mov dword ptr [rsp+100],0 # position
    mov dword ptr [rsp+104],0 # previous sample was valid
chart_sample:
    mov ecx,[rsp+48]
    mov edx,[rsp+100]
    call history_get
    test eax,eax
    js chart_gap
    mov ecx,eax
    mov edx,[rsp+72]
    mov r8d,[rsp+76]
    mov r9d,[rsp+96]
    sub r9d,[rsp+92]
    call history_scale
    mov edx,[rsp+96]
    sub edx,eax
    mov [rsp+136],edx
    mov eax,[rsp+88]
    sub eax,[rsp+84]
    imul eax,[rsp+100]
    xor edx,edx
    mov ecx,59
    div ecx
    add eax,[rsp+84]
    mov [rsp+140],eax
    cmp dword ptr [rsp+104],0
    jne chart_line
    # Mark the first valid point, even if no adjacent sample exists.
    mov edx,eax
    dec edx
    mov [rsp+112],edx
    add eax,2
    mov [rsp+120],eax
    mov eax,[rsp+136]
    dec eax
    mov [rsp+116],eax
    add eax,3
    mov [rsp+124],eax
    mov rcx,[rsp+40]
    lea rdx,[rsp+112]
    mov r8,[rip+brushCPU]
    cmp dword ptr [rsp+48],3
    jb chart_dot
    mov r8,[rip+brushGPU]
    cmp dword ptr [rsp+48],8
    jb chart_dot
    mov r8,[rip+brushPSU]
    cmp dword ptr [rsp+48],12
    jb chart_dot
    mov r8,[rip+brushRAM]
    cmp dword ptr [rsp+48],22
    jb chart_dot
    mov r8,[rip+brushPSU]
chart_dot:
    call FillRect
    mov rcx,[rsp+40]
    mov edx,[rsp+140]
    mov r8d,[rsp+136]
    xor r9d,r9d
    call MoveToEx
    mov dword ptr [rsp+104],1
    jmp chart_next
chart_line:
    mov rcx,[rsp+40]
    mov edx,[rsp+140]
    mov r8d,[rsp+136]
    call LineTo
    jmp chart_next
chart_gap:
    mov dword ptr [rsp+104],0
chart_next:
    inc dword ptr [rsp+100]
    cmp dword ptr [rsp+100],60
    jb chart_sample
    mov rcx,[rsp+40]
    mov rdx,[rsp+128]
    call SelectObject
chart_done:
    finish 168

# Macros expand ordinary calls with explicit constants. The layout is a
# simple vertically stacked set of cards; width adapts to the client.
.macro style font,color
    mov rcx,[rsp+40]
    mov rdx,[rip+\font]
    mov r8d,\color
    call ui_style
.endm
.macro text x,y,str
    mov rcx,[rsp+40]
    mov edx,\x
    mov r8d,\y
    lea r9,[rip+\str]
    call text_at
.endm
.macro panel top,bottom,accent
    mov rcx,[rsp+40]
    mov edx,\top
    mov r8d,\bottom
    mov r9,[rip+\accent]
    call draw_panel
.endm
.macro row metric,y
    mov rcx,[rsp+40]
    mov edx,\metric
    mov r8d,\y
    call draw_row
.endm
.macro chart metric,span
    mov rcx,[rsp+40]
    mov edx,\metric
    lea r8,[rsp+48]
    mov r9d,\span
    call draw_chart
.endm

frame draw_dashboard,120
    mov [rsp+40],rcx
    mov dword ptr [rip+panelLeft],0
    mov eax,[rip+clientRect+8]
    shr eax,1
    mov [rip+panelRight],eax
    # Header and live count from current, not historical, metrics.
    style fontSmall,MUTED
    text 16,14,systemHeader
    xor eax,eax
    xor ecx,ecx
    lea r10,[rip+metrics]
live_count:
    cmp ecx,16
    je live_skip
    cmp ecx,17
    je live_skip
    cmp dword ptr [r10+rcx*4],-1
    je live_skip
    inc eax
live_skip:
    inc ecx
    cmp ecx,22
    jb live_count
    mov ecx,eax
    call decimal_string
    # Copy the tiny count string and append /20 LIVE into a local buffer.
    lea r10,[rsp+80]
    xor ecx,ecx
live_copy:
    mov dl,[rax+rcx]
    test dl,dl
    jz live_append
    mov [r10+rcx],dl
    inc ecx
    jmp live_copy
live_append:
    lea rdx,[rip+liveSuffix]
    xor eax,eax
live_append_loop:
    mov r8b,[rdx+rax]
    mov [r10+rcx],r8b
    inc ecx
    inc eax
    test r8b,r8b
    jne live_append_loop
    style fontSmall,TEAL
    mov rcx,[rsp+40]
    lea rdx,[rsp+80]
    mov r8d,14
    mov r9d,[rip+panelRight]
    sub r9d,16
    call draw_right

    # CPU: two equally wide historical charts.
    panel 38,314,brushCPU
    style fontHead,TEAL
    text 28,51,headerCPU
    style fontSmall,MUTED
    mov dword ptr [rsp+48],28
    mov dword ptr [rsp+52],80
    mov eax,[rip+panelRight]
    sub eax,28
    mov [rsp+56],eax
    mov dword ptr [rsp+60],101
    mov rcx,[rsp+40]
    mov rdx,[rip+cpuName]
    mov r8d,-1
    lea r9,[rsp+48]
    mov dword ptr [rsp+32],0x8020
    call DrawTextA
    mov eax,[rip+panelRight]
    shr eax,1
    mov [rsp+64],eax
    mov rcx,[rsp+40]
    xor edx,edx
    mov r8d,28
    lea r9d,[rax-6]
    mov dword ptr [rsp+32],105
    call draw_hero
    mov rcx,[rsp+40]
    mov edx,1
    mov r8d,[rsp+64]
    add r8d,6
    mov r9d,[rip+panelRight]
    sub r9d,28
    mov dword ptr [rsp+32],105
    call draw_hero
    mov dword ptr [rsp+48],28
    mov dword ptr [rsp+52],157
    mov eax,[rsp+64]
    sub eax,6
    mov [rsp+56],eax
    mov dword ptr [rsp+60],225
    chart 0,10
    mov eax,[rsp+64]
    add eax,6
    mov [rsp+48],eax
    mov eax,[rip+panelRight]
    sub eax,28
    mov [rsp+56],eax
    chart 1,20
    mov rcx,[rsp+40]
    xor edx,edx
    mov r8d,28
    mov r9d,230
    call draw_peak
    mov rcx,[rsp+40]
    mov edx,1
    mov r8d,[rsp+64]
    add r8d,6
    mov r9d,230
    call draw_peak
    row 2,253
    row 18,277

    # GPU: identical chart geometry and color keyed to NVML.
    panel 326,634,brushGPU
    style fontHead,BLUE
    # Clip the driver-reported model if it is longer than the panel.
    mov dword ptr [rsp+48],28
    mov dword ptr [rsp+52],338
    mov eax,[rip+panelRight]
    sub eax,28
    mov [rsp+56],eax
    mov dword ptr [rsp+60],365
    lea rdx,[rip+headerGPU]
    cmp byte ptr [rip+gpuModelText],0
    je gpu_header_ready
    lea rdx,[rip+gpuModelLabel]
gpu_header_ready:
    mov rcx,[rsp+40]
    mov r8d,-1
    lea r9,[rsp+48]
    mov dword ptr [rsp+32],0x8820 # DT_SINGLELINE | DT_END_ELLIPSIS | DT_NOPREFIX
    call DrawTextA
    mov rcx,[rsp+40]
    mov edx,3
    mov r8d,28
    mov r9d,[rsp+64]
    sub r9d,6
    mov dword ptr [rsp+32],370
    call draw_hero
    mov rcx,[rsp+40]
    mov edx,4
    mov r8d,[rsp+64]
    add r8d,6
    mov r9d,[rip+panelRight]
    sub r9d,28
    mov dword ptr [rsp+32],370
    call draw_hero
    mov dword ptr [rsp+48],28
    mov dword ptr [rsp+52],422
    mov eax,[rsp+64]
    sub eax,6
    mov [rsp+56],eax
    mov dword ptr [rsp+60],490
    chart 3,10
    mov eax,[rsp+64]
    add eax,6
    mov [rsp+48],eax
    mov eax,[rip+panelRight]
    sub eax,28
    mov [rsp+56],eax
    chart 4,40
    mov rcx,[rsp+40]
    mov edx,3
    mov r8d,28
    mov r9d,495
    call draw_peak
    mov rcx,[rsp+40]
    mov edx,4
    mov r8d,[rsp+64]
    add r8d,6
    mov r9d,495
    call draw_peak
    row 5,516
    row 6,538
    row 19,560
    row 20,582
    row 21,604

    # PSU: full width output power chart; other verified fields below.
    panel 646,920,brushPSU
    style fontHead,GOLD
    text 28,658,headerPSU
    row 8,688
    mov dword ptr [rsp+48],28
    mov dword ptr [rsp+52],716
    mov eax,[rip+panelRight]
    sub eax,28
    mov [rsp+56],eax
    mov dword ptr [rsp+60],784
    chart 8,40
    mov rcx,[rsp+40]
    mov edx,8
    mov r8d,28
    mov r9d,789
    call draw_peak
    row 7,812
    row 9,836
    row 10,860
    row 11,884

    # RAM: a sixth historical chart. Configured DDR5 settings are not
    # included in the live count or charted as measurements.
    panel 932,1200,brushRAM
    style fontHead,VIOLET
    text 28,944,headerRAM
    row 12,976
    mov dword ptr [rsp+48],28
    mov dword ptr [rsp+52],1004
    mov eax,[rip+panelRight]
    sub eax,28
    mov [rsp+56],eax
    mov dword ptr [rsp+60],1068
    chart 12,4
    row 13,1076
    row 14,1100
    row 15,1124
    row 16,1148
    row 17,1172

    # Independent cadence and provider status; clipped to fit.
    style fontSmall,MUTED
    text 16,1212,footer
    cmp dword ptr [rip+metrics],-1
    jne dash_psu_status
    mov eax,[rip+amdStatus]
    cmp eax,6
    ja dash_done
    lea r10,[rip+amdStatusText]
    mov rdx,[r10+rax*8]
    jmp dash_status
dash_psu_status:
    mov eax,[rip+psuStatus]
    cmp eax,6
    ja dash_done
    cmp eax,1
    jne dash_psu_message
    cmp dword ptr [rip+metrics+32],-1
    jne dash_gpu_status
dash_psu_message:
    lea r10,[rip+psuStatusText]
    mov rdx,[r10+rax*8]
    jmp dash_status
dash_gpu_status:
    mov eax,[rip+gpuStatus]
    cmp eax,6
    ja dash_done
    cmp eax,1
    jne dash_gpu_message
    cmp dword ptr [rip+metrics+12],-1
    jne dash_ram_status
dash_gpu_message:
    lea r10,[rip+gpuStatusText]
    mov rdx,[r10+rax*8]
    jmp dash_status
dash_ram_status:
    cmp dword ptr [rip+metrics+48],-1
    jne dash_done
    lea rdx,[rip+ramStatusText]
dash_status:
    mov dword ptr [rsp+48],16
    mov dword ptr [rsp+52],1230
    mov eax,[rip+panelRight]
    sub eax,16
    mov [rsp+56],eax
    mov dword ptr [rsp+60],1251
    mov rcx,[rsp+40]
    mov r8d,-1
    lea r9,[rsp+48]
    mov dword ptr [rsp+32],0x8020
    call DrawTextA
dash_done:
    mov rcx,[rsp+40]
    call draw_storage_dashboard
    finish 120

.include "src/storage_dashboard.s"
