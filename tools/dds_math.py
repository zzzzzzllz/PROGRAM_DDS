import math
from dataclasses import dataclass

DDS_CLOCK_HZ = 100_000_000
PHASE_WIDTH = 32
SINE_DEPTH = 4096
DAC_BITS = 14
DAC_MAX = (1 << DAC_BITS) - 1
DAC_MID = 1 << (DAC_BITS - 1)
MIN_FREQ_HZ = 100
MAX_FREQ_HZ = 10_000_000
AM_MIN_FREQ_HZ = 1_000_000
FM_MIN_FREQ_HZ = 100_000

REG_MODE = 0x01
REG_CH1_FTW_LOW24 = 0x02
REG_CH1_FTW_HIGH8 = 0x03
REG_AMP = 0x04
REG_AM_DEPTH = 0x05
REG_FM_DEV_SEL = 0x06
REG_CH2_FTW_LOW24 = 0x07
REG_CH2_FTW_HIGH8 = 0x08
REG_BASEBAND_ENABLE = 0x09
REG_COMMIT = 0x0F

MODE_SINE = 0
MODE_AM = 1
MODE_FM = 2
MODE_ASK = 3
MODE_PSK = 4
MODE_CH2 = 5


def clamp_frequency_hz(freq_hz: int) -> int:
    freq = int(freq_hz)
    if freq < MIN_FREQ_HZ:
        return MIN_FREQ_HZ
    if freq > MAX_FREQ_HZ:
        return MAX_FREQ_HZ
    return freq


def clamp_am_frequency_hz(freq_hz: int) -> int:
    freq = clamp_frequency_hz(freq_hz)
    if freq < AM_MIN_FREQ_HZ:
        return AM_MIN_FREQ_HZ
    return freq


def clamp_fm_frequency_hz(freq_hz: int) -> int:
    freq = clamp_frequency_hz(freq_hz)
    if freq < FM_MIN_FREQ_HZ:
        return FM_MIN_FREQ_HZ
    return freq


def ftw_from_hz(freq_hz: int) -> int:
    freq = clamp_frequency_hz(freq_hz)
    return int((freq * (1 << PHASE_WIDTH) + DDS_CLOCK_HZ // 2) // DDS_CLOCK_HZ)


def ftw_low24(freq_hz: int) -> int:
    return ftw_from_hz(freq_hz) & 0x00FFFFFF


def ftw_high8(freq_hz: int) -> int:
    return (ftw_from_hz(freq_hz) >> 24) & 0xFF


@dataclass(frozen=True)
class FullDdsConfig:
    mode: int = MODE_SINE
    ch1_freq_hz: int = 1_000
    amp: int = DAC_MAX
    am_depth_percent: int = 50
    fm_dev_sel: int = 0
    ch2_freq_hz: int = 10_000
    baseband_enable: bool = True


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


def _clamp_depth(depth_percent: int) -> int:
    depth = int(depth_percent)
    if depth < 10:
        return 10
    if depth > 100:
        return 100
    return depth


def _mode_frequency(config: FullDdsConfig) -> int:
    if config.mode == MODE_AM:
        return clamp_am_frequency_hz(config.ch1_freq_hz)
    if config.mode == MODE_FM:
        return clamp_fm_frequency_hz(config.ch1_freq_hz)
    if config.mode in (MODE_ASK, MODE_PSK):
        return 100_000
    return clamp_frequency_hz(config.ch1_freq_hz)


def build_config_frames(config: FullDdsConfig) -> list[bytes]:
    ch1_freq = _mode_frequency(config)
    ch2_freq = clamp_frequency_hz(config.ch2_freq_hz)
    amp = max(0, min(DAC_MAX, int(config.amp)))
    fm_dev_sel = 1 if config.fm_dev_sel else 0
    baseband_enable = 1 if config.baseband_enable else 0

    return [
        encode_uart_frame(REG_MODE, int(config.mode) & 0xFF),
        encode_uart_frame(REG_CH1_FTW_LOW24, ftw_low24(ch1_freq)),
        encode_uart_frame(REG_CH1_FTW_HIGH8, ftw_high8(ch1_freq)),
        encode_uart_frame(REG_AMP, amp),
        encode_uart_frame(REG_AM_DEPTH, _clamp_depth(config.am_depth_percent)),
        encode_uart_frame(REG_FM_DEV_SEL, fm_dev_sel),
        encode_uart_frame(REG_CH2_FTW_LOW24, ftw_low24(ch2_freq)),
        encode_uart_frame(REG_CH2_FTW_HIGH8, ftw_high8(ch2_freq)),
        encode_uart_frame(REG_BASEBAND_ENABLE, baseband_enable),
        encode_uart_frame(REG_COMMIT, 1),
    ]


def generate_sine_table() -> list[int]:
    values: list[int] = []
    amplitude = DAC_MID - 1.5
    midpoint = DAC_MID - 0.5
    for idx in range(SINE_DEPTH):
        radians = 2.0 * math.pi * idx / SINE_DEPTH
        code = int(round(midpoint + amplitude * math.sin(radians)))
        values.append(max(0, min(DAC_MAX, code)))
    return values
