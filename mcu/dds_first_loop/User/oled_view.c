#include "oled_view.h"

#include <stdio.h>
#include "spi0_oled.h"

static char g_line0[24];
static char g_line1[24];
static char g_line2[24];

void oled_view_init(void)
{
    g_line0[0] = '\0';
    g_line1[0] = '\0';
    g_line2[0] = '\0';
    OLED_Init();
    OLED_Clear();
}

void oled_view_render(const ui_state_t *state)
{
    const char *send_text = "IDLE";

    if (state->send_state == UI_SEND_OK) {
        send_text = "OK";
    } else if (state->send_state == UI_SEND_EDITED) {
        send_text = "EDIT";
    } else if (state->send_state == UI_SEND_ERROR) {
        send_text = "ERR";
    }

    switch (state->mode) {
    case DDS_MODE_AM:
        snprintf(g_line0, sizeof(g_line0), "MODE: AM");
        snprintf(g_line1, sizeof(g_line1), "FC: %luHz", (unsigned long)state->freq_hz);
        snprintf(g_line2, sizeof(g_line2), "DEPTH: %u%% %s", state->am_depth_percent, send_text);
        break;
    case DDS_MODE_FM:
        snprintf(g_line0, sizeof(g_line0), "MODE: FM");
        snprintf(g_line1, sizeof(g_line1), "FC: %luHz", (unsigned long)state->freq_hz);
        snprintf(g_line2, sizeof(g_line2), "DEV: %ukHz %s", state->fm_dev_sel ? 10u : 5u, send_text);
        break;
    case DDS_MODE_ASK:
        snprintf(g_line0, sizeof(g_line0), "MODE: ASK");
        snprintf(g_line1, sizeof(g_line1), "FC: %luHz", (unsigned long)DDS_DIGITAL_CARRIER_HZ);
        snprintf(g_line2, sizeof(g_line2), "BB: 10kbps %s", send_text);
        break;
    case DDS_MODE_PSK:
        snprintf(g_line0, sizeof(g_line0), "MODE: PSK");
        snprintf(g_line1, sizeof(g_line1), "FC: %luHz", (unsigned long)DDS_DIGITAL_CARRIER_HZ);
        snprintf(g_line2, sizeof(g_line2), "BB: 10kbps %s", send_text);
        break;
    case DDS_MODE_CH2:
        snprintf(g_line0, sizeof(g_line0), "MODE: CH2");
        snprintf(g_line1, sizeof(g_line1), "CH1: %luHz", (unsigned long)state->freq_hz);
        snprintf(g_line2, sizeof(g_line2), "CH2: %luHz %s", (unsigned long)state->ch2_freq_hz, send_text);
        break;
    case DDS_MODE_SINE:
    default:
        snprintf(g_line0, sizeof(g_line0), "MODE: SINE");
        snprintf(g_line1, sizeof(g_line1), "FREQ: %luHz", (unsigned long)state->freq_hz);
        snprintf(g_line2, sizeof(g_line2), "SEND: %s", send_text);
        break;
    }

    /*
     * The referenced SSD1306 driver uses page coordinates, so rows are 0, 2,
     * and 4 for three 16-pixel text lines.
     */
    OLED_Clear();
    OLED_ShowString(0, 0, (u8 *)g_line0);
    OLED_ShowString(0, 2, (u8 *)g_line1);
    OLED_ShowString(0, 4, (u8 *)g_line2);
}
