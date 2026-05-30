# DDS Signal Generator First-Loop Software Design

## Purpose

Build the first software loop for the DDS signal generator so the project can reach the basic acceptance path before adding AM, FM, ASK, PSK, and second-channel features.

The first loop means:

- keypad input on the MSPM0G3519 board
- OLED display of the current target frequency and send state
- UART command transfer from MCU to FPGA
- FPGA DDS sine generation
- 14-bit parallel DAC904 output
- oscilloscope-verifiable sine output at required acceptance frequencies

## Confirmed Hardware Baseline

- FPGA: Altera Cyclone IV `EP4CE6F17C8`
- FPGA board clock: `50MHz`
- FPGA DDS clock: PLL-generated `100MHz`
- MCU: `MSPM0G3519` EVM board
- MCU-FPGA link: UART, default `UART1`
- MCU UART pins: `PB4=TX1`, `PB5=RX1`
- OLED: board-mounted SPI-like OLED using `OLED_CLK`, `OLED_MOSI`, `OLED_DC`, `OLED_CS`, `OLED_RES`
- Keypad: board-mounted matrix keypad
- DAC: default `DAC904`
- DAC interface: 14-bit parallel output from FPGA

## First-Version Scope

Included:

- SINE mode only
- frequency input in Hz
- 100Hz step adjustment
- acceptance shortcut frequency list
- OLED status screen
- UART register write protocol
- FPGA control registers
- FPGA DDS sine core
- default FPGA 1kHz output when UART is not connected
- DAC904 parallel data output

Reserved but not implemented in the first version:

- AM
- FM
- ASK
- PSK
- second-channel 10kHz Lissajous output
- serial readback from FPGA to MCU

This scope is intentionally narrow. The acceptance table gives most of the basic software points to stable sine generation, frequency control, and frequency accuracy. Modulation features add multipliers, signed arithmetic, and timing risk, so they should come after the sine loop is verified on hardware.

## System Architecture

```text
Matrix keypad -> MSPM0G3519 -> UART -> EP4CE6F17C8 -> DAC904 -> analog chain
                    |
                  OLED
```

Responsibilities:

- MCU owns user interaction, parameter editing, display, and command transmission.
- FPGA owns high-speed waveform generation, command register handling, DDS phase accumulation, ROM lookup, and DAC timing.
- DAC and analog chain are treated as external hardware blocks. Software must avoid clipping and provide stable full-scale digital codes, but final load amplitude depends on the analog design.

## FPGA Design

First-version FPGA module tree:

```text
top_dds
├─ pll_50_to_100
├─ uart_rx_frame
├─ ctrl_regs
├─ dds_core
│  ├─ phase_accumulator
│  └─ sine_rom_4096x14
└─ dac904_parallel_out
```

### `pll_50_to_100`

Converts the external `50MHz` board clock to a `100MHz` DDS clock. The design should expose reset/lock handling so DDS and UART-side parameter commits do not start before the PLL is stable.

### `uart_rx_frame`

Receives MCU UART bytes and emits decoded register writes. It should reject incomplete frames and only assert a register-write pulse after a complete frame is received.

### `ctrl_regs`

Holds pending and active configuration:

- mode
- low 24 bits of FTW
- high 8 bits of FTW
- amplitude setting
- commit pulse

The active DDS configuration changes only on `COMMIT`, so partial FTW writes do not cause output jumps.

### `dds_core`

Uses a 32-bit phase accumulator and a 4096-entry sine ROM.

Frequency formula:

```text
FTW = round(f_out * 2^32 / 100_000_000)
f_out = FTW * 100_000_000 / 2^32
```

The ROM address is `phase_acc[31:20]`.

The 32-bit phase width gives about `0.023Hz` frequency resolution at `100MHz`, which is comfortably below the required 100Hz step and supports the `<0.01%` relative-frequency target.

### `sine_rom_4096x14`

Stores unsigned 14-bit sine samples for the DAC904. The midpoint is approximately `8192`. The generated table should avoid overflowing the 14-bit maximum code.

### `dac904_parallel_out`

Drives 14-bit parallel DAC data. Clock/update/control outputs should be left explicit in the top-level port list so they can be matched to the final DAC904 wiring.

### FPGA Default Behavior

On reset, before any valid UART command arrives, FPGA outputs a 1kHz sine wave. This gives a hardware-only bring-up path for the DAC and analog chain.

## MCU Design

First-version MCU module tree:

```text
main
├─ board_init
├─ key_scan
├─ ui_state
├─ oled_view
├─ dds_param
└─ fpga_uart
```

### `board_init`

Initializes:

- system clock
- GPIO
- UART1 on `PB4/PB5`
- OLED interface
- keypad GPIO

### `key_scan`

Scans the board keypad and emits debounced key events. The rest of the application should consume events, not raw GPIO states.

### `ui_state`

Tracks:

- current mode, fixed to `SINE` in the first version
- current frequency in Hz
- edit buffer for numeric input
- selected shortcut frequency index
- last send state

