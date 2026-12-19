# Native Telemetry v0.10 | Native Windows x64 Assembly
.intel_syntax noprefix
# ARCHITECTURE DIFFERENCE: RCX, RDX, R8 and R9 carry integer arguments;
# RAX returns integer results, rather than MIPS $a0-$a3 and $v0.
# BEYOND COURSE MATERIAL: Win64 ABI requires 32 bytes of shadow space,
# 16-byte stack alignment before CALL, and unwind metadata. MIPS has
# its own argument and saved-register conventions (CSCI 39 Module 7/14).
# These macros only describe a stack frame; no application logic is hidden.
.macro frame name, size
.text
.globl \name
.seh_proc \name
\name:
    sub rsp, \size
    .seh_stackalloc \size
    .seh_endprologue
.endm
.macro finish size
    add rsp, \size
    ret
    .seh_endproc
.endm

.equ WM_DESTROY, 2
.equ WM_PAINT, 15
.equ WM_CLOSE, 16
.equ WM_ERASEBKGND, 20
.equ WM_GETMINMAXINFO, 36
.equ WM_DRAWITEM, 43
.equ WM_COMMAND, 273
.equ WM_TIMER, 275
.equ WM_EXITSIZEMOVE, 562
.equ ID_PIN, 100
.equ ID_EXIT, 101
.equ ID_RESET, 102
.equ BG, 0x160f0b
.equ TEXT, 0xf4eee8
.equ MUTED, 0xaf9c8b
.equ TEAL, 0xc1e546
.equ BLUE, 0xffa87b
.equ GOLD, 0x5eb5f0
.equ VIOLET, 0xf7a6cb
.equ CARD, 0x261b13
.equ BORDER, 0x463426
.equ PLOT, 0x1c130c
.equ MIN_W, 880
.equ MIN_H, 1332
.equ DEFAULT_W, 960
.equ DEFAULT_H, 1342

.section .rdata,"dr"
className: .asciz "NativeTelemetryWindow"
windowTitle: .asciz "Native Telemetry v0.10 | Hardware telemetry"
errorTitle: .asciz "Native Telemetry"
errorStartup: .asciz "Could not initialize the window or timer."
errorSave: .asciz "Could not save NativeTelemetry.ini beside the executable. Move it to a writable folder."
.data
.align 8
instance: .quad 0
window: .quad 0
# WNDCLASSEXA, 80 bytes on Win64. Static data, as in CSCI 39 Module 7.
windowClass: .zero 80
msg: .zero 48

# OS entry point. No C runtime or managed runtime.
frame main, 136
    xor ecx, ecx
    call GetModuleHandleA
    mov [rip+instance], rax
    call config_load
    call metrics_init
    # Native window class: structure offsets come from the Windows SDK.
    lea r10, [rip+windowClass]
    mov dword ptr [r10], 80
    mov dword ptr [r10+4], 3 # redraw on size changes
    lea rax, [rip+WindowProc]
    mov [r10+8], rax
    mov rax, [rip+instance]
    mov [r10+24], rax
    lea rax, [rip+className]
    mov [r10+64], rax
    xor ecx, ecx
    mov edx, 32512 # IDC_ARROW
    call LoadCursorA
    mov [rip+windowClass+40], rax
    lea rcx, [rip+windowClass]
    call RegisterClassExA
    test ax, ax
    jz startup_fail
    call ui_init
    test eax,eax
    jz startup_fail
    xor ecx, ecx
    cmp dword ptr [rip+pin], 0
    je create_window
    mov ecx, 8 # WS_EX_TOPMOST
create_window:
    lea rdx, [rip+className]
    lea r8, [rip+windowTitle]
    mov r9d, 0x02cf0000 # WS_CLIPCHILDREN # overlapped window, no maximize/minimize below
    and r9d, 0xfffcffff
    mov eax, [rip+cfgX]
    mov [rsp+32], eax
    mov eax, [rip+cfgY]
    mov [rsp+40], eax
    mov eax, [rip+cfgW]
    mov [rsp+48], eax
    mov eax, [rip+cfgH]
    mov [rsp+56], eax
    mov qword ptr [rsp+64], 0
    mov qword ptr [rsp+72], 0 # no system menu strip
    mov rax, [rip+instance]
    mov [rsp+80], rax
    mov qword ptr [rsp+88], 0
    call CreateWindowExA
    test rax, rax
    jz startup_fail
    mov [rip+window], rax
    call controls_create
    test eax,eax
    jz startup_fail
    call dark_caption
    mov rcx, [rip+window]
    mov edx, 5
    call ShowWindow
    call amd_start
    call psu_start
    call gpu_start
    call storage_start
    mov rcx, [rip+window]
    mov edx, 1
    mov r8d, 1000
    xor r9d, r9d
    call SetTimer
    test rax, rax
    jz startup_fail
    # COURSE CONCEPT: loop + conditional branch (same control flow as MIPS).
