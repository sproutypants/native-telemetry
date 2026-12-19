#!/bin/sh
# Host-side test of the exact Win64 Assembly, without a Windows desktop.
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/test.S" <<'ASM'
.intel_syntax noprefix
.macro frame name,size
.text
.globl \name
\name:
sub rsp, \size
.endm
.macro finish size
add rsp, \size
ret
.endm
ASM
sed -n '/^\.equ WM_DESTROY,/,/^\.section/{ /^\.section/d; p; }' src/main.s >> "$tmp/test.S"
cat >> "$tmp/test.S" <<'ASM'
.data
.globl metrics
metrics:
.rept 29
.long -1
.endr
.globl storageDisplay
storageDisplay: .long -1,-1,-1,-1,-1,-1,-1,-1,0,0
.zero 128
.globl nvmeDisplay
nvmeDisplay: .long -1,0
.zero 288
numBuffer: .zero 32
.globl clientRect
window: .quad 1
cpuName: .quad cpuBrand
cpuBrand: .asciz "AMD Ryzen 9 9950X3D2 16-Core Processor"
amdStatus: .long 2
psuStatus: .long 1
gpuStatus: .long 1
gpuModelLabel: .ascii "GPU / "
.globl gpuModelText
gpuModelText: .asciz "NVIDIA GeForce RTX 5080"
.zero 73
instance: .quad 1
.globl pin
pin: .long 1
amdStatusText: .quad tempStatus,tempStatus,tempStatus,tempStatus,tempStatus,tempStatus,tempStatus
psuStatusText: .quad tempStatus,tempStatus,tempStatus,tempStatus,tempStatus,tempStatus,tempStatus
gpuStatusText: .quad tempStatus,tempStatus,tempStatus,tempStatus,tempStatus,tempStatus,tempStatus
tempStatus: .asciz "CPU temp: run as administrator"
ASM
sed -n '/^\.section \.rdata/,/^# Paint into/{ /^# Paint into/d; p; }' src/render.s | sed 's/^\.section \.rdata,"dr"/.section .rodata/' >> "$tmp/test.S"
sed -n '/^# COURSE CONCEPT: integer division,/,$p' src/config.s >> "$tmp/test.S"
cat src/history.s >> "$tmp/test.S"
sed -e 's/^\.section \.rdata,"dr"/.section .rodata/' -e '/^\.include "src\/storage_dashboard.s"/d' src/dashboard.s >> "$tmp/test.S"
sed -e 's/^\.section \.rdata,"dr"/.section .rodata/' -e '/^\.include "src\/nvme_dashboard.s"/d' src/storage_dashboard.s >> "$tmp/test.S"
sed 's/^\.section \.rdata,"dr"/.section .rodata/' src/nvme_dashboard.s >> "$tmp/test.S"
sed 's/^\.section \.rdata,"dr"/.section .rodata/' src/controls.s >> "$tmp/test.S"
printf '\n.section .note.GNU-stack,"",@progbits\n' >> "$tmp/test.S"
gcc -no-pie -O2 -Wall -Wextra -Werror tests/test_dashboard.c "$tmp/test.S" -o "$tmp/test"
"$tmp/test" "$@"
