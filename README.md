# Native Telemetry

A lightweight Windows hardware monitoring dashboard written in x64 Assembly.

Displays live CPU, GPU, PSU, RAM and storage telemetry with rolling graphs and session peaks. It uses native Windows APIs and existing vendor drivers where needed.

## Build

Install LLVM with `clang` and `lld-link` on PATH. Run `build.cmd`, then launch `bin\NativeTelemetry.exe`.

## Compatibility

Windows x64. AMD CPU temperature and clock require the supported Ryzen Master SDK and administrator privileges. NVIDIA metrics require NVML. PSU telemetry currently targets the Corsair HX1500i.

Storage uses Windows PDH aggregate physical disk counters and fixed logical volume capacity. NVMe SMART health uses native read-only storage queries every five storage samples (device compatibility and privileges vary).

Unsupported readings display N/A.
