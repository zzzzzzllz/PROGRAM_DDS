# DDS First Loop Wiring And Bring-Up

## MCU To FPGA UART

Default wiring assumption:

- MSPM0G3519 UART TX -> FPGA `uart_rx`
- MSPM0G3519 UART RX <- FPGA reserved readback, not used in the first loop
- MCU GND -> FPGA GND

UART settings:

- 115200 baud
- 8 data bits
- no parity
- 1 stop bit
- LSB-first bytes

Current firmware note:

- `mcu/dds_first_loop/User/fpga_uart.c` is hardware independent and sends bytes through a registered writer callback.
- `mcu/dds_first_loop/User/main.c` registers the writer only when `FPGA_UART_INST` is defined.
- After enabling the selected UART in SysConfig, define `FPGA_UART_INST` as the generated instance macro, for example `UART_1_INST` if SysConfig creates that name.
- Do not define `FPGA_UART_INST` until the generated `ti_msp_dl_config.h` contains the matching UART instance and pins.

## FPGA To DAC904

Connect:

- FPGA `dac_data[13:0]` -> DAC904 parallel data inputs
- FPGA `dac_clk` -> DAC904 clock/update input according to the actual DAC904 module schematic
- FPGA GND -> DAC module GND

The final FPGA pin assignment must follow the actual DAC904 board wiring.

## FPGA Build Notes

- Top module: `top_dds`
- Input board clock: 50MHz
- DDS system clock target: 100MHz
- Generate a Quartus PLL IP named `pll_50_to_100_ip` for 50MHz input to 100MHz output, and add its generated files/QIP to the Quartus project before hardware frequency testing.
- Add `fpga/generated/sine_rom_4096x14.v` to the Quartus project, or replace it with a Quartus ROM initialized from `fpga/generated/sine_4096x14.mif`.

## MCU Build Notes

Add these files to the Keil User group if they are not already listed:

- `dds_param.c`
- `fpga_uart.c`
- `ui_state.c`
- `oled_view.c`

Board-specific work still required:

- Enable the selected UART TX pin in SysConfig.
- Define `FPGA_UART_INST` after confirming the generated UART instance name.
- Replace `key_scan_once()` in `main.c` with the actual keypad scan.
- Replace the placeholder body in `oled_view.c` with the actual OLED clear/draw/update calls.

## Bring-Up Order

1. Program FPGA alone.
2. Confirm default 1kHz output at DAC/analog output.
3. Power MCU and verify the application starts.
4. Probe MCU TX while sending a 1kHz command.
5. Connect MCU TX to FPGA RX.
6. Send each acceptance frequency and record measured output.
7. If a command does not change the FPGA output, first check UART frame bytes, then FPGA `uart_rx`, then `COMMIT` register handling.

## Acceptance Frequency List

- 100Hz
- 200Hz
- 1kHz
- 10.1kHz
- 100kHz
- 1MHz
- 1.001MHz
- 10MHz

## Expected UART Register Sequence

For each sine update, MCU sends five 6-byte frames:

1. `MODE = SINE`
2. `FTW_LOW24`
3. `FTW_HIGH8`
4. `AMP = 0x3FFF`
5. `COMMIT = 1`

Frame format:

```text
[ADDR][DATA0][DATA1][DATA2][0xFF][0xFF]
```
