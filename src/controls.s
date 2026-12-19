# Standard Windows BUTTON child controls, with an owner-drawn dark surface.
# Windows supplies pointer hit testing, click behavior, Tab and Space.
# No undocumented dark-menu APIs; title bar remains the system caption.
.section .rdata,"dr"
buttonClass: .asciz "BUTTON"
pinOnText: .asciz "Always on top: On"
pinOffText: .asciz "Always on top: Off"
resetText: .asciz "Reset position"
exitText: .asciz "Exit"
.data
.align 8
pinButton: .quad 0
resetButton: .quad 0
exitButton: .quad 0

# RCX=label, EDX=ID, R8D=x, R9D=width
frame controls_make,104
    mov [rsp+32],r8d
    mov dword ptr [rsp+40],7
    mov [rsp+48],r9d
    mov dword ptr [rsp+56],24
    mov rax,[rip+window]
    mov [rsp+64],rax
    mov [rsp+72],rdx
    mov rax,[rip+instance]
    mov [rsp+80],rax
    mov qword ptr [rsp+88],0
    mov r8,rcx
    xor ecx,ecx
    lea rdx,[rip+buttonClass]
    mov r9d,0x5001000b # WS_CHILD|WS_VISIBLE|WS_TABSTOP|BS_OWNERDRAW
    call CreateWindowExA
    finish 104
frame controls_create,40
    lea rcx,[rip+pinOffText]
    cmp dword ptr [rip+pin],0
    je create_pin
    lea rcx,[rip+pinOnText]
create_pin:
    mov edx,ID_PIN
    mov r8d,12
    mov r9d,146
    call controls_make
    mov [rip+pinButton],rax
    test rax,rax
    jz controls_failed
    lea rcx,[rip+resetText]
    mov edx,ID_RESET
    mov r8d,166
    mov r9d,112
    call controls_make
    mov [rip+resetButton],rax
    test rax,rax
    jz controls_failed
    lea rcx,[rip+exitText]
    mov edx,ID_EXIT
    mov r8d,286
    mov r9d,60
    call controls_make
    mov [rip+exitButton],rax
    test rax,rax
    jz controls_failed
    mov eax,1
    jmp controls_done
controls_failed:
    xor eax,eax
controls_done:
    finish 40

frame update_pin_control,40
    mov rcx,[rip+pinButton]
    lea rdx,[rip+pinOffText]
    cmp dword ptr [rip+pin],0
    je pin_caption
    lea rdx,[rip+pinOnText]
pin_caption:
    call SetWindowTextA
    mov rcx,[rip+pinButton]
    xor edx,edx
    xor r8d,r8d
    call InvalidateRect
    finish 40

# RCX: DRAWITEMSTRUCT* (Win64 offsets, documented SDK ABI)
# CtlType:0 CtlID:4 itemState:16 hDC:32 rcItem:40..55
frame control_draw,104
    test rcx,rcx
    jz control_unknown
    cmp dword ptr [rcx],4 # ODT_BUTTON
    jne control_unknown
    mov eax,[rcx+4]
    mov [rsp+40],eax
    mov eax,[rcx+16]
    mov [rsp+44],eax
    mov rax,[rcx+32]
    mov [rsp+48],rax
    mov rax,[rcx+40]
    mov [rsp+56],rax
    mov rax,[rcx+48]
    mov [rsp+64],rax
    mov eax,[rsp+40]
    lea r10,[rip+resetText]
    cmp eax,ID_RESET
    je control_label
    lea r10,[rip+exitText]
    cmp eax,ID_EXIT
    je control_label
    cmp eax,ID_PIN
    jne control_unknown
    lea r10,[rip+pinOffText]
    cmp dword ptr [rip+pin],0
    je control_label
    lea r10,[rip+pinOnText]
control_label:
    mov [rsp+72],r10
    mov dword ptr [rsp+80],TEXT
    mov r8,[rip+brushBorder]
    # Pinned uses teal; keyboard focus takes priority on the border.
    cmp dword ptr [rsp+40],ID_PIN
    jne control_focus_border
    cmp dword ptr [rip+pin],0
    je control_focus_border
    mov r8,[rip+brushCPU]
    mov dword ptr [rsp+80],TEAL
control_focus_border:
    test dword ptr [rsp+44],0x10 # ODS_FOCUS
    jz control_border
    mov r8,[rip+brushGPU]
control_border:
    mov rcx,[rsp+48]
    lea rdx,[rsp+56]
    call FillRect
    inc dword ptr [rsp+56]
    inc dword ptr [rsp+60]
    dec dword ptr [rsp+64]
    dec dword ptr [rsp+68]
    mov r8,[rip+brushCard]
    test dword ptr [rsp+44],1 # ODS_SELECTED
    jz control_fill
    mov r8,[rip+brushBorder]
control_fill:
    mov rcx,[rsp+48]
    lea rdx,[rsp+56]
    call FillRect
    mov rcx,[rsp+48]
    mov rdx,[rip+fontSmall]
    call SelectObject
    mov [rsp+88],rax
    mov rcx,[rsp+48]
    mov edx,1
    call SetBkMode
    mov rcx,[rsp+48]
    mov edx,[rsp+80]
    call SetTextColor
    mov rcx,[rsp+48]
    mov rdx,[rsp+72]
    mov r8d,-1
    lea r9,[rsp+56]
    mov dword ptr [rsp+32],0x825 # DT_CENTER|DT_VCENTER|DT_SINGLELINE|DT_NOPREFIX
    call DrawTextA
    mov rcx,[rsp+48]
    mov rdx,[rsp+88]
    test rdx,rdx
    jz control_handled
    cmp rdx,-1
    je control_handled
    call SelectObject
control_handled:
    mov eax,1
    jmp control_done
control_unknown:
    xor eax,eax
control_done:
    finish 104
