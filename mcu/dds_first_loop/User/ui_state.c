#include "ui_state.h"
#include "dds_param.h"

static const uint32_t k_shortcuts[] = {
    100u,
    200u,
    1000u,
    10100u,
    100000u,
    1000000u,
    1001000u,
    10000000u,
};

void ui_state_init(ui_state_t *state)
{
    state->freq_hz = 1000u;
    state->edit_value = 0u;
    state->editing = false;
    state->shortcut_index = 2u;
    state->send_state = UI_SEND_IDLE;
}

void ui_state_digit(ui_state_t *state, uint8_t digit)
{
    if (digit > 9u) {
        return;
    }
    if (!state->editing) {
        state->edit_value = 0u;
        state->editing = true;
    }
    if (state->edit_value <= 9999999u) {
        state->edit_value = state->edit_value * 10u + digit;
    }
    state->freq_hz = dds_clamp_frequency_hz(state->edit_value);
    state->send_state = UI_SEND_EDITED;
}

void ui_state_clear(ui_state_t *state)
{
    state->edit_value = 0u;
    state->editing = false;
    state->freq_hz = 1000u;
    state->send_state = UI_SEND_EDITED;
}

void ui_state_step(ui_state_t *state, int32_t delta_hz)
{
    int64_t next = (int64_t)state->freq_hz + (int64_t)delta_hz;
    if (next < (int64_t)DDS_MIN_FREQ_HZ) {
        next = (int64_t)DDS_MIN_FREQ_HZ;
    } else if (next > (int64_t)DDS_MAX_FREQ_HZ) {
        next = (int64_t)DDS_MAX_FREQ_HZ;
    }
    state->freq_hz = dds_clamp_frequency_hz((uint32_t)next);
    state->edit_value = state->freq_hz;
    state->editing = false;
    state->send_state = UI_SEND_EDITED;
}

void ui_state_shortcut_next(ui_state_t *state)
{
    state->shortcut_index = (uint8_t)((state->shortcut_index + 1u) % (sizeof(k_shortcuts) / sizeof(k_shortcuts[0])));
    state->freq_hz = k_shortcuts[state->shortcut_index];
    state->edit_value = state->freq_hz;
    state->editing = false;
    state->send_state = UI_SEND_EDITED;
}

void ui_state_home(ui_state_t *state)
{
    state->freq_hz = 1000u;
    state->edit_value = 1000u;
    state->editing = false;
    state->shortcut_index = 2u;
    state->send_state = UI_SEND_EDITED;
}

uint32_t ui_state_current_freq(const ui_state_t *state)
{
    return state->freq_hz;
}

void ui_state_mark_sent(ui_state_t *state)
{
    state->send_state = UI_SEND_OK;
}

void ui_state_mark_send_error(ui_state_t *state)
{
    state->send_state = UI_SEND_ERROR;
}