### `oled_view`

Displays a compact acceptance-oriented screen:

```text
MODE: SINE
FREQ: <value> Hz
STEP: 100 Hz
SEND: IDLE / OK / ERR
```

### `dds_param`

Converts a requested frequency in Hz to the 32-bit FTW used by the FPGA:

```text
ftw = round(freq_hz * 4294967296 / 100000000)
```

The MCU should clamp input to the accepted sine range:

```text
100Hz <= freq_hz <= 10_000_000Hz
```

### `fpga_uart`

Encodes and sends register writes over UART1. It exposes a higher-level helper such as `fpga_set_sine_frequency(freq_hz)` so UI code does not know register details.

## First-Version Key Mapping

- Numeric keys: enter frequency in Hz
- `A`: send current frequency to FPGA
- `B`: clear current numeric input
- `C`: increase frequency by 100Hz
- `D`: decrease frequency by 100Hz
- `#`: cycle acceptance shortcut frequencies
- `*`: return to 1kHz

Shortcut list:

```text
100Hz
200Hz
1kHz
10.1kHz
100kHz
1MHz
1.001MHz
10MHz
```

## UART Protocol

UART default settings:

```text
115200 baud, 8 data bits, no parity, 1 stop bit
```

One frame is 6 bytes:

```text
[ADDR] [DATA0] [DATA1] [DATA2] [0xFF] [0xFF]
```

The parser treats the frame as fixed length. The final two `0xFF` bytes are guard bytes used to reject malformed frames; they are not a variable-length stream delimiter.

Field meaning:

```text
ADDR   = register address
DATA0  = value[7:0]
DATA1  = value[15:8]
DATA2  = value[23:16]
```

Registers:

```text
0x01 MODE
0x02 FTW_LOW24
0x03 FTW_HIGH8
0x04 AMP
0x0F COMMIT
```

Send sequence:

```text
write MODE=SINE
write FTW_LOW24
write FTW_HIGH8
write AMP
write COMMIT=1
```

`FTW_HIGH8` uses only the low 8 bits of the 24-bit frame value. Unused high bits are ignored by FPGA.

## Data Flow

1. User enters or selects a frequency on the keypad.
2. MCU clamps the value to `100Hz..10MHz`.
3. MCU calculates FTW for a 100MHz DDS clock.
4. MCU updates the OLED screen.
5. User presses `A` to send.
6. MCU sends the UART register write sequence.
7. FPGA receives pending register writes.
8. FPGA updates the active DDS configuration on `COMMIT`.
9. DDS phase accumulator produces ROM addresses.
10. ROM output drives DAC904 parallel data.
11. Oscilloscope measures the analog output.

## Bring-Up And Verification Plan

### FPGA Standalone

1. Program FPGA with default 1kHz sine output.
2. Verify PLL lock.
3. Verify DAC904 digital data pins toggle.
4. Verify analog output exists before connecting MCU.

### MCU Standalone

1. Verify keypad events.
2. Verify OLED updates.
3. Verify FTW calculation for known frequencies.
4. Verify UART frame bytes with a USB serial adapter or logic analyzer.

### Integrated

1. Connect MCU UART TX/RX/GND to FPGA UART RX/TX/GND.
2. Send 1kHz and confirm output stays at 1kHz.
3. Cycle shortcut frequencies.
4. Measure acceptance frequencies:
   - range: 100Hz, 100kHz, 10MHz
   - step/control: 200Hz, 10.1kHz, 1.001MHz
   - error/load points: 1kHz, 1MHz, 10MHz
5. Record measured frequency, relative error, and load Vopp.

## Error Handling

FPGA:

- ignore malformed UART frames
- keep the last active DDS configuration if a frame is incomplete
- update active FTW only on `COMMIT`
- fall back to reset default 1kHz after reset

MCU:

- clamp frequency outside the valid range
- keep OLED state explicit when a value is edited but not sent
- use a send-status field so the operator knows whether the current displayed value has been transmitted

## Main Risks

- A 10MHz sine at 100MHz DDS clock has only 10 samples per cycle. Analog filtering and layout quality will strongly affect waveform quality.
- DAC904 wiring must be confirmed before final top-level FPGA pin assignment.
- UART protocol must be checked on a logic analyzer before assuming FPGA parsing is wrong.
- The analog load amplitude requirement depends on DAC, filter, and amplifier hardware. The first software version can only ensure stable full-scale digital output and optional amplitude control.
- AM/FM/ASK/PSK should not be added until the sine loop passes basic frequency checks.

## Acceptance Criteria For First Version

- FPGA outputs 1kHz sine by default without MCU.
- MCU displays SINE mode and current target frequency.
- Keypad can enter and adjust frequency.
- MCU sends UART register frames for frequency updates.
- FPGA updates DDS output only after `COMMIT`.
- Shortcut frequencies can be selected and sent.
- Output frequency can be measured at the main acceptance points.
- Code structure leaves explicit extension points for AM, FM, ASK, PSK, and second channel.
