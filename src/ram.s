# Native Windows RAM telemetry (no WMI, SDK, kernel driver or extra thread).
# COURSE: arrays, byte fields, bit masks, loops, branches, integer arithmetic.
# Beyond course: Win64 ABI, MEMORYSTATUSEX and firmware structure layout.
# Slots 12..15 = sampled used/available/usable GiB and usage %, hundredths.
# Slots 16..17 = configured DDR5 MT/s and nominal MHz (firmware, not live).
.equ RSMB,0x52534d42
.equ MAX_SMBIOS_SIZE,4194304
frame ram_init,56
    mov qword ptr [rip+metrics+64],-1
    call ram_sample
    # Fetch the raw SMBIOS table once through a documented Windows API.
    mov ecx,RSMB
    xor edx,edx
    xor r8d,r8d
    xor r9d,r9d
    call GetSystemFirmwareTable
    cmp eax,8
    jb ram_init_done
    cmp eax,MAX_SMBIOS_SIZE
    ja ram_init_done
    mov [rsp+32],eax
    call GetProcessHeap
    test rax,rax
    jz ram_init_done
    mov [rsp+40],rax
    mov rcx,rax
    xor edx,edx
    mov r8d,[rsp+32]
    call HeapAlloc
    mov [rsp+48],rax
    test rax,rax
    jz ram_init_done
    mov ecx,RSMB
    xor edx,edx
    mov r8,rax
    mov r9d,[rsp+32]
    call GetSystemFirmwareTable
    cmp eax,[rsp+32]
    jne ram_free_table
    mov rcx,[rsp+48]
    mov edx,eax
    call ram_parse_smbios
    test eax,eax
    js ram_free_table
    mov [rip+metrics+64],eax
    imul eax,eax,50 # DDR transfers twice per clock; hundredths MHz
    mov [rip+metrics+68],eax
ram_free_table:
    mov rcx,[rsp+40]
    xor edx,edx
    mov r8,[rsp+48]
    call HeapFree
ram_init_done:
    finish 56

# RCX = raw SMBIOS bytes, EDX = actual byte count. Returns a single
# configured DDR5 rate (MT/s) only if all installed Type 17 modules agree.
# Type 17 Size at 0x0c, Memory Type at 0x12, Configured Speed at 0x20;
# 0xffff uses Extended Configured Speed at 0x58. Empty slots ignored.
# SMBIOS 3.1+ specifies MT/s. Refuse malformed data and unknown rates.
# Leaf routine uses volatile Win64 registers only.
.text
.globl ram_parse_smbios
ram_parse_smbios:
    cmp edx,8
    jb smbios_invalid
    cmp byte ptr [rcx+1],3
    jb smbios_invalid
    ja smbios_version_ok
    cmp byte ptr [rcx+2],1
    jb smbios_invalid
smbios_version_ok:
    mov eax,[rcx+4]
    sub edx,8
    cmp eax,edx
    ja smbios_invalid
    lea r9,[rcx+8]
    lea r8,[r9+rax] # end (one past last byte)
    xor r10d,r10d # common positive speed, zero until installed DIMM found
smbios_next:
    mov rax,r8
    sub rax,r9
    cmp rax,4
    jb smbios_invalid
    movzx edx,byte ptr [r9+1]
    cmp edx,4
    jb smbios_invalid
    cmp rax,rdx
    jb smbios_invalid
    lea r11,[r9+rdx] # string set starts after formatted record
    cmp byte ptr [r9],17
    jne smbios_strings
    cmp edx,0x0e
    jb smbios_invalid
    movzx eax,word ptr [r9+0x0c]
    test eax,eax
    jz smbios_strings # unpopulated slot, not a speed source
    cmp eax,0xffff
    je smbios_invalid
    cmp edx,0x22
    jb smbios_invalid
    cmp byte ptr [r9+0x12],0x22 # DDR5 only, verified SMBIOS type
    jne smbios_invalid
    movzx eax,word ptr [r9+0x20]
    cmp eax,0xffff
    jne smbios_speed
    cmp edx,0x5c
    jb smbios_invalid
    mov eax,[r9+0x58]
smbios_speed:
    test eax,eax
    jz smbios_invalid
    cmp eax,100000
    ja smbios_invalid
    test r10d,r10d
    jz smbios_first
    cmp eax,r10d
    jne smbios_invalid
    jmp smbios_strings
smbios_first:
    mov r10d,eax
smbios_strings:
    # Every record must finish with a terminating double NUL, even type 127.
    lea rax,[r11+1]
    cmp rax,r8
    jae smbios_invalid
    cmp word ptr [r11],0
    je smbios_record_end
    inc r11
    jmp smbios_strings
smbios_record_end:
    cmp byte ptr [r9],127
    je smbios_finished
    lea r9,[r11+2]
    jmp smbios_next
smbios_finished:
    test r10d,r10d
    jz smbios_invalid
    mov eax,r10d
    ret
smbios_invalid:
    mov eax,-1
    ret

# Every GUI timer sample retrieves fresh physical memory data. No invented
# "free" value: available includes reusable standby memory per Windows.
frame ram_sample,136
    mov qword ptr [rip+metrics+48],-1
    mov qword ptr [rip+metrics+56],-1
    lea rcx,[rsp+32]
    mov dword ptr [rcx],64 # MEMORYSTATUSEX size
    call GlobalMemoryStatusEx
    test eax,eax
    jz ram_sample_done
    mov rax,[rsp+40] # ullTotalPhys
    test rax,rax
    jz ram_sample_done
    mov [rsp+96],rax
    mov rcx,[rsp+48] # ullAvailPhys
    cmp rcx,rax
    ja ram_sample_done
    sub rax,rcx # total minus available is used physical memory
    mov [rsp+104],rax
    mov rcx,[rsp+96]
    mov edx,10000 # hundredths of percent
    mul rdx
    div rcx
    mov [rsp+112],eax
    mov rcx,[rsp+104]
    call ram_gib100
    test eax,eax
    js ram_sample_done
    mov [rsp+116],eax
    mov rcx,[rsp+48]
    call ram_gib100
    test eax,eax
    js ram_sample_done
    mov [rsp+120],eax
    mov rcx,[rsp+96]
    call ram_gib100
    test eax,eax
    js ram_sample_done
    mov [rip+metrics+56],eax
    mov eax,[rsp+116]
    mov [rip+metrics+48],eax
    mov eax,[rsp+120]
    mov [rip+metrics+52],eax
    mov eax,[rsp+112]
    mov [rip+metrics+60],eax
ram_sample_done:
    finish 136

# RCX byte count -> floor(bytes * 100 / 2^30), -1 if signed slot overflow.
.text
.globl ram_gib100
ram_gib100:
    mov rax,rcx
    mov edx,100
    mul rdx # 128-bit product prevents overflow
    mov ecx,1073741824
    div rcx
    cmp rax,0x7fffffff
    ja ram_gib_bad
    ret
ram_gib_bad:
    mov eax,-1
    ret
