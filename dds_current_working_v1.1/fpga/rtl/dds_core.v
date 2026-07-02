module dds_core (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [31:0] ftw,
    output wire [13:0] sine_code
);
    reg [31:0] phase_acc;
    wire [11:0] rom_addr;

    assign rom_addr = phase_acc[31:20];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            phase_acc <= 32'd0;
        end else begin
            phase_acc <= phase_acc + ftw;
        end
    end

    sine_rom_4096x14 u_sine_rom (
        .clk(clk),
        .addr(rom_addr),
        .data(sine_code)
    );
endmodule
