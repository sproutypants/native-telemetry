#!/bin/sh
# Build-only tools: Clang (or local libLLVM-19 fallback) and PE-capable ld.
set -eu
cd "$(dirname "$0")/.."
mkdir -p build bin
assemble() {
    if command -v clang >/dev/null 2>&1; then
        clang --target=x86_64-pc-windows-msvc -c "$1" -o "$2"
    else
        python3 tools/emit_coff.py "$1" "$2"
    fi
}
assemble src/main.s build/main.obj
python3 tools/gen_imports.py build/imports.s
assemble build/imports.s build/imports.obj
"${LD:-ld}" -mi386pep --subsystem windows:6.0 --entry main --image-base 0x140000000 --dynamicbase --nxcompat --stack 1048576,4096 --strip-all -o bin/NativeTelemetry.exe build/main.obj build/imports.obj
