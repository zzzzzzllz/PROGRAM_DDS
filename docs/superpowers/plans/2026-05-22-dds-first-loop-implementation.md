# DDS First Loop Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the first working software loop for keypad-controlled DDS sine output: MSPM0G3519 keypad/OLED -> UART -> EP4CE6F17C8 DDS -> DAC904 14-bit parallel output.

**Architecture:** Keep the first loop narrow and testable. Python golden-model tests define FTW, UART frame, and sine table behavior; FPGA modules implement PLL boundary, UART frame parsing, control registers, DDS, ROM, and DAC output; MCU modules implement keypad state, OLED view state, FTW calculation, and UART sending on top of the provided MSPM0G3519 Keil project.

**Tech Stack:** Verilog-2001 for FPGA, Python 3 standard library for generated assets and host-side verification, C for MSPM0G3519 firmware, Keil project from `D:\Desktop_New\待办\mspg3519\EVM_G3519配套资料4.0 (1)\EVM_G3519配套资料4.0\Code\empty`.

---

## Scope Check

The design contains FPGA and MCU work, but it is one integrated first-loop milestone. The independent deliverable is a measurable SINE output controlled from the MCU. AM, FM, ASK, PSK, and second-channel output are explicitly out of scope for this implementation plan except for enum/register extension points.

## File Structure

Create:

- `tools/dds_math.py`: host-side FTW, UART frame, sine table helpers used by scripts and tests.
- `tools/gen_sine_rom.py`: generates Verilog ROM and MIF sine table assets.
- `tests/test_dds_math.py`: Python unit tests for FTW, UART frame encoding, frequency clamping, and sine table bounds.
- `fpga/rtl/uart_rx_frame.v`: UART byte receiver plus fixed 6-byte frame parser.
- `fpga/rtl/ctrl_regs.v`: pending/active control registers updated on COMMIT.
- `fpga/rtl/dds_core.v`: 32-bit phase accumulator and ROM address path.
- `fpga/rtl/dac904_parallel_out.v`: 14-bit DAC data output register.
- `fpga/rtl/top_dds.v`: FPGA top-level integration with a PLL wrapper boundary.
- `fpga/rtl/pll_50_to_100_stub.v`: simulation/build stub interface for Quartus PLL IP replacement.
- `fpga/generated/sine_rom_4096x14.v`: generated ROM case table.
- `fpga/generated/sine_4096x14.mif`: generated Quartus memory initialization file.
- `fpga/sim/tb_ctrl_regs.v`: lightweight Verilog testbench source for future simulator use.
- `mcu/dds_first_loop/User/dds_param.h`
- `mcu/dds_first_loop/User/dds_param.c`
- `mcu/dds_first_loop/User/fpga_uart.h`
- `mcu/dds_first_loop/User/fpga_uart.c`
- `mcu/dds_first_loop/User/ui_state.h`
- `mcu/dds_first_loop/User/ui_state.c`
- `mcu/dds_first_loop/User/oled_view.h`
- `mcu/dds_first_loop/User/oled_view.c`
- `mcu/dds_first_loop/User/key_map.h`
- `mcu/dds_first_loop/User/main.c`
- `docs/hardware_wiring_first_loop.md`: wiring assumptions and bring-up checklist.

Modify:

- No existing source files in the project root are required before implementation starts.
- Copy the provided MSPM0 empty Keil project into `mcu/dds_first_loop` before adding MCU files.

Validation commands use the bundled Python executable:

```powershell
& 'C:\Users\35075\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe' -m unittest discover -s tests -p 'test_*.py'
```

Expected output after the relevant tasks:

```text
Ran 4 tests

OK
```

This workspace is currently not a git repository. Each commit checkpoint should run `git status --short`; the expected current result is `fatal: not a git repository`. If the workspace is initialized as git later, run the listed commit commands.

---

### Task 1: Golden Model And Host Tests

**Files:**
- Create: `tools/dds_math.py`
- Create: `tests/test_dds_math.py`

- [ ] **Step 1: Create the failing tests**

Create `tests/test_dds_math.py` with this content:

```python
import unittest

from tools.dds_math import (
    DDS_CLOCK_HZ,
    clamp_frequency_hz,
    encode_uart_frame,
    ftw_from_hz,
    generate_sine_table,
)


class DdsMathTest(unittest.TestCase):
    def test_ftw_known_points(self):
        self.assertEqual(DDS_CLOCK_HZ, 100_000_000)
        self.assertEqual(ftw_from_hz(1_000), 42950)
        self.assertEqual(ftw_from_hz(10_000_000), 429496730)

    def test_clamp_frequency(self):
        self.assertEqual(clamp_frequency_hz(1), 100)
        self.assertEqual(clamp_frequency_hz(10_000_001), 10_000_000)
        self.assertEqual(clamp_frequency_hz(123_400), 123_400)

    def test_uart_frame(self):
        self.assertEqual(
            encode_uart_frame(0x02, 0x12_34_56),
            bytes([0x02, 0x56, 0x34, 0x12, 0xFF, 0xFF]),
        )

    def test_sine_table_bounds(self):
        table = generate_sine_table()
        self.assertEqual(len(table), 4096)
        self.assertGreaterEqual(min(table), 0)
        self.assertLessEqual(max(table), 16383)
        self.assertTrue(8188 <= table[0] <= 8195)


if __name__ == "__main__":
    unittest.main()
```

- [ ] **Step 2: Run tests to verify they fail**

Run:

```powershell
& 'C:\Users\35075\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe' -m unittest discover -s tests -p 'test_*.py'
```

