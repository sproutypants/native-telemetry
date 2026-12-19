# Configuration is intentionally small: position, dimensions, pin state.
# BEYOND COURSE MATERIAL: use Win32 INI I/O instead of MARS file syscalls.
# Save after each completed move/resize, pin toggle, reset, and normal exit.
.section .rdata,"dr"
iniName: .asciz "NativeTelemetry.ini"
sectionName: .asciz "Window"
keyX: .asciz "X"
keyY: .asciz "Y"
keyW: .asciz "Width"
keyH: .asciz "Height"
keyPin: .asciz "Pinned"
.data
.align 8
cfgX: .long 60
cfgY: .long 60
cfgW: .long DEFAULT_W
cfgH: .long DEFAULT_H
pin: .long 1
pathOK: .long 0
saveWarned: .long 0
iniPath: .zero 1024
windowRect: .zero 16
numBuffer: .zero 32

frame config_load, 56
    xor ecx, ecx
    lea rdx, [rip+iniPath]
    mov r8d, 1024
    call GetModuleFileNameA
    test eax, eax
    jz config_load_done
    cmp eax, 1000
    jae config_load_done
    # COURSE CONCEPT: traverse byte array backwards to find final separator.
    lea rdx, [rip+iniPath]
    mov ecx, eax
find_separator:
    dec ecx
    js config_load_done
    cmp byte ptr [rdx+rcx], 92
    jne find_separator
    inc ecx
    add rdx, rcx
    lea r8, [rip+iniName]
    xor ecx, ecx
copy_filename:
    mov al, [r8+rcx]
    mov [rdx+rcx], al
    inc ecx
    test al, al
    jne copy_filename
    mov dword ptr [rip+pathOK], 1
    lea rdx, [rip+keyX]
    mov r8d, 60
    call read_setting
    mov [rip+cfgX], eax
    lea rdx, [rip+keyY]
    mov r8d, 60
    call read_setting
    mov [rip+cfgY], eax
    lea rdx, [rip+keyW]
    mov r8d, DEFAULT_W
    call read_setting
    cmp eax, MIN_W
    jl default_width
    cmp eax, 3000
    jle width_ok
default_width:
    mov eax, DEFAULT_W
width_ok:
    mov [rip+cfgW], eax
    lea rdx, [rip+keyH]
    mov r8d, DEFAULT_H
    call read_setting
    cmp eax, MIN_H
    jl default_height
    cmp eax, 3000
    jle height_ok
default_height:
    mov eax, DEFAULT_H
height_ok:
    mov [rip+cfgH], eax
    lea rdx, [rip+keyPin]
    mov r8d, 1
    call read_setting
    test eax, eax
    setne al
    movzx eax, al
    mov [rip+pin], eax
    # Avoid overflow from malformed settings and recover off-screen windows.
    mov eax, [rip+cfgX]
    cmp eax, -100000
    jl reset_coords
    cmp eax, 100000
    jg reset_coords
    mov edx, [rip+cfgY]
    cmp edx, -100000
    jl reset_coords
    cmp edx, 100000
    jg reset_coords
    mov [rip+windowRect], eax
    mov [rip+windowRect+4], edx
    # Require the upper left portion, not just any edge, to be visible.
    add eax, 100
    add edx, 50
    mov [rip+windowRect+8], eax
    mov [rip+windowRect+12], edx
    lea rcx, [rip+windowRect]
    xor edx, edx # MONITOR_DEFAULTTONULL
    call MonitorFromRect
    test rax, rax
    jne config_load_done
reset_coords:
    mov dword ptr [rip+cfgX], 60
    mov dword ptr [rip+cfgY], 60
config_load_done:
    finish 56

frame read_setting, 40
    lea rcx, [rip+sectionName]
    lea r9, [rip+iniPath]
    call GetPrivateProfileIntA
    finish 40

frame config_save, 56
    cmp dword ptr [rip+pathOK], 1
    jne save_failed
    mov rcx, [rip+window]
    lea rdx, [rip+windowRect]
    call GetWindowRect
    test eax, eax
    jz save_failed
    lea rcx, [rip+keyX]
    mov edx, [rip+windowRect]
    call write_setting
    test eax, eax
    jz save_failed
    lea rcx, [rip+keyY]
    mov edx, [rip+windowRect+4]
    call write_setting
    test eax, eax
    jz save_failed
    lea rcx, [rip+keyW]
    mov edx, [rip+windowRect+8]
    sub edx, [rip+windowRect]
    call write_setting
    test eax, eax
    jz save_failed
    lea rcx, [rip+keyH]
    mov edx, [rip+windowRect+12]
    sub edx, [rip+windowRect+4]
    call write_setting
    test eax, eax
    jz save_failed
    lea rcx, [rip+keyPin]
    mov edx, [rip+pin]
    call write_setting
    test eax, eax
    jz save_failed
    mov dword ptr [rip+saveWarned], 0
    jmp save_done
save_failed:
    cmp dword ptr [rip+saveWarned], 1
    je save_done
    mov dword ptr [rip+saveWarned], 1
    mov rcx, [rip+window]
    lea rdx, [rip+errorSave]
    lea r8, [rip+errorTitle]
    mov r9d, 48
    call MessageBoxA
save_done:
    finish 56

frame write_setting, 56
    mov [rsp+40], rcx
    mov ecx, edx
    call decimal_string
    mov r8, rax
    mov rdx, [rsp+40]
    lea rcx, [rip+sectionName]
    lea r9, [rip+iniPath]
    call WritePrivateProfileStringA
    finish 56

# COURSE CONCEPT: integer division, remainder, ASCII, byte arrays.
# Input ECX = signed integer; RAX = pointer into a static decimal buffer.
# Leaf procedure, uses volatile registers only. No library formatter.
.text
decimal_string:
    mov eax, ecx
    lea r8, [rip+numBuffer+31]
    mov byte ptr [r8], 0
    mov r9d, ecx
    test eax, eax
    jns decimal_loop
    neg eax # INT_MIN magnitude still fits unsigned 32 bits
 decimal_loop:
    xor edx, edx
    mov ecx, 10
    div ecx
    add dl, 48
    dec r8
    mov [r8], dl
    test eax, eax
    jne decimal_loop
    test r9d, r9d
    jns decimal_done
    dec r8
    mov byte ptr [r8], 45
 decimal_done:
    mov rax, r8
    ret
