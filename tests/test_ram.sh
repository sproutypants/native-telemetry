#!/bin/sh
# Native memory provider and SMBIOS parser under Win64 ABI host mocks.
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
metrics: .long -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1
numBuffer: .zero 32
ASM
cat src/ram.s >> "$tmp/test.S"
sed -n '/^\.section \.rdata/,/^frame make_font/{ /^frame make_font/d; p; }' src/render.s | sed 's/^\.section \.rdata,"dr"/.section .rodata/' >> "$tmp/test.S"
sed -n '/^frame format_metric,/,/^# Paint into/{ /^# Paint into/d; p; }' src/render.s >> "$tmp/test.S"
sed -n '/^# COURSE CONCEPT: integer division,/,$p' src/config.s >> "$tmp/test.S"
printf '\n.section .note.GNU-stack,"",@progbits\n' >> "$tmp/test.S"
gcc -no-pie -O2 -Wall -Wextra -Werror tests/test_ram.c "$tmp/test.S" -o "$tmp/test"
"$tmp/test"
