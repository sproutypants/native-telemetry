#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/amd.S" <<'ASM'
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
metrics: .long -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1
numBuffer: .zero 32
.globl amdCPU,amdFree,amdPMTable,amdTemperature,amdClock,amdPendingClock,amdSequence,amdStatus,amdStamp,amdEvent
ASM
sed -e '/^[[:space:]]*\.seh_/d' -e 's/^\.section \.rdata,"dr"/.section .rodata/' src/amd.s >> "$tmp/amd.S"
sed -n '/^\.section \.rdata/,/^frame make_font/{ /^frame make_font/d; p; }' src/render.s | sed 's/^\.section \.rdata,"dr"/.section .rodata/' >> "$tmp/amd.S"
sed -n '/^frame format_metric,/,/^# Paint into/{ /^# Paint into/d; p; }' src/render.s >> "$tmp/amd.S"
sed -n '/^# COURSE CONCEPT: integer division,/,$p' src/config.s >> "$tmp/amd.S"
printf '\n.section .note.GNU-stack,"",@progbits\n' >> "$tmp/amd.S"
gcc -no-pie -O2 -Wall -Wextra -Werror tests/test_amd.c "$tmp/amd.S" -o "$tmp/test"
"$tmp/test"
