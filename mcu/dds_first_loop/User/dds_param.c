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

uint32_t dds_clamp_am_frequency_hz(uint32_t freq_hz)
{
    uint32_t freq = dds_clamp_frequency_hz(freq_hz);
    if (freq < DDS_AM_MIN_FREQ_HZ) {
        return DDS_AM_MIN_FREQ_HZ;
    }
    return freq;
}

uint32_t dds_clamp_fm_frequency_hz(uint32_t freq_hz)
{
    uint32_t freq = dds_clamp_frequency_hz(freq_hz);
    if (freq < DDS_FM_MIN_FREQ_HZ) {
        return DDS_FM_MIN_FREQ_HZ;
    }
    return freq;
}

uint8_t dds_clamp_am_depth_percent(uint8_t depth_percent)
{
    if (depth_percent < 10u) {
        return 10u;
    }
    if (depth_percent > 100u) {
        return 100u;
    }
    return depth_percent;
}

uint8_t dds_normalize_fm_dev_sel(uint8_t fm_dev_sel)
{
    return fm_dev_sel ? 1u : 0u;
}

uint32_t dds_ftw_from_hz(uint32_t freq_hz)
{
    uint64_t freq = dds_clamp_frequency_hz(freq_hz);
    uint64_t numerator = (freq << 32) + (DDS_CLOCK_HZ / 2u);
    return (uint32_t)(numerator / DDS_CLOCK_HZ);
}

void dds_config_defaults(dds_config_t *config)
{
    if (config == 0) {
        return;
    }

    config->mode = DDS_MODE_SINE;
    config->ch1_freq_hz = DDS_DEFAULT_CH1_FREQ_HZ;
    config->ch2_freq_hz = DDS_DEFAULT_CH2_FREQ_HZ;
    config->amp = DDS_MAX_AMP;
    config->am_depth_percent = 50u;
    config->fm_dev_sel = 0u;
    config->baseband_enable = true;
}
