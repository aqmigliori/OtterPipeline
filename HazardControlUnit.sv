`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: Aidan Migliori
// 
// Create Date: 11/06/2026 03:20:44 PM
// Design Name: 
// Module Name: HazardControlUnit
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////




module HazardControlUnit(
    input [6:0] opcodeE,
    input [4:0] RS1e, //rs1 address of the instruction in execute
    input [4:0] RS2e, //rs2 address of the instruction in execute
    input [4:0] RS1d, //rs1 address of the instruction in decode
    input [4:0] RS2d, //rs2 address of the instruction in decode
    input [4:0] RdE, //reg file destination reg addr of the instruction in the execute stage
    input [4:0] RdM, //reg file destination register addr of the instruction in Memory stage
    input [4:0] RdW, //reg file destination register addr of the instruction in the Writeback stage
    input regWriteM, //does the instruction currently in memory stage require writeback
    input regWriteW, //does the instruction currently in writeback stage require writeback
    output logic [1:0] ForwardA_EX, //serves as fwdA mux select, decides whether to forward and from where
    output logic [1:0] ForwardB_EX, //serves as fwdB mux select, decides whether to forward and from where
    output logic stallClear
    );
    
    
    
    
    //FORWARDING
    //check: 1) if src reg in execute stage matches the destination register in either the memory or writeback stage, 2) ensure that the instruction will require writeback, and 3) the src reg isnt x0
    // If all conditions are met, forwarding is required because it is a RAW hazard.
always_comb begin
    if ((RS1e == RdM) && (regWriteM) && (RS1e != 0)) //check if must forward from mem stage
    begin
        ForwardA_EX = 2'b10;
    end
    else if ((RS1e == RdW) && (regWriteW) && (RS1e != 0)) //check if must forward from writeback stage
    begin
        ForwardA_EX = 2'b01;
    end
    else begin ForwardA_EX = 2'b00; end
    
    
    if ((RS2e == RdM) && (regWriteM) && (RS2e != 0))
    begin
        ForwardB_EX = 2'b10;
    end
    else if ((RS2e == RdW) && (regWriteW) && (RS2e != 0))
    begin
        ForwardB_EX = 2'b01;
    end
    else begin ForwardB_EX = 2'b00; end
    
    end
    
    
    
    
    //stall if it is a lw instruction (check opcode), the destination register in the execute stage matches rs1 in the decode stage
    always_comb begin
    if ((opcodeE == 7'b0000011) && ((RS1d == RdE) || (RS2d == RdE))) begin
    stallClear = 1;
    end
    else begin
    stallClear = 0;
    end
    end
    

endmodule