message_loop:
    lea rcx, [rip+msg]
    xor edx, edx
    xor r8d, r8d
    xor r9d, r9d
    call GetMessageA
    cmp eax, 0
    jle message_done
    mov rcx,[rip+window]
    lea rdx,[rip+msg]
    call IsDialogMessageA # Tab, Shift+Tab, Space on real buttons
    test eax,eax
    jnz message_loop
    lea rcx, [rip+msg]
    call TranslateMessage
    lea rcx, [rip+msg]
    call DispatchMessageA
    jmp message_loop
message_done:
    setl al
    movzx eax, al
    mov [rsp+104], eax
    call storage_stop
    call gpu_stop
    call psu_stop
    call amd_stop
    call emi_close
    call cleanup_gdi
    mov ecx, [rsp+104]
    call ExitProcess
startup_fail:
    xor ecx, ecx
    lea rdx, [rip+errorStartup]
    lea r8, [rip+errorTitle]
    mov r9d, 16
    call MessageBoxA
    call storage_stop
    call gpu_stop
    call psu_stop
    call amd_stop
    call emi_close
    call cleanup_gdi
    mov ecx, 1
    call ExitProcess
    finish 136

# BEYOND COURSE MATERIAL: Windows sends messages to a callback. The OS
# owns the outer event loop; unlike MARS syscall I/O, it calls our code.
frame WindowProc, 72
    mov [rsp+40], rcx
    mov [rsp+48], rdx
    mov [rsp+56], r8
    mov [rsp+64], r9
    cmp edx, WM_GETMINMAXINFO
    je minmax
    cmp edx, WM_ERASEBKGND
    je erased
    cmp edx, WM_PAINT
    je paint
    cmp edx, WM_TIMER
    je tick
    cmp edx, WM_DRAWITEM
    je draw_control
    cmp edx, WM_COMMAND
    je command
    cmp edx, WM_EXITSIZEMOVE
    je save
    cmp edx, WM_CLOSE
    je close_window
    cmp edx, WM_DESTROY
    je destroy
    call DefWindowProcA
    jmp proc_done
minmax:
    mov dword ptr [r9+24], MIN_W
    mov dword ptr [r9+28], MIN_H
    jmp handled
erased:
    mov eax, 1
    jmp proc_done
paint:
    call render_window
    jmp handled
tick:
    cmp r8, 1
    jne handled
    call metrics_tick
    call history_record
    mov rcx, [rsp+40]
    xor edx, edx
    xor r8d, r8d
    call InvalidateRect
    jmp handled
draw_control:
    mov rcx,r9
    call control_draw
    jmp proc_done
command:
    # BN_CLICKED only; ignore other button notifications.
    mov eax,r8d
    shr eax,16
    test eax,eax
    jne handled
    movzx eax, r8w
    cmp eax, ID_PIN
    je toggle_pin
    cmp eax, ID_EXIT
    je close_window
    cmp eax, ID_RESET
    je reset_position
    jmp default_message
toggle_pin:
    xor dword ptr [rip+pin], 1
    mov rcx, [rsp+40]
    mov rdx, -2 # HWND_NOTOPMOST
    cmp dword ptr [rip+pin], 0
    je apply_pin
    mov rdx, -1 # HWND_TOPMOST
apply_pin:
    xor r8d, r8d
    xor r9d, r9d
    mov qword ptr [rsp+32], 0
    # 6th/7th args overlap our local slots, so use separate helper.
    call set_pin_position
    call update_pin_control
    jmp save
reset_position:
    call reset_window_position
    jmp save
save:
    call config_save
    jmp handled
close_window:
    call config_save
    mov rcx, [rsp+40]
    call DestroyWindow
    jmp handled
destroy:
    mov rcx, [rsp+40]
    mov edx, 1
    call KillTimer
    xor ecx, ecx
    call PostQuitMessage
    jmp handled
default_message:
    mov rcx, [rsp+40]
    mov rdx, [rsp+48]
    mov r8, [rsp+56]
    mov r9, [rsp+64]
    call DefWindowProcA
    jmp proc_done
handled:
    xor eax, eax
proc_done:
    finish 72

frame set_pin_position, 56
    xor r8d, r8d
    xor r9d, r9d
    mov qword ptr [rsp+32], 0
    mov qword ptr [rsp+40], 0
    mov qword ptr [rsp+48], 0x13 # NOSIZE | NOMOVE | NOACTIVATE
    call SetWindowPos
    finish 56

frame reset_window_position, 56
    mov rcx, [rip+window]
    xor edx, edx
    mov r8d, 60
    mov r9d, 60
    mov qword ptr [rsp+32], DEFAULT_W
    mov qword ptr [rsp+40], DEFAULT_H
    mov qword ptr [rsp+48], 0x14 # NOZORDER | NOACTIVATE
    call SetWindowPos
    finish 56

.include "src/config.s"
.include "src/metrics.s"
.include "src/history.s"
.include "src/render.s"

.include "src/controls.s"
