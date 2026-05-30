module dac904_parallel_out (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [13:0] sample_in,
    output reg  [13:0] dac_data,
    output wire        dac_clk
);
    assign dac_clk = clk;

    always @(negedge clk or negedge rst_n) begin
        if (!rst_n) begin
            dac_data <= 14'd8192;
        end else begin
            dac_data <= sample_in;
        end
    end
endmodule
