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
    amplitude = DAC_MID - 1.5
    midpoint = DAC_MID - 0.5
    for idx in range(SINE_DEPTH):
        radians = 2.0 * math.pi * idx / SINE_DEPTH
        code = int(round(midpoint + amplitude * math.sin(radians)))
        values.append(max(0, min(DAC_MAX, code)))
    return values
