from pathlib import Path
import sys
lines=['.intel_syntax noprefix']
for f in sorted(Path('imports').glob('*.def')):
    row=f.read_text().splitlines()
    dll=row[0].split()[1]
    k=f.stem
    names=[x.strip() for x in row[2:] if x.strip()]
    lines+=['.section .idata$2,"dr"',f'.rva {k}_ilt', '.long 0,0',f'.rva {k}_name',f'.rva {k}_iat']
    lines+=['.section .idata$4,"dr"', '.p2align 3', f'{k}_ilt:']
    for n in names: lines +=[f'.rva hint_{n}', '.long 0']
    lines+=['.quad 0','.section .idata$5,"dw"', '.p2align 3', f'{k}_iat:']
    for n in names: lines +=[f'.globl __imp_{n}',f'__imp_{n}:',f'.rva hint_{n}', '.long 0']
    lines+=['.quad 0','.section .idata$6,"dr"']
    for n in names: lines +=['.p2align 1',f'hint_{n}:','.short 0',f'.asciz "{n}"']
    lines+=['.section .idata$7,"dr"',f'{k}_name:',f'.asciz "{dll}"','.text']
    for n in names: lines +=[f'.globl {n}',f'{n}:',f'jmp qword ptr [rip+__imp_{n}]']
lines+=['.section .idata$3,"dr"', '.zero 20']
Path(sys.argv[1]).write_text('\n'.join(lines)+'\n')
