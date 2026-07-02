#include "bsp.h"

#define UART_TX_TIMEOUT_POLLS 10000u
#define KEY_SCAN_PERIOD_MS 50u
#define KEY_DEBOUNCE_TICKS 2u

#define DDS_FREQ_MIN_HZ 100u
#define DDS_FREQ_MAX_HZ 10000000u
#define DDS_FREQ_DEFAULT_HZ 100000u
#define DDS_STEP_DEFAULT_HZ 100u
#define DDS_SWEEP_START_HZ 100u
#define DDS_SWEEP_END_HZ 10000000u
#define DDS_SWEEP_INTERVAL_MS 500u
#define DDS_SWEEP_RATIO_DIVISOR 10u

typedef enum {
    DDS_MODE_CW = 0,
    DDS_MODE_AM,
    DDS_MODE_FM,
    DDS_MODE_ASK,
    DDS_MODE_PSK,
    DDS_MODE_COUNT,
} dds_mode_t;

typedef enum {
    KEY_ACTION_NONE = 0,
    KEY_ACTION_FREQ_UP,
    KEY_ACTION_FREQ_DOWN,
    KEY_ACTION_STEP_100HZ,
    KEY_ACTION_STEP_1KHZ,
    KEY_ACTION_STEP_10KHZ,
    KEY_ACTION_STEP_100KHZ,
    KEY_ACTION_STEP_1MHZ,
    KEY_ACTION_START,
    KEY_ACTION_STOP,
    KEY_ACTION_RESEND,
    KEY_ACTION_RESET,
    KEY_ACTION_MODE_NEXT,
    KEY_ACTION_PARAM_UP,
    KEY_ACTION_PARAM_DOWN,
    KEY_ACTION_SWEEP_TOGGLE,
} key_action_t;

typedef struct {
    dds_mode_t mode;
    uint32_t frequency_hz;
    uint32_t step_hz;
    uint32_t mode_param[DDS_MODE_COUNT];
    uint8_t output_enable;
    uint8_t sequence_id;
} dds_state_t;

static const uint32_t g_row_pins[4] = {
    Keyboard_H1_PIN,
    Keyboard_H2_PIN,
    Keyboard_H3_PIN,
    Keyboard_H4_PIN,
};

static const uint32_t g_col_pins[4] = {
    Keyboard_V1_PIN,
    Keyboard_V2_PIN,
    Keyboard_V3_PIN,
    Keyboard_V4_PIN,
};

static const char g_key_map[4][4] = {
    {'1', '2', '3', 'A'},
    {'4', '5', '6', 'B'},
    {'7', '8', '9', 'C'},
    {'*', '0', '#', 'D'},
};

static uint32_t g_frame_count;
static dds_state_t g_dds = {
    DDS_MODE_CW,
    DDS_FREQ_DEFAULT_HZ,
    DDS_STEP_DEFAULT_HZ,
    {0u, 500u, 1000u, 1000u, 1000u},
    0u,
    0u,
};
static char g_last_key = '-';
static char g_last_cmd = '-';
static bool g_key_down;
static bool g_last_uart_ok = true;
static bool g_sweep_enable;
static uint32_t g_sweep_elapsed_ms;

static void delay_ms_local(uint32_t ms)
{
    while (ms-- != 0u) {
        delay_cycles(CPUCLK_FREQ / 1000u);
    }
}

static bool uart_write_byte(uint8_t value)
{
    uint32_t polls;

    for (polls = 0u; polls < UART_TX_TIMEOUT_POLLS; polls++) {
        if (DL_UART_Main_transmitDataCheck(UART_0_INST, value)) {
            return true;
        }
    }

    return false;
}

static void uart_write_string(const char *text)
{
    while (*text != '\0') {
        if (!uart_write_byte((uint8_t)*text)) {
            g_last_uart_ok = false;
            return;
        }
        text++;
    }

    g_last_uart_ok = true;
}

static void append_char(char **cursor, char value)
{
    **cursor = value;
    (*cursor)++;
    **cursor = '\0';
}

static void append_string(char **cursor, const char *text)
{
    while (*text != '\0') {
        append_char(cursor, *text);
        text++;
    }
}

static void append_u32(char **cursor, uint32_t value)
{
    char digits[10];
    uint8_t count = 0u;

    if (value == 0u) {
        append_char(cursor, '0');
        return;
    }

    while (value != 0u) {
        digits[count++] = (char)('0' + (value % 10u));
        value /= 10u;
    }

    while (count != 0u) {
        append_char(cursor, digits[--count]);
    }
}

