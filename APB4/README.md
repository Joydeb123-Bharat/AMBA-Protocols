# APB4 Memory-Mapped Slave Peripheral

A fully verified AMBA APB4 slave implementation in SystemVerilog. 300-transaction regression: **100% functional coverage, 100% pass rate, zero protocol assertion failures.**

## Design Overview

`apb4_slave` is a parameterized, zero-wait-state APB4 peripheral with an 8-register memory-mapped register file featuring:

- **Byte-level write masking** via `PSTRB`
- **TrustZone-aware security**: highest register is secure-access-only when `PPROT[1]` (non-secure) is asserted
- **Read-only protection**: register 0 rejects all write attempts
- **Robust error reporting** via `PSLVERR` for out-of-bounds, unaligned, read-only, and security violations
- **Strict 2-phase protocol timing** (SETUP → ACCESS) with `PREADY` permanently tied high

## Files

| File | Description |
|------|-------------|
| `apb4_slave.sv` | APB4 slave RTL (DUT) |
| `tb_top.sv` | Testbench: interface, protocol checker, generator, driver, monitor, scoreboard, coverage, environment |

## How to Run (Vivado XSim)

1. Add `apb4_slave.sv` to design sources
2. Add `tb_top.sv` to simulation sources
3. Set simulation run time to `-all`
4. Run `launch_simulation` then `run -all` in the Tcl console
