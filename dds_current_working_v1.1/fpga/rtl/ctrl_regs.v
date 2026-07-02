module ctrl_regs (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        config_valid,
    input  wire [7:0]  config_mode,
    input  wire        config_output_enable,
    input  wire [31:0] config_frequency_hz,
    input  wire [31:0] config_param0,
    input  wire [15:0] config_param1,
    output reg  [7:0]  active_mode,
    output reg         active_output_enable,
    output wire [31:0] active_ch1_ftw,
    output reg  [15:0] active_am_depth_permille,
    output reg  [31:0] active_fm_dev_ftw,
    output reg         active_baseband_enable,
    output reg  [31:0] active_symbol_period_clks
);
    localparam [7:0] MODE_SINE = 8'h00;
    localparam [7:0] MODE_AM   = 8'h01;
    localparam [7:0] MODE_FM   = 8'h02;
    localparam [7:0] MODE_ASK  = 8'h03;
    localparam [7:0] MODE_PSK  = 8'h04;

    localparam [31:0] FTW_1KHZ = 32'd42950;
    localparam [31:0] FTW_5KHZ_APPROX = 32'd215000;
    localparam [31:0] PERIOD_100_BPS = 32'd1000000;
    localparam [31:0] PERIOD_1K_BPS = 32'd100000;
    localparam [31:0] PERIOD_10K_BPS = 32'd10000;
    localparam [31:0] PERIOD_100K_BPS = 32'd1000;

    reg [31:0] active_ftw;

    assign active_ch1_ftw = active_ftw;

    function [31:0] freq_to_ftw_approx;
        input [31:0] freq_hz;
        reg [31:0] x32;
        reg [31:0] x8;
        reg [31:0] x2;
        begin
            x32 = {freq_hz[26:0], 5'b00000};
            x8 = {freq_hz[28:0], 3'b000};
            x2 = {freq_hz[30:0], 1'b0};
            freq_to_ftw_approx = x32 + x8 + x2 + freq_hz;
        end
    endfunction

    function [15:0] clamp_am_permille;
        input [31:0] permille;
        begin
            if (permille >= 32'd1000) begin
                clamp_am_permille = 16'd1000;
            end else begin
                clamp_am_permille = permille[15:0];
            end
        end
    endfunction

    function [31:0] symbol_period_from_param;
        input [31:0] symbol_rate_bps;
        begin
            if (symbol_rate_bps >= 32'd100000) begin
                symbol_period_from_param = PERIOD_100K_BPS;
            end else if (symbol_rate_bps >= 32'd10000) begin
                symbol_period_from_param = PERIOD_10K_BPS;
            end else if (symbol_rate_bps >= 32'd1000) begin
                symbol_period_from_param = PERIOD_1K_BPS;
            end else if (symbol_rate_bps >= 32'd100) begin
                symbol_period_from_param = PERIOD_100_BPS;
            end else begin
                symbol_period_from_param = PERIOD_1K_BPS;
            end
        end
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            active_mode <= MODE_SINE;
            active_output_enable <= 1'b0;
            active_ftw <= FTW_1KHZ;
            active_am_depth_permille <= 16'd500;
            active_fm_dev_ftw <= FTW_5KHZ_APPROX;
            active_baseband_enable <= 1'b0;
            active_symbol_period_clks <= PERIOD_1K_BPS;
        end else if (config_valid) begin
            active_mode <= config_mode;
            active_output_enable <= config_output_enable;
            active_ftw <= freq_to_ftw_approx(config_frequency_hz);
            active_am_depth_permille <= clamp_am_permille(config_param0);
            active_fm_dev_ftw <= freq_to_ftw_approx(config_param0);
            active_baseband_enable <= (config_mode == MODE_ASK || config_mode == MODE_PSK);
            if (config_mode == MODE_AM || config_mode == MODE_FM) begin
                active_symbol_period_clks <= PERIOD_1K_BPS;
            end else begin
                active_symbol_period_clks <= symbol_period_from_param(config_param0);
            end
        end
    end
endmodule
