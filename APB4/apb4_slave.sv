`timescale 1ns / 1ps
`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:       [Your Company/Institution]
// Engineer:      [Your Name]
// 
// Create Date:   19.06.2026 20:39:05
// Design Name:   APB4 Memory-Mapped Register Peripheral
// Module Name:   apb4_slave
// Project Name:  AMBA Protocol Implementation
// Target Devices: Generic (ASIC / FPGA)
// Tool Versions: SystemVerilog 2012 Compliant Simulator
// Description:   
//   Fully compliant AMBA APB4 zero-wait-state slave module. 
//   Features include:
//   - Parameterized address width, data width, and register count.
//   - Byte-level write masking using PSTRB.
//   - TrustZone security protection using PPROT.
//   - Strict protocol timing adherence (1-cycle SETUP, combinational ACCESS).
//   - Robust error handling (PSLVERR) for out-of-bounds, unaligned, read-only, 
//     and security violations.
// 
// Dependencies:  None (Standalone IP)
// 
// Revision:
// Revision 1.00 - Final Production-Ready RTL Completed
// Additional Comments:
//   Custom Register Map Rules Applied:
//   - reg_file[0] is strictly Read-Only.
//   - reg_file[N_REGS-1] is Secure-Only (requires PPROT[1] == 0).
//   - PREADY is permanently tied to 1'b1 (0 wait states).
//////////////////////////////////////////////////////////////////////////////////

module apb4_slave #(
    parameter int ADDR_W = 12,  // Address bus width
    parameter int DATA_W = 32,  // Data width (typically 32 for APB)
    parameter int N_REGS = 8    // Number of 32-bit registers
) (
    // Global Clock and Reset
    input  logic                PCLK,
    input  logic                PRESETn,

    // Master to Slave (Bridge to Peripheral)
    input  logic [ADDR_W-1:0]   PADDR,
    input  logic                PSEL,
    input  logic                PENABLE,
    input  logic                PWRITE,
    input  logic [DATA_W-1:0]   PWDATA,
    input  logic [DATA_W/8-1:0] PSTRB,   // Byte-lane write enables
    input  logic [2:0]          PPROT,   // Protection attributes (TrustZone)

    // Slave to Master (Peripheral to Bridge)
    output logic                PREADY,
    output logic                PSLVERR,
    output logic [DATA_W-1:0]   PRDATA
);

    // Local Parameters
    localparam int ADDR_RANGE = N_REGS * (DATA_W/8);
    
    // Register File with the reg_file[N_REGS-1] as the most secure one and reg_file[0] is read only
    logic [DATA_W-1:0] reg_file [0:N_REGS-1]; 
    
    // Registers required
    logic error_flag; // For recording all errors
    logic [$clog2(N_REGS)-1:0] reg_idx; // For Indexing
    
    // Internal Phase and Transfer Qualifiers
    logic apb_setup;
    logic apb_access;
    logic apb_wr;
    logic apb_rd;
    
    assign reg_idx = PADDR[$clog2(N_REGS)+1 : 2]; // Index of the accessing register
    
    // Infer the FSM state directly from the bridge signals
    assign apb_setup  = PSEL & ~PENABLE;
    assign apb_access = PSEL & PENABLE;

    // Error logic: unaligned, out-of-bounds, TrustZone violation, or write to read-only reg
    assign error_flag = (PADDR[1:0] != 2'b00) ||
                        (PADDR > (ADDR_RANGE - 1)) || 
                        ((reg_idx == N_REGS - 1) && PPROT[1]) || // PPROT[1]==1 means Non-secure
                        ((reg_idx == 0) && PWRITE);

    // Qualify the transfers to protect the register file
    assign apb_wr = apb_access &  PWRITE & ~error_flag;
    assign apb_rd = apb_access & ~PWRITE & ~error_flag;
    
    // Write Logic    
    always_ff@(posedge PCLK)
    begin
         if(!PRESETn)
         begin
             for(int i = 0; i < N_REGS; i++) begin
                 reg_file[i] <= '0;
             end
         end
         else
         begin
             // Only write during a valid ACCESS phase write transfer
             if(apb_wr)
             begin
                 for (int b = 0; b < DATA_W/8; b++) // For writing to the particular byte of the reg_file
                 begin
                     if (PSTRB[b]) 
                     begin
                         reg_file[reg_idx][b*8 +: 8] <= PWDATA[b*8 +: 8]; //Index Part Select operator (+:) [starting_bit +: width]
                     end
                 end                   
             end
         end
    end
    
    // It is a zero wait state
    assign PREADY  = 1'b1;
    
    // PSLVERR must only be asserted simultaneously with PREADY=1 on the ACCESS cycle
    assign PSLVERR = apb_access & error_flag;
    
    // Read data is multiplexed combinationally to avoid 1-cycle lag
    assign PRDATA  = (apb_rd) ? reg_file[reg_idx] : '0;

endmodule
