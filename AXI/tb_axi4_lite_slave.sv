`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 28.06.2026 00:34:43
// Design Name: 
// Module Name: tb_axi4_lite_slave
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


`timescale 1ns / 1ps

// AXI4-Lite interface - defines all five channel signals and clocking blocks
interface axi4_lite_if #(
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 32
)(
    input logic ACLK,
    input logic ARESETn
);
    // Write Address Channel
    logic [ADDR_WIDTH-1:0]     AWADDR;
    logic [2:0]                AWPROT;
    logic                      AWVALID;
    logic                      AWREADY;

    // Write Data Channel
    logic [DATA_WIDTH-1:0]     WDATA;
    logic [(DATA_WIDTH/8)-1:0] WSTRB;
    logic                      WVALID;
    logic                      WREADY;

    // Write Response Channel
    logic [1:0]                BRESP;
    logic                      BVALID;
    logic                      BREADY;

    // Read Address Channel
    logic [ADDR_WIDTH-1:0]     ARADDR;
    logic [2:0]                ARPROT;
    logic                      ARVALID;
    logic                      ARREADY;

    // Read Data Channel
    logic [DATA_WIDTH-1:0]     RDATA;
    logic [1:0]                RRESP;
    logic                      RVALID;
    logic                      RREADY;

    clocking master_cb @(posedge ACLK);
        default input #1 output #1;
        output AWADDR, AWPROT, AWVALID;
        output WDATA, WSTRB, WVALID;
        input  AWREADY;
        input  WREADY;
        output BREADY;
        input  BRESP, BVALID;
        output ARADDR, ARPROT, ARVALID;
        input  ARREADY;
        output RREADY;
        input  RDATA, RRESP, RVALID;
    endclocking

    clocking monitor_cb @(posedge ACLK);
        default input #1;
        input AWADDR, AWPROT, AWVALID, AWREADY;
        input WDATA,  WSTRB,  WVALID,  WREADY;
        input BRESP,  BVALID, BREADY;
        input ARADDR, ARPROT, ARVALID, ARREADY;
        input RDATA,  RRESP,  RVALID,  RREADY;
    endclocking

    modport master  (clocking master_cb,  input ACLK, ARESETn);
    modport monitor (clocking monitor_cb, input ACLK, ARESETn);

endinterface


