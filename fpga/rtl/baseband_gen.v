module baseband_gen #(
    parameter integer CLK_HZ = 100000000,
    parameter integer BIT_RATE = 10000
) (
    input  wire clk,
    input  wire rst_n,
    input  wire enable,
    output reg  baseband_bit
);
    localparam integer CLKS_PER_BIT = CLK_HZ / BIT_RATE;

    reg [31:0] clk_count;
    reg [7:0] lfsr;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            clk_count <= 32'd0;
            lfsr <= 8'hA5;
            baseband_bit <= 1'b1;
        end else if (!enable) begin
            clk_count <= 32'd0;
            baseband_bit <= 1'b1;
        end else if (clk_count == CLKS_PER_BIT - 1) begin
            clk_count <= 32'd0;
            lfsr <= {lfsr[6:0], lfsr[7] ^ lfsr[5] ^ lfsr[4] ^ lfsr[3]};
            baseband_bit <= lfsr[0];
        end else begin
            clk_count <= clk_count + 32'd1;
        end
    end
endmodule