static void keyboard_rows_high(void)
{
    DL_GPIO_setPins(Keyboard_PORT,
        Keyboard_H1_PIN | Keyboard_H2_PIN | Keyboard_H3_PIN | Keyboard_H4_PIN);
}

static char keyboard_scan(void)
{
    uint8_t row;
    uint8_t col;

    for (row = 0u; row < 4u; row++) {
        keyboard_rows_high();
        DL_GPIO_clearPins(Keyboard_PORT, g_row_pins[row]);
        delay_cycles(CPUCLK_FREQ / 100000u);

        for (col = 0u; col < 4u; col++) {
            if (DL_GPIO_readPins(Keyboard_PORT, g_col_pins[col]) == 0u) {
                keyboard_rows_high();
                return g_key_map[row][col];
            }
        }
    }

    keyboard_rows_high();
    return '-';
}

static key_action_t key_to_action(char key)
{
    switch (key) {
        case '1':
            return KEY_ACTION_FREQ_UP;
        case '2':
            return KEY_ACTION_FREQ_DOWN;
        case '3':
            return KEY_ACTION_STEP_100HZ;
        case '4':
            return KEY_ACTION_STEP_1KHZ;
        case '5':
            return KEY_ACTION_STEP_10KHZ;
        case '6':
            return KEY_ACTION_STEP_100KHZ;
        case '7':
            return KEY_ACTION_STEP_1MHZ;
        case '8':
            return KEY_ACTION_SWEEP_TOGGLE;
        case '9':
            return KEY_ACTION_NONE;
        case 'A':
            return KEY_ACTION_START;
        case 'B':
            return KEY_ACTION_STOP;
        case 'C':
            return KEY_ACTION_RESEND;
        case 'D':
            return KEY_ACTION_RESET;
        case '*':
            return KEY_ACTION_MODE_NEXT;
        case '#':
            return KEY_ACTION_PARAM_UP;
        case '0':
            return KEY_ACTION_PARAM_DOWN;
        default:
            return KEY_ACTION_NONE;
    }
}

static void dds_reset_default(void)
{
    g_dds.mode = DDS_MODE_CW;
    g_dds.frequency_hz = DDS_FREQ_DEFAULT_HZ;
    g_dds.step_hz = DDS_STEP_DEFAULT_HZ;
    g_dds.mode_param[DDS_MODE_CW] = 0u;
    g_dds.mode_param[DDS_MODE_AM] = 500u;
    g_dds.mode_param[DDS_MODE_FM] = 1000u;
    g_dds.mode_param[DDS_MODE_ASK] = 1000u;
    g_dds.mode_param[DDS_MODE_PSK] = 1000u;
    g_dds.output_enable = 0u;
    g_sweep_enable = false;
    g_sweep_elapsed_ms = 0u;
}

static uint32_t dds_next_sweep_frequency(uint32_t frequency_hz)
{
    uint32_t next_frequency_hz;

    if (frequency_hz >= DDS_SWEEP_END_HZ) {
        return DDS_SWEEP_START_HZ;
    }

    next_frequency_hz = frequency_hz + (frequency_hz / DDS_SWEEP_RATIO_DIVISOR);
    if (next_frequency_hz > DDS_SWEEP_END_HZ || next_frequency_hz <= frequency_hz) {
        return DDS_SWEEP_START_HZ;
    }

    return next_frequency_hz;
}

static void dds_set_sweep_enabled(bool enable)
{
    g_sweep_enable = enable;
    g_sweep_elapsed_ms = 0u;

    if (enable) {
        g_dds.frequency_hz = DDS_SWEEP_START_HZ;
        g_dds.output_enable = 1u;
    }
}

static void dds_adjust_param(bool increase)
{
    uint32_t *param = &g_dds.mode_param[g_dds.mode];

    switch (g_dds.mode) {
        case DDS_MODE_AM:
            if (increase) {
                *param = (*param > 950u) ? 1000u : (*param + 50u);
            } else {
                *param = (*param < 50u) ? 0u : (*param - 50u);
            }
            break;
        case DDS_MODE_FM:
            if (increase) {
                *param = ((1000000u - *param) < g_dds.step_hz) ? 1000000u : (*param + g_dds.step_hz);
            } else {
                *param = (*param <= (100u + g_dds.step_hz)) ? 100u : (*param - g_dds.step_hz);
            }
            break;
        case DDS_MODE_ASK:
        case DDS_MODE_PSK:
            if (increase) {
                *param = ((100000u - *param) < g_dds.step_hz) ? 100000u : (*param + g_dds.step_hz);
            } else {
                *param = (*param <= (10u + g_dds.step_hz)) ? 10u : (*param - g_dds.step_hz);
            }
            break;
        case DDS_MODE_CW:
        default:
            *param = 0u;
            break;
    }
}

