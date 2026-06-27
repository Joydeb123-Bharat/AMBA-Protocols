`timescale 1ns/1ps

interface ahb_if #(
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 32
)(
    input logic hclk,
    input logic hresetn
);
    logic                    hsel;
    logic [ADDR_WIDTH-1:0]   haddr;
    logic [1:0]              htrans;
    logic                    hwrite;
    logic [2:0]              hsize;
    logic [2:0]              hburst;
    logic                    hready;

    logic [DATA_WIDTH-1:0]   hwdata;

    logic                    hreadyout;
    logic                    hresp;
    logic [DATA_WIDTH-1:0]   hrdata;

    clocking driver_cb @(posedge hclk);
        default input #1step output #1ns;
        input  hreadyout, hresp, hrdata;
        output hsel, haddr, htrans, hwrite, hsize, hburst, hready, hwdata;
    endclocking

    clocking monitor_cb @(posedge hclk);
        default input #1step;
        input hsel, haddr, htrans, hwrite, hsize, hburst, hready, hwdata;
        input hreadyout, hresp, hrdata;
    endclocking

    modport driver  (clocking driver_cb,  input hresetn);
    modport monitor (clocking monitor_cb, input hresetn);
    
    property p_hresp_stable;
        @(posedge hclk) disable iff(!hresetn)
        (hresp && !hreadyout) |-> ##1 (hresp == 1'b1);
    endproperty

    property p_hreadyout_low;
        @(posedge hclk) disable iff(!hresetn)
        $rose(hresp) |-> (hreadyout == 1'b0);
    endproperty 

    property p_hreadyout_recovery;
        @(posedge hclk) disable iff(!hresetn)
        $fell(hreadyout) |-> ##1 (hreadyout == 1'b1);
    endproperty

    property p_hsel_with_nonseq;
        @(posedge hclk) disable iff(!hresetn)
        (htrans == 2'b10 && hreadyout == 1'b1) |-> (hsel == 1'b1);
    endproperty

    property p_write_stable;
        @(posedge hclk) disable iff(!hresetn)
        (hreadyout == 1'b0 && hresp == 1'b0) |-> $stable(hwdata);
    endproperty

    assert property(p_hresp_stable)     else $error("ASSERT FAIL: hresp not stable during error");
    assert property(p_hreadyout_low)    else $error("ASSERT FAIL: hreadyout not low in ERR_CYC1");
    assert property(p_hreadyout_recovery) else $error("ASSERT FAIL: hreadyout not recovered");
    assert property(p_hsel_with_nonseq) else $error("ASSERT FAIL: hsel low during NONSEQ");
    assert property(p_write_stable)     else $error("ASSERT FAIL: hwdata changed during wait");

endinterface

class ahb_transaction #(parameter MEM_SIZE = 256);

    rand logic        hsel;
    rand logic [31:0] haddr;
    rand logic [1:0]  htrans;
    rand logic        hwrite;
    rand logic [2:0]  hsize;
    rand logic [2:0]  hburst;
    rand logic [31:0] hwdata;

    logic        hreadyout;
    logic        hresp;
    logic [31:0] hrdata;

    localparam logic [1:0] HTRANS_IDLE   = 2'b00;
    localparam logic [1:0] HTRANS_NONSEQ = 2'b10;
    localparam logic       HRESP_OKAY    = 1'b0;
    localparam logic       HRESP_ERROR   = 1'b1;

    constraint valid_align   { haddr[1:0] == 2'b00; }
    constraint valid_htrans  { htrans inside {HTRANS_NONSEQ}; }
    constraint valid_hsize   { hsize == 3'b010; }
    constraint valid_hsel    { (hsel == 1'b1); }
    constraint valid_inbound { (haddr >> 2) < MEM_SIZE; }
    constraint valid_hburst  { hburst == 3'b000; }
    
    function new();
    endfunction
    
    function void display(input string tag = "TXN");
        $display("[%s] %s ADDR=0x%08h WDATA=0x%08h RDATA=0x%08h HRESP=%s HREADYOUT=%b",
            tag,
            hwrite  ? "WRITE" : "READ ",
            haddr,
            hwdata,
            hrdata,
            (hresp === 1'b1) ? "ERROR" : "OKAY ",
            hreadyout
        );
    endfunction

    function void do_copy(ahb_transaction rhs);
        this.hsel      = rhs.hsel;
        this.haddr     = rhs.haddr;
        this.htrans    = rhs.htrans;
        this.hwrite    = rhs.hwrite;
        this.hsize     = rhs.hsize;
        this.hburst    = rhs.hburst;
        this.hwdata    = rhs.hwdata;
        this.hreadyout = rhs.hreadyout;
        this.hresp     = rhs.hresp;
        this.hrdata    = rhs.hrdata;
    endfunction

endclass

class ahb_generator;

    mailbox #(ahb_transaction) gen_drive; 
    
    integer count;
    int Trans_count;
    ahb_transaction txn;
    
    function new(input int Trans_count, mailbox #(ahb_transaction) gen_drive);
        this.gen_drive = gen_drive;
        count = 0;
        this.Trans_count = Trans_count;
    endfunction
    
    task run();
        repeat(Trans_count)
        begin
            txn = new();
            if(!txn.randomize())
                $fatal(1, "[GEN] Randomization failed at iteration %0d", count);
            txn.display("[GEN] ");
            gen_drive.put(txn);
            count++;
        end
        $display("[GEN] Complete - %0d/%0d transactions generated", count, Trans_count);
    endtask
endclass

class ahb_driver;
    virtual ahb_if.driver vif;
    int count;
    mailbox #(ahb_transaction) gen_driver;
    function new( mailbox #(ahb_transaction) gen_driver, virtual ahb_if.driver vif);
        this.vif = vif;
        this.gen_driver = gen_driver;
        count = 0;
    endfunction
    task reset_bus();
        @(vif.driver_cb);
        vif.driver_cb.hsel <= 1'b0;
        vif.driver_cb.haddr <= '0;
        vif.driver_cb.htrans <= 2'b0;
        vif.driver_cb.hwrite <= 1'b0;
        vif.driver_cb.hwdata <= '0;
        vif.driver_cb.hsize <= '0;
        vif.driver_cb.hburst <= '0;
        vif.driver_cb.hready <= 1'b1;
    endtask
    ahb_transaction txn;
    task run();
        reset_bus();
        wait(vif.hresetn);
        $display("[DRV] Reset deasserted - starting transfers");
        drive_transaction();
    endtask 
    task drive_transaction();
        forever
        begin
            gen_driver.get(txn);    
            @(vif.driver_cb);                
            vif.driver_cb.hsel <= txn.hsel;
            vif.driver_cb.haddr <= txn.haddr;
            vif.driver_cb.htrans <= 2'b10;
            vif.driver_cb.hwrite <= txn.hwrite;
            vif.driver_cb.hsize <= txn.hsize;
            vif.driver_cb.hburst <= txn.hburst;
            vif.driver_cb.hready <= 1'b1;
            
            @(vif.driver_cb);
            vif.driver_cb.htrans <= '0;
            vif.driver_cb.haddr <= '0;
            vif.driver_cb.hsel <= '0;
            vif.driver_cb.hready <= 1'b1;
            
            if(txn.hwrite)
            vif.driver_cb.hwdata <= txn.hwdata;
            
            while(vif.driver_cb.hreadyout === 1'b0)
            begin
                $display("[DRV] Backpressure - waiting");
                @(vif.driver_cb);
            end
            
            txn.hresp     = vif.driver_cb.hresp;
            txn.hrdata    = vif.driver_cb.hrdata;
            txn.hreadyout = vif.driver_cb.hreadyout;
            
            count++;
            $display("[DRV] Transfer of Transaction object count %0d is done ",count);
        end
    endtask
endclass

class ahb_monitor;

    virtual ahb_if.monitor vif;
    mailbox #(ahb_transaction) mon_score;
    function new(virtual ahb_if.monitor vif, mailbox #(ahb_transaction) mon_score);
        this.vif = vif;
        this.mon_score = mon_score;
    endfunction
    ahb_transaction txn;
    task run();
        wait(vif.hresetn);
        forever
        begin                  
            @(vif.monitor_cb);
            if(vif.monitor_cb.hsel    === 1'b1  &&
            vif.monitor_cb.htrans  === 2'b10)
            begin
                txn = new();
                txn.hsel = vif.monitor_cb.hsel;
                txn.haddr = vif.monitor_cb.haddr;
                txn.htrans = vif.monitor_cb.htrans;
                txn.hwrite = vif.monitor_cb.hwrite;
                txn.hsize = vif.monitor_cb.hsize;
                txn.hburst = vif.monitor_cb.hburst;
                
                
                @(vif.monitor_cb);
                txn.hwdata = vif.monitor_cb.hwdata;
                
                while(vif.monitor_cb.hreadyout === 1'b0)
                    @(vif.monitor_cb);

                txn.hresp     = vif.monitor_cb.hresp;
                txn.hrdata    = vif.monitor_cb.hrdata;
                txn.hreadyout = vif.monitor_cb.hreadyout;
                
                txn.display("[MON]");
                mon_score.put(txn);
            end
        end
    endtask
endclass

class ahb_scoreboard;

    mailbox #(ahb_transaction) mon_score;

    logic [31:0] ref_mem [logic [31:0]];

    int pass;
    int fail;
    int error;

    logic        hwrite;
    logic        hresp;
    logic [1:0]  htrans;
    logic [31:0] haddr;

    covergroup txn_coverage;

        cp_hwrite: coverpoint hwrite {
            bins read  = {1'b0};
            bins write = {1'b1};
        }

        cp_hresp: coverpoint hresp {
            bins okay  = {1'b0};
            bins error = {1'b1};
        }

        cp_htrans: coverpoint htrans {
            ignore_bins idle   = {2'b00};
            bins nonseq = {2'b10};
        }

        cp_addr_region: coverpoint haddr {
            bins low  = {[32'h000 : 32'h0FC]};
            bins mid  = {[32'h100 : 32'h2FC]};
            bins high = {[32'h300 : 32'h3FC]};
        }

        cp_addr_boundary: coverpoint haddr {
            bins first_word = {32'h000};
            bins last_word  = {32'h3FC};
        }

        cx_hwrite_hresp: cross cp_hwrite, cp_hresp;

        cx_hwrite_addr_region: cross cp_hwrite, cp_addr_region;

    endgroup

    int skipped;
    function new(mailbox #(ahb_transaction) mon_score);
        this.mon_score = mon_score;
        txn_coverage   = new();
        pass           = 0;
        fail           = 0;
        error          = 0;
        skipped        = 0;
    endfunction

    ahb_transaction txn;
    
    task run();
        forever
        begin
            mon_score.get(txn);
            haddr  = txn.haddr;
            hwrite = txn.hwrite;
            htrans = txn.htrans;
            hresp  = txn.hresp;

            txn_coverage.sample();

            check_transaction(txn);
        end
    endtask

    task check_transaction(ahb_transaction txn);
        if(txn.hresp === 1'b1)
            check_error(txn);
        else if(txn.hwrite === 1'b1)
            check_write(txn);
        else
            check_read(txn);
    endtask

    function void check_write(ahb_transaction txn);
        ref_mem[txn.haddr >> 2] = txn.hwdata;
        $display("[SCB] PASS: Write ADDR=0x%08h DATA=0x%08h",
                 txn.haddr, txn.hwdata);
        pass++;
    endfunction

     function void check_read(ahb_transaction txn);
        logic [31:0] expected;
    
        if(!ref_mem.exists(txn.haddr >> 2))
        begin
            $display("[SCB] INFO: Read before write ADDR=0x%08h - skipping",
                     txn.haddr);
            skipped++; 
            return;
        end
    
        expected = ref_mem[txn.haddr >> 2];
    
        if(txn.hrdata === expected)
        begin
            $display("[SCB] PASS: Read ADDR=0x%08h EXP=0x%08h GOT=0x%08h",
                     txn.haddr, expected, txn.hrdata);
            pass++;
        end
        else
        begin
            $error("[SCB] FAIL: Read ADDR=0x%08h EXP=0x%08h GOT=0x%08h",
                   txn.haddr, expected, txn.hrdata);
            fail++;
        end
    
    endfunction
    
    function void check_error(ahb_transaction txn);
        if(txn.hrdata !== 32'h0)
        begin
            $error("[SCB] FAIL: ERROR response hrdata=0x%08h nonzero at ADDR=0x%08h",
                   txn.hrdata, txn.haddr);
            fail++;
        end
        else
        begin
            $display("[SCB] PASS: ERROR response correct at ADDR=0x%08h",
                     txn.haddr);
            pass++;
        end
        error++;
    endfunction

    function void report();
        real cg_pct;
        cg_pct = txn_coverage.get_coverage();

        $display("[SCB] ============================================");
        $display("[SCB]  AHB-Lite Slave Verification Report        ");
        $display("[SCB] ============================================");
        $display("[SCB]  Transactions checked : %0d", pass + fail);
        $display("[SCB]  PASS                 : %0d", pass);
        $display("[SCB]  FAIL                 : %0d", fail);
        $display("[SCB]  ERROR responses      : %0d", error);
        $display("[SCB]  Skipped (RBW)        : %0d", skipped);
        $display("[SCB]  Functional coverage  : %0.1f%%", cg_pct);
        $display("[SCB] ============================================");
        if(fail == 0)
            $display("[SCB]  RESULT: ** SIMULATION PASSED **");
        else
            $display("[SCB]  RESULT: ** SIMULATION FAILED **");
        $display("[SCB] ============================================");
    endfunction

endclass

class ahb_environment;
    ahb_scoreboard  score;
    ahb_monitor     mon;
    ahb_generator   gen;
    ahb_driver      drv;

    mailbox #(ahb_transaction) gen_drive, mon_score;

    virtual ahb_if vif;

    int trans_count;

    function new(input int trans_count, virtual ahb_if vif);
        this.trans_count = trans_count;
        this.vif         = vif;
    endfunction

    function void build();
        mon_score = new();
        gen_drive = new();
        score     = new(mon_score);
        mon       = new(vif.monitor, mon_score);
        drv       = new(gen_drive, vif.driver);
        gen       = new(trans_count, gen_drive);
    endfunction

    task run();
        fork
            drv.run();
            gen.run();
            score.run();
            mon.run();
        join_any;
        #5000;

        $display("[ENV] Starting error injection phase");
        run_error_injection(5);

        #500;
        score.report();
    endtask

    task run_error_injection(input int count);
        ahb_transaction txn;
        logic [31:0] oob_addrs[5];
        oob_addrs[0] = 32'h00000400;
        oob_addrs[1] = 32'h00000800;
        oob_addrs[2] = 32'h00001000;
        oob_addrs[3] = 32'h00002000;
        oob_addrs[4] = 32'h0000FFFC;
        repeat(count)
        begin
            txn        = new();
            txn.haddr  = oob_addrs[count % 5];
            txn.hwrite = $urandom_range(0, 1);
            txn.hwdata = $urandom();
            txn.htrans = 2'b10;
            txn.hsel   = 1'b1;
            txn.hsize  = 3'b010;
            txn.hburst = 3'b000;
            txn.display("[ERR]");
            gen_drive.put(txn);
        end
    endtask

endclass


module ahb_tb_top;

    logic hclk, hresetn;

    initial hclk = 1'b0;
    always #5 hclk = ~hclk;

    initial
    begin
        hresetn = 1'b0;
        repeat(5) @(posedge hclk);
        hresetn = 1'b1;
    end

    ahb_if #(32, 32) inf(
        .hclk    (hclk),
        .hresetn (hresetn)
    );

    ahb_slave #(
        .ADDR_WIDTH (32),
        .DATA_WIDTH (32),
        .MEM_SIZE   (256)
    ) dut (
        .hclk      (hclk),
        .hresetn   (hresetn),
        .hsel      (inf.hsel),
        .haddr     (inf.haddr),
        .htrans    (inf.htrans),
        .hwrite    (inf.hwrite),
        .hsize     (inf.hsize),
        .hburst    (inf.hburst),
        .hready    (inf.hready),
        .hwdata    (inf.hwdata),
        .hreadyout (inf.hreadyout),
        .hresp     (inf.hresp),
        .hrdata    (inf.hrdata)
    );

    ahb_environment env;

    initial
    begin
        wait(hresetn === 1'b1);
        env = new(50, inf);
        env.build();

        force_directed_write(32'h000, 32'hAAAA_5555);
        force_directed_write(32'h3FC, 32'h5555_AAAA);

        env.run();
        $display("[TB] Simulation complete");
        $finish;
    end

    task force_directed_write(
        input logic [31:0] addr,
        input logic [31:0] data
    );
        automatic ahb_transaction txn = new();
        txn.haddr  = addr;
        txn.hwdata = data;
        txn.hwrite = 1'b1;
        txn.htrans = 2'b10;
        txn.hsel   = 1'b1;
        txn.hsize  = 3'b010;
        txn.hburst = 3'b000;
        env.gen_drive.put(txn);
    endtask

endmodule
