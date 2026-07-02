# dds_mcu_text_fpga

This FPGA project accepts the current MCU ASCII UART line:

```text
DDS START KEY=A SEQ=11 MODE=CW F=100000 STEP=100 PARAM=0 OUT=1
```

It parses `SEQ`, `MODE`, `F`, `PARAM`, and `OUT`, then updates the existing DDS control path after the line feed byte `0x0A`.

## UART

```text
baud rate : 115200
data bits : 8
parity    : none
stop bits : 1
flow ctrl : none
logic     : 3.3 V TTL
```

## Wiring

```text
MCU PA28 / UART0_TX -> FPGA P2-20 / PIN_T13 / uart_rx
FPGA P2-21 / PIN_R13 / uart_tx -> USB-TTL RX for ACK monitor
GND common
```

## ACK

The ACK format is unchanged:

```text
E2 seq mode out xor
```

For the example above, expected ACK is:

```text
E2 0B 00 01 E8
```

## Build

Open `dds_mcu_text_fpga.qpf` in Quartus II 13.1, compile, then program the FPGA with the generated `.sof`.
