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
