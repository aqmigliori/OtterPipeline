`timescale 1ns / 1ps
module ProgRom(
    input [31:0] PROG_ADDR,
    output logic [31:0] INSTRUCT
    );

    logic [13:0] wordAddr;

    // convert byte address to word address
    assign wordAddr = PROG_ADDR[15:2];
    
    (* rom_style="distributed" *) 
    (* ram_decomp = "power" *) logic [31:0] rom [0:16383];
    
    initial begin
        $readmemh("branch_prediction.mem", rom, 0, 16383);
    end 
    
    always_comb begin
        INSTRUCT = rom[wordAddr];
    end
              
endmodule