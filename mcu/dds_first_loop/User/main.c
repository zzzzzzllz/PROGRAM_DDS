#include "bsp.h"
#include "dds_param.h"
#include "fpga_uart.h"
#include "key_map.h"
#include "oled_view.h"
#include "ui_state.h"

#ifndef FPGA_UART_INST
#define FPGA_UART_INST UART_0_INST
#endif

static ui_state_t g_ui;

#ifdef FPGA_UART_INST
static void board_uart_write_byte(uint8_t value)
{
    while (DL_UART_isBusy(FPGA_UART_INST)) {
    }
    DL_UART_transmitData(FPGA_UART_INST, value);
}
#endif

static void board_uart_init(void)
{
#ifdef FPGA_UART_INST
    fpga_uart_set_byte_writer(board_uart_write_byte);
#endif
}

static key_event_t key_scan_once(void)
{
    return KEY_NONE;
}

static void handle_key(key_event_t key)
{
    if (key >= KEY_0 && key <= KEY_9) {
        ui_state_digit(&g_ui, (uint8_t)(key - KEY_0));
        return;
    }

    switch (key) {
    case KEY_A: {
        uint32_t freq = ui_state_current_freq(&g_ui);
        uint32_t ftw = dds_ftw_from_hz(freq);
        if (fpga_uart_send_sine(ftw)) {
            ui_state_mark_sent(&g_ui);
        } else {
            ui_state_mark_send_error(&g_ui);
        }
        break;
    }
    case KEY_B:
        ui_state_clear(&g_ui);
        break;
    case KEY_C:
        ui_state_step(&g_ui, 100);
        break;
    case KEY_D:
        ui_state_step(&g_ui, -100);
        break;
    case KEY_HASH:
        ui_state_shortcut_next(&g_ui);
        break;
    case KEY_STAR:
        ui_state_home(&g_ui);
        break;
    default:
        break;
    }
}

int main(void)
{
    SYSCFG_DL_init();
    board_uart_init();
    delay_ms(500);
    fpga_uart_send_sine(dds_ftw_from_hz(200));

    ui_state_init(&g_ui);
    oled_view_init();
    oled_view_render(&g_ui);

    while (1) {
        key_event_t key = key_scan_once();
        if (key != KEY_NONE) {
            handle_key(key);
            oled_view_render(&g_ui);
        }
    }
}
