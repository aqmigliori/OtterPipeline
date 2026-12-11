`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// OTTER_PIPELINE_TB
// Self-checking testbench for OTTER_PIPELINE (works with or without the instruction cache).
// Runs straight_line program (branch_prediction.mem). Every register write that reaches
// writeback and every store that reaches the memory stage is compared, in order, with the
// expected sequence from an instruction set simulator. Memory mapped stores (>= 0x10000)
// also check IOBUS_WR / IOBUS_ADDR / IOBUS_OUT.
// Expected: "PASS: 40 commits and 7 stores match the reference"
// Files needed in the simulation sources: branch_prediction.mem (ProgRom) and
// lab2_mat_mult.mem (data memory image) - both are the same file, straight_line.mem.
//////////////////////////////////////////////////////////////////////////////////
// Self-checking testbench for the branch-free OTTER_PIPELINE. Compares every register
// write that reaches writeback and every store that reaches memory, in order, against
// the expected sequence from an instruction set simulator (straight_line.s).
module OTTER_PIPELINE_TB();
logic CLK=0, RST=1, INTR=0;
logic [31:0] IOBUS_IN=0;
logic IOBUS_WR;
logic [31:0] IOBUS_OUT, IOBUS_ADDR;
OTTER_PIPELINE UUT(.CLK(CLK),.RST(RST),.INTR(INTR),.IOBUS_IN(IOBUS_IN),.IOBUS_WR(IOBUS_WR),.IOBUS_OUT(IOBUS_OUT),.IOBUS_ADDR(IOBUS_ADDR));
always #10 CLK=~CLK;

localparam NC=40; localparam NS=7;
logic [36:0] expc [0:NC-1]; logic [63:0] exps [0:NS-1];
initial begin
  expc[0] = {5'd1, 32'h00000005};
  expc[1] = {5'd2, 32'h00000008};
  expc[2] = {5'd3, 32'h0000000d};
  expc[3] = {5'd4, 32'h0000001a};
  expc[4] = {5'd5, 32'h00000001};
  expc[5] = {5'd5, 32'h00000002};
  expc[6] = {5'd5, 32'h00000003};
  expc[7] = {5'd6, 32'h00000006};
  expc[8] = {5'd7, 32'h00000005};
  expc[9] = {5'd8, 32'h12345000};
  expc[10] = {5'd8, 32'h12345678};
  expc[11] = {5'd9, 32'h00001030};
  expc[12] = {5'd10, 32'hedcba987};
  expc[13] = {5'd11, 32'h00000050};
  expc[14] = {5'd12, 32'hfedcba98};
  expc[15] = {5'd13, 32'h0edcba98};
  expc[16] = {5'd14, 32'h00000001};
  expc[17] = {5'd15, 32'h00000000};
  expc[18] = {5'd16, 32'h00000200};
  expc[19] = {5'd17, 32'h12345678};
  expc[20] = {5'd18, 32'h2468acf0};
  expc[21] = {5'd19, 32'h12345678};
  expc[22] = {5'd20, 32'h1234567d};
  expc[23] = {5'd21, 32'h12345678};
  expc[24] = {5'd22, 32'hedcba98d};
  expc[25] = {5'd23, 32'h12345678};
  expc[26] = {5'd24, 32'h12345678};
  expc[27] = {5'd25, 32'h00000078};
  expc[28] = {5'd26, 32'h00000012};
  expc[29] = {5'd27, 32'h00000012};
  expc[30] = {5'd28, 32'h00001234};
  expc[31] = {5'd29, 32'h0000a987};
  expc[32] = {5'd30, 32'h0000008a};
  expc[33] = {5'd31, 32'h00001246};
  expc[34] = {5'd1, 32'h0000a987};
  expc[35] = {5'd2, 32'h00000000};
  expc[36] = {5'd3, 32'h0000008a};
  expc[37] = {5'd4, 32'h00000114};
  expc[38] = {5'd5, 32'h00010000};
  expc[39] = {5'd6, 32'h00000007};
  exps[0] = {32'h00000200, 32'h12345678};
  exps[1] = {32'h00000204, 32'h00000005};
  exps[2] = {32'h00000208, 32'h0000a987};
  exps[3] = {32'h00000210, 32'h12345678};
  exps[4] = {32'h00000204, 32'h0000008a};
  exps[5] = {32'h00010000, 32'h00000114};
  exps[6] = {32'h00010004, 32'h12345678};
end

integer ci=0, si=0, errors=0, cyc=0;
logic [31:0] sd; logic [31:0] mask;
always @(negedge CLK) if (!RST) begin
  cyc++;
  // register write in writeback
  if (UUT.MEM_WB_reg.regWrite && UUT.MEM_WB_reg.instruction[11:7]!=0) begin
    if (ci>=NC) begin errors++; $display("EXTRA commit x%0d=%h", UUT.MEM_WB_reg.instruction[11:7], UUT.wd); end
    else begin
      if ({UUT.MEM_WB_reg.instruction[11:7], UUT.wd} !== expc[ci]) begin errors++;
        $display("COMMIT %0d mismatch: got x%0d=%h expected x%0d=%h (cycle %0d)", ci, UUT.MEM_WB_reg.instruction[11:7], UUT.wd, expc[ci][36:32], expc[ci][31:0], cyc); end
      ci++;
    end
  end
  // store in memory stage
  if (UUT.EXEC_MEM_reg.memWE2) begin
    case (UUT.EXEC_MEM_reg.instruction[13:12]) 2'd0: mask=32'hff; 2'd1: mask=32'hffff; default: mask=32'hffffffff; endcase
    sd = (UUT.EXEC_MEM_reg.ALU_result >= 32'h10000) ? UUT.EXEC_MEM_reg.rs2 : (UUT.EXEC_MEM_reg.rs2 & mask);
    if (UUT.IOBUS_WR !== (UUT.EXEC_MEM_reg.ALU_result >= 32'h10000)) begin errors++; $display("IOBUS_WR wrong"); end
    if (UUT.IOBUS_WR && ({IOBUS_ADDR, IOBUS_OUT} !== {UUT.EXEC_MEM_reg.ALU_result, UUT.EXEC_MEM_reg.rs2})) begin errors++; $display("IOBUS_ADDR/OUT wrong"); end
    if (si>=NS) begin errors++; $display("EXTRA store"); end
    else begin
      if ({UUT.EXEC_MEM_reg.ALU_result, sd} !== exps[si]) begin errors++;
        $display("STORE %0d mismatch: got [%h]=%h expected [%h]=%h", si, UUT.EXEC_MEM_reg.ALU_result, sd, exps[si][63:32], exps[si][31:0]); end
      si++;
    end
  end
end
initial begin
  #45 RST=0;
  #20000;
  if (ci!=NC) begin errors++; $display("only %0d of %0d commits seen", ci, NC); end
  if (si!=NS) begin errors++; $display("only %0d of %0d stores seen", si, NS); end
  if (errors==0) $display("PASS: %0d commits and %0d stores match the reference (%0d cycles)", ci, si, cyc);
  else $display("FAIL: %0d errors", errors);
  $finish;
end
endmodule