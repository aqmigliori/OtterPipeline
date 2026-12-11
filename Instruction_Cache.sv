`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: Cal Poly
// Engineer: Michael Wilson
// 
// Create Date: 12/10/2026 01:45:10 AM
// Design Name: 
// Module Name: Instruction_Cache
// Project Name: Pipeline CPU
// Target Devices: 
// Tool Versions: 
// Description: Direct mapped instruction cache (top_cache_system on the handout).
//              Main memory is the ProgRom module (PROG_ROM).
//              One word per block, 2^INDEX_WIDTH blocks (default 8 as in the handout).
//
//              Address split (word aligned, so the 2 offset bits are always 0):
//                cpu_addr[1:0]                     byte offset, unused
//                cpu_addr[INDEX_WIDTH+1:2]         index  (which cache block)
//                cpu_addr[INDEX_WIDTH+TAG_WIDTH+1:INDEX_WIDTH+2]   tag
//
//              The tag is 16 bits as on the handout. PROG_ROM is 64 KB (cpu_addr[15:2])
//              so bits above the tag only alias inside PROG_ROM and never change the data.
//
//              Hit:  ready = 1 in the same clock, cpu_data_out is the cached instruction.
//              Miss: ready = 0 while the controller fills the block from PROG_ROM,
//                    then ready = 1 with the instruction. The CPU must wait for ready.
//
//              cpu_cancel: the CPU is redirecting the PC so the address it is presenting is
//              not wanted. The cache ignores it (no ready, no miss, no fill) and aborts
//              a fill in progress.
//
//              access_count = clocks with ready high, miss_count = blocks filled.
//              (access_count - miss_count) = hits when every ready clock is a fetch.
//              If the CPU holds the request with ready high (lw stall) the same
//              address is counted again. A miss on a wrong path fetch that is
//              canceled before the block is filled is not counted.
//
// Dependencies: Cache_Mem, Cache_Controller, ProgRom
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments: no cpu_write / cpu_data_in on the handout top level because
//                      instruction memory is read only
// 
//////////////////////////////////////////////////////////////////////////////////


module Instruction_Cache #(parameter INDEX_WIDTH = 3,
                           parameter TAG_WIDTH = 16,
                           parameter MEM_LATENCY = 1) (
    input clk, reset,
    input cpu_read,
    input cpu_cancel,                   // CPU is redirecting the PC, current request is wrong path
    input [31:0] cpu_addr,
    output logic [31:0] cpu_data_out,
    output logic ready,
    output logic [31:0] access_count, miss_count
    );
    
    // Internal wires
    logic cache_hit, cache_we, mem_read, miss;
    logic cache_valid;
    logic [TAG_WIDTH-1:0] tag_to_cache, tag_from_cache;
    logic [31:0] data_from_cache, data_from_memory;
    logic [INDEX_WIDTH-1:0] index;
    
    // Split the CPU address into Tag, Index, and Block Offset
    assign index = cpu_addr[INDEX_WIDTH+1:2];
    assign tag_to_cache = cpu_addr[INDEX_WIDTH+TAG_WIDTH+1:INDEX_WIDTH+2];
    
    // Instantiate the controller
    Cache_Controller #(.MEM_LATENCY(MEM_LATENCY)) ctrl (
        .clk(clk),
        .reset(reset),
        .cpu_read(cpu_read),
        .cpu_cancel(cpu_cancel),
        .cache_hit(cache_hit),
        .mem_read(mem_read),
        .cache_we(cache_we),
        .ready(ready),
        .miss(miss)
    );
    
    // Instantiate the cache memory
    Cache_Mem #(.INDEX_WIDTH(INDEX_WIDTH), .TAG_WIDTH(TAG_WIDTH)) mem_block (
        .clk(clk),
        .reset(reset),
        .index(index),
        .we(cache_we),
        .tag_in(tag_to_cache),
        .data_in(data_from_memory),     // Data comes from main memory on a miss
        .tag_out(tag_from_cache),
        .data_out(data_from_cache),
        .valid_out(cache_valid)
    );
    
    // Hit detection logic
    assign cache_hit = (tag_to_cache == tag_from_cache) && cache_valid;
    
    // Main Memory (PROG_ROM). Only read here, mem_read from the controller marks
    // the clocks where the data is wanted
    ProgRom PROG_ROM (
        .PROG_ADDR(cpu_addr),           // ProgRom takes the byte address and drops [1:0] itself
        .INSTRUCT(data_from_memory)
    );
    
    // Instruction goes to the CPU from the cache
    assign cpu_data_out = data_from_cache;
    
    // Performance counters
    always_ff @ (posedge clk) begin
        if (reset) begin
            access_count <= 32'd0;
            miss_count <= 32'd0;
        end
        else begin
            if (ready) access_count <= access_count + 1;
            if (cache_we) miss_count <= miss_count + 1;     // a miss is counted when its block is filled
        end
    end
    
endmodule
