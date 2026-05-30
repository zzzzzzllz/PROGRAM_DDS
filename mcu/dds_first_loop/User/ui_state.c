#include "ui_state.h"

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
    state->mode = DDS_MODE_SINE;
    state->freq_hz = DDS_DEFAULT_CH1_FREQ_HZ;
    state->ch2_freq_hz = DDS_DEFAULT_CH2_FREQ_HZ;
    state->edit_value = 0u;
    state->editing = false;
    state->shortcut_index = 2u;
    state->am_depth_percent = 50u;
    state->fm_dev_sel = 0u;
    state->baseband_enable = true;
    state->send_state = UI_SEND_IDLE;
}

static uint32_t ui_state_clamp_mode_frequency(dds_mode_t mode, uint32_t value)
{
    if (mode == DDS_MODE_AM) {
        return dds_clamp_am_frequency_hz(value);
    }
    if (mode == DDS_MODE_FM) {
        return dds_clamp_fm_frequency_hz(value);
    }
    if (mode == DDS_MODE_ASK || mode == DDS_MODE_PSK) {
        return DDS_DIGITAL_CARRIER_HZ;
    }
    return dds_clamp_frequency_hz(value);
}

static void ui_state_set_edited_frequency(ui_state_t *state, uint32_t value)
{
    if (state->mode == DDS_MODE_CH2) {
        state->ch2_freq_hz = dds_clamp_frequency_hz(value);
    } else {
        state->freq_hz = ui_state_clamp_mode_frequency(state->mode, value);
    }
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
    ui_state_set_edited_frequency(state, state->edit_value);
    state->send_state = UI_SEND_EDITED;
}

void ui_state_clear(ui_state_t *state)
{
    state->edit_value = 0u;
    state->editing = false;
    if (state->mode == DDS_MODE_CH2) {
        state->ch2_freq_hz = DDS_DEFAULT_CH2_FREQ_HZ;
    } else {
        state->freq_hz = ui_state_clamp_mode_frequency(state->mode, DDS_DEFAULT_CH1_FREQ_HZ);
    }
    state->send_state = UI_SEND_EDITED;
}

void ui_state_step(ui_state_t *state, int32_t delta_hz)
{
    uint32_t current = (state->mode == DDS_MODE_CH2) ? state->ch2_freq_hz : state->freq_hz;
    int64_t next;

    if (state->mode == DDS_MODE_AM) {
        if (delta_hz > 0) {
            state->am_depth_percent = dds_clamp_am_depth_percent((uint8_t)(state->am_depth_percent + 10u));
        } else {
            state->am_depth_percent = dds_clamp_am_depth_percent((uint8_t)(state->am_depth_percent - 10u));
        }
        state->send_state = UI_SEND_EDITED;
        return;
    }

    next = (int64_t)current + (int64_t)delta_hz;
    if (next < (int64_t)DDS_MIN_FREQ_HZ) {
        next = (int64_t)DDS_MIN_FREQ_HZ;
    } else if (next > (int64_t)DDS_MAX_FREQ_HZ) {
        next = (int64_t)DDS_MAX_FREQ_HZ;
    }
    ui_state_set_edited_frequency(state, (uint32_t)next);
    state->edit_value = (state->mode == DDS_MODE_CH2) ? state->ch2_freq_hz : state->freq_hz;
    state->editing = false;
    state->send_state = UI_SEND_EDITED;
}

void ui_state_shortcut_next(ui_state_t *state)
{
    state->shortcut_index = (uint8_t)((state->shortcut_index + 1u) % (sizeof(k_shortcuts) / sizeof(k_shortcuts[0])));
    ui_state_set_edited_frequency(state, k_shortcuts[state->shortcut_index]);
    state->edit_value = (state->mode == DDS_MODE_CH2) ? state->ch2_freq_hz : state->freq_hz;
    state->editing = false;
    state->send_state = UI_SEND_EDITED;
}

void ui_state_home(ui_state_t *state)
{
    state->mode = DDS_MODE_SINE;
    state->freq_hz = DDS_DEFAULT_CH1_FREQ_HZ;
    state->ch2_freq_hz = DDS_DEFAULT_CH2_FREQ_HZ;
    state->edit_value = DDS_DEFAULT_CH1_FREQ_HZ;
    state->editing = false;
    state->shortcut_index = 2u;
    state->am_depth_percent = 50u;
    state->fm_dev_sel = 0u;
    state->baseband_enable = true;
    state->send_state = UI_SEND_EDITED;
}

void ui_state_cycle_mode(ui_state_t *state)
{
    if (state->mode == DDS_MODE_CH2) {
        state->mode = DDS_MODE_SINE;
    } else {
        state->mode = (dds_mode_t)((uint8_t)state->mode + 1u);
    }
    state->editing = false;
    state->freq_hz = ui_state_clamp_mode_frequency(state->mode, state->freq_hz);
    state->send_state = UI_SEND_EDITED;
}

void ui_state_toggle_option(ui_state_t *state)
{
    if (state->mode == DDS_MODE_FM) {
        state->fm_dev_sel = state->fm_dev_sel ? 0u : 1u;
    } else if (state->mode == DDS_MODE_ASK || state->mode == DDS_MODE_PSK) {
        state->baseband_enable = !state->baseband_enable;
    } else {
        ui_state_shortcut_next(state);
        return;
    }
    state->editing = false;
    state->send_state = UI_SEND_EDITED;
}

uint32_t ui_state_current_freq(const ui_state_t *state)
{
    return (state->mode == DDS_MODE_CH2) ? state->ch2_freq_hz : state->freq_hz;
}

void ui_state_to_config(const ui_state_t *state, dds_config_t *config)
{
    if (config == 0) {
        return;
    }

    dds_config_defaults(config);
    config->mode = state->mode;
    config->ch1_freq_hz = ui_state_clamp_mode_frequency(state->mode, state->freq_hz);
    config->ch2_freq_hz = dds_clamp_frequency_hz(state->ch2_freq_hz);
    config->amp = DDS_MAX_AMP;
    config->am_depth_percent = dds_clamp_am_depth_percent(state->am_depth_percent);
    config->fm_dev_sel = dds_normalize_fm_dev_sel(state->fm_dev_sel);
    config->baseband_enable = state->baseband_enable;
}

void ui_state_mark_sent(ui_state_t *state)
{
    state->send_state = UI_SEND_OK;
}

void ui_state_mark_send_error(ui_state_t *state)
{
    state->send_state = UI_SEND_ERROR;
}
