# AMBA Protocols — SystemVerilog RTL & Verification

A unified repository containing RTL implementations and class-based SystemVerilog verification environments for three AMBA bus protocols: AXI4-Lite, APB4, and AHB-Lite.

All designs target Vivado 2025.2 / XSim and use a UVM-mirrored methodology without any UVM dependency.

---

## Repository Structure

```
AMBA-Protocols/
├── AXI/
│   ├── axi4_lite_slave.sv       — AXI4-Lite slave RTL (DUT)
│   ├── tb_axi4_lite_slave.sv    — Testbench with interface, classes, SVA, top
│   └── README.md
│
├── APB4/
│   ├── apb4_slave.sv            — APB4 slave RTL (DUT)
│   ├── tb_top.sv                — Testbench with generator, driver, monitor, scoreboard
│   └── README.md
│
├── AHB_LITE/
│   ├── ahb_slave.sv             — AHB-Lite slave memory endpoint (DUT)
│   ├── ahb_top_tb.sv            — Complete class-based testbench
│   └── README.md
│
└── README.md                    — This file
```

---

## Protocol Summaries

### AXI4-Lite (`AXI/`)

A 4-register AXI4-Lite slave implementing all five channels (AW, W, B, AR, R) with order-independent write handling, byte-lane strobes, SLVERR for invalid addresses, and 15 SVA protocol assertions.

| Metric | Result |
|--------|--------|
| Scoreboard checks | 150 / 150 PASSED |
| Functional coverage | 100% |
| SVA violations | 0 |

### APB4 (`APB4/`)

A parameterized, zero-wait-state APB4 slave with an 8-register file, byte-lane masking via `PSTRB`, TrustZone protection (`PPROT`), read-only register enforcement, and 5 SVA protocol assertions.

| Metric | Result |
|--------|--------|
| Transactions | 300 |
| Functional coverage | 100% |
| Pass rate | 100% |

### AHB-Lite (`AHB_LITE/`)

A 256-word AHB-Lite slave memory endpoint with a protocol-compliant 2-cycle error response FSM for out-of-bounds access detection, and 5 SVA properties bound in the interface.

| Metric | Result |
|--------|--------|
| Transactions checked | 32 |
| PASS | 32 |
| Functional coverage | 100% |

---

## Tool Environment

| Item | Details |
|------|---------|
| Language | SystemVerilog (IEEE 1800-2017) |
| Simulator | Vivado XSim 2025.2 |
| Methodology | Class-based SV, UVM-mirrored (no UVM dependency) |
| Protocol references | ARM IHI0022E (AXI), ARM IHI0024 (APB), ARM IHI0033 (AHB-Lite) |



<img width="2816" height="1536" alt="AMBA Protocol Image" src="https://github.com/user-attachments/assets/b05d4702-5e86-4f1c-8d5e-30f13c4217cb" />
