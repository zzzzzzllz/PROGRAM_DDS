module dds_modulator (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [7:0]  active_mode,
    input  wire [31:0] active_ch1_ftw,
    input  wire [15:0] active_am_depth_permille,
    input  wire [31:0] active_fm_dev_ftw,
    input  wire        active_baseband_enable,
    input  wire        baseband_bit,
    input  wire [13:0] ch1_sine_code,
    output reg  [31:0] ch1_runtime_ftw,
    output reg  [13:0] dac_code
);
    localparam [7:0] MODE_SINE = 8'd0;
    localparam [7:0] MODE_AM   = 8'd1;
    localparam [7:0] MODE_FM   = 8'd2;
    localparam [7:0] MODE_ASK  = 8'd3;
    localparam [7:0] MODE_PSK  = 8'd4;

    localparam signed [14:0] DAC_MID_SIGNED = 15'sd8192;
    localparam [31:0] MOD_1KHZ_FTW = 32'd42950;

    reg [31:0] mod_phase_acc;
    wire [11:0] mod_rom_addr = mod_phase_acc[31:20];
    wire [13:0] mod_sine_code;

    reg signed [14:0] ch1_signed;
    reg signed [14:0] mod_sine_signed;
    reg signed [14:0] selected_signed;
    reg [31:0] runtime_ftw;
    reg [14:0] unsigned_sum;
    reg [13:0] next_dac;
    reg signed [25:0] am_depth_product;
    reg signed [16:0] am_gain_q14;
    reg signed [31:0] am_scaled_product;
    reg signed [47:0] fm_product;
    reg signed [47:0] fm_offset_ftw;
    reg signed [48:0] fm_runtime_signed;

    sine_rom_4096x14 u_mod_sine_rom (
        .clk(clk),
        .addr(mod_rom_addr),
        .data(mod_sine_code)
    );

    function [14:0] signed_to_unsigned_dac;
        input signed [14:0] value;
        reg signed [15:0] shifted;
        begin
            shifted = value + DAC_MID_SIGNED;
            if (shifted < 16'sd0) begin
                signed_to_unsigned_dac = 15'd0;
            end else if (shifted > 16'sd16383) begin
                signed_to_unsigned_dac = 15'd16383;
            end else begin
                signed_to_unsigned_dac = shifted[14:0];
            end
        end
    endfunction

    always @(active_mode or active_ch1_ftw or active_am_depth_permille or
             active_fm_dev_ftw or active_baseband_enable or baseband_bit or
             ch1_sine_code or mod_sine_code) begin
        ch1_signed = $signed({1'b0, ch1_sine_code}) - DAC_MID_SIGNED;
        mod_sine_signed = $signed({1'b0, mod_sine_code}) - DAC_MID_SIGNED;
        runtime_ftw = active_ch1_ftw;
        selected_signed = ch1_signed;

        am_depth_product = $signed({1'b0, active_am_depth_permille}) * mod_sine_signed;
        am_gain_q14 = 17'sd16384 + (am_depth_product / 26'sd500);
        am_scaled_product = ch1_signed * am_gain_q14;

        fm_product = $signed({1'b0, active_fm_dev_ftw}) * mod_sine_signed;
        fm_offset_ftw = fm_product >>> 13;
        fm_runtime_signed = $signed({1'b0, active_ch1_ftw}) + fm_offset_ftw;

        case (active_mode)
            MODE_AM: begin
                selected_signed = am_scaled_product >>> 15;
            end
            MODE_FM: begin
                if (fm_runtime_signed <= 49'sd0) begin
                    runtime_ftw = 32'd0;
                end else if (fm_runtime_signed > 49'sh0FFFFFFFF) begin
                    runtime_ftw = 32'hFFFFFFFF;
                end else begin
                    runtime_ftw = fm_runtime_signed[31:0];
                end
            end
            MODE_ASK: begin
                if (active_baseband_enable && !baseband_bit) begin
                    selected_signed = 15'sd0;
                end
            end
            MODE_PSK: begin
                if (active_baseband_enable && baseband_bit) begin
                    selected_signed = -ch1_signed;
                end
            end
            default: selected_signed = ch1_signed;
        endcase

        unsigned_sum = signed_to_unsigned_dac(selected_signed);
        next_dac = unsigned_sum[13:0];
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mod_phase_acc <= 32'd0;
            ch1_runtime_ftw <= 32'd42950;
            dac_code <= 14'd8192;
        end else begin
            mod_phase_acc <= mod_phase_acc + MOD_1KHZ_FTW;
            ch1_runtime_ftw <= runtime_ftw[31:0];
            dac_code <= next_dac;
        end
    end
endmodule
