module top_dds (
    input  wire        clk_50m,
    input  wire        rst_n,
    input  wire        uart_rx,
    output wire        uart_tx,
    output wire [13:0] dac_data,
    output wire        dac_clk,
    output wire        baseband_scope
);
    wire clk_100m;
    wire pll_locked;
    wire sys_rst_n;
    wire config_valid;
    wire [7:0] uart_seq_id;
    wire [7:0] config_mode;
    wire config_output_enable;
    wire [31:0] config_frequency_hz;
    wire [31:0] config_param0;
    wire [15:0] config_param1;
    wire [7:0] active_mode;
    wire active_output_enable;
    wire [31:0] active_ch1_ftw;
    wire [15:0] active_am_depth_permille;
    wire [31:0] active_fm_dev_ftw;
    wire active_baseband_enable;
    wire [31:0] active_symbol_period_clks;
    wire [13:0] ch1_sine_code;
    wire [13:0] modulated_code;
    wire [31:0] ch1_runtime_ftw;
    wire baseband_bit;
    wire [13:0] dac_sample;
    wire async_reset_n = rst_n & pll_locked;
    reg [1:0] rst_sync;

    assign sys_rst_n = rst_sync[1];
    assign dac_sample = active_output_enable ? modulated_code : 14'd8192;
    assign baseband_scope = baseband_bit;

    always @(posedge clk_100m or negedge async_reset_n) begin
        if (!async_reset_n) begin
            rst_sync <= 2'b00;
        end else begin
            rst_sync <= {rst_sync[0], 1'b1};
        end
    end

    pll_50_to_100_stub u_pll (
        .inclk0(clk_50m),
        .rst(~rst_n),
        .c0(clk_100m),
        .locked(pll_locked)
    );

    uart_rx_text_dds u_uart (
        .clk(clk_100m),
        .rst_n(sys_rst_n),
        .uart_rx(uart_rx),
        .config_valid(config_valid),
        .seq_id(uart_seq_id),
        .mode(config_mode),
        .output_enable(config_output_enable),
        .frequency_hz(config_frequency_hz),
        .param0(config_param0),
        .param1(config_param1)
    );

    uart_tx_ack u_uart_ack (
        .clk(clk_100m),
        .rst_n(sys_rst_n),
        .start(config_valid),
        .seq_id(uart_seq_id),
        .mode(config_mode),
        .output_enable(config_output_enable),
        .uart_tx(uart_tx),
        .busy()
    );

    ctrl_regs u_ctrl (
        .clk(clk_100m),
        .rst_n(sys_rst_n),
        .config_valid(config_valid),
        .config_mode(config_mode),
        .config_output_enable(config_output_enable),
        .config_frequency_hz(config_frequency_hz),
        .config_param0(config_param0),
        .config_param1(config_param1),
        .active_mode(active_mode),
        .active_output_enable(active_output_enable),
        .active_ch1_ftw(active_ch1_ftw),
        .active_am_depth_permille(active_am_depth_permille),
        .active_fm_dev_ftw(active_fm_dev_ftw),
        .active_baseband_enable(active_baseband_enable),
        .active_symbol_period_clks(active_symbol_period_clks)
    );

    baseband_gen u_baseband (
        .clk(clk_100m),
        .rst_n(sys_rst_n),
        .enable(active_baseband_enable),
        .period_clks(active_symbol_period_clks),
        .baseband_bit(baseband_bit)
    );

    dds_core u_ch1_dds (
        .clk(clk_100m),
        .rst_n(sys_rst_n),
        .ftw(ch1_runtime_ftw),
        .sine_code(ch1_sine_code)
    );

    dds_modulator u_modulator (
        .clk(clk_100m),
        .rst_n(sys_rst_n),
        .active_mode(active_mode),
        .active_ch1_ftw(active_ch1_ftw),
        .active_am_depth_permille(active_am_depth_permille),
        .active_fm_dev_ftw(active_fm_dev_ftw),
        .active_baseband_enable(active_baseband_enable),
        .baseband_bit(baseband_bit),
        .ch1_sine_code(ch1_sine_code),
        .ch1_runtime_ftw(ch1_runtime_ftw),
        .dac_code(modulated_code)
    );

    dac904_parallel_out u_dac (
        .clk(clk_100m),
        .rst_n(sys_rst_n),
        .sample_in(dac_sample),
        .dac_data(dac_data),
        .dac_clk(dac_clk)
    );
endmodule
