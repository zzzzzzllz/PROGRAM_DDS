# DDS Current Working Package

This folder contains the currently useful MCU and FPGA projects for the text-protocol UART link.
Version v1.1 adds true 1 kHz sine modulation for AM/FM and exports the ASK/PSK
baseband sequence on a separate FPGA pin for oscilloscope comparison.

## Folder Layout

```text
dds_current_working/
  mcu/   Current MSPM0G3519 keyboard/OLED project. Sends ASCII DDS lines.
  fpga/  Current Quartus FPGA project. Parses the MCU ASCII DDS lines.
```

## MCU Project

Open in Keil:

```text
D:\Desktop_New\PROGRAM_DDS\dds_current_working\mcu\Project\empty.uvprojx
```

The MCU sends UART text like:

```text
DDS START KEY=A SEQ=11 MODE=CW F=100000 STEP=100 PARAM=0 OUT=1
```

Useful fields for FPGA control:

```text
SEQ    ACK sequence
MODE   CW / AM / FM / ASK / PSK
F      output/carrier frequency in Hz
PARAM  AM depth, FM deviation, ASK/PSK symbol rate
OUT    0 off, 1 on
```

v1.1 modulation behavior:

```text
AM   PARAM is modulation depth in permille: 1000 = 100%, 700 = 70%, 100 = 10%.
     FPGA uses a fixed 1 kHz sine modulating waveform.
FM   PARAM is peak frequency deviation in Hz.
     FPGA uses a fixed 1 kHz sine modulating waveform.
ASK  PARAM is baseband symbol rate in bps.
PSK  PARAM is baseband symbol rate in bps.
```

UART pins:

```text
PA28 / UART0_TX -> FPGA uart_rx
PA31 / UART0_RX <- FPGA uart_tx, optional
115200 8N1
```

## FPGA Project

Open in Quartus II 13.1:

```text
D:\Desktop_New\PROGRAM_DDS\dds_current_working\fpga\dds_mcu_text_fpga.qpf
```

Effective UART parser:

```text
fpga\rtl\uart_rx_text_dds.v
```

The old copied file `fpga\rtl\uart_rx_protocol_v2.v` is not referenced by the QSF and is not part of this project build.

UART pins:

```text
FPGA PIN_T13 / P2-20 = uart_rx
FPGA PIN_R13 / P2-21 = uart_tx
```

ASK/PSK baseband scope output:

```text
FPGA PIN_T14 = baseband_scope
```

Use `baseband_scope` as the second oscilloscope channel when observing ASK/PSK,
with DAC output as the first channel.

ACK format:

```text
E2 seq mode out xor
```

Example:

```text
MCU: DDS START KEY=A SEQ=11 MODE=CW F=100000 STEP=100 PARAM=0 OUT=1
FPGA: E2 0B 00 01 E8
```

## Board Test

1. Build and flash the MCU project.
2. Build and program the FPGA project.
3. Connect common GND.
4. Connect MCU `PA28` to FPGA `P2-20 / PIN_T13`.
5. Connect FPGA `P2-21 / PIN_R13` to USB-TTL RX if ACK monitoring is needed.
6. Press `A` on MCU: FPGA output enables and VOFA should show an `E2` ACK.
7. Press `B` on MCU: FPGA output disables and DAC output stays at midscale.
8. Use `1/2` for frequency up/down, `*` for mode switching, `#/0` for parameter up/down.
   For FM/ASK/PSK, `#/0` uses the selected `3/4/5/6/7` frequency step.
