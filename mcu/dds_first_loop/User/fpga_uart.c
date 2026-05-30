#include "fpga_uart.h"

static fpga_uart_byte_writer_t s_byte_writer;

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
