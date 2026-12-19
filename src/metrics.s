# Provider boundary: 27 sampled slots and two static DDR5 config slots. -1 = unavailable, never fabricated zero.
# Temperature, CPU/GPU/PSU power and PSU voltage use hundredths. RPM/percent/CPU and GPU clocks use integers.
# CPU temperature is published by the independent AMD worker.
# GPU values come from NVIDIA NVML. PSU values come from native HID.
# COURSE CONCEPT: Module 14 contiguous arrays and indexed offsets.
.data
.align 4
.globl metrics
metrics: .long -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1
.rept 7
    .long -1
.endr

frame metrics_init, 40
    call cpu_identify
    call cpu_sample
    call emi_sample
    call ram_init
    finish 40

frame metrics_tick, 40
    call amd_copy_sample
    call psu_copy_sample
    call gpu_copy_sample
    call cpu_sample
    call emi_sample
    call ram_sample
    call storage_copy_sample
    call nvme_copy_sample
    finish 40

.include "src/cpu.s"

.include "src/emi.s"

.include "src/amd.s"

.include "src/psu.s"

.include "src/gpu.s"

.include "src/ram.s"

.include "src/storage.s"

.include "src/nvme.s"
