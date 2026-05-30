module ctrl_regs (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        wr_en,
    input  wire [7:0]  wr_addr,
    input  wire [23:0] wr_data,
    output reg  [7:0]  active_mode,
    output reg  [31:0] active_ftw,
    output wire [31:0] active_ch1_ftw,
    output reg  [13:0] active_amp,
    output reg  [7:0]  active_am_depth,
    output reg         active_fm_dev_sel,
    output reg  [31:0] active_ch2_ftw,
    output reg         active_baseband_enable
);
    localparam [7:0] REG_MODE            = 8'h01;
    localparam [7:0] REG_CH1_FTW_LOW24   = 8'h02;
    localparam [7:0] REG_CH1_FTW_HIGH8   = 8'h03;
    localparam [7:0] REG_AMP             = 8'h04;
    localparam [7:0] REG_AM_DEPTH        = 8'h05;
    localparam [7:0] REG_FM_DEV_SEL      = 8'h06;
    localparam [7:0] REG_CH2_FTW_LOW24   = 8'h07;
    localparam [7:0] REG_CH2_FTW_HIGH8   = 8'h08;
    localparam [7:0] REG_BASEBAND_ENABLE = 8'h09;
    localparam [7:0] REG_COMMIT          = 8'h0F;

    localparam [7:0] MODE_SINE = 8'h00;
    localparam [31:0] FTW_1KHZ = 32'd42950;
    localparam [31:0] FTW_10KHZ = 32'd429497;

    reg [7:0] pending_mode;
    reg [31:0] pending_ftw;
    reg [13:0] pending_amp;
    reg [7:0] pending_am_depth;
    reg pending_fm_dev_sel;
    reg [31:0] pending_ch2_ftw;
    reg pending_baseband_enable;

    assign active_ch1_ftw = active_ftw;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pending_mode <= MODE_SINE;
            pending_ftw <= FTW_1KHZ;
            pending_amp <= 14'd16383;
            pending_am_depth <= 8'd50;
            pending_fm_dev_sel <= 1'b0;
            pending_ch2_ftw <= FTW_10KHZ;
            pending_baseband_enable <= 1'b1;
            active_mode <= MODE_SINE;
            active_ftw <= FTW_1KHZ;
            active_amp <= 14'd16383;
            active_am_depth <= 8'd50;
            active_fm_dev_sel <= 1'b0;
            active_ch2_ftw <= FTW_10KHZ;
            active_baseband_enable <= 1'b1;
        end else if (wr_en) begin
            case (wr_addr)
                REG_MODE: begin
                    pending_mode <= wr_data[7:0];
                end
                REG_CH1_FTW_LOW24: begin
                    pending_ftw[23:0] <= wr_data;
                end
                REG_CH1_FTW_HIGH8: begin
                    pending_ftw[31:24] <= wr_data[7:0];
                end
                REG_AMP: begin
                    pending_amp <= wr_data[13:0];
                end
                REG_AM_DEPTH: begin
                    pending_am_depth <= wr_data[7:0];
                end
                REG_FM_DEV_SEL: begin
                    pending_fm_dev_sel <= wr_data[0];
                end
                REG_CH2_FTW_LOW24: begin
                    pending_ch2_ftw[23:0] <= wr_data;
                end
                REG_CH2_FTW_HIGH8: begin
                    pending_ch2_ftw[31:24] <= wr_data[7:0];
                end
                REG_BASEBAND_ENABLE: begin
                    pending_baseband_enable <= wr_data[0];
                end
                REG_COMMIT: begin
                    active_mode <= pending_mode;
                    active_ftw <= pending_ftw;
                    active_amp <= pending_amp;
                    active_am_depth <= pending_am_depth;
                    active_fm_dev_sel <= pending_fm_dev_sel;
                    active_ch2_ftw <= pending_ch2_ftw;
                    active_baseband_enable <= pending_baseband_enable;
                end
                default: begin
                    active_mode <= active_mode;
                    active_ftw <= active_ftw;
                    active_amp <= active_amp;
                    active_am_depth <= active_am_depth;
                    active_fm_dev_sel <= active_fm_dev_sel;
                    active_ch2_ftw <= active_ch2_ftw;
                    active_baseband_enable <= active_baseband_enable;
                end
            endcase
        end
    end
endmodule
