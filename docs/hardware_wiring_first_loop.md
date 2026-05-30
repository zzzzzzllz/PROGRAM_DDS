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

For each full-function update, MCU sends ten 6-byte frames:

1. `MODE`
2. `CH1_FTW_LOW24`
3. `CH1_FTW_HIGH8`
4. `AMP = 0x3FFF`
5. `AM_DEPTH`
6. `FM_DEV_SEL`
7. `CH2_FTW_LOW24`
8. `CH2_FTW_HIGH8`
9. `BASEBAND_ENABLE`
10. `COMMIT = 1`

Frame format:

```text
[ADDR][DATA0][DATA1][DATA2][0xFF][0xFF]
```

## Full-Function Register Map

```text
0x01 MODE              0=SINE, 1=AM, 2=FM, 3=ASK, 4=PSK, 5=CH2
0x02 CH1_FTW_LOW24
0x03 CH1_FTW_HIGH8
0x04 AMP               14-bit DAC amplitude, default 0x3FFF
0x05 AM_DEPTH          10..100 percent
0x06 FM_DEV_SEL        0=5kHz, 1=10kHz
0x07 CH2_FTW_LOW24
0x08 CH2_FTW_HIGH8
0x09 BASEBAND_ENABLE   0=hold carrier behavior, 1=10kbps baseband enabled
0x0F COMMIT            write 1 to atomically activate pending values
```

MCU sends all registers on every update and writes `COMMIT` last. FPGA keeps pending values separate from active values, so partial UART updates should not change the waveform.

## Mode Bring-Up Notes

- SINE: verify the existing acceptance list first: 100Hz, 200Hz, 1kHz, 10.1kHz, 100kHz, 1MHz, 1.001MHz, 10MHz.
- AM: verify 1MHz/100%, 5.5MHz/50%, and 10MHz/10%. If timing fails in Quartus, pipeline `dds_modulator`.
- FM: verify 100kHz/10kHz deviation, 1.5MHz/5kHz deviation, and 10MHz/5kHz deviation.
- ASK/PSK: carrier defaults to 100kHz and baseband is generated in FPGA at 10kbps.
- CH2: the logic and register path are present. If only one DAC is wired, `MODE=CH2` routes CH2 to the primary DAC as a single-DAC fallback; true Lissajous output still requires a second physical output path and pin assignment.