static void dds_apply_action(key_action_t action)
{
    switch (action) {
        case KEY_ACTION_FREQ_UP:
            if ((DDS_FREQ_MAX_HZ - g_dds.frequency_hz) < g_dds.step_hz) {
                g_dds.frequency_hz = DDS_FREQ_MAX_HZ;
            } else {
                g_dds.frequency_hz += g_dds.step_hz;
            }
            break;
        case KEY_ACTION_FREQ_DOWN:
            if (g_dds.frequency_hz <= (DDS_FREQ_MIN_HZ + g_dds.step_hz)) {
                g_dds.frequency_hz = DDS_FREQ_MIN_HZ;
            } else {
                g_dds.frequency_hz -= g_dds.step_hz;
            }
            break;
        case KEY_ACTION_STEP_100HZ:
            g_dds.step_hz = 100u;
            break;
        case KEY_ACTION_STEP_1KHZ:
            g_dds.step_hz = 1000u;
            break;
        case KEY_ACTION_STEP_10KHZ:
            g_dds.step_hz = 10000u;
            break;
        case KEY_ACTION_STEP_100KHZ:
            g_dds.step_hz = 100000u;
            break;
        case KEY_ACTION_STEP_1MHZ:
            g_dds.step_hz = 1000000u;
            break;
        case KEY_ACTION_START:
            g_dds.output_enable = 1u;
            break;
        case KEY_ACTION_STOP:
            g_dds.output_enable = 0u;
            g_sweep_enable = false;
            g_sweep_elapsed_ms = 0u;
            break;
        case KEY_ACTION_RESET:
            dds_reset_default();
            break;
        case KEY_ACTION_MODE_NEXT:
            g_dds.mode = (dds_mode_t)((g_dds.mode + 1u) % DDS_MODE_COUNT);
            break;
        case KEY_ACTION_PARAM_UP:
            dds_adjust_param(true);
            break;
        case KEY_ACTION_PARAM_DOWN:
            dds_adjust_param(false);
            break;
        case KEY_ACTION_SWEEP_TOGGLE:
            dds_set_sweep_enabled(!g_sweep_enable);
            break;
        case KEY_ACTION_RESEND:
        case KEY_ACTION_NONE:
        default:
            break;
    }
}

static const char *mode_name(dds_mode_t mode)
{
    switch (mode) {
        case DDS_MODE_CW:
            return "CW";
        case DDS_MODE_AM:
            return "AM";
        case DDS_MODE_FM:
            return "FM";
        case DDS_MODE_ASK:
            return "ASK";
        case DDS_MODE_PSK:
            return "PSK";
        default:
            return "?";
    }
}

static const char *action_name(key_action_t action)
{
    switch (action) {
        case KEY_ACTION_FREQ_UP:
            return "+FREQ";
        case KEY_ACTION_FREQ_DOWN:
            return "-FREQ";
        case KEY_ACTION_STEP_100HZ:
            return "STEP100";
        case KEY_ACTION_STEP_1KHZ:
            return "STEP1K";
        case KEY_ACTION_STEP_10KHZ:
            return "STEP10K";
        case KEY_ACTION_STEP_100KHZ:
            return "STEP100K";
        case KEY_ACTION_STEP_1MHZ:
            return "STEP1M";
        case KEY_ACTION_START:
            return "START";
        case KEY_ACTION_STOP:
            return "STOP";
        case KEY_ACTION_RESEND:
            return "RESEND";
        case KEY_ACTION_RESET:
            return "RESET";
        case KEY_ACTION_MODE_NEXT:
            return "MODE";
        case KEY_ACTION_PARAM_UP:
            return "+PARAM";
        case KEY_ACTION_PARAM_DOWN:
            return "-PARAM";
        case KEY_ACTION_SWEEP_TOGGLE:
            return "SWEEP";
        case KEY_ACTION_NONE:
        default:
            return "NONE";
    }
}

