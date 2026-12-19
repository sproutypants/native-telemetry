#!/bin/sh
# On Linux x86-64: test actual provider code, translating only PE-specific
# section and unwind declarations into ELF equivalents. No Windows GUI test.
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/cpu.S" <<'ASM'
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
.data
.globl metrics
metrics: .long -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1
.globl cpuName
ASM
sed -e '/^[[:space:]]*\.seh_/d' -e 's/^\.section \.rdata,"dr"/.section .rodata/' src/cpu.s >> "$tmp/cpu.S"
printf '\n.section .note.GNU-stack,"",@progbits\n' >> "$tmp/cpu.S"
gcc -O2 -Wall -Wextra tests/test_cpu.c "$tmp/cpu.S" -o "$tmp/test_cpu"
"$tmp/test_cpu"
