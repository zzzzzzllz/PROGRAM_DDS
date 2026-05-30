#ifndef DDS_PARAM_H
#define DDS_PARAM_H

#include <stdbool.h>
#include <stdint.h>

#define DDS_CLOCK_HZ 100000000u
#define DDS_MIN_FREQ_HZ 100u
#define DDS_MAX_FREQ_HZ 10000000u
#define DDS_AM_MIN_FREQ_HZ 1000000u
#define DDS_FM_MIN_FREQ_HZ 100000u
#define DDS_DEFAULT_CH1_FREQ_HZ 1000u
#define DDS_DEFAULT_CH2_FREQ_HZ 10000u
#define DDS_DIGITAL_CARRIER_HZ 100000u
#define DDS_MAX_AMP 0x3FFFu

typedef enum {
    DDS_MODE_SINE = 0,
    DDS_MODE_AM = 1,
    DDS_MODE_FM = 2,
    DDS_MODE_ASK = 3,
    DDS_MODE_PSK = 4,
    DDS_MODE_CH2 = 5
} dds_mode_t;

typedef struct {
    dds_mode_t mode;
    uint32_t ch1_freq_hz;
    uint32_t ch2_freq_hz;
    uint16_t amp;
    uint8_t am_depth_percent;
    uint8_t fm_dev_sel;
    bool baseband_enable;
} dds_config_t;

uint32_t dds_clamp_frequency_hz(uint32_t freq_hz);
uint32_t dds_clamp_am_frequency_hz(uint32_t freq_hz);
uint32_t dds_clamp_fm_frequency_hz(uint32_t freq_hz);
uint8_t dds_clamp_am_depth_percent(uint8_t depth_percent);
uint8_t dds_normalize_fm_dev_sel(uint8_t fm_dev_sel);
uint32_t dds_ftw_from_hz(uint32_t freq_hz);
void dds_config_defaults(dds_config_t *config);

#endif
