module uart_rx_frame #(
    parameter integer CLK_HZ = 100000000,
    parameter integer BAUD = 115200
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        uart_rx,
    output reg         wr_en,
    output reg  [7:0]  wr_addr,
    output reg  [23:0] wr_data
);
    localparam integer CLKS_PER_BIT = CLK_HZ / BAUD;

    function integer clog2;
        input integer value;
        integer v;
        begin
            v = value - 1;
            for (clog2 = 0; v > 0; clog2 = clog2 + 1)
                v = v >> 1;
        end
    endfunction

    localparam integer CLK_COUNT_WIDTH = (CLKS_PER_BIT <= 2) ? 2 : clog2(CLKS_PER_BIT);

    reg [CLK_COUNT_WIDTH-1:0] clk_count;
    reg [3:0] bit_index;
    reg [7:0] rx_shift;
    reg [2:0] state;
    reg [2:0] frame_index;
    reg [7:0] frame [0:5];
    reg uart_rx_meta;
    reg uart_rx_sync;

    localparam [2:0] S_IDLE  = 3'd0;
    localparam [2:0] S_START = 3'd1;
    localparam [2:0] S_DATA  = 3'd2;
    localparam [2:0] S_STOP  = 3'd3;

    integer i;

    function is_valid_addr;
        input [7:0] addr;
        begin
            case (addr)
                8'h01,
                8'h02,
                8'h03,
                8'h04,
                8'h05,
                8'h06,
                8'h07,
                8'h08,
                8'h09,
                8'h0F: is_valid_addr = 1'b1;
                default: is_valid_addr = 1'b0;
            endcase
        end
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            clk_count <= {CLK_COUNT_WIDTH{1'b0}};
            bit_index <= 4'd0;
            rx_shift <= 8'd0;
            state <= S_IDLE;
            frame_index <= 3'd0;
            uart_rx_meta <= 1'b1;
            uart_rx_sync <= 1'b1;
            wr_en <= 1'b0;
            wr_addr <= 8'd0;
            wr_data <= 24'd0;
            for (i = 0; i < 6; i = i + 1) begin
                frame[i] <= 8'd0;
            end
        end else begin
            uart_rx_meta <= uart_rx;
            uart_rx_sync <= uart_rx_meta;
            wr_en <= 1'b0;
            case (state)
                S_IDLE: begin
                    clk_count <= {CLK_COUNT_WIDTH{1'b0}};
                    bit_index <= 4'd0;
                    if (uart_rx_sync == 1'b0) begin
                        state <= S_START;
                    end
                end
                S_START: begin
                    if (clk_count == (CLKS_PER_BIT / 2)) begin
                        clk_count <= {CLK_COUNT_WIDTH{1'b0}};
                        if (uart_rx_sync == 1'b0) begin
                            state <= S_DATA;
                        end else begin
                            state <= S_IDLE;
                        end
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end
                S_DATA: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= {CLK_COUNT_WIDTH{1'b0}};
                        rx_shift[bit_index] <= uart_rx_sync;
                        if (bit_index == 4'd7) begin
                            bit_index <= 4'd0;
                            state <= S_STOP;
                        end else begin
                            bit_index <= bit_index + 4'd1;
                        end
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end
                S_STOP: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= {CLK_COUNT_WIDTH{1'b0}};
                        state <= S_IDLE;
                        if (uart_rx_sync == 1'b1) begin
                            frame[frame_index] <= rx_shift;
                            if (frame_index == 3'd5) begin
                                if (frame[4] == 8'hFF && rx_shift == 8'hFF && is_valid_addr(frame[0])) begin
                                    wr_addr <= frame[0];
                                    wr_data <= {frame[3], frame[2], frame[1]};
                                    wr_en <= 1'b1;
                                    frame_index <= 3'd0;
                                end else begin
                                    frame[0] <= frame[1];
                                    frame[1] <= frame[2];
                                    frame[2] <= frame[3];
                                    frame[3] <= frame[4];
                                    frame[4] <= rx_shift;
                                    frame_index <= 3'd5;
                                end
                            end else begin
                                frame_index <= frame_index + 3'd1;
                            end
                        end
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end
                default: begin
                    state <= S_IDLE;
                end
            endcase
        end
    end
endmodule