class axi4_lite_txn;
    localparam ADDR_WIDTH = 32;
    localparam DATA_WIDTH = 32;

    typedef enum logic { READ, WRITE } txn_kind_t;

    rand txn_kind_t              kind;
    rand logic [31:0]            addr;
    rand logic [31:0]            data;
    rand logic [3:0]             strb;
    rand int unsigned            bready_delay;
    rand int unsigned            rready_delay;

    constraint valid_addr_c   { addr inside {32'h0, 32'h4, 32'h8, 32'hC}; }
    constraint strb_nonzero_c { strb != 4'h0; }
    constraint bready_delay_c { bready_delay inside {[0:5]}; }
    constraint rready_delay_c { rready_delay inside {[0:5]}; }

    logic [1:0]  bresp;
    logic [31:0] rdata;
    logic [1:0]  rresp;

    function void print(input string tag = "TXN");
        $display("[%0t][%s] %s addr=0x%08h data=0x%08h strb=0b%04b bresp=%02b rresp=%02b",
                 $time, tag,
                 kind == WRITE ? "WRITE" : "READ ",
                 addr, data, strb, bresp, rresp);
    endfunction

endclass


class axi4_lite_driver;

    virtual axi4_lite_if #(32, 32).master vif;

    function new(virtual axi4_lite_if #(32, 32).master vif);
        this.vif = vif;
    endfunction

    task idle();
        vif.master_cb.AWVALID <= 1'b0;
        vif.master_cb.AWADDR  <= '0;
        vif.master_cb.AWPROT  <= '0;
        vif.master_cb.WVALID  <= 1'b0;
        vif.master_cb.WDATA   <= '0;
        vif.master_cb.WSTRB   <= '0;
        vif.master_cb.BREADY  <= 1'b0;
        vif.master_cb.ARVALID <= 1'b0;
        vif.master_cb.ARADDR  <= '0;
        vif.master_cb.ARPROT  <= '0;
        vif.master_cb.RREADY  <= 1'b0;
    endtask

    task drive(axi4_lite_txn txn);
        if (txn.kind == axi4_lite_txn::WRITE)
            drive_write(txn);
        else
            drive_read(txn);
    endtask

    task drive_write(axi4_lite_txn txn);
        fork
            drive_aw(txn);
            drive_w(txn);
        join
        drive_b(txn);
    endtask

    task drive_aw(axi4_lite_txn txn);
        vif.master_cb.AWADDR  <= txn.addr;
        vif.master_cb.AWPROT  <= 3'b000;
        vif.master_cb.AWVALID <= 1'b1;
        @(vif.master_cb);
        while (!vif.master_cb.AWREADY)
            @(vif.master_cb);
        vif.master_cb.AWVALID <= 1'b0;
        vif.master_cb.AWADDR  <= '0;
    endtask

    task drive_w(axi4_lite_txn txn);
        vif.master_cb.WDATA  <= txn.data;
        vif.master_cb.WSTRB  <= txn.strb;
        vif.master_cb.WVALID <= 1'b1;
        @(vif.master_cb);
        while (!vif.master_cb.WREADY)
            @(vif.master_cb);
        vif.master_cb.WVALID <= 1'b0;
        vif.master_cb.WDATA  <= '0;
        vif.master_cb.WSTRB  <= '0;
    endtask

    task drive_b(axi4_lite_txn txn);
        while (!vif.master_cb.BVALID)
            @(vif.master_cb);
        repeat(txn.bready_delay) @(vif.master_cb);
        vif.master_cb.BREADY <= 1'b1;
        @(vif.master_cb);
        txn.bresp = vif.master_cb.BRESP;
        vif.master_cb.BREADY <= 1'b0;
    endtask

    task drive_read(axi4_lite_txn txn);
        vif.master_cb.ARADDR  <= txn.addr;
        vif.master_cb.ARPROT  <= 3'b000;
        vif.master_cb.ARVALID <= 1'b1;
        @(vif.master_cb);
        while (!vif.master_cb.ARREADY)
            @(vif.master_cb);
        vif.master_cb.ARVALID <= 1'b0;
        vif.master_cb.ARADDR  <= '0;
        while (!vif.master_cb.RVALID)
            @(vif.master_cb);
        repeat(txn.rready_delay) @(vif.master_cb);
        vif.master_cb.RREADY <= 1'b1;
        @(vif.master_cb);
        txn.rdata = vif.master_cb.RDATA;
        txn.rresp = vif.master_cb.RRESP;
        vif.master_cb.RREADY <= 1'b0;
    endtask

endclass


class axi4_lite_scoreboard;
    localparam DATA_WIDTH = 32;
    localparam NUM_REGS   = 4;

    logic [31:0] ref_regs [NUM_REGS];

    int unsigned checks_passed;
    int unsigned checks_failed;

    function new();
        foreach (ref_regs[i]) ref_regs[i] = '0;
        checks_passed = 0;
        checks_failed = 0;
    endfunction

    function int get_reg_idx(input logic [31:0] addr);
        int idx = int'(addr[31:2]);
        if (idx >= NUM_REGS) return -1;
        return idx;
    endfunction

    function void check_write(axi4_lite_txn txn);
        int idx = get_reg_idx(txn.addr);
        automatic logic [1:0] expected_bresp;

        if (idx < 0) begin
            expected_bresp = 2'b10;
        end else begin
            expected_bresp = 2'b00;
            for (int b = 0; b < 4; b++)
                if (txn.strb[b])
                    ref_regs[idx][8*b +: 8] = txn.data[8*b +: 8];
        end

        if (txn.bresp !== expected_bresp) begin
            $error("[SCOREBOARD][FAIL] WRITE addr=0x%08h: BRESP got %02b expected %02b",
                   txn.addr, txn.bresp, expected_bresp);
            checks_failed++;
        end else begin
            $display("[SCOREBOARD][PASS] WRITE addr=0x%08h data=0x%08h strb=0b%04b BRESP=%02b",
                     txn.addr, txn.data, txn.strb, txn.bresp);
            checks_passed++;
        end
    endfunction

    function void check_read(axi4_lite_txn txn);
        int idx = get_reg_idx(txn.addr);
        automatic logic [31:0] expected_data;
        automatic logic [1:0]  expected_rresp;

        if (idx < 0) begin
            expected_rresp = 2'b10;
            expected_data  = '0;
        end else begin
            expected_rresp = 2'b00;
            expected_data  = ref_regs[idx];
        end

        if (txn.rresp !== expected_rresp) begin
            $error("[SCOREBOARD][FAIL] READ  addr=0x%08h: RRESP got %02b expected %02b",
                   txn.addr, txn.rresp, expected_rresp);
            checks_failed++;
        end else if (idx >= 0 && txn.rdata !== expected_data) begin
            $error("[SCOREBOARD][FAIL] READ  addr=0x%08h: RDATA got 0x%08h expected 0x%08h",
                   txn.addr, txn.rdata, expected_data);
            checks_failed++;
        end else begin
            $display("[SCOREBOARD][PASS] READ  addr=0x%08h RDATA=0x%08h RRESP=%02b",
                     txn.addr, txn.rdata, txn.rresp);
            checks_passed++;
        end
    endfunction

    function void check(axi4_lite_txn txn);
        if (txn.kind == axi4_lite_txn::WRITE)
            check_write(txn);
        else
            check_read(txn);
    endfunction

    function void report();
        $display("[SCOREBOARD] Total checks: %0d  PASSED: %0d  FAILED: %0d",
                 checks_passed + checks_failed, checks_passed, checks_failed);
        if (checks_failed == 0)
            $display("[SCOREBOARD] ALL TESTS PASSED");
        else
            $error("[SCOREBOARD] %0d TEST(S) FAILED", checks_failed);
    endfunction

endclass


class axi4_lite_coverage;

    logic [31:0]               sample_addr;
    axi4_lite_txn::txn_kind_t  sample_kind;
    logic [1:0]                sample_resp;
    logic [3:0]                sample_strb;
    int unsigned               sample_bready_dly;
    int unsigned               sample_rready_dly;

    covergroup axi4_lite_cg;
        cp_addr: coverpoint sample_addr {
            bins reg0    = {32'h00};
            bins reg1    = {32'h04};
            bins reg2    = {32'h08};
            bins reg3    = {32'h0C};
            bins invalid = {[32'h10:32'hFF]};
        }

        cp_kind: coverpoint sample_kind {
            bins write = {axi4_lite_txn::WRITE};
            bins read  = {axi4_lite_txn::READ};
        }

        cp_resp: coverpoint sample_resp {
            bins okay   = {2'b00};
            bins slverr = {2'b10};
        }

        cp_strb: coverpoint sample_strb {
            bins byte0_only = {4'b0001};
            bins byte1_only = {4'b0010};
            bins byte2_only = {4'b0100};
            bins byte3_only = {4'b1000};
            bins lower_half = {4'b0011};
            bins upper_half = {4'b1100};
            bins all_bytes  = {4'b1111};
            bins other[]    = default;
        }

        cp_bready_dly: coverpoint sample_bready_dly {
            bins immediate = {0};
            bins short_dly = {[1:2]};
            bins long_dly  = {[3:5]};
        }

        cp_rready_dly: coverpoint sample_rready_dly {
            bins immediate = {0};
            bins short_dly = {[1:2]};
            bins long_dly  = {[3:5]};
        }

        cx_addr_kind: cross cp_addr, cp_kind {
            ignore_bins invalid_read = binsof(cp_addr.invalid) && binsof(cp_kind.read);
        }

        cx_kind_resp: cross cp_kind, cp_resp;

    endgroup

    function new();
        axi4_lite_cg = new();
    endfunction

    function void sample(axi4_lite_txn txn);
        sample_addr       = txn.addr;
        sample_kind       = txn.kind;
        sample_resp       = (txn.kind == axi4_lite_txn::WRITE) ? txn.bresp : txn.rresp;
        sample_strb       = txn.strb;
        sample_bready_dly = txn.bready_delay;
        sample_rready_dly = txn.rready_delay;
        axi4_lite_cg.sample();
    endfunction

    function void report();
        $display("[COVERAGE] Functional coverage: %.2f%%", axi4_lite_cg.get_coverage());
    endfunction

endclass


module axi4_lite_sva #(
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 32
)(
    input logic                      ACLK,
    input logic                      ARESETn,
    input logic [ADDR_WIDTH-1:0]     AWADDR,
    input logic                      AWVALID,
    input logic                      AWREADY,
    input logic [DATA_WIDTH-1:0]     WDATA,
    input logic [(DATA_WIDTH/8)-1:0] WSTRB,
    input logic                      WVALID,
    input logic                      WREADY,
    input logic [1:0]                BRESP,
    input logic                      BVALID,
    input logic                      BREADY,
    input logic [ADDR_WIDTH-1:0]     ARADDR,
    input logic                      ARVALID,
    input logic                      ARREADY,
    input logic [DATA_WIDTH-1:0]     RDATA,
    input logic [1:0]                RRESP,
    input logic                      RVALID,
    input logic                      RREADY
);

    property aw_valid_stable;
        @(posedge ACLK) disable iff (!ARESETn)
        (AWVALID && !AWREADY) |=> AWVALID;
    endproperty
    assert_aw_valid_stable: assert property(aw_valid_stable)
        else $error("[SVA] AWVALID deasserted before AWREADY handshake");

    property aw_addr_stable;
        @(posedge ACLK) disable iff (!ARESETn)
        (AWVALID && !AWREADY) |=> $stable(AWADDR);
    endproperty
    assert_aw_addr_stable: assert property(aw_addr_stable)
        else $error("[SVA] AWADDR changed while AWVALID high and AWREADY low");

    property w_valid_stable;
        @(posedge ACLK) disable iff (!ARESETn)
        (WVALID && !WREADY) |=> WVALID;
    endproperty
    assert_w_valid_stable: assert property(w_valid_stable)
        else $error("[SVA] WVALID deasserted before WREADY handshake");

    property w_data_stable;
        @(posedge ACLK) disable iff (!ARESETn)
        (WVALID && !WREADY) |=> ($stable(WDATA) && $stable(WSTRB));
    endproperty
    assert_w_data_stable: assert property(w_data_stable)
        else $error("[SVA] WDATA/WSTRB changed while WVALID high and WREADY low");

    property b_valid_stable;
        @(posedge ACLK) disable iff (!ARESETn)
        (BVALID && !BREADY) |=> BVALID;
    endproperty
    assert_b_valid_stable: assert property(b_valid_stable)
        else $error("[SVA] BVALID deasserted before BREADY handshake");

    property b_resp_stable;
        @(posedge ACLK) disable iff (!ARESETn)
        (BVALID && !BREADY) |=> $stable(BRESP);
    endproperty
    assert_b_resp_stable: assert property(b_resp_stable)
        else $error("[SVA] BRESP changed while BVALID high and BREADY low");

    property ar_valid_stable;
        @(posedge ACLK) disable iff (!ARESETn)
        (ARVALID && !ARREADY) |=> ARVALID;
    endproperty
    assert_ar_valid_stable: assert property(ar_valid_stable)
        else $error("[SVA] ARVALID deasserted before ARREADY handshake");

    property ar_addr_stable;
        @(posedge ACLK) disable iff (!ARESETn)
        (ARVALID && !ARREADY) |=> $stable(ARADDR);
    endproperty
    assert_ar_addr_stable: assert property(ar_addr_stable)
        else $error("[SVA] ARADDR changed while ARVALID high and ARREADY low");

    property r_valid_stable;
        @(posedge ACLK) disable iff (!ARESETn)
        (RVALID && !RREADY) |=> RVALID;
    endproperty
    assert_r_valid_stable: assert property(r_valid_stable)
        else $error("[SVA] RVALID deasserted before RREADY handshake");

    property r_data_stable;
        @(posedge ACLK) disable iff (!ARESETn)
        (RVALID && !RREADY) |=> ($stable(RDATA) && $stable(RRESP));
    endproperty
    assert_r_data_stable: assert property(r_data_stable)
        else $error("[SVA] RDATA/RRESP changed while RVALID high and RREADY low");

    property b_resp_legal;
        @(posedge ACLK) disable iff (!ARESETn)
        BVALID |-> (BRESP == 2'b00 || BRESP == 2'b10);
    endproperty
    assert_b_resp_legal: assert property(b_resp_legal)
        else $error("[SVA] Illegal BRESP value: %02b", BRESP);

    property r_resp_legal;
        @(posedge ACLK) disable iff (!ARESETn)
        RVALID |-> (RRESP == 2'b00 || RRESP == 2'b10);
    endproperty
    assert_r_resp_legal: assert property(r_resp_legal)
        else $error("[SVA] Illegal RRESP value: %02b", RRESP);

    property aw_ready_pulse;
        @(posedge ACLK) disable iff (!ARESETn)
        (AWVALID && AWREADY) |=> !AWREADY;
    endproperty
    assert_aw_ready_pulse: assert property(aw_ready_pulse)
        else $error("[SVA] AWREADY held high for more than one cycle after handshake");

    property ar_ready_pulse;
        @(posedge ACLK) disable iff (!ARESETn)
        (ARVALID && ARREADY) |=> !ARREADY;
    endproperty
    assert_ar_ready_pulse: assert property(ar_ready_pulse)
        else $error("[SVA] ARREADY held high for more than one cycle after handshake");

    property wstrb_nonzero;
        @(posedge ACLK) disable iff (!ARESETn)
        WVALID |-> (WSTRB != '0);
    endproperty
    assert_wstrb_nonzero: assert property(wstrb_nonzero)
        else $error("[SVA] WSTRB is all-zero while WVALID asserted");

endmodule


module tb_axi4_lite_slave;

    localparam ADDR_WIDTH = 32;
    localparam DATA_WIDTH = 32;

    logic ACLK    = 0;
    logic ARESETn = 0;

    always #5 ACLK = ~ACLK;  // 100 MHz

    axi4_lite_if #(ADDR_WIDTH, DATA_WIDTH) axi_if (.ACLK(ACLK), .ARESETn(ARESETn));

    axi4_lite_slave #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH)
    ) dut (
        .ACLK    (ACLK),
        .ARESETn (ARESETn),
        .AWADDR  (axi_if.AWADDR),
        .AWPROT  (axi_if.AWPROT),
        .AWVALID (axi_if.AWVALID),
        .AWREADY (axi_if.AWREADY),
        .WDATA   (axi_if.WDATA),
        .WSTRB   (axi_if.WSTRB),
        .WVALID  (axi_if.WVALID),
        .WREADY  (axi_if.WREADY),
        .BRESP   (axi_if.BRESP),
        .BVALID  (axi_if.BVALID),
        .BREADY  (axi_if.BREADY),
        .ARADDR  (axi_if.ARADDR),
        .ARPROT  (axi_if.ARPROT),
        .ARVALID (axi_if.ARVALID),
        .ARREADY (axi_if.ARREADY),
        .RDATA   (axi_if.RDATA),
        .RRESP   (axi_if.RRESP),
        .RVALID  (axi_if.RVALID),
        .RREADY  (axi_if.RREADY)
    );

    axi4_lite_sva #(ADDR_WIDTH, DATA_WIDTH) sva_checker (
        .ACLK    (ACLK),
        .ARESETn (ARESETn),
        .AWADDR  (axi_if.AWADDR),
        .AWVALID (axi_if.AWVALID),
        .AWREADY (axi_if.AWREADY),
        .WDATA   (axi_if.WDATA),
        .WSTRB   (axi_if.WSTRB),
        .WVALID  (axi_if.WVALID),
        .WREADY  (axi_if.WREADY),
        .BRESP   (axi_if.BRESP),
        .BVALID  (axi_if.BVALID),
        .BREADY  (axi_if.BREADY),
        .ARADDR  (axi_if.ARADDR),
        .ARVALID (axi_if.ARVALID),
        .ARREADY (axi_if.ARREADY),
        .RDATA   (axi_if.RDATA),
        .RRESP   (axi_if.RRESP),
        .RVALID  (axi_if.RVALID),
        .RREADY  (axi_if.RREADY)
    );

    axi4_lite_driver     driver;
    axi4_lite_scoreboard scoreboard;
    axi4_lite_coverage   coverage;

    axi4_lite_txn txn;

    task run_txn(axi4_lite_txn t);
        driver.drive(t);
        scoreboard.check(t);
        coverage.sample(t);
        t.print("TB");
    endtask

    task write(
        input logic [31:0] addr,
        input logic [31:0] data,
        input logic [3:0]  strb       = 4'hF,
        input int unsigned bready_dly = 0
    );
        txn              = new();
        txn.kind         = axi4_lite_txn::WRITE;
        txn.addr         = addr;
        txn.data         = data;
        txn.strb         = strb;
        txn.bready_delay = bready_dly;
        run_txn(txn);
    endtask

    task read(
        input logic [31:0] addr,
        input int unsigned rready_dly = 0
    );
        txn              = new();
        txn.kind         = axi4_lite_txn::READ;
        txn.addr         = addr;
        txn.strb         = 4'hF;
        txn.rready_delay = rready_dly;
        run_txn(txn);
    endtask

    task test_basic_write_read();
        $display("\n[TEST 1] Basic write and read-back on all registers");
        write(32'h00, 32'hDEAD_BEEF);
        write(32'h04, 32'hCAFE_BABE);
        write(32'h08, 32'hA5A5_A5A5);
        write(32'h0C, 32'h5A5A_5A5A);
        read(32'h00);
        read(32'h04);
        read(32'h08);
        read(32'h0C);
    endtask

    task test_byte_strobes();
        $display("\n[TEST 2] Byte strobe partial writes");
        write(32'h00, 32'hFFFF_FFFF, 4'hF);
        write(32'h00, 32'h0000_00AA, 4'h1);
        read(32'h00);
        write(32'h00, 32'hBB00_0000, 4'h8);
        read(32'h00);
        write(32'h04, 32'h1234_5678, 4'hF);
        write(32'h04, 32'h0000_CCDD, 4'h3);
        read(32'h04);
    endtask

    task test_invalid_address();
        $display("\n[TEST 3] Invalid address error response");
        write(32'h00, 32'hABCD_1234);
        txn              = new();
        txn.kind         = axi4_lite_txn::WRITE;
        txn.addr         = 32'h10;
        txn.data         = 32'hDEAD_DEAD;
        txn.strb         = 4'hF;
        txn.bready_delay = 0;
        run_txn(txn);
        read(32'h00);
        txn              = new();
        txn.kind         = axi4_lite_txn::READ;
        txn.addr         = 32'hFF;
        txn.rready_delay = 0;
        run_txn(txn);
    endtask

    task test_bready_delay();
        $display("\n[TEST 4] Delayed BREADY handshake");
        write(32'h00, 32'h1111_1111, 4'hF, 3);
        write(32'h04, 32'h2222_2222, 4'hF, 5);
        read(32'h00);
        read(32'h04);
    endtask

    task test_rready_delay();
        $display("\n[TEST 5] Delayed RREADY handshake");
        write(32'h08, 32'h3333_3333);
        read(32'h08, 4);
        write(32'h0C, 32'h4444_4444);
        read(32'h0C, 5);
    endtask

    task test_consecutive_writes();
        $display("\n[TEST 6] Consecutive writes to all registers");
        write(32'h00, 32'hAAAA_AAAA);
        write(32'h04, 32'hBBBB_BBBB);
        write(32'h08, 32'hCCCC_CCCC);
        write(32'h0C, 32'hDDDD_DDDD);
        read(32'h00);
        read(32'h04);
        read(32'h08);
        read(32'h0C);
    endtask

    task test_write_after_read();
        $display("\n[TEST 7] Write-after-read coherence");
        write(32'h00, 32'h0000_0001);
        read(32'h00);
        write(32'h00, 32'h0000_0002);
        read(32'h00);
        write(32'h00, 32'hFFFF_FFFF);
        read(32'h00);
    endtask

    task test_random(input int unsigned num_txns = 50);
        $display("\n[TEST 8] Constrained random - %0d transactions", num_txns);
        repeat(num_txns) begin
            txn = new();
            if (!txn.randomize())
                $fatal(1, "[TB] Randomization failed");
            run_txn(txn);
        end
    endtask

    task test_data_patterns();
        $display("\n[TEST 9] Data boundary patterns");
        write(32'h00, 32'hFFFF_FFFF);
        read(32'h00);
        write(32'h00, 32'h0000_0000);
        read(32'h00);
        write(32'h00, 32'h5555_5555);
        read(32'h00);
        write(32'h00, 32'hAAAA_AAAA);
        read(32'h00);
    endtask

    initial begin
        driver     = new(axi_if.master);
        scoreboard = new();
        coverage   = new();

        driver.idle();

        ARESETn = 1'b0;
        repeat(5) @(posedge ACLK);
        @(negedge ACLK);
        ARESETn = 1'b1;
        $display("[TB] Reset deasserted at %0t", $time);

        repeat(2) @(posedge ACLK);

        test_basic_write_read();
        test_byte_strobes();
        test_invalid_address();
        test_bready_delay();
        test_rready_delay();
        test_consecutive_writes();
        test_write_after_read();
        test_data_patterns();
        test_random(100);

        repeat(10) @(posedge ACLK);

        scoreboard.report();
        coverage.report();

        $finish;
    end

    initial begin
        #500000;
        $fatal(1, "[TB] TIMEOUT: simulation exceeded 500us - possible protocol deadlock");
    end

    initial begin
        $dumpfile("tb_axi4_lite_slave.vcd");
        $dumpvars(0, tb_axi4_lite_slave);
    end

endmodule
