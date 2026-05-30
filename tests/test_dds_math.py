import unittest

from tools.dds_math import (
    DDS_CLOCK_HZ,
    FullDdsConfig,
    MODE_AM,
    MODE_ASK,
    MODE_CH2,
    MODE_FM,
    MODE_PSK,
    MODE_SINE,
    REG_AM_DEPTH,
    REG_BASEBAND_ENABLE,
    REG_CH1_FTW_HIGH8,
    REG_CH1_FTW_LOW24,
    REG_CH2_FTW_HIGH8,
    REG_CH2_FTW_LOW24,
    REG_COMMIT,
    REG_FM_DEV_SEL,
    REG_MODE,
    clamp_frequency_hz,
    clamp_am_frequency_hz,
    clamp_fm_frequency_hz,
    build_config_frames,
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

    def test_uart_frame_boundaries(self):
        self.assertEqual(
            encode_uart_frame(0x00, 0x000000),
            bytes([0, 0, 0, 0, 0xFF, 0xFF]),
        )
        self.assertEqual(
            encode_uart_frame(0xFF, 0xFFFFFF),
            bytes([0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF]),
        )

    def test_uart_frame_rejects_out_of_range_values(self):
        with self.assertRaises(ValueError):
            encode_uart_frame(-1, 0)
        with self.assertRaises(ValueError):
            encode_uart_frame(0x100, 0)
        with self.assertRaises(ValueError):
            encode_uart_frame(0, -1)
        with self.assertRaises(ValueError):
            encode_uart_frame(0, 0x1000000)

    def test_full_config_frames_send_all_registers_before_commit(self):
        config = FullDdsConfig(
            mode=MODE_AM,
            ch1_freq_hz=1_000_000,
            amp=0x2AAA,
            am_depth_percent=70,
            fm_dev_sel=1,
            ch2_freq_hz=10_000,
            baseband_enable=True,
        )

        frames = build_config_frames(config)

        expected_addrs = [
            REG_MODE,
            REG_CH1_FTW_LOW24,
            REG_CH1_FTW_HIGH8,
            0x04,
            REG_AM_DEPTH,
            REG_FM_DEV_SEL,
            REG_CH2_FTW_LOW24,
            REG_CH2_FTW_HIGH8,
            REG_BASEBAND_ENABLE,
            REG_COMMIT,
        ]
        self.assertEqual([frame[0] for frame in frames], expected_addrs)
        self.assertEqual(frames[0], encode_uart_frame(REG_MODE, MODE_AM))
        self.assertEqual(frames[4], encode_uart_frame(REG_AM_DEPTH, 70))
        self.assertEqual(frames[5], encode_uart_frame(REG_FM_DEV_SEL, 1))
        self.assertEqual(frames[-1], encode_uart_frame(REG_COMMIT, 1))

    def test_mode_specific_frequency_clamps_and_defaults(self):
        self.assertEqual(MODE_SINE, 0)
        self.assertEqual(MODE_AM, 1)
        self.assertEqual(MODE_FM, 2)
        self.assertEqual(MODE_ASK, 3)
        self.assertEqual(MODE_PSK, 4)
        self.assertEqual(MODE_CH2, 5)
        self.assertEqual(clamp_am_frequency_hz(100_000), 1_000_000)
        self.assertEqual(clamp_am_frequency_hz(20_000_000), 10_000_000)
        self.assertEqual(clamp_fm_frequency_hz(10_000), 100_000)
        self.assertEqual(clamp_fm_frequency_hz(20_000_000), 10_000_000)

        ask_frames = build_config_frames(FullDdsConfig(mode=MODE_ASK))
        psk_frames = build_config_frames(FullDdsConfig(mode=MODE_PSK))
        ask_low = ftw_from_hz(100_000) & 0x00FFFFFF
        self.assertEqual(ask_frames[1], encode_uart_frame(REG_CH1_FTW_LOW24, ask_low))
        self.assertEqual(psk_frames[8], encode_uart_frame(REG_BASEBAND_ENABLE, 1))

    def test_sine_table_bounds(self):
        table = generate_sine_table()
        self.assertEqual(len(table), 4096)
        self.assertTrue(all(isinstance(entry, int) for entry in table))
        self.assertEqual(min(table), 1)
        self.assertEqual(max(table), 16382)
        self.assertEqual(table[0], 8192)
        self.assertEqual(table[1024], 16382)
        self.assertEqual(table[2048], 8192)
        self.assertEqual(table[3072], 1)


if __name__ == "__main__":
    unittest.main()
