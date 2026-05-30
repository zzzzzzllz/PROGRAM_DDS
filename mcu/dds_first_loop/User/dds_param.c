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
