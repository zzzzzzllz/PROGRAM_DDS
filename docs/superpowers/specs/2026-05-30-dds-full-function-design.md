# DDS Full-Function MCU And FPGA Design

## Purpose

Extend the current first-loop DDS project from SINE-only control into a full acceptance-oriented signal generator. The completed system should let the MCU select and configure SINE, AM, FM, ASK, PSK, and second-channel/Lissajous output, then send coherent register updates to the FPGA over UART. The FPGA should implement the matching waveform and modulation paths so the selected mode can be measured on hardware.

The existing SINE loop remains the baseline. Full-function work must preserve the current FTW formula, UART framing, commit behavior, and default 1kHz FPGA output.

## Scope

Included:

- MCU menu/state support for SINE, AM, FM, ASK, PSK, and CH2/Lissajous.
- MCU numeric frequency input, 100Hz stepping, shortcut frequency list, AM depth editing, and FM deviation selection.
- MCU OLED display of mode, frequency, mode-specific parameter, and send state.
- MCU UART command generation for all full-function registers.
- FPGA control registers for mode, CH1 FTW, amplitude, AM depth, FM deviation, CH2 FTW, baseband enable, and commit.
- FPGA waveform paths for SINE, AM, FM, ASK, PSK, and CH2 where hardware output ports are available.
- Tests for protocol encoding, register commit behavior, and mode-specific control behavior.

Out of scope:

- Analog filter or amplifier changes.
- Final second-DAC pin assignment if the hardware wiring is not present in the current Quartus top-level constraints.
- Serial readback from FPGA to MCU.
- Closed-loop calibration of measured analog amplitude.

## Existing Baseline

Current repo state already provides:

- `fpga/rtl/dds_core.v`: 32-bit DDS phase accumulator with 4096-entry 14-bit sine ROM.
- `fpga/rtl/ctrl_regs.v`: SINE-oriented pending/active registers and COMMIT behavior.
- `fpga/rtl/top_dds.v`: PLL, UART frame parser, control registers, DDS, and DAC904 output.
- `mcu/dds_first_loop/User/dds_param.*`: frequency clamp and FTW calculation.
- `mcu/dds_first_loop/User/fpga_uart.*`: hardware-independent UART byte writer and SINE register sequence.
- `mcu/dds_first_loop/User/ui_state.*`: SINE frequency editing state.
- `mcu/dds_first_loop/User/oled_view.*`: placeholder OLED text formatting.
- `mcu/dds_first_loop/User/main.c`: basic loop, UART registration, and placeholder key scan.

The first implementation should extend these files rather than replace the architecture.

## Register Protocol

The UART frame remains six bytes:

```text
[ADDR] [DATA0] [DATA1] [DATA2] [0xFF] [0xFF]
```

Register values are 24-bit little-endian payloads:

```text
DATA0 = value[7:0]
DATA1 = value[15:8]
DATA2 = value[23:16]
```

Registers:

```text
0x01 MODE
0x02 CH1_FTW_LOW24
0x03 CH1_FTW_HIGH8
0x04 AMP
0x05 AM_DEPTH
0x06 FM_DEV_SEL
0x07 CH2_FTW_LOW24
0x08 CH2_FTW_HIGH8
0x09 BASEBAND_ENABLE
0x0F COMMIT
```

Mode values:

```text
0 SINE
1 AM
2 FM
3 ASK
4 PSK
5 CH2
```

The FPGA keeps separate pending and active register banks. Any parameter write updates only pending state. Writing `COMMIT=1` atomically copies all pending state to active state. This prevents output glitches from partial FTW or mode updates.

## FPGA Design

### Control Registers

`ctrl_regs` should expose active outputs for:

- `active_mode`
- `active_ch1_ftw`
- `active_amp`
- `active_am_depth`
- `active_fm_dev_sel`
- `active_ch2_ftw`
- `active_baseband_enable`

Reset defaults:

- mode: SINE
- CH1 FTW: 1kHz at 100MHz DDS clock
- amplitude: full-scale 14-bit
- AM depth: 50%
- FM deviation: 5kHz
- CH2 FTW: 10kHz at 100MHz DDS clock
- baseband enable: enabled

### Waveform Paths

`top_dds` should select the DAC output from a dedicated modulation block, not directly from `dds_core`. The modulation block consumes active registers and produces the primary 14-bit DAC code.

SINE:

- Use CH1 DDS output.
- Apply amplitude scaling if the existing timing budget allows it. If timing fails, keep full-scale output, keep the amplitude register in the protocol, and document amplitude scaling as a deferred FPGA timing task rather than exposing it as an operator control.

AM:

- CH1 DDS is the carrier.
- A fixed 1kHz DDS is the modulation source.
- `AM_DEPTH` is clamped to 10..100 percent.
- Arithmetic should convert unsigned sine samples to signed centered values before multiplication, then convert back to unsigned DAC code.

FM:

- CH1 FTW is the carrier center frequency.
- A fixed 1kHz DDS modulates the instantaneous FTW.
- `FM_DEV_SEL=0` selects 5kHz deviation; `FM_DEV_SEL=1` selects 10kHz deviation.
- The deviation FTW is derived from the same 100MHz DDS clock.

ASK:

- Carrier is fixed at 100kHz unless the MCU sends another CH1 frequency for diagnostics.
- Baseband is a 10kbps bit stream generated in FPGA.
- `bit=1` outputs the carrier; `bit=0` outputs zero or a low-amplitude center code.
- The current baseband bit should be available as an output signal when the top-level hardware port is added.

PSK:

- Carrier is fixed at 100kHz unless the MCU sends another CH1 frequency for diagnostics.
- Baseband is the same 10kbps source as ASK.
- `bit=0` outputs normal carrier phase; `bit=1` outputs inverted signed carrier.