Expected: FAIL with `ModuleNotFoundError: No module named 'tools.dds_math'`.

- [ ] **Step 3: Implement the golden model**

Create `tools/dds_math.py` with this content:

```python
import math

DDS_CLOCK_HZ = 100_000_000
PHASE_WIDTH = 32
SINE_DEPTH = 4096
DAC_BITS = 14
DAC_MAX = (1 << DAC_BITS) - 1
DAC_MID = 1 << (DAC_BITS - 1)
MIN_FREQ_HZ = 100
MAX_FREQ_HZ = 10_000_000


def clamp_frequency_hz(freq_hz: int) -> int:
    freq = int(freq_hz)
    if freq < MIN_FREQ_HZ:
        return MIN_FREQ_HZ
    if freq > MAX_FREQ_HZ:
        return MAX_FREQ_HZ
    return freq


def ftw_from_hz(freq_hz: int) -> int:
    freq = clamp_frequency_hz(freq_hz)
    return int((freq * (1 << PHASE_WIDTH) + DDS_CLOCK_HZ // 2) // DDS_CLOCK_HZ)


def encode_uart_frame(addr: int, value24: int) -> bytes:
    if not 0 <= addr <= 0xFF:
        raise ValueError("addr must fit in one byte")
    if not 0 <= value24 <= 0xFFFFFF:
        raise ValueError("value24 must fit in 24 bits")
    return bytes(
        [
            addr & 0xFF,
            value24 & 0xFF,
            (value24 >> 8) & 0xFF,
            (value24 >> 16) & 0xFF,
            0xFF,
            0xFF,
        ]
    )


def generate_sine_table() -> list[int]:
    values: list[int] = []
    amplitude = (DAC_MAX - 1) / 2.0
    midpoint = DAC_MAX / 2.0
    for idx in range(SINE_DEPTH):
        radians = 2.0 * math.pi * idx / SINE_DEPTH
        code = int(round(midpoint + amplitude * math.sin(radians)))
        values.append(max(0, min(DAC_MAX, code)))
    return values
```

- [ ] **Step 4: Run tests to verify they pass**

Run:

```powershell
& 'C:\Users\35075\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe' -m unittest discover -s tests -p 'test_*.py'
```

Expected: `Ran 4 tests` and `OK`.

- [ ] **Step 5: Checkpoint**

Run:

```powershell
git status --short
```

Expected in current workspace: `fatal: not a git repository`. If git is initialized, run:

```powershell
git add tools/dds_math.py tests/test_dds_math.py
git commit -m "test: add dds golden model checks"
```

---

### Task 2: Sine ROM Asset Generator

**Files:**
- Create: `tools/gen_sine_rom.py`
- Create by script: `fpga/generated/sine_rom_4096x14.v`
- Create by script: `fpga/generated/sine_4096x14.mif`

- [ ] **Step 1: Create the ROM generator**

Create `tools/gen_sine_rom.py` with this content:

```python
from pathlib import Path

from dds_math import DAC_BITS, SINE_DEPTH, generate_sine_table


ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "fpga" / "generated"


def write_verilog(table: list[int]) -> None:
    path = OUT_DIR / "sine_rom_4096x14.v"
    lines = [
        "module sine_rom_4096x14(",
        "    input  wire [11:0] addr,",
        "    output reg  [13:0] data",
        ");",
        "always @* begin",
        "    case (addr)",
    ]
    for idx, value in enumerate(table):
        lines.append(f"        12'd{idx}: data = 14'd{value};")
    lines.extend(
        [
            "        default: data = 14'd8192;",
            "    endcase",
            "end",
            "endmodule",
            "",
        ]
    )
    path.write_text("\n".join(lines), encoding="ascii")


def write_mif(table: list[int]) -> None:
    path = OUT_DIR / "sine_4096x14.mif"
    lines = [
        f"WIDTH={DAC_BITS};",
        f"DEPTH={SINE_DEPTH};",
        "",
        "ADDRESS_RADIX=UNS;",
        "DATA_RADIX=UNS;",
        "",
        "CONTENT BEGIN",
    ]
    for idx, value in enumerate(table):
        lines.append(f"    {idx} : {value};")
    lines.extend(["END;", ""])
    path.write_text("\n".join(lines), encoding="ascii")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    table = generate_sine_table()
    write_verilog(table)
    write_mif(table)
    print(f"generated {SINE_DEPTH} samples in {OUT_DIR}")


if __name__ == "__main__":
    main()
```

- [ ] **Step 2: Run the generator**

Run:

```powershell
& 'C:\Users\35075\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe' tools\gen_sine_rom.py
```

Expected:

```text
generated 4096 samples in D:\Desktop_New\PROGRAM_DDS\fpga\generated
```

- [ ] **Step 3: Verify generated file sizes and boundaries**

Run:

```powershell
Get-Item fpga\generated\sine_rom_4096x14.v, fpga\generated\sine_4096x14.mif | Select-Object Name,Length
Select-String -Path fpga\generated\sine_rom_4096x14.v -Pattern "12'd0:","12'd1024:","12'd2048:","12'd3072:"
```

Expected: both files exist; selected ROM entries show midpoint, near max, midpoint, near min.

- [ ] **Step 4: Re-run host tests**

Run:

```powershell
& 'C:\Users\35075\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe' -m unittest discover -s tests -p 'test_*.py'
```

Expected: `Ran 4 tests` and `OK`.

- [ ] **Step 5: Checkpoint**

Run:

```powershell
git status --short
```

