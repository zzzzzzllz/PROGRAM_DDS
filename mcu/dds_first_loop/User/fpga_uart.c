#include "fpga_uart.h"

static fpga_uart_byte_writer_t s_byte_writer;

static uint8_t fpga_mode_from_dds_mode(dds_mode_t mode)
{
    switch (mode) {
    case DDS_MODE_AM:
        return FPGA_MODE_AM;
    case DDS_MODE_FM:
        return FPGA_MODE_FM;
    case DDS_MODE_ASK:
        return FPGA_MODE_ASK;
    case DDS_MODE_PSK:
        return FPGA_MODE_PSK;
    case DDS_MODE_CH2:
        return FPGA_MODE_CH2;
    case DDS_MODE_SINE:
    default:
        return FPGA_MODE_SINE;
    }
}

void fpga_uart_set_byte_writer(fpga_uart_byte_writer_t writer)
{
    s_byte_writer = writer;
}

bool fpga_uart_is_ready(void)
{
    return s_byte_writer != 0;
}

bool fpga_uart_send_reg(uint8_t addr, uint32_t value24)
{
    fpga_uart_byte_writer_t writer = s_byte_writer;

    if (writer == 0) {
        return false;
    }

    writer(addr);
    writer((uint8_t)(value24 & 0xFFu));
    writer((uint8_t)((value24 >> 8) & 0xFFu));
    writer((uint8_t)((value24 >> 16) & 0xFFu));
    writer(0xFFu);
    writer(0xFFu);
    return true;
}

bool fpga_uart_send_sine(uint32_t ftw)
{
    if (!fpga_uart_send_reg(FPGA_REG_MODE, FPGA_MODE_SINE)) {
        return false;
    }
    if (!fpga_uart_send_reg(FPGA_REG_FTW_LOW24, ftw & 0x00FFFFFFu)) {
        return false;
    }
    if (!fpga_uart_send_reg(FPGA_REG_FTW_HIGH8, (ftw >> 24) & 0xFFu)) {
        return false;
    }
    if (!fpga_uart_send_reg(FPGA_REG_AMP, 0x003FFFu)) {
        return false;
    }
    return fpga_uart_send_reg(FPGA_REG_COMMIT, 0x000001u);
}

bool fpga_uart_send_config(const dds_config_t *config)
{
    uint32_t ch1_freq_hz;
    uint32_t ch2_freq_hz;
    uint32_t ch1_ftw;
    uint32_t ch2_ftw;
    uint32_t amp;
    uint8_t mode;

    if (config == 0) {
        return false;
    }

    ch1_freq_hz = config->ch1_freq_hz;
    if (config->mode == DDS_MODE_AM) {
        ch1_freq_hz = dds_clamp_am_frequency_hz(config->ch1_freq_hz);
    } else if (config->mode == DDS_MODE_FM) {
        ch1_freq_hz = dds_clamp_fm_frequency_hz(config->ch1_freq_hz);
    } else if (config->mode == DDS_MODE_ASK || config->mode == DDS_MODE_PSK) {
        ch1_freq_hz = DDS_DIGITAL_CARRIER_HZ;
    } else {
        ch1_freq_hz = dds_clamp_frequency_hz(config->ch1_freq_hz);
    }

    ch2_freq_hz = dds_clamp_frequency_hz(config->ch2_freq_hz);
    ch1_ftw = dds_ftw_from_hz(ch1_freq_hz);
    ch2_ftw = dds_ftw_from_hz(ch2_freq_hz);
    amp = config->amp;
    if (amp > DDS_MAX_AMP) {
        amp = DDS_MAX_AMP;
    }
    mode = fpga_mode_from_dds_mode(config->mode);

    if (!fpga_uart_send_reg(FPGA_REG_MODE, mode)) {
        return false;
    }
    if (!fpga_uart_send_reg(FPGA_REG_FTW_LOW24, ch1_ftw & 0x00FFFFFFu)) {
        return false;
    }
    if (!fpga_uart_send_reg(FPGA_REG_FTW_HIGH8, (ch1_ftw >> 24) & 0xFFu)) {
        return false;
    }
    if (!fpga_uart_send_reg(FPGA_REG_AMP, amp)) {
        return false;
    }
    if (!fpga_uart_send_reg(FPGA_REG_AM_DEPTH, dds_clamp_am_depth_percent(config->am_depth_percent))) {
        return false;
    }
    if (!fpga_uart_send_reg(FPGA_REG_FM_DEV_SEL, dds_normalize_fm_dev_sel(config->fm_dev_sel))) {
        return false;
    }
    if (!fpga_uart_send_reg(FPGA_REG_CH2_FTW_LOW24, ch2_ftw & 0x00FFFFFFu)) {
        return false;
    }
    if (!fpga_uart_send_reg(FPGA_REG_CH2_FTW_HIGH8, (ch2_ftw >> 24) & 0xFFu)) {
        return false;
    }
    if (!fpga_uart_send_reg(FPGA_REG_BASEBAND_ENABLE, config->baseband_enable ? 1u : 0u)) {
        return false;
    }
    return fpga_uart_send_reg(FPGA_REG_COMMIT, 0x000001u);
}