static void uart_send_state(char key, key_action_t action)
{
    char line[96];
    char *cursor = line;

    append_string(&cursor, "DDS ");
    append_string(&cursor, action_name(action));
    append_string(&cursor, " KEY=");
    append_char(&cursor, key);
    append_string(&cursor, " SEQ=");
    append_u32(&cursor, g_dds.sequence_id);
    append_string(&cursor, " MODE=");
    append_string(&cursor, mode_name(g_dds.mode));
    append_string(&cursor, " F=");
    append_u32(&cursor, g_dds.frequency_hz);
    append_string(&cursor, " STEP=");
    append_u32(&cursor, g_dds.step_hz);
    append_string(&cursor, " PARAM=");
    append_u32(&cursor, g_dds.mode_param[g_dds.mode]);
    append_string(&cursor, " OUT=");
    append_u32(&cursor, g_dds.output_enable);
    append_string(&cursor, "\r\n");

    uart_write_string(line);
    if (g_last_uart_ok) {
        g_frame_count++;
        g_dds.sequence_id++;
    }
}

static void oled_render(void)
{
    OLED_Clear();
    OLED_ShowString(0, 0, (u8 *)mode_name(g_dds.mode));
    OLED_ShowString(32, 0, g_dds.output_enable ? (u8 *)"ON" : (u8 *)"OFF");
    OLED_ShowString(64, 0, (u8 *)"K:");
    OLED_ShowChar(80, 0, g_key_down ? g_last_key : '-');
    OLED_ShowString(0, 2, (u8 *)"F:");
    OLED_ShowNum(16, 2, g_dds.frequency_hz, 8, 16);
    OLED_ShowString(0, 4, (u8 *)"P:");
    if (g_dds.mode == DDS_MODE_CW) {
        OLED_ShowChar(16, 4, '-');
    } else {
        OLED_ShowNum(16, 4, g_dds.mode_param[g_dds.mode], 8, 16);
    }
    OLED_ShowString(0, 6, g_last_uart_ok ? (u8 *)"TX:OK" : (u8 *)"TX:ER");
    OLED_ShowString(48, 6, (u8 *)"S:");
    OLED_ShowChar(64, 6, g_sweep_enable ? '1' : '0');
    OLED_ShowString(80, 6, (u8 *)"A:");
    OLED_ShowChar(96, 6, g_last_cmd);
}

static void dds_sweep_tick(void)
{
    if (!g_sweep_enable) {
        return;
    }

    g_sweep_elapsed_ms += KEY_SCAN_PERIOD_MS;
    if (g_sweep_elapsed_ms >= DDS_SWEEP_INTERVAL_MS) {
        g_sweep_elapsed_ms = 0u;
        g_dds.frequency_hz = dds_next_sweep_frequency(g_dds.frequency_hz);
        uart_send_state('8', KEY_ACTION_SWEEP_TOGGLE);
        oled_render();
    }
}

int main(void)
{
    char key;
    char stable_key = '-';
    char previous_stable_key = '-';
    char debounce_candidate = '-';
    uint8_t debounce_ticks = 0u;
    key_action_t action;

    SYSCFG_DL_init();
    delay_ms_local(200u);
    OLED_Init();
    OLED_Clear();
    oled_render();
    uart_send_state('-', KEY_ACTION_RESEND);
    oled_render();

    while (1) {
        key = keyboard_scan();

        if (key == debounce_candidate) {
            if (debounce_ticks < KEY_DEBOUNCE_TICKS) {
                debounce_ticks++;
            }
        } else {
            debounce_candidate = key;
            debounce_ticks = 0u;
        }

        if (debounce_ticks >= KEY_DEBOUNCE_TICKS) {
            stable_key = debounce_candidate;
        }

        g_key_down = (stable_key != '-');
        if (g_key_down) {
            g_last_key = stable_key;
        }

        if ((stable_key != '-') && (stable_key != previous_stable_key)) {
            action = key_to_action(stable_key);
            if (action != KEY_ACTION_NONE) {
                dds_apply_action(action);
                g_last_key = stable_key;
                g_last_cmd = stable_key;
                uart_send_state(stable_key, action);
            }
        }

        if (stable_key != previous_stable_key) {
            oled_render();
            previous_stable_key = stable_key;
        }

        delay_ms_local(KEY_SCAN_PERIOD_MS);
        dds_sweep_tick();
    }
}
