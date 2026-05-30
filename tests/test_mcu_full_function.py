from pathlib import Path
import unittest


PROJECT_ROOT = Path(__file__).resolve().parents[1]
USER = PROJECT_ROOT / "mcu" / "dds_first_loop" / "User"


class McuFullFunctionTest(unittest.TestCase):
    def test_dds_param_declares_full_config_model(self):
        header = (USER / "dds_param.h").read_text(encoding="utf-8")
        source = (USER / "dds_param.c").read_text(encoding="utf-8")

        for name in (
            "dds_mode_t",
            "DDS_MODE_SINE",
            "DDS_MODE_AM",
            "DDS_MODE_FM",
            "DDS_MODE_ASK",
            "DDS_MODE_PSK",
            "DDS_MODE_CH2",
            "dds_config_t",
            "dds_config_defaults",
            "dds_clamp_am_frequency_hz",
            "dds_clamp_fm_frequency_hz",
            "dds_clamp_am_depth_percent",
        ):
            self.assertIn(name, header + source)

    def test_fpga_uart_declares_full_register_map_and_sender(self):
        header = (USER / "fpga_uart.h").read_text(encoding="utf-8")
        source = (USER / "fpga_uart.c").read_text(encoding="utf-8")

        for name in (
            "FPGA_REG_AM_DEPTH",
            "FPGA_REG_FM_DEV_SEL",
            "FPGA_REG_CH2_FTW_LOW24",
            "FPGA_REG_CH2_FTW_HIGH8",
            "FPGA_REG_BASEBAND_ENABLE",
            "FPGA_MODE_AM",
            "FPGA_MODE_FM",
            "FPGA_MODE_ASK",
            "FPGA_MODE_PSK",
            "FPGA_MODE_CH2",
            "fpga_uart_send_config",
        ):
            self.assertIn(name, header + source)

    def test_fpga_uart_full_config_send_sequence_contains_commit_last(self):
        source = (USER / "fpga_uart.c").read_text(encoding="utf-8")

        self.assertIn("dds_config_t", source)
        self.assertIn("ch1_ftw = dds_ftw_from_hz(ch1_freq_hz)", source)
        self.assertIn("ch2_ftw = dds_ftw_from_hz(ch2_freq_hz)", source)
        self.assertIn("FPGA_REG_BASEBAND_ENABLE", source)
        self.assertIn("FPGA_REG_COMMIT", source)
        self.assertLess(source.rfind("FPGA_REG_BASEBAND_ENABLE"), source.rfind("FPGA_REG_COMMIT"))

    def test_ui_state_exposes_full_function_controls(self):
        header = (USER / "ui_state.h").read_text(encoding="utf-8")
        source = (USER / "ui_state.c").read_text(encoding="utf-8")

        for name in (
            "ui_state_cycle_mode",
            "ui_state_toggle_option",
            "ui_state_to_config",
            "am_depth_percent",
            "fm_dev_sel",
            "baseband_enable",
            "DDS_MODE_CH2",
        ):
            self.assertIn(name, header + source)

    def test_oled_view_contains_mode_specific_labels(self):
        source = (USER / "oled_view.c").read_text(encoding="utf-8")

        for label in ("MODE: SINE", "MODE: AM", "MODE: FM", "MODE: ASK", "MODE: PSK", "MODE: CH2"):
            self.assertIn(label, source)
        for label in ("DEPTH:", "DEV:", "BB:", "CH2:"):
            self.assertIn(label, source)

    def test_main_uses_full_config_sender_and_mode_controls(self):
        source = (USER / "main.c").read_text(encoding="utf-8")

        self.assertIn("ui_state_to_config", source)
        self.assertIn("fpga_uart_send_config", source)
        self.assertIn("ui_state_cycle_mode", source)
        self.assertIn("ui_state_toggle_option", source)


if __name__ == "__main__":
    unittest.main()
