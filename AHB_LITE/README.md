# AHB-Lite Slave — RTL Design & Functional Verification

A zero-wait-state AHB-Lite slave memory endpoint with a fully protocol-compliant 2-cycle error response FSM. Verified with a UVM-mirrored class-based SystemVerilog testbench.

**Final result:** 32 checks, 32 PASS, 0 FAIL, 100% functional coverage.

## Features

| Feature | Details |
|---------|---------|
| Memory capacity | 256 × 32-bit words (1 KB) |
| Transfer width | 32-bit word only |
| Out-of-bounds detection | Combinational — triggers 2-cycle error FSM |
| Error response | AHB-Lite spec-compliant 2-cycle handshake |
| Reset | Synchronous active-low (`HRESETN`) |

## Files

| File | Description |
|------|-------------|
| `ahb_slave.sv` | AHB-Lite slave memory endpoint (DUT) |
| `ahb_top_tb.sv` | Complete class-based SV testbench |

## How to Run (Vivado XSim)

1. Add `ahb_slave.sv` as a **Design Source**
2. Add `ahb_top_tb.sv` as a **Simulation Source**
3. Set `ahb_tb_top` as the simulation top
4. Run **Flow → Run Simulation → Run Behavioral Simulation → Run All**
