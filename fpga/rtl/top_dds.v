module top_dds (
    input  wire        clk_50m,
    input  wire        rst_n,
    input  wire        uart_rx,
    output wire [13:0] dac_data,
    output wire        dac_clk
);
    wire clk_100m;
    wire pll_locked;
    wire sys_rst_n;
    wire wr_en;
    wire [7:0] wr_addr;
    wire [23:0] wr_data;
    wire [7:0] active_mode;
    wire [31:0] active_ftw;
    wire [13:0] active_amp;
    wire [13:0] sine_code;
    wire [13:0] scaled_code;
    wire async_reset_n = rst_n & pll_locked;
    reg [1:0] rst_sync;

    assign sys_rst_n = rst_sync[1];

    always @(posedge clk_100m or negedge async_reset_n) begin
        if (!async_reset_n) begin
            rst_sync <= 2'b00;
        end else begin
            rst_sync <= {rst_sync[0], 1'b1};
        end
    end

    // First-loop scope: only sine pass-through is integrated here.
    // active_mode and active_amp are registered for later waveform/amplitude support.
    assign scaled_code = sine_code;

    pll_50_to_100_stub u_pll (
        .inclk0(clk_50m),
        .rst(~rst_n),
        .c0(clk_100m),
        .locked(pll_locked)
    );

    uart_rx_frame u_uart (
        .clk(clk_100m),
        .rst_n(sys_rst_n),
        .uart_rx(uart_rx),
        .wr_en(wr_en),
        .wr_addr(wr_addr),
        .wr_data(wr_data)
    );

    ctrl_regs u_ctrl (
        .clk(clk_100m),
        .rst_n(sys_rst_n),
        .wr_en(wr_en),
        .wr_addr(wr_addr),
        .wr_data(wr_data),
        .active_mode(active_mode),
        .active_ftw(active_ftw),
        .active_amp(active_amp)
    );

    dds_core u_dds (
        .clk(clk_100m),
        .rst_n(sys_rst_n),
        .ftw(active_ftw),
        .sine_code(sine_code)
    );

    dac904_parallel_out u_dac (
        .clk(clk_100m),
        .rst_n(sys_rst_n),
        .sample_in(scaled_code),
        .dac_data(dac_data),
        .dac_clk(dac_clk)
    );
endmodule
