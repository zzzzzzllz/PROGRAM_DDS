from pathlib import Path
import re
import unittest


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DELIVERY = PROJECT_ROOT / "dds_current_working_v1.1"
RTL = DELIVERY / "fpga" / "rtl"
MCU_MAIN = DELIVERY / "mcu" / "User" / "main.c"


class DdsV11RtlTest(unittest.TestCase):
    def test_delivery_folder_exists_with_current_project_layout(self):
        self.assertTrue((DELIVERY / "README.md").exists())
        self.assertTrue((DELIVERY / "mcu" / "Project" / "empty.uvprojx").exists())
        self.assertTrue((DELIVERY / "fpga" / "dds_mcu_text_fpga.qpf").exists())

    def test_am_fm_use_one_khz_sine_modulation_not_baseband_toggle(self):
        modulator = (RTL / "dds_modulator.v").read_text(encoding="utf-8")

        self.assertIn("MOD_1KHZ_FTW", modulator)
        self.assertIn("mod_sine_signed", modulator)
        self.assertIn("am_gain_q14", modulator)
        self.assertIn("fm_offset_ftw", modulator)

        am_block = re.search(r"MODE_AM: begin(?P<body>.*?)end", modulator, re.S)
        fm_block = re.search(r"MODE_FM: begin(?P<body>.*?)end", modulator, re.S)
        self.assertIsNotNone(am_block)
        self.assertIsNotNone(fm_block)
        self.assertNotIn("baseband_bit", am_block.group("body"))
        self.assertNotIn("baseband_bit", fm_block.group("body"))

    def test_ask_psk_baseband_is_exported_to_scope_pin(self):
        top = (RTL / "top_dds.v").read_text(encoding="utf-8")
        ctrl = (RTL / "ctrl_regs.v").read_text(encoding="utf-8")
        qsf = (DELIVERY / "fpga" / "dds_mcu_text_fpga.qsf").read_text(encoding="utf-8")
        readme = (DELIVERY / "README.md").read_text(encoding="utf-8")

        self.assertIn("output wire        baseband_scope", top)
        self.assertIn("assign baseband_scope = baseband_bit", top)
        self.assertIn("config_mode == MODE_ASK || config_mode == MODE_PSK", ctrl)
        self.assertIn("set_location_assignment PIN_T14 -to baseband_scope", qsf)
        self.assertIn("baseband_scope", readme)

    def test_ask_psk_param_uses_selected_frequency_step(self):
        main = MCU_MAIN.read_text(encoding="utf-8")
        ask_psk_block = re.search(
            r"case DDS_MODE_ASK:\s+case DDS_MODE_PSK:(?P<body>.*?)break;",
            main,
            re.S,
        )

        self.assertIsNotNone(ask_psk_block)
        self.assertIn("g_dds.step_hz", ask_psk_block.group("body"))
        self.assertNotIn("+ 100u", ask_psk_block.group("body"))
        self.assertNotIn("- 100u", ask_psk_block.group("body"))

    def test_key_8_toggles_mcu_sweep_mode(self):
        main = MCU_MAIN.read_text(encoding="utf-8")
        key_8_block = re.search(r"case '8':(?P<body>.*?)case '9':", main, re.S)

        self.assertIsNotNone(key_8_block)
        self.assertIn("KEY_ACTION_SWEEP_TOGGLE", key_8_block.group("body"))
        self.assertIn("case KEY_ACTION_SWEEP_TOGGLE:", main)
        self.assertIn('return "SWEEP";', main)

    def test_mcu_sweep_uses_requested_range_interval_and_ratio(self):
        main = MCU_MAIN.read_text(encoding="utf-8")

        self.assertIn("#define DDS_SWEEP_START_HZ 100u", main)
        self.assertIn("#define DDS_SWEEP_END_HZ 10000000u", main)
        self.assertIn("#define DDS_SWEEP_INTERVAL_MS 500u", main)
        self.assertIn("#define DDS_SWEEP_RATIO_DIVISOR 10u", main)

        next_freq_block = re.search(
            r"static uint32_t dds_next_sweep_frequency\(uint32_t frequency_hz\)"
            r"\s*\{(?P<body>.*?)\n\}",
            main,
            re.S,
        )
        self.assertIsNotNone(next_freq_block)
        self.assertIn("frequency_hz + (frequency_hz / DDS_SWEEP_RATIO_DIVISOR)", next_freq_block.group("body"))
        self.assertIn("DDS_SWEEP_START_HZ", next_freq_block.group("body"))
        self.assertIn("DDS_SWEEP_END_HZ", next_freq_block.group("body"))

    def test_stop_and_reset_disable_mcu_sweep(self):
        main = MCU_MAIN.read_text(encoding="utf-8")
        stop_block = re.search(r"case KEY_ACTION_STOP:(?P<body>.*?)break;", main, re.S)
        reset_block = re.search(r"static void dds_reset_default\(void\)\s*\{(?P<body>.*?)\n\}", main, re.S)

        self.assertIsNotNone(stop_block)
        self.assertIsNotNone(reset_block)
        self.assertIn("g_sweep_enable = false;", stop_block.group("body"))
        self.assertIn("g_sweep_enable = false;", reset_block.group("body"))


if __name__ == "__main__":
    unittest.main()
