`timescale 1ns/1ps

module tb_ctrl_regs;
    reg clk = 1'b0;
    reg rst_n = 1'b0;
    reg wr_en = 1'b0;
    reg [7:0] wr_addr = 8'h00;
    reg [23:0] wr_data = 24'h0;
    wire [7:0] active_mode;
    wire [31:0] active_ftw;
    wire [13:0] active_amp;

    always #5 clk = ~clk;

    ctrl_regs dut (
        .clk(clk),
        .rst_n(rst_n),
        .wr_en(wr_en),
        .wr_addr(wr_addr),
        .wr_data(wr_data),
        .active_mode(active_mode),
        .active_ftw(active_ftw),
        .active_amp(active_amp)
    );

    task write_reg;
        input [7:0] addr;
        input [23:0] data;
        begin
            @(posedge clk);
            wr_en <= 1'b1;
            wr_addr <= addr;
            wr_data <= data;
            @(posedge clk);
            wr_en <= 1'b0;
        end
    endtask

    initial begin
        repeat (4) @(posedge clk);
        rst_n <= 1'b1;
        repeat (2) @(posedge clk);
        write_reg(8'h02, 24'h00A7C6);
        write_reg(8'h03, 24'h000000);
        #1;
        if (active_ftw !== 32'd42950) $fatal(1, "FTW changed before commit");
        write_reg(8'h0F, 24'h000001);
        #1;
        if (active_ftw !== 32'h0000A7C6) $fatal(1, "FTW did not commit");
        $finish;
    end
endmodule