Expected in current workspace: `fatal: not a git repository`. If git is initialized, run:

```powershell
git add tools/gen_sine_rom.py fpga/generated/sine_rom_4096x14.v fpga/generated/sine_4096x14.mif
git commit -m "feat: generate dds sine rom assets"
```

---

### Task 3: FPGA DDS Core And Control Registers

**Files:**
- Create: `fpga/rtl/dds_core.v`
- Create: `fpga/rtl/ctrl_regs.v`
- Create: `fpga/sim/tb_ctrl_regs.v`

- [ ] **Step 1: Create `dds_core.v`**

Create `fpga/rtl/dds_core.v` with this content:

```verilog
module dds_core (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [31:0] ftw,
    output wire [13:0] sine_code
);
    reg [31:0] phase_acc;
    wire [11:0] rom_addr;

    assign rom_addr = phase_acc[31:20];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            phase_acc <= 32'd0;
        end else begin
            phase_acc <= phase_acc + ftw;
        end
    end

    sine_rom_4096x14 u_sine_rom (
        .addr(rom_addr),
        .data(sine_code)
    );
endmodule
```

- [ ] **Step 2: Create `ctrl_regs.v`**

Create `fpga/rtl/ctrl_regs.v` with this content:

```verilog
module ctrl_regs (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        wr_en,
    input  wire [7:0]  wr_addr,
    input  wire [23:0] wr_data,
    output reg  [7:0]  active_mode,
    output reg  [31:0] active_ftw,
    output reg  [13:0] active_amp
);
    localparam [7:0] REG_MODE      = 8'h01;
    localparam [7:0] REG_FTW_LOW24 = 8'h02;
    localparam [7:0] REG_FTW_HIGH8 = 8'h03;
    localparam [7:0] REG_AMP       = 8'h04;
    localparam [7:0] REG_COMMIT    = 8'h0F;

    localparam [7:0] MODE_SINE = 8'h00;
    localparam [31:0] FTW_1KHZ = 32'd42950;

    reg [7:0] pending_mode;
    reg [31:0] pending_ftw;
    reg [13:0] pending_amp;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pending_mode <= MODE_SINE;
            pending_ftw  <= FTW_1KHZ;
            pending_amp  <= 14'd16383;
            active_mode  <= MODE_SINE;
            active_ftw   <= FTW_1KHZ;
            active_amp   <= 14'd16383;
        end else if (wr_en) begin
            case (wr_addr)
                REG_MODE: begin
                    pending_mode <= wr_data[7:0];
                end
                REG_FTW_LOW24: begin
                    pending_ftw[23:0] <= wr_data;
                end
                REG_FTW_HIGH8: begin
                    pending_ftw[31:24] <= wr_data[7:0];
                end
                REG_AMP: begin
                    pending_amp <= wr_data[13:0];
                end
                REG_COMMIT: begin
                    active_mode <= pending_mode;
                    active_ftw  <= pending_ftw;
                    active_amp  <= pending_amp;
                end
                default: begin
                    active_mode <= active_mode;
                    active_ftw  <= active_ftw;
                    active_amp  <= active_amp;
                end
            endcase
        end
    end
endmodule
```

- [ ] **Step 3: Create future simulator testbench**

Create `fpga/sim/tb_ctrl_regs.v` with this content:

```verilog
`timescale 1ns/1ps

