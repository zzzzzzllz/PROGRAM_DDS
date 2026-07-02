module uart_rx_protocol_v2 #(
    parameter integer CLK_HZ = 100000000,
    parameter integer BAUD = 115200
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        uart_rx,
    output reg         config_valid,
    output reg  [7:0]  seq_id,
    output reg  [7:0]  mode,
    output reg         output_enable,
    output reg  [31:0] frequency_hz,
    output reg  [31:0] param0,
    output reg  [15:0] param1
);
    localparam integer CLKS_PER_BIT = CLK_HZ / BAUD;
    localparam [7:0] HEADER0 = 8'hAA;
    localparam [7:0] HEADER1 = 8'h55;
    localparam [7:0] PROTOCOL_VERSION = 8'h02;
    localparam integer FRAME_LEN = 20;
    localparam [31:0] MIN_FREQ_HZ = 32'd100;
    localparam [31:0] MAX_FREQ_HZ = 32'd10000000;
    localparam [31:0] MAX_SYMBOL_RATE_BPS = 32'd100000;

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

    localparam [1:0] U_IDLE  = 2'd0;
    localparam [1:0] U_START = 2'd1;
    localparam [1:0] U_DATA  = 2'd2;
    localparam [1:0] U_STOP  = 2'd3;

    localparam [1:0] P_HEADER0 = 2'd0;
    localparam [1:0] P_HEADER1 = 2'd1;
    localparam [1:0] P_BODY    = 2'd2;

    reg [1:0] uart_state;
    reg [CLK_COUNT_WIDTH-1:0] clk_count;
    reg [3:0] bit_index;
    reg [7:0] rx_shift;
    reg uart_rx_meta;
    reg uart_rx_sync;
    reg rx_valid;
    reg [7:0] rx_byte;
    reg [1:0] parse_state;
    reg [4:0] frame_index;
    reg [7:0] frame [0:19];

    function is_valid_mode;
        input [7:0] value;
        begin
            is_valid_mode = (value <= 8'd4);
        end
    endfunction

    function is_valid_frequency;
        input [31:0] value;
        begin
            is_valid_frequency = (value >= MIN_FREQ_HZ && value <= MAX_FREQ_HZ);
        end
    endfunction

    function is_valid_params;
        input [7:0] value_mode;
        input [31:0] value_param0;
        input [15:0] value_param1;
        begin
            case (value_mode)
                8'd0: is_valid_params = (value_param0 == 32'd0 && value_param1 == 16'd0);
                8'd1: is_valid_params = (value_param0 <= 32'd1000 && value_param1 == 16'd0);
                8'd2: is_valid_params = (value_param0 <= 32'd100000 && value_param1 == 16'd0);
                8'd3: is_valid_params = (value_param0 >= 32'd1 && value_param0 <= MAX_SYMBOL_RATE_BPS && value_param1 == 16'd0);
                8'd4: is_valid_params = (value_param0 >= 32'd1 && value_param0 <= MAX_SYMBOL_RATE_BPS && value_param1 == 16'd180);
                default: is_valid_params = 1'b0;
            endcase
        end
    endfunction

    wire [31:0] next_frequency_hz = {frame[6], frame[7], frame[8], frame[9]};
    wire [31:0] next_param0 = {frame[10], frame[11], frame[12], frame[13]};
    wire [15:0] next_param1 = {frame[14], frame[15]};
    wire [7:0] expected_xor =
        frame[2] ^ frame[3] ^ frame[4] ^ frame[5] ^
        frame[6] ^ frame[7] ^ frame[8] ^ frame[9] ^
        frame[10] ^ frame[11] ^ frame[12] ^ frame[13] ^
        frame[14] ^ frame[15] ^ frame[16] ^ frame[17] ^ frame[18];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            uart_state <= U_IDLE;
            clk_count <= {CLK_COUNT_WIDTH{1'b0}};
            bit_index <= 4'd0;
            rx_shift <= 8'd0;
            uart_rx_meta <= 1'b1;
            uart_rx_sync <= 1'b1;
            rx_valid <= 1'b0;
            rx_byte <= 8'd0;
        end else begin
            uart_rx_meta <= uart_rx;
            uart_rx_sync <= uart_rx_meta;
            rx_valid <= 1'b0;

            case (uart_state)
                U_IDLE: begin
                    clk_count <= {CLK_COUNT_WIDTH{1'b0}};
                    bit_index <= 4'd0;
                    if (uart_rx_sync == 1'b0) begin
                        uart_state <= U_START;
                    end
                end
                U_START: begin
                    if (clk_count == (CLKS_PER_BIT / 2)) begin
                        clk_count <= {CLK_COUNT_WIDTH{1'b0}};
                        uart_state <= (uart_rx_sync == 1'b0) ? U_DATA : U_IDLE;
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end
                U_DATA: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= {CLK_COUNT_WIDTH{1'b0}};
                        rx_shift[bit_index] <= uart_rx_sync;
                        if (bit_index == 4'd7) begin
                            bit_index <= 4'd0;
                            uart_state <= U_STOP;
                        end else begin
                            bit_index <= bit_index + 4'd1;
                        end
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end
                U_STOP: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= {CLK_COUNT_WIDTH{1'b0}};
                        uart_state <= U_IDLE;
                        if (uart_rx_sync == 1'b1) begin
                            rx_byte <= rx_shift;
                            rx_valid <= 1'b1;
                        end
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end
                default: begin
                    uart_state <= U_IDLE;
                end
            endcase
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            parse_state <= P_HEADER0;
            frame_index <= 5'd0;
            config_valid <= 1'b0;
            seq_id <= 8'd0;
            mode <= 8'd0;
            output_enable <= 1'b0;
            frequency_hz <= 32'd1000;
            param0 <= 32'd0;
            param1 <= 16'd0;
        end else begin
            config_valid <= 1'b0;

            if (rx_valid) begin
                case (parse_state)
                    P_HEADER0: begin
                        if (rx_byte == HEADER0) begin
                            frame[0] <= rx_byte;
                            parse_state <= P_HEADER1;
                        end
                    end
                    P_HEADER1: begin
                        if (rx_byte == HEADER1) begin
                            frame[1] <= rx_byte;
                            frame_index <= 5'd2;
                            parse_state <= P_BODY;
                        end else if (rx_byte == HEADER0) begin
                            frame[0] <= rx_byte;
                            parse_state <= P_HEADER1;
                        end else begin
                            parse_state <= P_HEADER0;
                        end
                    end
                    P_BODY: begin
                        if (frame_index < 5'd19) begin
                            frame[frame_index] <= rx_byte;
                            frame_index <= frame_index + 5'd1;
                        end else begin
                            frame[19] <= rx_byte;
                            if (frame[2] == PROTOCOL_VERSION &&
                                frame[5] <= 8'd1 &&
                                frame[16] == 8'd0 &&
                                frame[17] == 8'd0 &&
                                frame[18] == 8'd0 &&
                                rx_byte == expected_xor &&
                                is_valid_mode(frame[4]) &&
                                is_valid_frequency(next_frequency_hz) &&
                                is_valid_params(frame[4], next_param0, next_param1)) begin
                                config_valid <= 1'b1;
                                seq_id <= frame[3];
                                mode <= frame[4];
                                output_enable <= frame[5][0];
                                frequency_hz <= {frame[6], frame[7], frame[8], frame[9]};
                                param0 <= {frame[10], frame[11], frame[12], frame[13]};
                                param1 <= {frame[14], frame[15]};
                            end
                            parse_state <= P_HEADER0;
                            frame_index <= 5'd0;
                        end
                    end
                    default: begin
                        parse_state <= P_HEADER0;
                    end
                endcase
            end
        end
    end
endmodule
