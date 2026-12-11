`timescale 1ns / 1ps

module OTTER_PIPELINE(
    input CLK, RST, INTR,
    input [31:0] IOBUS_IN,
    output logic IOBUS_WR,
    output logic [31:0] IOBUS_OUT, IOBUS_ADDR
    );



    typedef struct packed {
        // added in Fetch
        logic [31:0] instruction; // opcode, rd, funct3 (mem size/sign) still needed later
        logic [31:0] PC;
        logic [31:0] PC_PLUS4;
        // added in Decode
        logic [31:0] rs1; //reg file output data
        logic [31:0] rs2; //reg file output data
        logic [31:0] I_type;//addi, andi, jalr, ...
        logic [31:0] B_type;// branch instructions
        logic [31:0] J_type;// jal
        logic [31:0] U_type;//lui / auipc
        logic [31:0] S_type; // stores
        logic [3:0]  alu_fun;
        logic [1:0]  rf_wr_sel;
        logic regWrite;
        logic memWE2;
        logic memRDEN2;
        logic alu_srcA;
        logic [1:0] alu_srcB;
        // added in Execute
        logic [31:0] ALU_result; // data memory address, or value to write back
        //added in Memory
        logic [31:0] mem_data; //load result
    } pipe_reg;

    pipe_reg IF_DEC_reg;    // Fetch -> Decode
    pipe_reg DEC_EXEC_reg;    // Decode -> Execute
    pipe_reg EXEC_MEM_reg;    // Execute -> Memory
    pipe_reg MEM_WB_reg; //Memory -> Writeback


    
    // Fetch stage declarations
    logic [31:0] pc, pc_plus4; 
    assign pc_plus4 = pc + 4;
    logic [31:0] pc_din;        // PC input
    logic [31:0] ir;            // output of ProgRom
    logic PCWrite;
    logic [1:0] pcSource;
    logic [31:0] jalr;
    logic [31:0] branch;
    logic [31:0] jal;

    //lw dependency
    logic stallClear; //for stall, wired to stallClear
    
    //control hazards - branch prediction
    logic branchFlush; //1 when either branch is taken or jal/jalr instruction
    assign branchFlush = (pcSource == 0 ? 0 : 1); //if pcSource is 0 (PC+4), then don't flush. If not, then flush.

    logic icache_miss, icache_ready;
    assign icache_miss = ~icache_ready; //added for icache miss signal
    assign PCWrite  = ~stallClear & (~icache_miss | branchFlush);    
    
    // PC_MUX
    always_comb begin
        case(pcSource)
            2'b00: pc_din = pc_plus4;
            2'b01: pc_din = jalr;
            2'b10: pc_din = branch;
            2'b11: pc_din = jal;
            default: pc_din = 32'hDEADDEAD; // distinct value to stand out if default
        endcase
    end

    Program_Counter PC(
        .reset(RST),
        .PCWrite(PCWrite),
        .clk(CLK),
        .pc_din(pc_din),
        .pc(pc)
    );

    Instruction_Cache IC (
        .clk(CLK), .reset(RST), .cpu_read(1'b1),
       .cpu_cancel(pcSource != 2'd0),
        .cpu_addr(pc), .cpu_data_out(ir),
        .ready(icache_ready),
        .access_count(), .miss_count()
    );
    // PIPELINE REGISTER: Fetch -> Decode
    always_ff @(posedge CLK or posedge RST) begin
        if (RST) begin
            IF_DEC_reg <= '0; //set all fields to 0
        end
        else if (branchFlush) begin IF_DEC_reg <= '0; end
        else if (icache_miss && !stallClear) begin
            IF_DEC_reg <= '0; //cache miss: bubble into decode (do not overwrite a lw stall hold)
        end
        else begin
            if (!stallClear) begin
                IF_DEC_reg.instruction <= ir;
                IF_DEC_reg.PC <= pc;
                IF_DEC_reg.PC_PLUS4 <= pc_plus4;
            end
        end
    end  
    
    logic [6:0] opcodeD;
    assign opcodeD = IF_DEC_reg.instruction[6:0];
    
    logic [6:0] opcodeE;
    assign opcodeE = DEC_EXEC_reg.instruction[6:0];

    logic [31:0] rs1, rs2;      // Reg File outputs
    logic [31:0] U_type, I_type, S_type, B_type, J_type; // immediate generator outputs
    logic [31:0] srcA, srcB;    // ALU inputs (actual data), only used as inputs in the ALU and not carried down the pipeline
    logic [3:0]  alu_fun;
    logic alu_srcA; // mux select for srcA
    logic [1:0] alu_srcB, rf_wr_sel; //mux select for srcB and rf_wr_sel (2bits)
    logic regWrite, memWE2, memRDEN2;

    // Write port signals - driven by the Writeback stage
   
    logic [31:0] wd;
    
    
    //deciding whether to writeback to registers and data memory read/write for each instrtuction type
    always_comb begin
    case (opcodeD)
        7'b0100011: begin 
        regWrite = 1'b0; memWE2 = 1'b1; memRDEN2 = 1'b0; //sw --> no wb, writes memory, no read memory
        end 
        
        7'b1100011: begin
        regWrite = 1'b0; memWE2 = 1'b0; memRDEN2 = 1'b0;//branch --> no wb, no mem read, no mem write
        end
        
        7'b0000011: begin 
        regWrite = 1'b1; memWE2 = 1'b0; memRDEN2 = 1'b1;//lw --> reads memory, no mem write, yes wb
        end
        
        default: begin
        regWrite = 1'b1; memWE2 = 1'b0; memRDEN2 = 1'b0; //default--> wb, no mem read, no mem write
        end
    endcase
    end
  
    REG_FILE RF(
        .clk(CLK),
        .en(MEM_WB_reg.regWrite), //comes from
        .adr1(IF_DEC_reg.instruction[19:15]), //read in decode
        .adr2(IF_DEC_reg.instruction[24:20]), //read in decode
        .wa(MEM_WB_reg.instruction[11:7]), // write in Writeback
        .wd(wd), //comes from RF mux
        .rs1(rs1), 
        .rs2(rs2)
    );

    Immediate_Generator IG(
        .ir(IF_DEC_reg.instruction),
        .U_type(U_type),
        .I_type(I_type),
        .S_type(S_type),
        .J_type(J_type),
        .B_type(B_type)
    );

    CU_DCDR CU_DCDR (
        .opcode(opcodeD),
        .funct3(IF_DEC_reg.instruction[14:12]),
        .ir_30(IF_DEC_reg.instruction[30]),
        .br_eq(1'b0), //branch decision is made in execute stage, by the branch condition generator, not by the decoder
        .br_lt(1'b0),
        .br_ltu(1'b0),
        .alu_fun(alu_fun),
        .alu_srcA(alu_srcA),
        .alu_srcB(alu_srcB),
        .pcSource(),
        .rf_wr_sel(rf_wr_sel)
    );
    
    logic [1:0] ForwardA_EX;
    logic [1:0] ForwardB_EX;
    
    logic [31:0] fwd_rs1;
    logic [31:0] fwd_rs2;
    
    
   


    logic [31:0] mem_data; //from load, used as input in writeback
    // Reg_File_MUX
    always_comb begin
        case(MEM_WB_reg.rf_wr_sel)          
            2'b00: wd = MEM_WB_reg.PC_PLUS4;         
            2'b01: wd = 32'b0; //tied to CSR_reg
            2'b10: wd = mem_data;          
            2'b11: wd = MEM_WB_reg.ALU_result;
            default: wd = 32'b0;
        endcase
    end
        
    
    
    //Decode -> Execute PIPELINE REGISTER
    always_ff @(posedge CLK or posedge RST) begin
        if (RST) begin
            DEC_EXEC_reg <= '0; // reset all signals
        end
        else if (stallClear || branchFlush) begin
            DEC_EXEC_reg <= '0;  //flush execute, which propagates down all the stages
        end
        else begin
            DEC_EXEC_reg <= IF_DEC_reg; //obtain all signals from prev stage 
            DEC_EXEC_reg.rs1 <= rs1;
            DEC_EXEC_reg.rs2 <= rs2;
            DEC_EXEC_reg.alu_srcA <= alu_srcA;
            DEC_EXEC_reg.alu_srcB <= alu_srcB;
            DEC_EXEC_reg.I_type <= I_type;
            DEC_EXEC_reg.B_type <= B_type;
            DEC_EXEC_reg.J_type <= J_type;
            DEC_EXEC_reg.S_type <= S_type;
            DEC_EXEC_reg.U_type <= U_type;
            DEC_EXEC_reg.alu_fun <= alu_fun;
            DEC_EXEC_reg.rf_wr_sel <= rf_wr_sel;
            DEC_EXEC_reg.regWrite <= regWrite;
            DEC_EXEC_reg.memWE2 <= memWE2;
            DEC_EXEC_reg.memRDEN2 <= memRDEN2;
        end
    end

           
   //Execute stage declarations
 
   
    logic [31:0] result;        // ALU output
    logic br_eq, br_lt, br_ltu; // BCG outputs
    logic [2:0] func3_EX;
    assign func3_EX = DEC_EXEC_reg.instruction[14:12];
    
    
   
    //check opcode of execute stage. Check if branch instruction. if branch instruction then check func3 bits to determine type of branch instruction
    always_comb begin
    case (opcodeE)
    
        7'b1100011: /*branch instruction*/
            case (func3_EX)
                /*BEQ*/ 3'b000: if (br_eq == 1) begin pcSource = 2'b10;  end /*branch taken*/ else begin pcSource = 2'b00; end /*branch not taken*/
                /*BNE*/ 3'b001: if (br_eq == 0) begin pcSource = 2'b10;  end else begin pcSource = 2'b00; end
                /*BLT*/ 3'b100: if (br_lt == 1) begin pcSource = 2'b10;  end else begin pcSource = 2'b00; end
                /*BGE*/ 3'b101: if (br_lt == 0) begin pcSource = 2'b10;  end else begin pcSource = 2'b00; end
                /*BLTU*/3'b110: if (br_ltu == 1) begin pcSource = 2'b10; end else begin pcSource = 2'b00; end
                /*BGEU*/3'b111: if (br_ltu == 0) begin pcSource = 2'b10; end else begin pcSource = 2'b00; end
                default: pcSource = 2'b00; //this will never happen, but needed so doesn't latch
            endcase
        
        7'b1101111: pcSource = 2'b11;/*jal*/
            
        7'b1100111: pcSource = 2'b01;/*jalr*/
        default: pcSource = 2'b00; //default: not branch, jal, or jalr
               
        endcase        
        end
    

 //Execute-->Memory PIPELINE REGISTER
    always_ff @(posedge CLK or posedge RST) begin
        if (RST) begin
            EXEC_MEM_reg <= '0;
        end
        else begin
            EXEC_MEM_reg <= DEC_EXEC_reg;
            EXEC_MEM_reg.ALU_result <= result;
            EXEC_MEM_reg.rs2 <= fwd_rs2; //needed in memory stage, use updated forwarded value
        end
    end



    Memory MEM(
        .MEM_CLK(CLK),
        .MEM_RDEN1(1'b0),
        .MEM_ADDR1(14'b0),
        .MEM_DOUT1(),
        .MEM_RDEN2(EXEC_MEM_reg.memRDEN2),
        .MEM_WE2(EXEC_MEM_reg.memWE2),
        .MEM_ADDR2(EXEC_MEM_reg.ALU_result),
        .MEM_DIN2(EXEC_MEM_reg.rs2),
        .MEM_SIZE(EXEC_MEM_reg.instruction[13:12]), //func3 bits?
        .MEM_SIGN(EXEC_MEM_reg.instruction[14]),
        .IO_IN(IOBUS_IN), //top level
        .IO_WR(IOBUS_WR),
        .MEM_DOUT2(mem_data)        
    );
    
    //Memory--> Writeback PIPELINE REGISTER
    always_ff @(posedge CLK or posedge RST) begin
        if (RST) begin 
            MEM_WB_reg <= '0;
        end
        else begin
            MEM_WB_reg <= EXEC_MEM_reg; 
        end
    end     
    




 //forwarding ALU muxes
    always_comb begin
        case (ForwardA_EX)
            2'b00: fwd_rs1 = DEC_EXEC_reg.rs1; //from reg file, latched at dec_exec reg
            2'b01: fwd_rs1 = wd; //pulling from the mem_writeback stage result
            2'b10: fwd_rs1 = EXEC_MEM_reg.ALU_result; //pulling exec_mem stage alu result
            default: fwd_rs1 = DEC_EXEC_reg.rs1;
            
        endcase
    end
    
    always_comb begin
        case (ForwardB_EX)
            2'b00: fwd_rs2 = DEC_EXEC_reg.rs2;
            2'b01: fwd_rs2 = wd;
            2'b10: fwd_rs2 = EXEC_MEM_reg.ALU_result;
            default: fwd_rs2 = DEC_EXEC_reg.rs2;
        endcase
    end

    //ALU muxes adjust here:
    always_comb begin
        case (DEC_EXEC_reg.alu_srcA)
            1'b0: srcA = fwd_rs1;
            1'b1: srcA = DEC_EXEC_reg.U_type;
        endcase
    end
    
    always_comb begin
    case (DEC_EXEC_reg.alu_srcB)
        2'b00: srcB = fwd_rs2;
        2'b01: srcB = DEC_EXEC_reg.I_type;
        2'b10: srcB = DEC_EXEC_reg.S_type;
        2'b11: srcB = DEC_EXEC_reg.PC;
        endcase
    end    
    
    Arithmetic_Logic_Unit ALU(
        .alu_srcA(srcA), //tie to alu mux output
        .alu_srcB(srcB), //tie to alu mux output
        .alu_fun(DEC_EXEC_reg.alu_fun),
        .result(result)
    );

    Branch_Conditional_Generator BCG(
        .rs1(fwd_rs1),
        .rs2(fwd_rs2),
        .br_eq(br_eq),
        .br_lt(br_lt),
        .br_ltu(br_ltu)
    );

    Branch_Address_Generator BAG(
        .pc(DEC_EXEC_reg.PC),
        .J_type(DEC_EXEC_reg.J_type),
        .B_type(DEC_EXEC_reg.B_type),
        .I_type(DEC_EXEC_reg.I_type),
        .rs1(fwd_rs1),
        .jalr(jalr),
        .branch(branch),
        .jal(jal)
    );
    
    HazardControlUnit HCU(
        .opcodeE(opcodeE),
        .RS1e(DEC_EXEC_reg.instruction[19:15]),
        .RS2e(DEC_EXEC_reg.instruction[24:20]),
        .RS1d(IF_DEC_reg.instruction[19:15]),
        .RS2d(IF_DEC_reg.instruction[24:20]),
        .RdE(DEC_EXEC_reg.instruction[11:7]),
        .RdM(EXEC_MEM_reg.instruction[11:7]),
        .RdW(MEM_WB_reg.instruction[11:7]),
        .regWriteM(EXEC_MEM_reg.regWrite),
        .regWriteW(MEM_WB_reg.regWrite),
        .ForwardA_EX(ForwardA_EX),
        .ForwardB_EX(ForwardB_EX),
        .stallClear(stallClear)
    );


   //Change later
    assign IOBUS_OUT = EXEC_MEM_reg.rs2;
    assign IOBUS_ADDR= EXEC_MEM_reg.ALU_result;

endmodule
