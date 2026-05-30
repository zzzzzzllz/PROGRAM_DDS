#include "oled_view.h"

#include <stdio.h>

static char g_line0[24];
static char g_line1[24];
static char g_line2[24];

void oled_view_init(void)
{
    g_line0[0] = '\0';
    g_line1[0] = '\0';
    g_line2[0] = '\0';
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

    snprintf(g_line0, sizeof(g_line0), "MODE: SINE");
    snprintf(g_line1, sizeof(g_line1), "FREQ: %luHz", (unsigned long)state->freq_hz);
    snprintf(g_line2, sizeof(g_line2), "SEND: %s", send_text);

    /*
     * Board OLED driver names are not enabled in the copied empty project yet.
     * Replace this adapter body with clear/draw/update calls after OLED pins and
     * driver files are confirmed.
     */
    (void)g_line0;
    (void)g_line1;
    (void)g_line2;
}