module tb_ctrl_regs;
    reg clk = 1'b0;
    reg rst_n = 1'b0;
    reg wr_en = 1'b0;
    reg [7:0] wr_addr = 8'h00;
    reg [23:0] wr_data = 24'h0;
    wire [7:0] active_mode;
    wire [31:0] active_ftw;
    wire [13:0] active_amp;

    always #5 clk = ~clk;

    ctrl_regs dut (
        .clk(clk),
        .rst_n(rst_n),
        .wr_en(wr_en),
        .wr_addr(wr_addr),
        .wr_data(wr_data),
        .active_mode(active_mode),
        .active_ftw(active_ftw),
        .active_amp(active_amp)
    );

    task write_reg;
        input [7:0] addr;
        input [23:0] data;
        begin
            @(posedge clk);
            wr_en <= 1'b1;
            wr_addr <= addr;
            wr_data <= data;
            @(posedge clk);
            wr_en <= 1'b0;
        end
    endtask

    initial begin
        repeat (4) @(posedge clk);
        rst_n <= 1'b1;
        repeat (2) @(posedge clk);
        write_reg(8'h02, 24'h00A7C6);
        write_reg(8'h03, 24'h000000);
        if (active_ftw !== 32'd42950) $fatal(1, "FTW changed before commit");
        write_reg(8'h0F, 24'h000001);
        if (active_ftw !== 32'h0000A7C6) $fatal(1, "FTW did not commit");
        $finish;
    end
endmodule
```

- [ ] **Step 4: Run static file checks**

Run:

```powershell
Select-String -Path fpga\rtl\dds_core.v,fpga\rtl\ctrl_regs.v -Pattern "module ","endmodule","FTW_1KHZ","phase_acc"
```

Expected: both modules have matching `module`/`endmodule`; `FTW_1KHZ` is `32'd42950`; `phase_acc` exists in `dds_core.v`.

- [ ] **Step 5: Re-run host tests**

Run:

```powershell
& 'C:\Users\35075\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe' -m unittest discover -s tests -p 'test_*.py'
```

Expected: `Ran 4 tests` and `OK`.

- [ ] **Step 6: Checkpoint**

Run:

```powershell
git status --short
```

Expected in current workspace: `fatal: not a git repository`. If git is initialized, run:

```powershell
git add fpga/rtl/dds_core.v fpga/rtl/ctrl_regs.v fpga/sim/tb_ctrl_regs.v
git commit -m "feat: add fpga dds core and control registers"
```

---

### Task 4: FPGA UART Frame Parser And DAC Output

**Files:**
- Create: `fpga/rtl/uart_rx_frame.v`
- Create: `fpga/rtl/dac904_parallel_out.v`

- [ ] **Step 1: Create `uart_rx_frame.v`**

Create `fpga/rtl/uart_rx_frame.v` with this content:

```verilog
module uart_rx_frame #(
    parameter integer CLK_HZ = 100000000,
    parameter integer BAUD = 115200
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        uart_rx,
    output reg         wr_en,
    output reg  [7:0]  wr_addr,
    output reg  [23:0] wr_data
);
    localparam integer CLKS_PER_BIT = CLK_HZ / BAUD;

    reg [15:0] clk_count;
    reg [3:0] bit_index;
    reg [7:0] rx_shift;
    reg [2:0] state;
    reg [2:0] frame_index;
    reg [7:0] frame [0:5];

    localparam [2:0] S_IDLE  = 3'd0;
    localparam [2:0] S_START = 3'd1;
    localparam [2:0] S_DATA  = 3'd2;
    localparam [2:0] S_STOP  = 3'd3;

    integer i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            clk_count <= 16'd0;
            bit_index <= 4'd0;
            rx_shift <= 8'd0;
            state <= S_IDLE;
            frame_index <= 3'd0;
            wr_en <= 1'b0;
            wr_addr <= 8'd0;
            wr_data <= 24'd0;
            for (i = 0; i < 6; i = i + 1) begin
                frame[i] <= 8'd0;
            end
        end else begin
            wr_en <= 1'b0;
            case (state)
                S_IDLE: begin
                    clk_count <= 16'd0;
                    bit_index <= 4'd0;
                    if (uart_rx == 1'b0) begin
                        state <= S_START;
                    end
                end
                S_START: begin
                    if (clk_count == (CLKS_PER_BIT / 2)) begin
                        clk_count <= 16'd0;
                        state <= S_DATA;
                    end else begin
                        clk_count <= clk_count + 16'd1;
                    end
                end
                S_DATA: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= 16'd0;
                        rx_shift[bit_index] <= uart_rx;
                        if (bit_index == 4'd7) begin
                            bit_index <= 4'd0;
                            state <= S_STOP;
                        end else begin
                            bit_index <= bit_index + 4'd1;
                        end
                    end else begin
                        clk_count <= clk_count + 16'd1;
                    end
                end
                S_STOP: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= 16'd0;
                        state <= S_IDLE;
                        frame[frame_index] <= rx_shift;
                        if (frame_index == 3'd5) begin
                            frame_index <= 3'd0;
                            if (frame[4] == 8'hFF && rx_shift == 8'hFF) begin
                                wr_addr <= frame[0];
                                wr_data <= {frame[3], frame[2], frame[1]};
                                wr_en <= 1'b1;
                            end
                        end else begin
                            frame_index <= frame_index + 3'd1;
                        end
                    end else begin
                        clk_count <= clk_count + 16'd1;
                    end
                end
                default: begin
                    state <= S_IDLE;
                end
            endcase
        end
    end
endmodule
```

- [ ] **Step 2: Create `dac904_parallel_out.v`**

Create `fpga/rtl/dac904_parallel_out.v` with this content:

```verilog
module dac904_parallel_out (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [13:0] sample_in,
    output reg  [13:0] dac_data,
    output reg         dac_clk
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            dac_data <= 14'd8192;
            dac_clk <= 1'b0;
        end else begin
            dac_data <= sample_in;
            dac_clk <= ~dac_clk;
        end
    end
endmodule
```

- [ ] **Step 3: Run static file checks**

Run:

```powershell
Select-String -Path fpga\rtl\uart_rx_frame.v,fpga\rtl\dac904_parallel_out.v -Pattern "module ","endmodule","115200","dac_data"
```

Expected: both modules have `module` and `endmodule`; UART parameter contains `115200`; DAC output contains `dac_data`.

- [ ] **Step 4: Re-run host tests**

Run:

```powershell
& 'C:\Users\35075\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe' -m unittest discover -s tests -p 'test_*.py'
```

Expected: `Ran 4 tests` and `OK`.

- [ ] **Step 5: Checkpoint**

Run:

```powershell
git status --short
```

Expected in current workspace: `fatal: not a git repository`. If git is initialized, run:

```powershell
git add fpga/rtl/uart_rx_frame.v fpga/rtl/dac904_parallel_out.v
git commit -m "feat: add fpga uart parser and dac output"
```

---

### Task 5: FPGA Top-Level Integration

**Files:**
- Create: `fpga/rtl/pll_50_to_100_stub.v`
- Create: `fpga/rtl/top_dds.v`

- [ ] **Step 1: Create PLL boundary stub**

Create `fpga/rtl/pll_50_to_100_stub.v` with this content:

```verilog
module pll_50_to_100_stub (
    input  wire inclk0,
    output wire c0,
    output wire locked
);
    assign c0 = inclk0;
    assign locked = 1'b1;
endmodule
```

In Quartus, replace this stub with a real PLL IP named `pll_50_to_100` that maps `inclk0=50MHz` to `c0=100MHz`.

- [ ] **Step 2: Create `top_dds.v`**

Create `fpga/rtl/top_dds.v` with this content:

```verilog
module top_dds (
    input  wire        clk_50m,
    input  wire        rst_n,
    input  wire        uart_rx,
    output wire [13:0] dac_data,
    output wire        dac_clk
);
    wire clk_100m;
    wire pll_locked;
    wire sys_rst_n;
    wire wr_en;
    wire [7:0] wr_addr;
    wire [23:0] wr_data;
    wire [7:0] active_mode;
    wire [31:0] active_ftw;
    wire [13:0] active_amp;
    wire [13:0] sine_code;
    wire [13:0] scaled_code;

    assign sys_rst_n = rst_n & pll_locked;
    assign scaled_code = sine_code;

    pll_50_to_100_stub u_pll (
        .inclk0(clk_50m),
        .c0(clk_100m),
        .locked(pll_locked)
    );

    uart_rx_frame u_uart (
        .clk(clk_100m),
        .rst_n(sys_rst_n),
        .uart_rx(uart_rx),
        .wr_en(wr_en),
        .wr_addr(wr_addr),
        .wr_data(wr_data)
    );

    ctrl_regs u_ctrl (
        .clk(clk_100m),
        .rst_n(sys_rst_n),
        .wr_en(wr_en),
        .wr_addr(wr_addr),
        .wr_data(wr_data),
        .active_mode(active_mode),
        .active_ftw(active_ftw),
        .active_amp(active_amp)
    );

    dds_core u_dds (
        .clk(clk_100m),
        .rst_n(sys_rst_n),
        .ftw(active_ftw),
        .sine_code(sine_code)
    );

    dac904_parallel_out u_dac (
        .clk(clk_100m),
        .rst_n(sys_rst_n),
        .sample_in(scaled_code),
        .dac_data(dac_data),
        .dac_clk(dac_clk)
    );
endmodule
```

- [ ] **Step 3: Run static integration checks**

Run:

```powershell
Select-String -Path fpga\rtl\top_dds.v -Pattern "uart_rx_frame","ctrl_regs","dds_core","dac904_parallel_out","pll_50_to_100_stub"
```

Expected: all five module instances appear.

- [ ] **Step 4: Re-run host tests**

Run:

```powershell
& 'C:\Users\35075\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe' -m unittest discover -s tests -p 'test_*.py'
```

Expected: `Ran 4 tests` and `OK`.

- [ ] **Step 5: Quartus handoff note**

In Quartus, add these files to the project:

```text
fpga/rtl/top_dds.v
fpga/rtl/uart_rx_frame.v
fpga/rtl/ctrl_regs.v
fpga/rtl/dds_core.v
fpga/rtl/dac904_parallel_out.v
fpga/generated/sine_rom_4096x14.v
```

Replace `pll_50_to_100_stub` with PLL IP before final hardware build.

- [ ] **Step 6: Checkpoint**

Run:

```powershell
git status --short
```

Expected in current workspace: `fatal: not a git repository`. If git is initialized, run:

```powershell
git add fpga/rtl/pll_50_to_100_stub.v fpga/rtl/top_dds.v
git commit -m "feat: integrate fpga dds top level"
```

---

### Task 6: MCU Project Skeleton And Pure Logic Modules

**Files:**
- Copy source project directory into: `mcu/dds_first_loop`
- Create: `mcu/dds_first_loop/User/dds_param.h`
- Create: `mcu/dds_first_loop/User/dds_param.c`
- Create: `mcu/dds_first_loop/User/fpga_uart.h`
- Create: `mcu/dds_first_loop/User/fpga_uart.c`
- Create: `mcu/dds_first_loop/User/ui_state.h`
- Create: `mcu/dds_first_loop/User/ui_state.c`
- Create: `mcu/dds_first_loop/User/key_map.h`

- [ ] **Step 1: Copy the empty MCU project**

Run:

```powershell
New-Item -ItemType Directory -Force -Path mcu | Out-Null
Copy-Item -LiteralPath 'D:\Desktop_New\待办\mspg3519\EVM_G3519配套资料4.0 (1)\EVM_G3519配套资料4.0\Code\empty' -Destination 'mcu\dds_first_loop' -Recurse -Force
```

Expected: `mcu\dds_first_loop\User\main.c` exists.

- [ ] **Step 2: Create `dds_param`**

Create `mcu/dds_first_loop/User/dds_param.h`:

```c
#ifndef DDS_PARAM_H
#define DDS_PARAM_H

#include <stdint.h>

#define DDS_CLOCK_HZ 100000000u
#define DDS_MIN_FREQ_HZ 100u
#define DDS_MAX_FREQ_HZ 10000000u

uint32_t dds_clamp_frequency_hz(uint32_t freq_hz);
uint32_t dds_ftw_from_hz(uint32_t freq_hz);

#endif
```

Create `mcu/dds_first_loop/User/dds_param.c`:

```c
#include "dds_param.h"

uint32_t dds_clamp_frequency_hz(uint32_t freq_hz)
{
    if (freq_hz < DDS_MIN_FREQ_HZ) {
        return DDS_MIN_FREQ_HZ;
    }
    if (freq_hz > DDS_MAX_FREQ_HZ) {
        return DDS_MAX_FREQ_HZ;
    }
    return freq_hz;
}

uint32_t dds_ftw_from_hz(uint32_t freq_hz)
{
    uint64_t freq = dds_clamp_frequency_hz(freq_hz);
    uint64_t numerator = (freq << 32) + (DDS_CLOCK_HZ / 2u);
    return (uint32_t)(numerator / DDS_CLOCK_HZ);
}
```

- [ ] **Step 3: Create `fpga_uart`**

Create `mcu/dds_first_loop/User/fpga_uart.h`:

```c
#ifndef FPGA_UART_H
#define FPGA_UART_H

#include <stdint.h>

#define FPGA_REG_MODE      0x01u
#define FPGA_REG_FTW_LOW24 0x02u
#define FPGA_REG_FTW_HIGH8 0x03u
#define FPGA_REG_AMP       0x04u
#define FPGA_REG_COMMIT    0x0Fu
#define FPGA_MODE_SINE     0x00u

void fpga_uart_send_reg(uint8_t addr, uint32_t value24);
void fpga_uart_send_sine(uint32_t ftw);

#endif
```

Create `mcu/dds_first_loop/User/fpga_uart.c`:

```c
#include "fpga_uart.h"
#include "ti_msp_dl_config.h"

static void fpga_uart_send_byte(uint8_t value)
{
    while (DL_UART_isBusy(UART_0_INST)) {
    }
    DL_UART_transmitData(UART_0_INST, value);
}

void fpga_uart_send_reg(uint8_t addr, uint32_t value24)
{
    fpga_uart_send_byte(addr);
    fpga_uart_send_byte((uint8_t)(value24 & 0xFFu));
    fpga_uart_send_byte((uint8_t)((value24 >> 8) & 0xFFu));
    fpga_uart_send_byte((uint8_t)((value24 >> 16) & 0xFFu));
    fpga_uart_send_byte(0xFFu);
    fpga_uart_send_byte(0xFFu);
}

void fpga_uart_send_sine(uint32_t ftw)
{
    fpga_uart_send_reg(FPGA_REG_MODE, FPGA_MODE_SINE);
    fpga_uart_send_reg(FPGA_REG_FTW_LOW24, ftw & 0x00FFFFFFu);
    fpga_uart_send_reg(FPGA_REG_FTW_HIGH8, (ftw >> 24) & 0xFFu);
    fpga_uart_send_reg(FPGA_REG_AMP, 0x003FFFu);
    fpga_uart_send_reg(FPGA_REG_COMMIT, 0x000001u);
}
```

If the generated TI config uses a UART instance name other than `UART_0_INST`, replace only that symbol after checking `mcu/dds_first_loop/User/ti_msp_dl_config.h`.

- [ ] **Step 4: Create UI state modules**

Create `mcu/dds_first_loop/User/ui_state.h`:

```c
#ifndef UI_STATE_H
#define UI_STATE_H

#include <stdbool.h>
#include <stdint.h>

typedef enum {
    UI_SEND_IDLE = 0,
    UI_SEND_OK = 1,
    UI_SEND_EDITED = 2
} ui_send_state_t;

typedef struct {
    uint32_t freq_hz;
    uint32_t edit_value;
    bool editing;
    uint8_t shortcut_index;
    ui_send_state_t send_state;
} ui_state_t;

void ui_state_init(ui_state_t *state);
void ui_state_digit(ui_state_t *state, uint8_t digit);
void ui_state_clear(ui_state_t *state);
void ui_state_step(ui_state_t *state, int32_t delta_hz);
void ui_state_shortcut_next(ui_state_t *state);
void ui_state_home(ui_state_t *state);
uint32_t ui_state_current_freq(const ui_state_t *state);
void ui_state_mark_sent(ui_state_t *state);

#endif
```

Create `mcu/dds_first_loop/User/ui_state.c`:

```c
#include "ui_state.h"
#include "dds_param.h"

static const uint32_t k_shortcuts[] = {
    100u,
    200u,
    1000u,
    10100u,
    100000u,
    1000000u,
    1001000u,
    10000000u,
};

void ui_state_init(ui_state_t *state)
{
    state->freq_hz = 1000u;
    state->edit_value = 0u;
    state->editing = false;
    state->shortcut_index = 2u;
    state->send_state = UI_SEND_IDLE;
}

void ui_state_digit(ui_state_t *state, uint8_t digit)
{
    if (digit > 9u) {
        return;
    }
    if (!state->editing) {
        state->edit_value = 0u;
        state->editing = true;
    }
    if (state->edit_value <= 9999999u) {
        state->edit_value = state->edit_value * 10u + digit;
    }
    state->freq_hz = dds_clamp_frequency_hz(state->edit_value);
    state->send_state = UI_SEND_EDITED;
}

void ui_state_clear(ui_state_t *state)
{
    state->edit_value = 0u;
    state->editing = false;
    state->freq_hz = 1000u;
    state->send_state = UI_SEND_EDITED;
}

void ui_state_step(ui_state_t *state, int32_t delta_hz)
{
    int32_t next = (int32_t)state->freq_hz + delta_hz;
    if (next < (int32_t)DDS_MIN_FREQ_HZ) {
        next = (int32_t)DDS_MIN_FREQ_HZ;
    }
    state->freq_hz = dds_clamp_frequency_hz((uint32_t)next);
    state->edit_value = state->freq_hz;
    state->editing = false;
    state->send_state = UI_SEND_EDITED;
}

void ui_state_shortcut_next(ui_state_t *state)
{
    state->shortcut_index = (uint8_t)((state->shortcut_index + 1u) % (sizeof(k_shortcuts) / sizeof(k_shortcuts[0])));
    state->freq_hz = k_shortcuts[state->shortcut_index];
    state->edit_value = state->freq_hz;
    state->editing = false;
    state->send_state = UI_SEND_EDITED;
}

void ui_state_home(ui_state_t *state)
{
    state->freq_hz = 1000u;
    state->edit_value = 1000u;
    state->editing = false;
    state->shortcut_index = 2u;
    state->send_state = UI_SEND_EDITED;
}

uint32_t ui_state_current_freq(const ui_state_t *state)
{
    return state->freq_hz;
}

void ui_state_mark_sent(ui_state_t *state)
{
    state->send_state = UI_SEND_OK;
}
```

- [ ] **Step 5: Create key map**

Create `mcu/dds_first_loop/User/key_map.h`:

```c
#ifndef KEY_MAP_H
#define KEY_MAP_H

typedef enum {
    KEY_NONE = 0,
    KEY_0,
    KEY_1,
    KEY_2,
    KEY_3,
    KEY_4,
    KEY_5,
    KEY_6,
    KEY_7,
    KEY_8,
    KEY_9,
    KEY_A,
    KEY_B,
    KEY_C,
    KEY_D,
    KEY_STAR,
    KEY_HASH
} key_event_t;

#endif
```

- [ ] **Step 6: Run host checks**

Run:

```powershell
Get-Item mcu\dds_first_loop\User\dds_param.c,mcu\dds_first_loop\User\fpga_uart.c,mcu\dds_first_loop\User\ui_state.c,mcu\dds_first_loop\User\key_map.h | Select-Object Name,Length
Select-String -Path mcu\dds_first_loop\User\*.c,mcu\dds_first_loop\User\*.h -Pattern "dds_ftw_from_hz","fpga_uart_send_sine","UI_SEND_EDITED","KEY_HASH"
```

Expected: all files exist and all four symbols are found.

- [ ] **Step 7: Re-run host tests**

Run:

```powershell
& 'C:\Users\35075\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe' -m unittest discover -s tests -p 'test_*.py'
```

Expected: `Ran 4 tests` and `OK`.

- [ ] **Step 8: Checkpoint**

Run:

```powershell
git status --short
```

Expected in current workspace: `fatal: not a git repository`. If git is initialized, run:

```powershell
git add mcu/dds_first_loop/User/dds_param.* mcu/dds_first_loop/User/fpga_uart.* mcu/dds_first_loop/User/ui_state.* mcu/dds_first_loop/User/key_map.h
git commit -m "feat: add mcu dds control logic"
```

---

### Task 7: MCU Main Loop And OLED Adapter Boundary

**Files:**
- Create: `mcu/dds_first_loop/User/oled_view.h`
- Create: `mcu/dds_first_loop/User/oled_view.c`
- Modify: `mcu/dds_first_loop/User/main.c`

- [ ] **Step 1: Create OLED view adapter**

Create `mcu/dds_first_loop/User/oled_view.h`:

```c
#ifndef OLED_VIEW_H
#define OLED_VIEW_H

#include "ui_state.h"

void oled_view_init(void);
void oled_view_render(const ui_state_t *state);

#endif
```

Create `mcu/dds_first_loop/User/oled_view.c`:

```c
#include "oled_view.h"
#include <stdio.h>

void oled_view_init(void)
{
}

void oled_view_render(const ui_state_t *state)
{
    char line0[24];
    char line1[24];
    char line2[24];
    const char *send_text = "IDLE";

    if (state->send_state == UI_SEND_OK) {
        send_text = "OK";
    } else if (state->send_state == UI_SEND_EDITED) {
        send_text = "EDIT";
    }

    snprintf(line0, sizeof(line0), "MODE: SINE");
    snprintf(line1, sizeof(line1), "FREQ: %luHz", (unsigned long)state->freq_hz);
    snprintf(line2, sizeof(line2), "SEND: %s", send_text);

    (void)line0;
    (void)line1;
    (void)line2;
}
```

The first implementation keeps OLED drawing behind this adapter. After the board's OLED driver function names are confirmed, replace the `(void)line*` lines with actual clear/draw/update calls.

- [ ] **Step 2: Replace `main.c` with first-loop application**

Write `mcu/dds_first_loop/User/main.c` with this content:

```c
#include "bsp.h"
#include "dds_param.h"
#include "fpga_uart.h"
#include "key_map.h"
#include "oled_view.h"
#include "ui_state.h"

static ui_state_t g_ui;

static key_event_t key_scan_once(void)
{
    return KEY_NONE;
}

static void handle_key(key_event_t key)
{
    if (key >= KEY_0 && key <= KEY_9) {
        ui_state_digit(&g_ui, (uint8_t)(key - KEY_0));
        return;
    }

    switch (key) {
    case KEY_A: {
        uint32_t freq = ui_state_current_freq(&g_ui);
        uint32_t ftw = dds_ftw_from_hz(freq);
        fpga_uart_send_sine(ftw);
        ui_state_mark_sent(&g_ui);
        break;
    }
    case KEY_B:
        ui_state_clear(&g_ui);
        break;
    case KEY_C:
        ui_state_step(&g_ui, 100);
        break;
    case KEY_D:
        ui_state_step(&g_ui, -100);
        break;
    case KEY_HASH:
        ui_state_shortcut_next(&g_ui);
        break;
    case KEY_STAR:
        ui_state_home(&g_ui);
        break;
    default:
        break;
    }
}

int main(void)
{
    SYSCFG_DL_init();
    ui_state_init(&g_ui);
    oled_view_init();
    oled_view_render(&g_ui);

    while (1) {
        key_event_t key = key_scan_once();
        if (key != KEY_NONE) {
            handle_key(key);
            oled_view_render(&g_ui);
        }
    }
}
```

The `key_scan_once` function intentionally returns `KEY_NONE` until the exact keypad scan pins from the EVM board are wired into the firmware. This preserves the application state machine and UART path while keeping board-specific GPIO isolated.

- [ ] **Step 3: Run host checks**

Run:

```powershell
Select-String -Path mcu\dds_first_loop\User\main.c,mcu\dds_first_loop\User\oled_view.c -Pattern "SYSCFG_DL_init","fpga_uart_send_sine","key_scan_once","oled_view_render"
```

Expected: all four symbols are found.

- [ ] **Step 4: Keil project update checkpoint**

Open `mcu\dds_first_loop\Project\empty.uvprojx` in Keil and add these files to the User group:

```text
..\User\dds_param.c
..\User\fpga_uart.c
..\User\ui_state.c
..\User\oled_view.c
```

Build expected: compile reaches either success or a UART instance symbol error. If the error is `UART_0_INST` undefined, inspect `User\ti_msp_dl_config.h` and replace `UART_0_INST` in `fpga_uart.c` with the generated UART instance name.

- [ ] **Step 5: Re-run host tests**

Run:

```powershell
& 'C:\Users\35075\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe' -m unittest discover -s tests -p 'test_*.py'
```

Expected: `Ran 4 tests` and `OK`.

- [ ] **Step 6: Checkpoint**

Run:

```powershell
git status --short
```

Expected in current workspace: `fatal: not a git repository`. If git is initialized, run:

```powershell
git add mcu/dds_first_loop/User/main.c mcu/dds_first_loop/User/oled_view.*
git commit -m "feat: wire mcu first-loop application"
```

---

### Task 8: Wiring And Bring-Up Documentation

**Files:**
- Create: `docs/hardware_wiring_first_loop.md`

- [ ] **Step 1: Create wiring checklist**

Create `docs/hardware_wiring_first_loop.md` with this content:

```markdown
# DDS First Loop Wiring And Bring-Up

## MCU To FPGA UART

Default:

- MSPM0G3519 `PB4/TX1` -> FPGA `uart_rx`
- MSPM0G3519 `PB5/RX1` <- FPGA `uart_tx` reserved for future readback
- MCU GND -> FPGA GND

UART settings:

- 115200 baud
- 8 data bits
- no parity
- 1 stop bit

## FPGA To DAC904

Connect:

- FPGA `dac_data[13:0]` -> DAC904 data inputs
- FPGA `dac_clk` -> DAC904 clock/update input according to the actual DAC904 module schematic
- FPGA GND -> DAC module GND

The final FPGA pin assignment must follow the actual DAC904 board wiring.

## Bring-Up Order

1. Program FPGA alone.
2. Confirm default 1kHz output at DAC/analog output.
3. Power MCU and verify OLED starts.
4. Probe MCU TX while sending 1kHz command.
5. Connect MCU TX to FPGA RX.
6. Send 100Hz, 1kHz, 100kHz, 1MHz, 10MHz shortcuts.
7. Record measured frequency and relative error.

## Acceptance Frequency List

- 100Hz
- 200Hz
- 1kHz
- 10.1kHz
- 100kHz
- 1MHz
- 1.001MHz
- 10MHz
```

- [ ] **Step 2: Verify documentation content**

Run:

```powershell
Select-String -Path docs\hardware_wiring_first_loop.md -Pattern "PB4","PB5","DAC904","115200","10MHz"
```

Expected: all five terms are found.

- [ ] **Step 3: Final host verification**

Run:

```powershell
& 'C:\Users\35075\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe' -m unittest discover -s tests -p 'test_*.py'
Get-ChildItem fpga\rtl,fpga\generated,mcu\dds_first_loop\User,docs | Select-Object Name,Length
```

Expected: Python tests pass; FPGA, MCU, and docs files are listed.

- [ ] **Step 4: Checkpoint**

Run:

```powershell
git status --short
```

Expected in current workspace: `fatal: not a git repository`. If git is initialized, run:

```powershell
git add docs/hardware_wiring_first_loop.md
git commit -m "docs: add first-loop wiring checklist"
```

---

## Execution Notes

- Keep verification minimal unless the user explicitly asks for deeper checks. Use Python unit tests, static file checks, and short command-line inspections. Do not run large HDL simulations, Quartus synthesis, Keil builds, or long hardware-style verification loops in this workspace; leave those to the user or a separate explicit approval step.
- Do not add AM/FM/ASK/PSK during this plan.
- Do not tune analog output amplitude in firmware until the basic sine frequency path works.
- Do not replace the OLED adapter with board-specific calls until the driver names in the EVM examples are confirmed.
- Do not assign final FPGA pins until the actual DAC904 module wiring is visible.
- After the first-loop code exists, the next plan should cover board-specific keypad scanning and OLED driver integration if the EVM example names differ from the adapter assumptions.

## Plan Self-Review

- Spec coverage: covered first-loop SINE mode, FPGA 1kHz default, 100MHz DDS clock assumption, UART 115200 fixed frame, FTW calculation, OLED/keypad state, DAC904 parallel output, and bring-up frequency list.
- Scope gaps: board-specific final FPGA pin assignments, actual Quartus PLL IP generation, exact OLED draw function names, and exact keypad GPIO scan are intentionally deferred because they depend on board project/IP setup and physical wiring.
- Marker scan: no unfinished-work markers are used. Deferred hardware-dependent decisions are stated as explicit execution notes.
- Type consistency: `ftw` is 32-bit in Python, C, and FPGA; UART register payload is 24-bit; register names match between MCU and FPGA.
