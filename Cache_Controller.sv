`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: Cal Poly
// Engineer: Michael Wilson
// 
// Create Date: 12/10/2026 01:45:10 AM
// Design Name: 
// Module Name: Cache_Controller
// Project Name: Pipeline CPU
// Target Devices: 
// Tool Versions: 
// Description: FSM cache controller (cache_controller on the handout) for the
//              instruction cache. Read only, so there is no WRITE_BACK state.
//
//              IDLE:        waits for a CPU request (cpu_read)
//              COMPARE_TAG: checks for a hit. A hit is served in this same cycle
//                           (ready = 1) and the FSM stays here for the next
//                           fetch. A miss goes to ALLOCATE.
//              ALLOCATE:    reads the instruction from main memory (PROG_ROM) and
//                           writes it into the cache. MEM_LATENCY is the number of
//                           clocks spent here, 1 = the handout's single ALLOCATE clock.
//
//              Differences from the handout:
//                - ALLOCATE goes back to COMPARE_TAG instead of IDLE. With a request
//                  still pending, going through IDLE would cost an extra clock on
//                  every miss. The tag is compared again and now hits.
//                - COMPARE_TAG stays in COMPARE_TAG after a hit while cpu_read is
//                  still high. The pipeline fetches every clock, going through
//                  IDLE would cost an extra clock on every hit.
//                - ready and miss outputs added. ready tells the CPU the data is
//                  valid, miss pulses for one clock when a miss starts a fill.
//                - cpu_cancel input added. A pipeline CPU fetches ahead, and when a
//                  branch / jump redirects the PC the instruction being fetched
//                  is on the wrong path. While cpu_cancel is high the request is
//                  thrown away: no ready, no miss, no new ALLOCATE, and an ALLOCATE
//                  in progress is aborted without writing the cache. Without it
//                  every taken branch would start a useless fill from PROG_ROM
//                  and stall the pipeline.
//
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module Cache_Controller #(parameter MEM_LATENCY = 1) (
    input clk, reset,
    input cpu_read,
    input cpu_cancel,           // request is being thrown away (PC is being redirected)
    input cache_hit,
    output logic mem_read,      // Signal to read from main memory
    output logic cache_we,      // Enable to write new data into cache
    output logic ready,         // CPU data is valid this clock
    output logic miss           // pulses for one clock on every miss
    );
    
    typedef enum{IDLE, COMPARE_TAG, ALLOCATE} STATES;
    STATES NS, PS;
    
    logic [7:0] wait_count;     // clocks spent in ALLOCATE so far
    
    // State transition logic
    always_ff @ (posedge clk or posedge reset) begin
        if (reset) begin
            PS <= IDLE;
            wait_count <= 8'd0;
        end
        else begin
            PS <= NS;
            if (PS == ALLOCATE && NS == ALLOCATE) wait_count <= wait_count + 1;
            else wait_count <= 8'd0;
        end
    end
    
    // Next state logic and output logic
    always_comb begin
        // initialize all outputs to zero
        mem_read = 1'b0;
        cache_we = 1'b0;
        ready = 1'b0;
        miss = 1'b0;
        NS = IDLE;
        
        case (PS)
            IDLE: begin
                if (cpu_read) NS = COMPARE_TAG;
                else NS = IDLE;
            end
            
            COMPARE_TAG: begin
                if (!cpu_read) NS = IDLE;
                else if (cpu_cancel) NS = COMPARE_TAG;  // wrong path fetch, ignore it
                else if (cache_hit) begin
                    ready = 1'b1;               // hit, data goes to the CPU now
                    NS = COMPARE_TAG;
                end
                else begin
                    miss = 1'b1;                // On a miss
                    NS = ALLOCATE;
                end
            end
            
            ALLOCATE: begin
                if (cpu_cancel) NS = COMPARE_TAG;       // PC redirected, abort the fill
                else begin
                mem_read = 1'b1;
                if (wait_count >= MEM_LATENCY - 1) begin   // After data is fetched
                    cache_we = 1'b1;            // write on the last ALLOCATE clock
                    NS = COMPARE_TAG;
                end
                else NS = ALLOCATE;
                end
            end
            
            default: NS = IDLE;
        endcase
    end
    
endmodule
