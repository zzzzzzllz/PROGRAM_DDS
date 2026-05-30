# DDS Full Function Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Extend the DDS project from SINE-only control to MCU-selectable SINE, AM, FM, ASK, PSK, and CH2/Lissajous-capable FPGA behavior.

**Architecture:** Keep the existing UART register and COMMIT architecture. Add shared protocol constants in Python and C, extend FPGA control registers, add a small modulation block and baseband generator, then extend MCU state/UI/UART to send complete configurations. The current SINE first loop remains the regression baseline.

**Tech Stack:** Verilog-2001 RTL, Python 3.12 `unittest`, C firmware for MSPM0G3519/Keil, TI MSPM0 driverlib.

---

## File Map

- Modify `tools/dds_math.py`: protocol constants, mode constants, full-config UART sequence builder, clamp helpers.
- Modify `tests/test_dds_math.py`: failing tests for full-function constants and UART sequences.
- Modify `fpga/rtl/uart_rx_frame.v`: accept all new register addresses.
- Modify `fpga/rtl/ctrl_regs.v`: pending/active banks for full-function registers.
- Create `fpga/rtl/baseband_gen.v`: 10kbps baseband bit generator from 100MHz clock.
- Create `fpga/rtl/dds_modulator.v`: mode-selecting SINE/AM/FM/ASK/PSK/CH2 primary DAC generator.
- Modify `fpga/rtl/top_dds.v`: wire new active registers, baseband, and modulation output.
- Modify `fpga/sim/tb_ctrl_regs.v`: verify defaults and COMMIT behavior for full register bank.
- Modify `mcu/dds_first_loop/User/dds_param.h`: config struct, mode enum, bounds, helper declarations.
- Modify `mcu/dds_first_loop/User/dds_param.c`: mode-specific clamp and config defaults.
- Modify `mcu/dds_first_loop/User/fpga_uart.h`: full register map and `fpga_uart_send_config`.
- Modify `mcu/dds_first_loop/User/fpga_uart.c`: full configuration send sequence.
- Modify `mcu/dds_first_loop/User/ui_state.h`: full UI state model.
- Modify `mcu/dds_first_loop/User/ui_state.c`: mode cycling, parameter editing, config export.
- Modify `mcu/dds_first_loop/User/oled_view.c`: compact mode-specific OLED text.
- Modify `mcu/dds_first_loop/User/main.c`: mode-aware key handling and send path.
- Modify `top_dds.qsf`: include new RTL files if source assignments are explicit.
- Modify `docs/hardware_wiring_first_loop.md`: update register map and CH2 fallback note.

Validation command:

```powershell
& 'C:\Users\35075\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe' -m unittest discover -s tests -p 'test_*.py'
```

Expected clean baseline: `Ran 10 tests` and `OK`.

## Task 1: Python Protocol Golden Model

**Files:**
- Modify: `tests/test_dds_math.py`
- Modify: `tools/dds_math.py`

- [ ] **Step 1: Write failing protocol tests**

Add tests that import `MODE_AM`, `MODE_FM`, `MODE_ASK`, `MODE_PSK`, `MODE_CH2`, register constants, `FullDdsConfig`, `build_config_frames`, and clamp helpers. Verify AM sends mode/depth/commit, FM sends deviation selection, and ASK/PSK use 100kHz carrier.

- [ ] **Step 2: Run tests to verify RED**

Run the validation command. Expected: import errors for missing constants/functions.

- [ ] **Step 3: Implement minimal Python helpers**

Add constants, a `dataclass FullDdsConfig`, `clamp_am_frequency_hz`, `clamp_fm_frequency_hz`, `ftw_low24`, `ftw_high8`, and `build_config_frames(config)`.

- [ ] **Step 4: Run tests to verify GREEN**

Run the validation command. Expected: all Python tests pass.

## Task 2: FPGA Control Register Bank

**Files:**
- Modify: `fpga/rtl/uart_rx_frame.v`
- Modify: `fpga/rtl/ctrl_regs.v`
- Modify: `fpga/sim/tb_ctrl_regs.v`
- Add tests through Python static checks if no Verilog simulator is available.

- [ ] **Step 1: Write failing static/behavior tests**

Add Python tests that read RTL source and assert the new register addresses, active outputs, reset defaults, and COMMIT assignments exist.

- [ ] **Step 2: Run tests to verify RED**

Run the validation command. Expected: missing `REG_AM_DEPTH`, `REG_CH2_FTW_LOW24`, and active output names.

- [ ] **Step 3: Extend UART address validation and ctrl_regs**

Allow addresses `0x05..0x09`. Add pending and active registers for AM depth, FM deviation selection, CH2 FTW, and baseband enable. Reset to SINE, 1kHz CH1, full amplitude, 50% AM, 5kHz FM, 10kHz CH2, baseband enabled.

- [ ] **Step 4: Update testbench wiring**

Expose new `wire` declarations in `tb_ctrl_regs.v`, connect them, and add checks that pending writes do not affect active state before COMMIT.

- [ ] **Step 5: Run tests to verify GREEN**

Run the validation command.

## Task 3: FPGA Modulation Path

**Files:**
- Create: `fpga/rtl/baseband_gen.v`
- Create: `fpga/rtl/dds_modulator.v`
- Modify: `fpga/rtl/top_dds.v`
- Modify: `top_dds.qsf`
- Modify: `tests/test_pll_wrapper.py` or create `tests/test_full_function_rtl.py`

