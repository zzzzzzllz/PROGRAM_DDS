#ifndef DDS_PARAM_H
#define DDS_PARAM_H

#include <stdint.h>

#define DDS_CLOCK_HZ 100000000u
#define DDS_MIN_FREQ_HZ 100u
#define DDS_MAX_FREQ_HZ 10000000u

uint32_t dds_clamp_frequency_hz(uint32_t freq_hz);
uint32_t dds_ftw_from_hz(uint32_t freq_hz);

#endif
