module uart_rx_text_dds #(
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

    localparam [7:0] MODE_CW  = 8'd0;
    localparam [7:0] MODE_AM  = 8'd1;
    localparam [7:0] MODE_FM  = 8'd2;
    localparam [7:0] MODE_ASK = 8'd3;
    localparam [7:0] MODE_PSK = 8'd4;

    localparam [31:0] MIN_FREQ_HZ = 32'd100;
    localparam [31:0] MAX_FREQ_HZ = 32'd10000000;
    localparam [31:0] MAX_AM_PERMILLE = 32'd1000;
    localparam [31:0] MAX_FM_DEV_HZ = 32'd1000000;
    localparam [31:0] MAX_SYMBOL_RATE_BPS = 32'd100000;

    localparam [7:0] ASCII_LF = 8'h0A;
    localparam [7:0] ASCII_CR = 8'h0D;
    localparam [7:0] ASCII_SPACE = 8'h20;
    localparam [7:0] ASCII_0 = 8'h30;
    localparam [7:0] ASCII_1 = 8'h31;
    localparam [7:0] ASCII_9 = 8'h39;
    localparam [7:0] ASCII_A = 8'h41;
    localparam [7:0] ASCII_C = 8'h43;
    localparam [7:0] ASCII_D = 8'h44;
    localparam [7:0] ASCII_E = 8'h45;
    localparam [7:0] ASCII_F = 8'h46;
    localparam [7:0] ASCII_I = 8'h49;
    localparam [7:0] ASCII_K = 8'h4B;
    localparam [7:0] ASCII_M = 8'h4D;
    localparam [7:0] ASCII_O = 8'h4F;
    localparam [7:0] ASCII_P = 8'h50;
    localparam [7:0] ASCII_Q = 8'h51;
    localparam [7:0] ASCII_R = 8'h52;
    localparam [7:0] ASCII_S = 8'h53;
    localparam [7:0] ASCII_T = 8'h54;
    localparam [7:0] ASCII_U = 8'h55;
    localparam [7:0] ASCII_W = 8'h57;
    localparam [7:0] ASCII_EQ = 8'h3D;

    localparam [2:0] FIELD_NONE  = 3'd0;
    localparam [2:0] FIELD_SEQ   = 3'd1;
    localparam [2:0] FIELD_MODE  = 3'd2;
    localparam [2:0] FIELD_FREQ  = 3'd3;
    localparam [2:0] FIELD_PARAM = 3'd4;
    localparam [2:0] FIELD_OUT   = 3'd5;

    localparam [2:0] MP_IDLE = 3'd0;
    localparam [2:0] MP_C    = 3'd1;
    localparam [2:0] MP_A    = 3'd2;
    localparam [2:0] MP_AS   = 3'd3;
    localparam [2:0] MP_F    = 3'd4;
    localparam [2:0] MP_P    = 3'd5;
    localparam [2:0] MP_PS   = 3'd6;

    localparam [1:0] U_IDLE  = 2'd0;
    localparam [1:0] U_START = 2'd1;
    localparam [1:0] U_DATA  = 2'd2;
    localparam [1:0] U_STOP  = 2'd3;

    // Accepted MCU line:
    // DDS START KEY=A SEQ=11 MODE=CW F=100000 STEP=100 PARAM=0 OUT=1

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

    reg [1:0] uart_state;
    reg [CLK_COUNT_WIDTH-1:0] clk_count;
    reg [3:0] bit_index;
    reg [7:0] rx_shift;
    reg uart_rx_meta;
    reg uart_rx_sync;
    reg rx_valid;
    reg [7:0] rx_byte;

    reg line_has_dds;
    reg seq_seen;
    reg mode_seen;
    reg freq_seen;
    reg param_seen;
    reg out_seen;
    reg mode_error;
    reg out_error;

    reg [1:0] match_dds;
    reg [2:0] match_seq;
    reg [2:0] match_mode;
    reg [1:0] match_freq;
    reg [2:0] match_param;
    reg [2:0] match_out;

    reg [2:0] capture_field;
    reg [2:0] mode_parse_state;
    reg [31:0] line_seq;
    reg [7:0] line_mode;
    reg [31:0] line_frequency_hz;
    reg [31:0] line_param0;
    reg line_output_enable;

    wire rx_is_digit = (rx_byte >= ASCII_0 && rx_byte <= ASCII_9);
    wire [31:0] rx_digit_value = {28'd0, rx_byte[3:0]};
    function is_valid_frequency;
        input [31:0] value;
        begin
            is_valid_frequency = (value >= MIN_FREQ_HZ && value <= MAX_FREQ_HZ);
        end
    endfunction

    function is_valid_params;
        input [7:0] value_mode;
        input [31:0] value_param0;
        begin
            case (value_mode)
                MODE_CW:  is_valid_params = (value_param0 == 32'd0);
                MODE_AM:  is_valid_params = (value_param0 <= MAX_AM_PERMILLE);
                MODE_FM:  is_valid_params = (value_param0 <= MAX_FM_DEV_HZ);
                MODE_ASK: is_valid_params = (value_param0 >= 32'd1 && value_param0 <= MAX_SYMBOL_RATE_BPS);
                MODE_PSK: is_valid_params = (value_param0 >= 32'd1 && value_param0 <= MAX_SYMBOL_RATE_BPS);
                default:  is_valid_params = 1'b0;
            endcase
        end
    endfunction

    function [31:0] append_decimal_digit;
        input [31:0] value;
        input [31:0] digit;
        begin
            append_decimal_digit = (value << 3) + (value << 1) + digit;
        end
    endfunction

    wire line_valid = line_has_dds &&
                      seq_seen &&
                      mode_seen &&
                      freq_seen &&
                      param_seen &&
                      out_seen &&
                      !mode_error &&
                      !out_error &&
                      is_valid_frequency(line_frequency_hz) &&
                      is_valid_params(line_mode, line_param0);

    task reset_line_parser;
        input unused;
        begin
            line_has_dds <= 1'b0;
            seq_seen <= 1'b0;
            mode_seen <= 1'b0;
            freq_seen <= 1'b0;
            param_seen <= 1'b0;
            out_seen <= 1'b0;
            mode_error <= 1'b0;
            out_error <= 1'b0;
            match_dds <= 2'd0;
            match_seq <= 3'd0;
            match_mode <= 3'd0;
            match_freq <= 2'd0;
            match_param <= 3'd0;
            match_out <= 3'd0;
            capture_field <= FIELD_NONE;
            mode_parse_state <= MP_IDLE;
            line_seq <= 32'd0;
            line_mode <= MODE_CW;
            line_frequency_hz <= 32'd0;
            line_param0 <= 32'd0;
            line_output_enable <= 1'b0;
        end
    endtask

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
            config_valid <= 1'b0;
            seq_id <= 8'd0;
            mode <= MODE_CW;
            output_enable <= 1'b0;
            frequency_hz <= 32'd1000;
            param0 <= 32'd0;
            param1 <= 16'd0;
            reset_line_parser(1'b0);
        end else begin
            config_valid <= 1'b0;

            if (rx_valid) begin
                if (rx_byte == ASCII_LF) begin
                    if (line_valid) begin
                        config_valid <= 1'b1;
                        seq_id <= line_seq[7:0];
                        mode <= line_mode;
                        output_enable <= line_output_enable;
                        frequency_hz <= line_frequency_hz;
                        param0 <= line_param0;
                        if (line_mode == MODE_PSK) begin
                            param1 <= 16'd180;
                        end else begin
                            param1 <= 16'd0;
                        end
                    end
                    reset_line_parser(1'b0);
                end else begin
                    if (rx_byte == ASCII_D) begin
                        if (match_dds == 2'd0) begin
                            match_dds <= 2'd1;
                        end else if (match_dds == 2'd1) begin
                            match_dds <= 2'd2;
                        end else begin
                            match_dds <= 2'd1;
                        end
                    end else if (rx_byte == ASCII_S && match_dds == 2'd2) begin
                        line_has_dds <= 1'b1;
                        match_dds <= 2'd0;
                    end else begin
                        match_dds <= 2'd0;
                    end

                    case (match_seq)
                        3'd0: match_seq <= (rx_byte == ASCII_S) ? 3'd1 : 3'd0;
                        3'd1: match_seq <= (rx_byte == ASCII_E) ? 3'd2 : ((rx_byte == ASCII_S) ? 3'd1 : 3'd0);
                        3'd2: match_seq <= (rx_byte == ASCII_Q) ? 3'd3 : ((rx_byte == ASCII_S) ? 3'd1 : 3'd0);
                        3'd3: begin
                            if (rx_byte == ASCII_EQ) begin
                                match_seq <= 3'd0;
                                capture_field <= FIELD_SEQ;
                                line_seq <= 32'd0;
                                seq_seen <= 1'b0;
                            end else begin
                                match_seq <= (rx_byte == ASCII_S) ? 3'd1 : 3'd0;
                            end
                        end
                        default: match_seq <= 3'd0;
                    endcase

                    case (match_mode)
                        3'd0: match_mode <= (rx_byte == ASCII_M) ? 3'd1 : 3'd0;
                        3'd1: match_mode <= (rx_byte == ASCII_O) ? 3'd2 : ((rx_byte == ASCII_M) ? 3'd1 : 3'd0);
                        3'd2: match_mode <= (rx_byte == ASCII_D) ? 3'd3 : ((rx_byte == ASCII_M) ? 3'd1 : 3'd0);
                        3'd3: match_mode <= (rx_byte == ASCII_E) ? 3'd4 : ((rx_byte == ASCII_M) ? 3'd1 : 3'd0);
                        3'd4: begin
                            if (rx_byte == ASCII_EQ) begin
                                match_mode <= 3'd0;
                                capture_field <= FIELD_MODE;
                                mode_parse_state <= MP_IDLE;
                                mode_seen <= 1'b0;
                                mode_error <= 1'b0;
                            end else begin
                                match_mode <= (rx_byte == ASCII_M) ? 3'd1 : 3'd0;
                            end
                        end
                        default: match_mode <= 3'd0;
                    endcase

                    case (match_freq)
                        2'd0: match_freq <= (rx_byte == ASCII_F) ? 2'd1 : 2'd0;
                        2'd1: begin
                            if (rx_byte == ASCII_EQ) begin
                                match_freq <= 2'd0;
                                capture_field <= FIELD_FREQ;
                                line_frequency_hz <= 32'd0;
                                freq_seen <= 1'b0;
                            end else begin
                                match_freq <= (rx_byte == ASCII_F) ? 2'd1 : 2'd0;
                            end
                        end
                        default: match_freq <= 2'd0;
                    endcase

                    case (match_param)
                        3'd0: match_param <= (rx_byte == ASCII_P) ? 3'd1 : 3'd0;
                        3'd1: match_param <= (rx_byte == ASCII_A) ? 3'd2 : ((rx_byte == ASCII_P) ? 3'd1 : 3'd0);
                        3'd2: match_param <= (rx_byte == ASCII_R) ? 3'd3 : ((rx_byte == ASCII_P) ? 3'd1 : 3'd0);
                        3'd3: match_param <= (rx_byte == ASCII_A) ? 3'd4 : ((rx_byte == ASCII_P) ? 3'd1 : 3'd0);
                        3'd4: match_param <= (rx_byte == ASCII_M) ? 3'd5 : ((rx_byte == ASCII_P) ? 3'd1 : 3'd0);
                        3'd5: begin
                            if (rx_byte == ASCII_EQ) begin
                                match_param <= 3'd0;
                                capture_field <= FIELD_PARAM;
                                line_param0 <= 32'd0;
                                param_seen <= 1'b0;
                            end else begin
                                match_param <= (rx_byte == ASCII_P) ? 3'd1 : 3'd0;
                            end
                        end
                        default: match_param <= 3'd0;
                    endcase

                    case (match_out)
                        3'd0: match_out <= (rx_byte == ASCII_O) ? 3'd1 : 3'd0;
                        3'd1: match_out <= (rx_byte == ASCII_U) ? 3'd2 : ((rx_byte == ASCII_O) ? 3'd1 : 3'd0);
                        3'd2: match_out <= (rx_byte == ASCII_T) ? 3'd3 : ((rx_byte == ASCII_O) ? 3'd1 : 3'd0);
                        3'd3: begin
                            if (rx_byte == ASCII_EQ) begin
                                match_out <= 3'd0;
                                capture_field <= FIELD_OUT;
                                line_output_enable <= 1'b0;
                                out_seen <= 1'b0;
                                out_error <= 1'b0;
                            end else begin
                                match_out <= (rx_byte == ASCII_O) ? 3'd1 : 3'd0;
                            end
                        end
                        default: match_out <= 3'd0;
                    endcase

                    if (capture_field == FIELD_SEQ) begin
                        if (rx_is_digit) begin
                            line_seq <= append_decimal_digit(line_seq, rx_digit_value);
                            seq_seen <= 1'b1;
                        end else if (seq_seen) begin
                            capture_field <= FIELD_NONE;
                        end
                    end else if (capture_field == FIELD_FREQ) begin
                        if (rx_is_digit) begin
                            line_frequency_hz <= append_decimal_digit(line_frequency_hz, rx_digit_value);
                            freq_seen <= 1'b1;
                        end else if (freq_seen) begin
                            capture_field <= FIELD_NONE;
                        end
                    end else if (capture_field == FIELD_PARAM) begin
                        if (rx_is_digit) begin
                            line_param0 <= append_decimal_digit(line_param0, rx_digit_value);
                            param_seen <= 1'b1;
                        end else if (param_seen) begin
                            capture_field <= FIELD_NONE;
                        end
                    end else if (capture_field == FIELD_OUT) begin
                        if (rx_is_digit) begin
                            if (rx_byte == ASCII_0) begin
                                line_output_enable <= 1'b0;
                                out_seen <= 1'b1;
                            end else if (rx_byte == ASCII_1) begin
                                line_output_enable <= 1'b1;
                                out_seen <= 1'b1;
                            end else begin
                                out_error <= 1'b1;
                            end
                        end else if (out_seen || out_error) begin
                            capture_field <= FIELD_NONE;
                        end
                    end else if (capture_field == FIELD_MODE) begin
                        if (rx_byte == ASCII_SPACE || rx_byte == ASCII_CR) begin
                            capture_field <= FIELD_NONE;
                        end else begin
                            case (mode_parse_state)
                                MP_IDLE: begin
                                    if (rx_byte == ASCII_C) begin
                                        mode_parse_state <= MP_C;
                                    end else if (rx_byte == ASCII_A) begin
                                        mode_parse_state <= MP_A;
                                    end else if (rx_byte == ASCII_F) begin
                                        mode_parse_state <= MP_F;
                                    end else if (rx_byte == ASCII_P) begin
                                        mode_parse_state <= MP_P;
                                    end else begin
                                        mode_error <= 1'b1;
                                    end
                                end
                                MP_C: begin
                                    if (rx_byte == ASCII_W) begin
                                        line_mode <= MODE_CW;
                                        mode_seen <= 1'b1;
                                    end else begin
                                        mode_error <= 1'b1;
                                    end
                                end
                                MP_A: begin
                                    if (rx_byte == ASCII_M) begin
                                        line_mode <= MODE_AM;
                                        mode_seen <= 1'b1;
                                    end else if (rx_byte == ASCII_S) begin
                                        mode_parse_state <= MP_AS;
                                    end else begin
                                        mode_error <= 1'b1;
                                    end
                                end
                                MP_AS: begin
                                    if (rx_byte == ASCII_K) begin
                                        line_mode <= MODE_ASK;
                                        mode_seen <= 1'b1;
                                    end else begin
                                        mode_error <= 1'b1;
                                    end
                                end
                                MP_F: begin
                                    if (rx_byte == ASCII_M) begin
                                        line_mode <= MODE_FM;
                                        mode_seen <= 1'b1;
                                    end else begin
                                        mode_error <= 1'b1;
                                    end
                                end
                                MP_P: begin
                                    if (rx_byte == ASCII_S) begin
                                        mode_parse_state <= MP_PS;
                                    end else begin
                                        mode_error <= 1'b1;
                                    end
                                end
                                MP_PS: begin
                                    if (rx_byte == ASCII_K) begin
                                        line_mode <= MODE_PSK;
                                        mode_seen <= 1'b1;
                                    end else begin
                                        mode_error <= 1'b1;
                                    end
                                end
                                default: begin
                                    mode_error <= 1'b1;
                                end
                            endcase
                        end
                    end
                end
            end
        end
    end
endmodule
