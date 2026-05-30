module dds_modulator (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [7:0]  active_mode,
    input  wire [31:0] active_ch1_ftw,
    input  wire [13:0] active_amp,
    input  wire [7:0]  active_am_depth,
    input  wire        active_fm_dev_sel,
    input  wire [31:0] active_ch2_ftw,
    input  wire        active_baseband_enable,
    input  wire        baseband_bit,
    input  wire [13:0] ch1_sine_code,
    input  wire [13:0] mod_sine_code,
    input  wire [13:0] ch2_sine_code,
    output reg  [31:0] ch1_runtime_ftw,
    output reg  [13:0] dac_code
);
    localparam [7:0] MODE_SINE = 8'd0;
    localparam [7:0] MODE_AM   = 8'd1;
    localparam [7:0] MODE_FM   = 8'd2;
    localparam [7:0] MODE_ASK  = 8'd3;
    localparam [7:0] MODE_PSK  = 8'd4;
    localparam [7:0] MODE_CH2  = 8'd5;

    localparam integer DAC_MID = 8192;
    localparam integer DAC_MAX = 16383;
    localparam integer FM_DEV_5K_FTW = 214748;
    localparam integer FM_DEV_10K_FTW = 429497;

    integer ch1_signed;
    integer mod_signed;
    integer ch2_signed;
    integer am_depth;
    integer am_mod_scaled;
    integer am_scaled;
    integer psk_signed;
    integer amp_scaled;
    integer fm_dev_ftw;
    integer fm_offset;
    integer next_dac;
    integer runtime_ftw;

    function [13:0] clamp_dac;
        input integer value;
        begin
            if (value < 0) begin
                clamp_dac = 14'd0;
            end else if (value > DAC_MAX) begin
                clamp_dac = 14'd16383;
            end else begin
                clamp_dac = value[13:0];
            end
        end
    endfunction

    always @* begin
        ch1_signed = $signed({1'b0, ch1_sine_code}) - DAC_MID;
        mod_signed = $signed({1'b0, mod_sine_code}) - DAC_MID;
        ch2_signed = $signed({1'b0, ch2_sine_code}) - DAC_MID;
        am_depth = active_am_depth;
        if (am_depth < 10) begin
            am_depth = 10;
        end else if (am_depth > 100) begin
            am_depth = 100;
        end

        fm_dev_ftw = active_fm_dev_sel ? FM_DEV_10K_FTW : FM_DEV_5K_FTW;
        fm_offset = (mod_signed * (fm_dev_ftw / 8191));
        runtime_ftw = active_ch1_ftw;
        next_dac = ch1_sine_code;

        case (active_mode)
            MODE_AM: begin
                am_mod_scaled = (mod_signed * am_depth) / 100;
                am_scaled = ch1_signed + ((ch1_signed * am_mod_scaled) / 8191);
                amp_scaled = (am_scaled * active_amp) / DAC_MAX;
                next_dac = DAC_MID + amp_scaled;
            end
            MODE_FM: begin
                runtime_ftw = active_ch1_ftw + fm_offset;
                amp_scaled = (ch1_signed * active_amp) / DAC_MAX;
                next_dac = DAC_MID + amp_scaled;
            end
            MODE_ASK: begin
                if (active_baseband_enable && !baseband_bit) begin
                    next_dac = DAC_MID;
                end else begin
                    amp_scaled = (ch1_signed * active_amp) / DAC_MAX;
                    next_dac = DAC_MID + amp_scaled;
                end
            end
            MODE_PSK: begin
                psk_signed = (active_baseband_enable && baseband_bit) ? -ch1_signed : ch1_signed;
                amp_scaled = (psk_signed * active_amp) / DAC_MAX;
                next_dac = DAC_MID + amp_scaled;
            end
            MODE_CH2: begin
                amp_scaled = (ch2_signed * active_amp) / DAC_MAX;
                next_dac = DAC_MID + amp_scaled;
            end
            default: begin
                amp_scaled = (ch1_signed * active_amp) / DAC_MAX;
                next_dac = DAC_MID + amp_scaled;
            end
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ch1_runtime_ftw <= 32'd42950;
            dac_code <= 14'd8192;
        end else begin
            ch1_runtime_ftw <= runtime_ftw[31:0];
            dac_code <= clamp_dac(next_dac);
        end
    end
endmodule
