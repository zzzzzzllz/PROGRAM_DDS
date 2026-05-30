#ifndef UI_STATE_H
#define UI_STATE_H

#include <stdbool.h>
#include <stdint.h>

#include "dds_param.h"

typedef enum {
    UI_SEND_IDLE = 0,
    UI_SEND_OK = 1,
    UI_SEND_EDITED = 2,
    UI_SEND_ERROR = 3
} ui_send_state_t;

typedef struct {
    dds_mode_t mode;
    uint32_t freq_hz;
    uint32_t ch2_freq_hz;
    uint32_t edit_value;
    bool editing;
    uint8_t shortcut_index;
    uint8_t am_depth_percent;
    uint8_t fm_dev_sel;
    bool baseband_enable;
    ui_send_state_t send_state;
} ui_state_t;

void ui_state_init(ui_state_t *state);
void ui_state_digit(ui_state_t *state, uint8_t digit);
void ui_state_clear(ui_state_t *state);
void ui_state_step(ui_state_t *state, int32_t delta_hz);
void ui_state_shortcut_next(ui_state_t *state);
void ui_state_home(ui_state_t *state);
void ui_state_cycle_mode(ui_state_t *state);
void ui_state_toggle_option(ui_state_t *state);
uint32_t ui_state_current_freq(const ui_state_t *state);
void ui_state_to_config(const ui_state_t *state, dds_config_t *config);
void ui_state_mark_sent(ui_state_t *state);
void ui_state_mark_send_error(ui_state_t *state);

#endif
