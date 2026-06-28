# AXI4-Lite Slave Peripheral — RTL Design & Functional Verification

A fully verified AXI4-Lite slave peripheral implemented in SystemVerilog, with a class-based UVM-mirrored testbench. All 150 functional checks pass with 100% coverage closure.

---

## Results

| Metric | Result |
|--------|--------|
| Scoreboard checks | 150 / 150 PASSED |
| Functional coverage | 100% |
| SVA assertion violations | 0 |
| Simulator | Vivado XSim 2025.2 |

---

## Design Overview

The DUT is a 4-register AXI4-Lite slave with the following features:

- **All five AXI4-Lite channels** implemented: AW, W, B, AR, R
- **Order-independent AW/W handling** — write address and write data are accepted independently, in either order, using separate pending flags
- **Byte-lane strobe support** — each write byte lane is independently controllable via `WSTRB`
- **SLVERR generation** — out-of-range addresses return AXI SLVERR (`2'b10`) on both read and write paths
- **Protocol-correct handshake timing** — `AWREADY` and `ARREADY` are one-cycle pulses; all `VALID` signals are held stable until their respective `READY` handshakes complete
- **Parameterized** — `ADDR_WIDTH` and `DATA_WIDTH` are module parameters

### Register Map

| Offset | Name | Access | Reset |
|--------|------|--------|-------|
| `0x00` | REG0 | R/W | `0x00000000` |
| `0x04` | REG1 | R/W | `0x00000000` |
| `0x08` | REG2 | R/W | `0x00000000` |
| `0x0C` | REG3 | R/W | `0x00000000` |

Any address outside `[0x00:0x0C]` or any unaligned access returns SLVERR.

---

## Files

| File | Description |
|------|-------------|
| `axi4_lite_slave.sv` | AXI4-Lite slave RTL (DUT) |
| `tb_axi4_lite_slave.sv` | Testbench: interface, classes, SVA checker, top module |

## How to Run (Vivado XSim)

1. Add `axi4_lite_slave.sv` as a **Design Source**
2. Add `tb_axi4_lite_slave.sv` as a **Simulation Source**
3. Set `tb_axi4_lite_slave` as the simulation top
4. Run **Flow → Run Simulation → Run Behavioral Simulation → Run All**
