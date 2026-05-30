module pll_50_to_100_stub (
    input  wire inclk0,
    input  wire rst,
    output wire c0,
    output wire locked
);
`ifdef SIM
    reg sim_clk;
    reg sim_locked;

    assign c0 = sim_clk;
    assign locked = sim_locked;

    initial begin
        sim_clk = 1'b0;
        forever #5 sim_clk = ~sim_clk;
    end

    always @(posedge inclk0 or posedge rst) begin
        if (rst) begin
            sim_locked <= 1'b0;
        end else begin
            sim_locked <= 1'b1;
        end
    end
`else
    pll_50_to_100_ip u_pll_50_to_100_ip (
        .areset   (rst),
        .inclk0   (inclk0),
        .c0       (c0),
        .locked   (locked)
    );
`endif
endmodule
