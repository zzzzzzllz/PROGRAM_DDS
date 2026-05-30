#ifndef FPGA_UART_H
#define FPGA_UART_H

#include <stdbool.h>
#include <stdint.h>

#define FPGA_REG_MODE      0x01u
#define FPGA_REG_FTW_LOW24 0x02u
#define FPGA_REG_FTW_HIGH8 0x03u
#define FPGA_REG_AMP       0x04u
#define FPGA_REG_COMMIT    0x0Fu
#define FPGA_MODE_SINE     0x00u

typedef void (*fpga_uart_byte_writer_t)(uint8_t value);

void fpga_uart_set_byte_writer(fpga_uart_byte_writer_t writer);
bool fpga_uart_is_ready(void);
bool fpga_uart_send_reg(uint8_t addr, uint32_t value24);
bool fpga_uart_send_sine(uint32_t ftw);

#endif
