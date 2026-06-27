`timescale 1ns / 1ps

// APB4 slave verification environment: generator, driver, monitor, scoreboard, coverage, checker

interface apb4_if #(
    parameter int ADDR_W = 12,
    parameter int DATA_W = 32,
    parameter int N_REGS = 8
) (input logic PCLK, input logic PRESETn);
    logic [ADDR_W-1:0]   PADDR;
    logic                PSEL;
    logic                PENABLE;
    logic                PWRITE;
    logic [DATA_W-1:0]   PWDATA;
    logic [DATA_W/8-1:0] PSTRB;
    logic [2:0]          PPROT;

    logic                PREADY;
    logic                PSLVERR;
    logic [DATA_W-1:0]   PRDATA;

    clocking cb @(posedge PCLK);
        default input #1step output #1;
        output PADDR;
        output PSEL; output PENABLE; output PWRITE;
        output  PWDATA;
        output  PSTRB;
        output PPROT;
        input  PREADY; 
        input PSLVERR;
        input PRDATA;
    endclocking
    
    modport master_mp (clocking cb);

endinterface


module apb4_checker (
    input logic        PCLK,
    input logic        PRESETn,
    input logic        PSEL,
    input logic        PENABLE,
    input logic [11:0] PADDR,
    input logic        PREADY,
    input logic        PSLVERR
);

    property p_setup_one_cycle;
        @(posedge PCLK) disable iff (!PRESETn) $rose(PSEL) |-> !PENABLE;
    endproperty
    AP_SETUP_ONE_CYCLE: assert property(p_setup_one_cycle) 
        else $error("[APB4] SETUP rule violation");

    property p_penable_after_setup;
        @(posedge PCLK) disable iff (!PRESETn) $rose(PENABLE) |-> $past(PSEL);
    endproperty
    AP_PENABLE_AFTER_SETUP: assert property(p_penable_after_setup) 
        else $error("[APB4] ACCESS phase started without SETUP");

    property p_penable_needs_psel;
        @(posedge PCLK) disable iff (!PRESETn) PENABLE |-> PSEL;
    endproperty
    AP_PENABLE_NEEDS_PSEL: assert property(p_penable_needs_psel) 
        else $error("[APB4] Illegal PENABLE high without PSEL");

    property p_stable_paddr;
        @(posedge PCLK) disable iff (!PRESETn) (PSEL && PENABLE && !PREADY) |=> $stable(PADDR);
    endproperty
    AP_PADDR_STABLE: assert property(p_stable_paddr) 
        else $error("[APB4] PADDR stability violation during wait state");

    property p_pslverr_timing;
        @(posedge PCLK) disable iff (!PRESETn) PSLVERR |-> (PSEL && PENABLE && PREADY);
    endproperty
    AP_PSLVERR_TIMING: assert property(p_pslverr_timing) 
        else $error("[APB4] PSLVERR asserted outside allowed window");

endmodule


class apb_transaction;
    rand logic [31:0] wdata;

    logic [31:0] addr;
    logic        pwrite;
    logic [2:0]  pprot;
    logic [3:0]  pstrb;
    logic [31:0] rdata;
    logic        pslverr;

    function void post_randomize();
        int roll;
        logic [5:0] addr_idx;

        roll = $urandom_range(99, 0);
        if (roll < 90) addr_idx = $urandom_range(7, 0);
        else           addr_idx = $urandom_range(63, 8);
        addr = {24'd0, addr_idx, 2'b00};

        roll = $urandom_range(99, 0);
        pwrite = (roll < 65);

        roll = $urandom_range(99, 0);
        pprot[1] = (roll < 20);
        pprot[0] = $urandom_range(1, 0);
        pprot[2] = $urandom_range(1, 0);

        if (pwrite) begin
            roll = $urandom_range(99, 0);
            if      (roll < 60) pstrb = 4'b1111;
            else if (roll < 65) pstrb = 4'b0001;
            else if (roll < 70) pstrb = 4'b0010;
            else if (roll < 75) pstrb = 4'b0100;
            else if (roll < 80) pstrb = 4'b1000;
            else if (roll < 90) pstrb = 4'b0011;
            else                pstrb = 4'b1100;
        end else begin
            pstrb = 4'b0000;
        end
    endfunction

    function void display(input string tag = "TX");
        string dir = pwrite ? "WRITE" : "READ ";
        if (pwrite)
            $display("[%s] %s | Addr: 0x%02h | WData: 0x%08h | STRB: 4'b%04b | PROT: 3'b%03b | ERR: %b", 
                     tag, dir, addr, wdata, pstrb, pprot, pslverr);
        else
            $display("[%s] %s | Addr: 0x%02h | RData: 0x%08h | STRB: 4'b%04b | PROT: 3'b%03b | ERR: %b", 
                     tag, dir, addr, rdata, pstrb, pprot, pslverr);
    endfunction
    
endclass


class apb_generator;
    mailbox #(apb_transaction) mbx;
    int num_transactions = 300;

    function new(mailbox #(apb_transaction) m);
        this.mbx = m;
    endfunction

    task run();
        apb_transaction tx;
        for (int i = 0; i < num_transactions; i++)
        begin
            tx = new();
            if (!tx.randomize()) $error("Randomization failed!");
                mbx.put(tx); 
        end
    endtask
endclass


class apb_driver;
    virtual apb4_if vif;
    mailbox #(apb_transaction) mbx;

    function new(virtual apb4_if v, mailbox #(apb_transaction) m);
        this.vif = v;
        this.mbx = m;
    endfunction

    task run(int num_transactions);
        apb_transaction tx;
        reset_bus();

        repeat (num_transactions)
        begin
            mbx.get(tx);
            if (tx.pwrite) 
                apb_write(tx);
            else           
                apb_read(tx);
        end
    endtask

    task reset_bus();
        wait(vif.PRESETn === 1'b1);
        vif.cb.PSEL    <= 1'b0;
        vif.cb.PENABLE <= 1'b0;
        vif.cb.PADDR   <= '0;
        vif.cb.PWDATA  <= '0;
        vif.cb.PSTRB   <= '0;
        vif.cb.PPROT   <= '0;
        vif.cb.PWRITE  <= 1'b0;
    endtask

    task apb_write(apb_transaction tx);
        @(vif.cb);

        vif.cb.PSEL    <= 1'b1;
        vif.cb.PENABLE <= 1'b0;
        vif.cb.PWRITE  <= 1'b1;
        vif.cb.PADDR   <= tx.addr;
        vif.cb.PWDATA  <= tx.wdata;
        vif.cb.PSTRB   <= tx.pstrb;
        vif.cb.PPROT   <= tx.pprot;

        @(vif.cb); 
        vif.cb.PENABLE <= 1'b1;

        @(vif.cb);        
        while (vif.cb.PREADY !== 1'b1) begin
            @(vif.cb);
        end

        tx.pslverr = vif.cb.PSLVERR;

        vif.cb.PSEL    <= 1'b0;
        vif.cb.PENABLE <= 1'b0;
        vif.cb.PSTRB   <= '0;
        
        tx.display("DRIVER Write Done");
    endtask
    
    task apb_read(apb_transaction tx);
        @(vif.cb); 

        vif.cb.PSEL    <= 1'b1;
        vif.cb.PENABLE <= 1'b0;
        vif.cb.PWRITE  <= 1'b0;
        vif.cb.PADDR   <= tx.addr;
        vif.cb.PSTRB   <= 4'b0000;
        vif.cb.PPROT   <= tx.pprot;

        @(vif.cb); 

        vif.cb.PENABLE <= 1'b1;

        @(vif.cb); 
        while (vif.cb.PREADY !== 1'b1)
        begin
            @(vif.cb);
        end

        tx.rdata   = vif.cb.PRDATA;
        tx.pslverr = vif.cb.PSLVERR;

        vif.cb.PSEL    <= 1'b0;
        vif.cb.PENABLE <= 1'b0;
        
        tx.display("DRIVER Read Done");
    endtask
endclass


class apb_monitor;
    virtual apb4_if vif;
    mailbox #(apb_transaction) mon2scb_mbx;

    function new(virtual apb4_if v, mailbox #(apb_transaction) m);
        this.vif = v;
        this.mon2scb_mbx = m;
    endfunction

    task run();
        apb_transaction tx;
        $display("[MONITOR] Started passive bus observation...");

        forever begin
            @(vif.cb);
            
            if (vif.PSEL === 1'b1 && vif.PENABLE === 1'b1 && vif.cb.PREADY === 1'b1) 
            begin
                tx = new();
                
                tx.addr    = vif.PADDR;   
                tx.pwrite  = vif.PWRITE;  
                tx.pstrb   = vif.PSTRB;   
                tx.pprot   = vif.PPROT;   
                
                tx.pslverr = vif.cb.PSLVERR; 
                
                if (tx.pwrite) begin
                    tx.wdata = vif.PWDATA;   
                end else begin
                    tx.rdata = vif.cb.PRDATA; 
                end
                
                mon2scb_mbx.put(tx);
            end
        end
    endtask
endclass


class apb_scoreboard;
    logic [31:0] shadow_reg [0:7];

    int num_checks_total;
    int num_checks_passed;
    int num_checks_failed;
    int num_writes_total;
    int num_reads_total;
    int num_in_range;
    int num_out_of_range;

    function new();
        for(int i=0; i<8; i++) 
            shadow_reg[i] = 32'h0;

        num_checks_total  = 0;
        num_checks_passed = 0;
        num_checks_failed = 0;
        num_writes_total  = 0;
        num_reads_total   = 0;
        num_in_range      = 0;
        num_out_of_range  = 0;
    endfunction

    function void evaluate_write(apb_transaction tx);
        int idx = tx.addr[4:2];
        bit addr_in_range;

        num_writes_total++;

        addr_in_range = !(tx.addr > 32'h1C || tx.addr[1:0] != 2'b00);
        if (addr_in_range) num_in_range++;
        else                num_out_of_range++;

        if (tx.addr > 32'h1C || tx.addr[1:0] != 2'b00 || idx == 0 || (idx == 7 && tx.pprot[1] == 1'b1)) 
        begin
            num_checks_total++;
            if (tx.pslverr !== 1'b1) begin
                num_checks_failed++;
                $error("[SCOREBOARD] FAILED: RTL did not assert PSLVERR for illegal WRITE to %0h", tx.addr);
            end else begin
                num_checks_passed++;
            end
            return; 
        end

        for (int b = 0; b < 4; b++) begin
            if (tx.pstrb[b]) begin
                shadow_reg[idx][b*8 +: 8] = tx.wdata[b*8 +: 8];
            end
        end
    endfunction

    function void evaluate_read(apb_transaction tx);
        int idx = tx.addr[4:2];
        logic [31:0] expected_data;
        bit addr_in_range;

        num_reads_total++;

        addr_in_range = !(tx.addr > 32'h1C || tx.addr[1:0] != 2'b00);
        if (addr_in_range) num_in_range++;
        else                num_out_of_range++;

        if (tx.addr > 32'h1C || tx.addr[1:0] != 2'b00 || (idx == 7 && tx.pprot[1] == 1'b1)) 
        begin
            num_checks_total++;
            if (tx.pslverr !== 1'b1) begin
                num_checks_failed++;
                $error("[SCOREBOARD] FAILED: RTL did not assert PSLVERR for illegal address %0h", tx.addr);
            end else begin
                num_checks_passed++;
            end
            return;
        end

        if (tx.pslverr == 1'b0) 
        begin
            num_checks_total++;
            expected_data = shadow_reg[idx];
            if (tx.rdata !== expected_data) 
            begin
                num_checks_failed++;
                $error("[SCOREBOARD] DATA MISMATCH at Addr 0x%0h | Expected: 0x%0h | Actual: 0x%0h", 
                        tx.addr, expected_data, tx.rdata);
            end 
            else 
            begin
                num_checks_passed++;
                $display("[SCOREBOARD] PASS: Read Data Match at Addr 0x%0h", tx.addr);
            end
        end
    endfunction

    function void report();
        real pass_rate;
        real in_range_pct;

        pass_rate    = (num_checks_total > 0) ? (100.0 * num_checks_passed / num_checks_total) : 0.0;
        in_range_pct = ((num_writes_total + num_reads_total) > 0) ?
                       (100.0 * num_in_range / (num_writes_total + num_reads_total)) : 0.0;

        $display("-----------------------------------------------------------");
        $display("[SCOREBOARD SUMMARY]");
        $display("  Transactions      : %0d  (Writes: %0d, Reads: %0d)",
                  num_writes_total + num_reads_total, num_writes_total, num_reads_total);
        $display("  Address hit ratio : %0d in-range / %0d out-of-range  (%.1f%% in-range)",
                  num_in_range, num_out_of_range, in_range_pct);
        $display("  Checks performed  : %0d", num_checks_total);
        $display("  Checks passed     : %0d", num_checks_passed);
        $display("  Checks failed     : %0d", num_checks_failed);
        $display("  Pass rate         : %.1f%%", pass_rate);
        if (num_checks_failed == 0 && num_checks_total > 0)
            $display("  RESULT            : *** PASS ***");
        else if (num_checks_total == 0)
            $display("  RESULT            : *** NO CHECKS RAN -- INCONCLUSIVE ***");
        else
            $display("  RESULT            : *** FAIL (%0d failing check(s)) ***", num_checks_failed);
        $display("-----------------------------------------------------------");
    endfunction
endclass


class apb_coverage;
    apb_transaction tx;

    covergroup cg_apb;
        cp_addr: coverpoint tx.addr {
            bins reg_0 = {32'h00};
            bins reg_1 = {32'h04};
            bins reg_2 = {32'h08};
            bins reg_3 = {32'h0C};
            bins reg_4 = {32'h10};
            bins reg_5 = {32'h14};
            bins reg_6 = {32'h18};           
            bins reg_7_secure = {32'h1C};
            bins illegal_out_of_bounds = {[32'h20:32'hFF]};
        }

        cp_dir: coverpoint tx.pwrite {
            bins read_op  = {0};
            bins write_op = {1};
        }

        cp_err: coverpoint tx.pslverr {
            bins okay  = {0};
            bins error = {1};
        }

        cp_strb: coverpoint tx.pstrb {
            bins full_word = {4'b1111};
            bins byte_only = {4'b0001, 4'b0010, 4'b0100, 4'b1000};
            bins half_word = {4'b1100, 4'b0011};
        }

        cross_addr_dir: cross cp_addr, cp_dir;
    endgroup

    function new();
        cg_apb = new();
    endfunction

    function void sample(apb_transaction t);
        this.tx = t;
        cg_apb.sample();
    endfunction
endclass


class apb_env;
    apb_generator  gen;
    apb_driver     drv;
    apb_monitor    mon;
    apb_scoreboard scb;
    apb_coverage   cov;

    mailbox #(apb_transaction) gen2drv_mbx;
    mailbox #(apb_transaction) mon2scb_mbx;

    virtual apb4_if vif;

    function new(virtual apb4_if v);
        this.vif = v;
        
        gen2drv_mbx = new();
        mon2scb_mbx = new();

        gen = new(gen2drv_mbx);
        drv = new(vif, gen2drv_mbx);
        mon = new(vif, mon2scb_mbx);
        scb = new();
        cov = new();
    endfunction

    task run();
        $display("[ENVIRONMENT] Starting Verification Environment...");

        fork
            mon.run();

            forever begin
                apb_transaction obs_tx;
                mon2scb_mbx.get(obs_tx);
                
                if (obs_tx.pwrite) scb.evaluate_write(obs_tx);
                else               scb.evaluate_read(obs_tx);
                
                cov.sample(obs_tx);
            end
        join_none

        fork
            gen.run();
            drv.run(gen.num_transactions);
        join

        #50; 
    endtask
endclass


module tb_top;

    logic PCLK = 0;
    logic PRESETn;
    always #5 PCLK = ~PCLK;

    apb4_if apb_bus(.PCLK(PCLK), .PRESETn(PRESETn));

    apb4_slave DUT (
        .PCLK(apb_bus.PCLK),
        .PRESETn(apb_bus.PRESETn),
        .PADDR(apb_bus.PADDR),
        .PSEL(apb_bus.PSEL),
        .PENABLE(apb_bus.PENABLE),
        .PWRITE(apb_bus.PWRITE),
        .PWDATA(apb_bus.PWDATA),
        .PSTRB(apb_bus.PSTRB),
        .PPROT(apb_bus.PPROT),
        .PREADY(apb_bus.PREADY),
        .PSLVERR(apb_bus.PSLVERR),
        .PRDATA(apb_bus.PRDATA)
    );

    apb4_checker checker_inst (
        .PCLK     (PCLK),
        .PRESETn  (PRESETn),
        .PSEL     (apb_bus.PSEL),
        .PENABLE  (apb_bus.PENABLE),
        .PADDR    (apb_bus.PADDR),
        .PREADY   (apb_bus.PREADY),
        .PSLVERR  (apb_bus.PSLVERR)
    );

    apb_env env;

    initial begin
        env = new(apb_bus);

        PRESETn = 0;
        #20 PRESETn = 1;

        env.run();

        $display("\n=================================");
        $display("TEST COMPLETE. Functional Coverage: %0.2f%%", env.cov.cg_apb.get_inst_coverage());
        $display("=================================\n");

        env.scb.report();

        $finish;
    end
endmodule
