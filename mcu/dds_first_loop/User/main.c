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

static key_event_t key_char_to_event(char value)
{
    if (value >= '0' && value <= '9') {
        return (key_event_t)(KEY_0 + (value - '0'));
    }

    switch (value) {
    case 'A':
        return KEY_A;
    case 'B':
        return KEY_B;
    case 'C':
        return KEY_C;
    case 'D':
        return KEY_D;
    case '*':
        return KEY_STAR;
    case '#':
        return KEY_HASH;
    default:
        return KEY_NONE;
    }
}

static char keyboard_scan_raw(void)
{
    static const uint32_t h_pins[4] = {
        Keyboard_H1_PIN,
        Keyboard_H2_PIN,
        Keyboard_H3_PIN,
        Keyboard_H4_PIN,
    };
    static const uint32_t v_pins[4] = {
        Keyboard_V1_PIN,
        Keyboard_V2_PIN,
        Keyboard_V3_PIN,
        Keyboard_V4_PIN,
    };
    static const char key_map[16] = {
        '1', '4', '7', '*',
        '2', '5', '8', '0',
        '3', '6', '9', '#',
        'A', 'B', 'C', 'D',
    };
    uint8_t row;
    uint8_t col;

    DL_GPIO_setPins(Keyboard_PORT,
        Keyboard_H1_PIN | Keyboard_H2_PIN | Keyboard_H3_PIN | Keyboard_H4_PIN);

    for (row = 0u; row < 4u; row++) {
        DL_GPIO_setPins(Keyboard_PORT,
            Keyboard_H1_PIN | Keyboard_H2_PIN | Keyboard_H3_PIN | Keyboard_H4_PIN);
        DL_GPIO_clearPins(Keyboard_PORT, h_pins[row]);
        delay_cycles(5);

        for (col = 0u; col < 4u; col++) {
            if (DL_GPIO_readPins(Keyboard_PORT, v_pins[col]) == 0u) {
                DL_GPIO_setPins(Keyboard_PORT,
                    Keyboard_H1_PIN | Keyboard_H2_PIN | Keyboard_H3_PIN | Keyboard_H4_PIN);
                return key_map[col * 4u + row];
            }
        }
    }

    return '\0';
}

static key_event_t key_scan_once(void)
{
    static bool was_pressed = false;
    char value = keyboard_scan_raw();

    if (value == '\0') {
        was_pressed = false;
        return KEY_NONE;
    }

    if (was_pressed) {
        return KEY_NONE;
    }

    was_pressed = true;
    return key_char_to_event(value);
}

static void handle_key(key_event_t key)
{
    dds_config_t config;

    if (key >= KEY_0 && key <= KEY_9) {
        ui_state_digit(&g_ui, (uint8_t)(key - KEY_0));
        return;
    }

    switch (key) {
    case KEY_A: {
        ui_state_to_config(&g_ui, &config);
        if (fpga_uart_send_config(&config)) {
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
        ui_state_toggle_option(&g_ui);
        break;
    case KEY_STAR:
        ui_state_cycle_mode(&g_ui);
        break;
    default:
        break;
    }
}

int main(void)
{
    dds_config_t config;

    SYSCFG_DL_init();
    board_uart_init();
    delay_ms(500);

    ui_state_init(&g_ui);
    ui_state_to_config(&g_ui, &config);
    fpga_uart_send_config(&config);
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
