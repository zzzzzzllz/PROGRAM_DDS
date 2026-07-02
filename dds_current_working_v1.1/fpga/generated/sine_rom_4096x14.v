module sine_rom_4096x14(
    input  wire        clk,
    input  wire [11:0] addr,
    output wire [13:0] data
);
    altsyncram altsyncram_component (
        .address_a(addr),
        .clock0(clk),
        .q_a(data)
    );

    defparam
        altsyncram_component.address_aclr_a = "NONE",
        altsyncram_component.clock_enable_input_a = "BYPASS",
        altsyncram_component.clock_enable_output_a = "BYPASS",
        altsyncram_component.init_file = "generated/sine_4096x14.mif",
        altsyncram_component.intended_device_family = "Cyclone IV E",
        altsyncram_component.lpm_hint = "ENABLE_RUNTIME_MOD=NO",
        altsyncram_component.lpm_type = "altsyncram",
        altsyncram_component.numwords_a = 4096,
        altsyncram_component.operation_mode = "ROM",
        altsyncram_component.outdata_aclr_a = "NONE",
        altsyncram_component.outdata_reg_a = "CLOCK0",
        altsyncram_component.ram_block_type = "M9K",
        altsyncram_component.width_a = 14,
        altsyncram_component.widthad_a = 12,
        altsyncram_component.width_byteena_a = 1;
endmodule
