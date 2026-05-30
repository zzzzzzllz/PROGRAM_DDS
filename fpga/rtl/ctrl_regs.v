module ctrl_regs (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        wr_en,
    input  wire [7:0]  wr_addr,
    input  wire [23:0] wr_data,
    output reg  [7:0]  active_mode,
    output reg  [31:0] active_ftw,
    output reg  [13:0] active_amp
);
    localparam [7:0] REG_MODE      = 8'h01;
    localparam [7:0] REG_FTW_LOW24 = 8'h02;
    localparam [7:0] REG_FTW_HIGH8 = 8'h03;
    localparam [7:0] REG_AMP       = 8'h04;
    localparam [7:0] REG_COMMIT    = 8'h0F;

    localparam [7:0] MODE_SINE = 8'h00;
    localparam [31:0] FTW_1KHZ = 32'd42950;

    reg [7:0] pending_mode;
    reg [31:0] pending_ftw;
    reg [13:0] pending_amp;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pending_mode <= MODE_SINE;
            pending_ftw  <= FTW_1KHZ;
            pending_amp  <= 14'd16383;
            active_mode  <= MODE_SINE;
            active_ftw   <= FTW_1KHZ;
            active_amp   <= 14'd16383;
        end else if (wr_en) begin
            case (wr_addr)
                REG_MODE: begin
                    pending_mode <= wr_data[7:0];
                end
                REG_FTW_LOW24: begin
                    pending_ftw[23:0] <= wr_data;
                end
                REG_FTW_HIGH8: begin
                    pending_ftw[31:24] <= wr_data[7:0];
                end
                REG_AMP: begin
                    pending_amp <= wr_data[13:0];
                end
                REG_COMMIT: begin
                    active_mode <= pending_mode;
                    active_ftw  <= pending_ftw;
                    active_amp  <= pending_amp;
                end
                default: begin
                    active_mode <= active_mode;
                    active_ftw  <= active_ftw;
                    active_amp  <= active_amp;
                end
            endcase
        end
    end
endmodule
