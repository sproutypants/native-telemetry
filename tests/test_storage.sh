#!/bin/sh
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
.data
.globl metrics
metrics: .zero 116
ASM
sed 's/^\.section \.rdata,"dr"/.section .rodata/' src/storage.s >> "$tmp/test.S"
printf '\n.section .note.GNU-stack,"",@progbits\n' >> "$tmp/test.S"
gcc -no-pie -O2 -Wall -Wextra -Werror tests/test_storage.c "$tmp/test.S" -o "$tmp/test"
"$tmp/test"
