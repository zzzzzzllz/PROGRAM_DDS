# DDS

DDS signal generator project with FPGA logic, MCU firmware, tooling, tests, and bring-up notes.

## Layout

- `fpga/rtl`: Verilog source for the DDS core, UART register control, DAC output, and top-level module.
- `fpga/generated`: generated sine ROM files used by the Quartus project.
- `fpga/ip`: PLL IP files used by the Quartus project.
- `mcu/dds_first_loop`: Keil/MSPM0 firmware project.
- `tools`: Python helpers for DDS math and ROM generation.
- `tests`: Python tests for DDS math and HDL project checks.
- `docs`: wiring, bring-up, design, and implementation notes.

## Main Project Files

- Quartus project: `top_dds.qpf`, `top_dds.qsf`, `top_dds.sdc`
- FPGA top module: `fpga/rtl/top_dds.v`
- MCU Keil project: `mcu/dds_first_loop/Project/empty.uvprojx`

## Notes

The repository intentionally excludes generated build outputs and local IDE state. The MCU tree keeps the TI driverlib, device headers, and CMSIS include files referenced by the Keil project, while excluding unrelated SDK examples and libraries.
