`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: Cal Poly
// Engineer: Michael Wilson
// 
// Create Date: 12/10/2026 01:45:10 AM
// Design Name: 
// Module Name: Cache_Mem
// Project Name: Pipeline CPU
// Target Devices: 
// Tool Versions: 
// Description: Cache memory (cache_mem on the handout) of the direct mapped
//              instruction cache. One block = one word, so every set holds
//              a tag, a 32-bit instruction, and a valid bit.
//
//              Differences from the handout:
//                - tag_out / data_out are NOT registered. They follow the index
//                  immediately so a hit is found in the same cycle as the fetch.
//                  A registered read would make every hit cost an extra cycle.
//                - valid_out is added (the handout's top level uses a valid bit
//                  but cache_mem never output it).
//                - reset input added. Valid bits are cleared with reset instead
//                  of an initial block so the design is synthesizable.
//
// Cache_Mem mem_block (
//    .clk       (),
//    .reset     (),
//    .index     (),
//    .we        (),
//    .tag_in    (),
//    .data_in   (),
//    .tag_out   (),
//    .data_out  (),
//    .valid_out ()  );
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module Cache_Mem #(parameter INDEX_WIDTH = 3, TAG_WIDTH = 16) (
    input clk, reset,
    input [INDEX_WIDTH-1:0] index,      // 3-bit index for 8 cache lines (2^3)
    input we,                           // Write Enable for Data & Tag
    input [TAG_WIDTH-1:0] tag_in,       // 16-bit Tag
    input [31:0] data_in,               // 32-bit Data word (instruction)
    output logic [TAG_WIDTH-1:0] tag_out,
    output logic [31:0] data_out,
    output logic valid_out
    );
    
    localparam NUM_LINES = 2**INDEX_WIDTH;
    
    // Define cache arrays
    logic [TAG_WIDTH-1:0] tag_array [0:NUM_LINES-1];    // 8 entries, each 16-bit tag
    logic [31:0] data_array [0:NUM_LINES-1];            // 8 entries, each 32-bit data
    logic [NUM_LINES-1:0] valid_bit;                    // 8 valid bits
    
    // write data and tag to the specified index
    always_ff @ (posedge clk) begin
        if (we) begin
            tag_array[index] <= tag_in;
            data_array[index] <= data_in;
        end
    end
    
    // valid bits: reset marks every block invalid, a write marks the block valid
    always_ff @ (posedge clk) begin
        if (reset) valid_bit <= '0;
        else if (we) valid_bit[index] <= 1'b1;
    end
    
    // always output the data, tag and valid bit at the current index
    assign tag_out = tag_array[index];
    assign data_out = data_array[index];
    assign valid_out = valid_bit[index];
    
endmodule
