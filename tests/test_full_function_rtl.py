from pathlib import Path
import re
import unittest


PROJECT_ROOT = Path(__file__).resolve().parents[1]
RTL = PROJECT_ROOT / "fpga" / "rtl"
QSF = PROJECT_ROOT / "top_dds.qsf"


class FullFunctionRtlTest(unittest.TestCase):
    def test_uart_accepts_full_function_register_addresses(self):
        source = (RTL / "uart_rx_frame.v").read_text(encoding="utf-8")

        for addr in ("8'h05", "8'h06", "8'h07", "8'h08", "8'h09"):
            self.assertIn(addr, source)

    def test_ctrl_regs_exposes_full_active_register_bank(self):
        source = (RTL / "ctrl_regs.v").read_text(encoding="utf-8")

        for name in (
            "REG_AM_DEPTH",
            "REG_FM_DEV_SEL",
            "REG_CH2_FTW_LOW24",
            "REG_CH2_FTW_HIGH8",
            "REG_BASEBAND_ENABLE",
            "active_am_depth",
            "active_fm_dev_sel",
            "active_ch2_ftw",
            "active_baseband_enable",
            "pending_am_depth",
            "pending_fm_dev_sel",
            "pending_ch2_ftw",
            "pending_baseband_enable",
        ):
            self.assertIn(name, source)

    def test_ctrl_regs_reset_defaults_and_commit_full_bank(self):
        source = (RTL / "ctrl_regs.v").read_text(encoding="utf-8")

        self.assertIn("FTW_10KHZ", source)
        self.assertRegex(source, re.compile(r"active_am_depth\s+<=\s+8'd50"))
        self.assertRegex(source, re.compile(r"active_fm_dev_sel\s+<=\s+1'b0"))
        self.assertRegex(source, re.compile(r"active_baseband_enable\s+<=\s+1'b1"))
        self.assertIn("active_ch2_ftw <= pending_ch2_ftw", source)
        self.assertIn("active_am_depth <= pending_am_depth", source)
        self.assertIn("active_fm_dev_sel <= pending_fm_dev_sel", source)
        self.assertIn("active_baseband_enable <= pending_baseband_enable", source)

    def test_baseband_generator_and_modulator_modules_exist(self):
        baseband = RTL / "baseband_gen.v"
        modulator = RTL / "dds_modulator.v"

        self.assertTrue(baseband.exists())
        self.assertTrue(modulator.exists())
        self.assertIn("parameter integer CLK_HZ = 100000000", baseband.read_text(encoding="utf-8"))
        self.assertIn("parameter integer BIT_RATE = 10000", baseband.read_text(encoding="utf-8"))
        mod_source = modulator.read_text(encoding="utf-8")
        for name in ("MODE_SINE", "MODE_AM", "MODE_FM", "MODE_ASK", "MODE_PSK", "MODE_CH2"):
            self.assertIn(name, mod_source)
        self.assertIn("fm_dev_ftw", mod_source)
        self.assertIn("baseband_bit", mod_source)

    def test_top_wires_full_modulation_path(self):
        source = (RTL / "top_dds.v").read_text(encoding="utf-8")

        for name in (
            "u_baseband",
            "u_modulator",
            "ch1_sine_code",
            "mod_sine_code",
            "ch2_sine_code",
            "active_am_depth",
            "active_fm_dev_sel",
            "active_ch2_ftw",
            "active_baseband_enable",
        ):
            self.assertIn(name, source)

    def test_quartus_project_references_full_function_rtl(self):
        source = QSF.read_text(encoding="utf-8")

        self.assertIn("set_global_assignment -name VERILOG_FILE fpga/rtl/baseband_gen.v", source)
        self.assertIn("set_global_assignment -name VERILOG_FILE fpga/rtl/dds_modulator.v", source)


if __name__ == "__main__":
    unittest.main()