- [ ] **Step 1: Write failing RTL source tests**

Assert `baseband_gen.v`, `dds_modulator.v`, `dds_core` instances for CH1/mod/CH2, and top-level wiring are present.

- [ ] **Step 2: Run tests to verify RED**

Run the validation command. Expected: missing new RTL files and module names.

- [ ] **Step 3: Add baseband generator**

Implement a 10kbps divider for a 100MHz clock, toggling or LFSR-updating a bit every 10,000 cycles. Keep reset deterministic.

- [ ] **Step 4: Add dds_modulator**

Implement combinational/pipelined mode selection for SINE, AM, FM, ASK, PSK, and CH2 primary DAC output. Use centered signed arithmetic for AM and PSK inversion.

- [ ] **Step 5: Wire top_dds**

Replace direct `scaled_code = sine_code` with `dds_modulator`. Wire active registers and include CH2/baseband signals.

- [ ] **Step 6: Update Quartus source list**

Add source assignments for `baseband_gen.v` and `dds_modulator.v` if `top_dds.qsf` lists explicit Verilog files.

- [ ] **Step 7: Run tests to verify GREEN**

Run the validation command.

## Task 4: MCU Protocol And Parameter Model

**Files:**
- Modify: `mcu/dds_first_loop/User/dds_param.h`
- Modify: `mcu/dds_first_loop/User/dds_param.c`
- Modify: `mcu/dds_first_loop/User/fpga_uart.h`
- Modify: `mcu/dds_first_loop/User/fpga_uart.c`
- Modify: `tests/test_dds_math.py` or source static tests.

- [ ] **Step 1: Write failing C source tests**

Add Python static tests that check for `dds_mode_t`, `dds_config_t`, mode-specific clamp functions, full register macros, and `fpga_uart_send_config`.

- [ ] **Step 2: Run tests to verify RED**

Run the validation command. Expected: missing C symbols.

- [ ] **Step 3: Extend dds_param**

Add mode enum, config struct, default config initializer, mode-specific clamp helpers, AM depth clamp, and FM deviation toggle helper.

- [ ] **Step 4: Extend fpga_uart**

Add full register macros and implement `fpga_uart_send_config(const dds_config_t *config)` by sending MODE, CH1 FTW, AMP, AM depth, FM deviation, CH2 FTW, baseband enable, and COMMIT.

- [ ] **Step 5: Run tests to verify GREEN**

Run the validation command.

## Task 5: MCU UI State, OLED, And Main Loop

**Files:**
- Modify: `mcu/dds_first_loop/User/ui_state.h`
- Modify: `mcu/dds_first_loop/User/ui_state.c`
- Modify: `mcu/dds_first_loop/User/oled_view.c`
- Modify: `mcu/dds_first_loop/User/main.c`
- Modify: `tests/test_dds_math.py` or source static tests.

- [ ] **Step 1: Write failing source tests**

Add Python static tests for `ui_state_cycle_mode`, `ui_state_toggle_option`, `ui_state_to_config`, mode names in OLED rendering, and `fpga_uart_send_config` use in `main.c`.

- [ ] **Step 2: Run tests to verify RED**

Run the validation command. Expected: missing UI symbols and main send call.

- [ ] **Step 3: Extend UI state**

Track mode, CH1 frequency, CH2 frequency, edit buffer, shortcut index, AM depth, FM deviation selection, baseband enable, and send state. Implement mode cycling and mode-specific `C/D/#` behavior.

- [ ] **Step 4: Extend OLED formatting**

Render SINE, AM, FM, ASK/PSK, and CH2 lines using existing isolated string buffers.

- [ ] **Step 5: Update main key handling**

Use `*` to cycle mode, `#` for shortcut or option, and `A` to export config and call `fpga_uart_send_config`.

- [ ] **Step 6: Run tests to verify GREEN**

Run the validation command.

## Task 6: Docs And Final Verification

**Files:**
- Modify: `docs/hardware_wiring_first_loop.md`
- Inspect: all changed source files

- [ ] **Step 1: Update hardware notes**

Document the full register map, mode values, expected send sequence, and CH2 single-DAC fallback.

- [ ] **Step 2: Run final automated tests**

Run the validation command. Expected: all tests pass.

- [ ] **Step 3: Inspect git diff**

Run `git diff --stat` and `git diff --check`. Expected: no whitespace errors, changes limited to planned files.

- [ ] **Step 4: Commit implementation**

Stage planned files and commit with `feat: add full dds mcu fpga control`.

## Self-Review

Spec coverage:

- MCU menu/state, OLED, UART full-config sender: Task 4 and Task 5.
- FPGA full register bank and COMMIT behavior: Task 2.
- FPGA modulation and baseband behavior: Task 3.
- CH2/Lissajous fallback: Task 3 and Task 6.
- Tests and docs: Task 1 through Task 6.

Placeholder scan:

- The plan contains no unresolved placeholders or unspecified error-handling steps.

Type consistency:

- Python, C, and Verilog all use `MODE`, `CH1_FTW_LOW24`, `CH1_FTW_HIGH8`, `AMP`, `AM_DEPTH`, `FM_DEV_SEL`, `CH2_FTW_LOW24`, `CH2_FTW_HIGH8`, `BASEBAND_ENABLE`, and `COMMIT`.
