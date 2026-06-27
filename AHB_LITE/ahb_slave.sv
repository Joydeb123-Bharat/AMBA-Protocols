`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:        Open Source / Educational
// Engineer:       Hardware Design Engineer
// 
// Create Date:    20.06.2026 20:51:01
// Design Name:    AHB-Lite Memory Endpoint
// Module Name:    ahb_slave
// Project Name:   AMBA AHB-Lite Protocol Implementation
// Target Devices: Generic ASIC / FPGA
// Tool Versions:  SystemVerilog (IEEE 1800-2012)
// Description:    A zero-wait-state AHB-Lite Slave memory interface.
//                 Features pipelined 32-bit word-aligned reads and writes, 
//                 along with a fully protocol-compliant, non-blocking 
//                 2-cycle error response mechanism for out-of-bounds access.
// 
// Dependencies:   None (Standalone RTL module)
// 
// Revision:
// Revision 1.00 - RTL Design Locked and Verified for Synthesis
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

module ahb_slave #(
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 32,
    parameter MEM_SIZE   = 256 // Number of 32-bit words in the memory
)(
    // Global Signals
    input  logic                    hclk,
    input  logic                    hresetn,

    // Address and Control Phase Signals (From Master)
    input  logic                    hsel,
    input  logic [ADDR_WIDTH-1:0]   haddr,
    input  logic [1:0]              htrans, // 00: IDLE, 01: BUSY, 10: NONSEQ, 11: SEQ
    input  logic                    hwrite, // 1: Write, 0: Read
    input  logic [2:0]              hsize,  // 000: 8-bit, 001: 16-bit, 010: 32-bit
    input  logic [2:0]              hburst, // (Optional to handle for basic slave, but good to have in port list)
    input  logic                    hready, // Bus ready signal from the multiplexer/master

    // Data Phase Signals (From Master)
    input  logic [DATA_WIDTH-1:0]   hwdata,

    // Slave Response Signals (To Master)
    output logic                    hreadyout, // Slave ready signal
    output logic                    hresp,     // 0: OKAY, 1: ERROR
    output logic [DATA_WIDTH-1:0]   hrdata     // Read data out
);
    // Internal memory array declaration
    logic [31:0] mem [0:MEM_SIZE-1];
    
    // Pipeline registers for address and write control
    logic [ADDR_WIDTH-1:0] addr;
    logic [2:0] size, burst;
    logic data_flag; // To check whether to write or read to or from the memory
    logic wr_flag; // 1 for write and 0 for read
    
    // Htrans parameters
    localparam logic [1:0] HTRANS_IDLE   = 2'b00;
    localparam logic [1:0] HTRANS_BUSY   = 2'b01;
    localparam logic [1:0] HTRANS_NONSEQ = 2'b10;
    localparam logic [1:0] HTRANS_SEQ    = 2'b11;
    
    // Response encoding
    localparam logic HRESP_OKAY  = 1'b0;
    localparam logic HRESP_ERROR = 1'b1;
    
    // State Machine Encodings for the Error Response
    typedef enum logic [1:0] {
        STATE_NORMAL   = 2'b00, // Operating normally (OKAY response, HREADYOUT=1)
        STATE_ERR_CYC1 = 2'b01, // First cycle of error (ERROR response, HREADYOUT=0)
        STATE_ERR_CYC2 = 2'b10  // Second cycle of error (ERROR response, HREADYOUT=1)
    } state_t;
    
    // State registers
    state_t current_state, next_state;    
    
     // Combinational block for error detection
    logic addr_invalid;
    assign addr_invalid = (hsel && hready && (htrans == HTRANS_NONSEQ || htrans == HTRANS_SEQ) && ((haddr >> 2) > MEM_SIZE - 1));
    
    // Combinational assignment for zero-wait-state reads
    assign hrdata = (data_flag && !wr_flag) ? mem[addr[ADDR_WIDTH-1:2]] : '0;
    
    // Sequential block for reset, pipeline updates, and memory writes
    always_ff@(posedge hclk)
    begin
        if(!hresetn)
        begin
            addr <= '0;
            size <= '0;
            burst <= '0;
            data_flag <= '0;
            wr_flag <= '0;
        end
        else
        begin
            if(data_flag && wr_flag && current_state == STATE_NORMAL) // To latch the data
            begin
                mem[addr[ADDR_WIDTH-1:2]] <= hwdata; 
            end
            
            if(hsel && current_state == STATE_NORMAL && hready)
            begin
                data_flag <= (htrans == HTRANS_NONSEQ || htrans == HTRANS_SEQ) ? 1'b1 : 1'b0; 
                wr_flag <= hwrite;
                
                if(htrans == HTRANS_NONSEQ || htrans == HTRANS_SEQ) // To latch the address
                    addr <= haddr;
                else
                    addr <= '0;
            end
            
            else if(current_state == STATE_ERR_CYC1)
            begin
                 addr <= '0;
                 wr_flag <= '0;
                 data_flag <= '0;      
            end
        end
    end
    
    // Combinational block for state machine logic and output evaluation
    always_comb
    begin
        hresp = HRESP_OKAY;
        hreadyout = 1'b1;
        next_state = current_state;
        
        case(current_state)
            STATE_NORMAL: // Currently functioning correctly
                begin
                    if(addr_invalid)
                        begin
                            next_state = STATE_ERR_CYC1;
                        end
                end
            STATE_ERR_CYC1: // First error cycle
                begin
                    hreadyout = 1'b0;
                    hresp = HRESP_ERROR;
                    next_state = STATE_ERR_CYC2;
                end
            STATE_ERR_CYC2: // Second error cycle
                begin
                    hresp = HRESP_ERROR;
                    hreadyout = 1'b1;
                    next_state = STATE_NORMAL;
                end
            default: next_state = STATE_NORMAL;
        endcase
    end
    
    // Sequential block for state machine updates
    always_ff@(posedge hclk)
    begin
        if(!hresetn)
            current_state <= STATE_NORMAL;
        else
            current_state <= next_state;
    end
    
endmodule