CH2/Lissajous:

- CH2 FTW defaults to 10kHz.
- If a second DAC output exists, route CH2 DDS to it.
- If the current hardware exposes only one DAC output, keep the CH2 registers and DDS path implemented, document the missing top-level output, and keep the primary DAC on CH1 or selected CH2 according to mode.

## MCU Design

### State Model

`ui_state` should track:

- current mode
- CH1 frequency in Hz
- CH2 frequency in Hz
- numeric edit buffer
- selected shortcut index
- AM depth percent
- FM deviation selection
- send state

Frequency inputs are clamped to `100Hz..10MHz`. AM carrier input is clamped to `1MHz..10MHz` when mode is AM. FM carrier input is clamped to `100kHz..10MHz` when mode is FM. ASK and PSK default to 100kHz carrier for acceptance testing.

### UART Sender

`fpga_uart` should expose a full-parameter command helper, for example:

```c
bool fpga_uart_send_config(const dds_config_t *config);
```

The helper sends all active parameters every time, ending with `COMMIT=1`. The UI layer should not know register addresses.

### OLED View

The OLED view should render compact mode-specific status:

```text
MODE: SINE
FREQ: 1000Hz
STEP: 100Hz
SEND: OK
```

For AM:

```text
MODE: AM
FC: 1000000Hz
DEPTH: 50%
SEND: EDIT
```

For FM:

```text
MODE: FM
FC: 1500000Hz
DEV: 5kHz
SEND: OK
```

For ASK/PSK:

```text
MODE: ASK
FC: 100000Hz
BB: 10kbps
SEND: OK
```

For CH2:

```text
MODE: CH2
CH1: 1000Hz
CH2: 10000Hz
SEND: OK
```

The current OLED adapter may remain isolated behind `oled_view.c`; board-specific draw calls can be added after the OLED driver names and pins are confirmed.

### Key Mapping

Keep the first-loop keys and extend them conservatively:

```text
0..9  numeric frequency input
A     send current full configuration
B     clear current edit buffer
C     increment selected value
D     decrement selected value
#     cycle shortcut or mode-specific option
*     cycle mode
```

Mode-specific behavior:

- In SINE/FM/CH2 frequency edit context, `C/D` step frequency by 100Hz.
- In AM, `C/D` adjust AM depth by 10 percent.
- In FM, `#` toggles 5kHz/10kHz deviation.
- In ASK/PSK, `#` toggles baseband enable.
- `*` cycles `SINE -> AM -> FM -> ASK -> PSK -> CH2 -> SINE`.

## Data Flow

1. User edits mode or parameters through keypad events.
2. MCU clamps values according to the current mode.
3. MCU updates the OLED state to `EDIT`.
4. User presses `A`.
5. MCU converts frequencies to FTWs and sends all FPGA registers.
6. MCU sends `COMMIT=1`.
7. FPGA atomically activates the new mode and parameters.
8. FPGA modulation logic selects the corresponding DAC output.
9. MCU marks send state as `OK` or `ERR`.

## Testing Strategy

Python tests should cover:

- FTW known points for CH1, CH2, 1kHz modulation, 5kHz deviation, 10kHz deviation, and 100kHz carrier.
- UART frame encoding for all full-function registers.
- Expected register sequence for each mode.

RTL tests should cover:

- `ctrl_regs` reset defaults.
- Pending register writes do not alter active outputs before COMMIT.
- COMMIT activates all full-function registers together.
- ASK/PSK baseband generator produces a 10kbps bit cadence from the 100MHz clock.
- Mode selection routes the expected waveform path.

MCU host-side or static tests should cover:

- Mode cycling.
- Frequency clamps by mode.
- AM depth bounds and 10 percent stepping.
- FM deviation toggle.
- UART send sequence produced from a UI configuration.

Manual hardware verification should cover:

- SINE at 100Hz, 200Hz, 1kHz, 10.1kHz, 100kHz, 1MHz, 1.001MHz, and 10MHz.
- AM at 1MHz/100%, 5.5MHz/50%, and 10MHz/10%.
- FM at 100kHz/10kHz deviation, 1.5MHz/5kHz deviation, and 10MHz/5kHz deviation.
- ASK/PSK 100kHz carrier with 10kbps baseband.
- CH2 10kHz output or documented single-DAC fallback.

## Implementation Order

1. Add full-function Python golden-model tests and constants.
2. Extend FPGA `ctrl_regs` and its tests.
3. Add FPGA baseband generator and modulation block.
4. Wire modulation block into `top_dds`.
5. Extend MCU data types and UART full-config sender.
6. Extend MCU UI state transitions.
7. Extend OLED rendering.
8. Update `main.c` key handling.
9. Update wiring/build notes with new registers and hardware caveats.
10. Run automated tests and perform source-level checks for Keil/Quartus project references.

## Risks

- AM and FM arithmetic may add timing pressure at 100MHz. Multiplication should be pipelined if timing fails.
- 10MHz sine output has only ten 100MHz samples per cycle, so analog filtering strongly affects waveform quality.
- CH2 output depends on actual hardware ports and pin constraints.
- The current MCU keypad and OLED functions are placeholders; board-specific pin/driver confirmation may be required before firmware can be validated on hardware.
- Existing Keil project files may need manual source group updates if the IDE does not auto-include new C files.

## Acceptance Criteria

- Existing SINE flow still works.
- MCU can display and send every supported mode.
- UART sequences end with COMMIT and match the register map.
- FPGA register state updates only on COMMIT.
- FPGA produces measurable SINE, AM, FM, ASK, and PSK behavior on the primary DAC.
- CH2/Lissajous logic is implemented, with either a second output path or a documented single-DAC fallback.
- Automated tests cover the protocol and control behavior added by this feature.
