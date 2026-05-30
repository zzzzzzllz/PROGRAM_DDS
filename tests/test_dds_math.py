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
