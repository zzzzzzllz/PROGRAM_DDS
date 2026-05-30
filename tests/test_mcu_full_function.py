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

    def test_main_scans_reference_keyboard_matrix(self):
        source = (USER / "main.c").read_text(encoding="utf-8")

        for name in (
            "Keyboard_H1_PIN",
            "Keyboard_H2_PIN",
            "Keyboard_H3_PIN",
            "Keyboard_H4_PIN",
            "Keyboard_V1_PIN",
            "Keyboard_V2_PIN",
            "Keyboard_V3_PIN",
            "Keyboard_V4_PIN",
            "DL_GPIO_clearPins",
            "DL_GPIO_readPins",
            "key_char_to_event",
        ):
            self.assertIn(name, source)
        self.assertNotIn("return KEY_NONE;\n}", source)

    def test_oled_driver_is_connected_to_view_and_project(self):
        bsp = (PROJECT_ROOT / "mcu" / "dds_first_loop" / "BSP" / "bsp.h").read_text(encoding="utf-8")
        view = (USER / "oled_view.c").read_text(encoding="utf-8")
        project = (PROJECT_ROOT / "mcu" / "dds_first_loop" / "Project" / "empty.uvprojx").read_text(encoding="utf-8")

        self.assertIn("spi0_oled.h", bsp)
        self.assertIn("OLED_Init()", view)
        self.assertIn("OLED_Clear()", view)
        self.assertIn("OLED_ShowString", view)
        self.assertIn("spi0_oled.c", project)
        self.assertIn("..\\BSP\\OLED", project)

    def test_syscfg_declares_keyboard_oled_and_spi(self):
        syscfg = (USER / "config.syscfg").read_text(encoding="utf-8")
        header = (USER / "ti_msp_dl_config.h").read_text(encoding="utf-8")

        for text in (
            'GPIO1.$name                         = "OLED"',
            'GPIO2.$name                              = "Keyboard"',
            'SPI1.$name                      = "SPI_0"',
            'GPIO2.associatedPins[0].pin.$assign      = "PB6"',
            'GPIO2.associatedPins[4].pin.$assign      = "PB20"',
            'SPI1.peripheral.sclkPin.$assign = "PB3"',
            'SPI1.peripheral.mosiPin.$assign = "PB2"',
        ):
            self.assertIn(text, syscfg)
        for name in ("OLED_RES_PIN", "OLED_DC_PIN", "OLED_CS_PIN", "SPI_0_INST", "Keyboard_H1_PIN", "Keyboard_V4_PIN"):
            self.assertIn(name, header)


if __name__ == "__main__":
    unittest.main()
