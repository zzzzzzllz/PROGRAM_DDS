module uart_tx_ack #(
    parameter integer CLK_HZ = 100000000,
    parameter integer BAUD = 115200
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       start,
    input  wire [7:0] seq_id,
    input  wire [7:0] mode,
    input  wire       output_enable,
    output reg        uart_tx,
    output reg        busy
);
    localparam integer CLKS_PER_BIT = CLK_HZ / BAUD;
    localparam [7:0] ACK_HEADER = 8'hE2;
    localparam [2:0] ACK_LAST_INDEX = 3'd4;

    reg [15:0] clk_count;
    reg [3:0] bit_index;
    reg [2:0] byte_index;
    reg [9:0] tx_shift;
    reg [7:0] latched_seq;
    reg [7:0] latched_mode;
    reg       latched_output;

    function [7:0] ack_byte_at;
        input [2:0] index;
        input [7:0] seq_value;
        input [7:0] mode_value;
        input       output_value;
        begin
            case (index)
                3'd0: ack_byte_at = ACK_HEADER;
                3'd1: ack_byte_at = seq_value;
                3'd2: ack_byte_at = mode_value;
                3'd3: ack_byte_at = {7'b0, output_value};
                default: ack_byte_at = ACK_HEADER ^ seq_value ^ mode_value ^ {7'b0, output_value};
            endcase
        end
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            uart_tx <= 1'b1;
            busy <= 1'b0;
            clk_count <= 16'd0;
            bit_index <= 4'd0;
            byte_index <= 3'd0;
            tx_shift <= 10'h3FF;
            latched_seq <= 8'd0;
            latched_mode <= 8'd0;
            latched_output <= 1'b0;
        end else if (!busy) begin
            uart_tx <= 1'b1;
            clk_count <= 16'd0;
            bit_index <= 4'd0;
            byte_index <= 3'd0;
            if (start) begin
                busy <= 1'b1;
                latched_seq <= seq_id;
                latched_mode <= mode;
                latched_output <= output_enable;
                tx_shift <= {1'b1, ack_byte_at(3'd0, seq_id, mode, output_enable), 1'b0};
                uart_tx <= 1'b0;
            end
        end else if (clk_count == CLKS_PER_BIT - 1) begin
            clk_count <= 16'd0;
            if (bit_index == 4'd9) begin
                bit_index <= 4'd0;
                if (byte_index == ACK_LAST_INDEX) begin
                    busy <= 1'b0;
                    byte_index <= 3'd0;
                    uart_tx <= 1'b1;
                    tx_shift <= 10'h3FF;
                end else begin
                    byte_index <= byte_index + 3'd1;
                    tx_shift <= {1'b1, ack_byte_at(byte_index + 3'd1, latched_seq, latched_mode, latched_output), 1'b0};
                    uart_tx <= 1'b0;
                end
            end else begin
                bit_index <= bit_index + 4'd1;
                tx_shift <= {1'b1, tx_shift[9:1]};
                uart_tx <= tx_shift[1];
            end
        end else begin
            clk_count <= clk_count + 16'd1;
        end
    end
endmodule
