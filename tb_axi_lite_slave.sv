`timescale 1ns / 1ps

module tb_axi_lite_slave;

    // -------------------------------------------------------
    // Parameters
    // -------------------------------------------------------
    localparam int NUM_REGS   = 10;
    localparam int DATA_WIDTH = 32;
    localparam int ADDR_WIDTH = 6;
    localparam int CLK_PERIOD = 10; // 100MHz

    // -------------------------------------------------------
    // Signals
    // -------------------------------------------------------
    logic                    aclk;
    logic                    aresetn;

    logic [ADDR_WIDTH-1:0]   s_axi_awaddr;
    logic [2:0]              s_axi_awprot;
    logic                    s_axi_awvalid;
    logic                    s_axi_awready;

    logic [DATA_WIDTH-1:0]   s_axi_wdata;
    logic [DATA_WIDTH/8-1:0] s_axi_wstrb;
    logic                    s_axi_wvalid;
    logic                    s_axi_wready;

    logic [1:0]              s_axi_bresp;
    logic                    s_axi_bvalid;
    logic                    s_axi_bready;

    logic [ADDR_WIDTH-1:0]   s_axi_araddr;
    logic [2:0]              s_axi_arprot;
    logic                    s_axi_arvalid;
    logic                    s_axi_arready;

    logic [DATA_WIDTH-1:0]   s_axi_rdata;
    logic [1:0]              s_axi_rresp;
    logic                    s_axi_rvalid;
    logic                    s_axi_rready;

    logic [DATA_WIDTH-1:0]   reg_out [NUM_REGS];

    // -------------------------------------------------------
    // DUT
    // -------------------------------------------------------
    axi_lite_slave #(
        .NUM_REGS   (NUM_REGS),
        .DATA_WIDTH (DATA_WIDTH),
        .ADDR_WIDTH (ADDR_WIDTH)
    ) u_dut (
        .aclk           (aclk),
        .aresetn        (aresetn),
        .s_axi_awaddr   (s_axi_awaddr),
        .s_axi_awprot   (s_axi_awprot),
        .s_axi_awvalid  (s_axi_awvalid),
        .s_axi_awready  (s_axi_awready),
        .s_axi_wdata    (s_axi_wdata),
        .s_axi_wstrb    (s_axi_wstrb),
        .s_axi_wvalid   (s_axi_wvalid),
        .s_axi_wready   (s_axi_wready),
        .s_axi_bresp    (s_axi_bresp),
        .s_axi_bvalid   (s_axi_bvalid),
        .s_axi_bready   (s_axi_bready),
        .s_axi_araddr   (s_axi_araddr),
        .s_axi_arprot   (s_axi_arprot),
        .s_axi_arvalid  (s_axi_arvalid),
        .s_axi_arready  (s_axi_arready),
        .s_axi_rdata    (s_axi_rdata),
        .s_axi_rresp    (s_axi_rresp),
        .s_axi_rvalid   (s_axi_rvalid),
        .s_axi_rready   (s_axi_rready),
        .reg_out        (reg_out)
    );

    // -------------------------------------------------------
    // Clock generation
    // -------------------------------------------------------
    initial aclk = 1'b0;
    always #(CLK_PERIOD / 2) aclk = ~aclk;

    // -------------------------------------------------------
    // AXI Write task
    // -------------------------------------------------------
    task axi_write(
        input logic [ADDR_WIDTH-1:0]   addr,
        input logic [DATA_WIDTH-1:0]   data,
        input logic [DATA_WIDTH/8-1:0] strb = 4'hF
    );
        // Drive AW + W simultaneously
        @(posedge aclk);
        s_axi_awaddr  <= addr;
        s_axi_awprot  <= 3'b000;
        s_axi_awvalid <= 1'b1;
        s_axi_wdata   <= data;
        s_axi_wstrb   <= strb;
        s_axi_wvalid  <= 1'b1;
        s_axi_bready  <= 1'b1;

        // Wait for both handshakes
        fork
            begin
                wait (s_axi_awready && s_axi_awvalid);
                @(posedge aclk);
                s_axi_awvalid <= 1'b0;
            end
            begin
                wait (s_axi_wready && s_axi_wvalid);
                @(posedge aclk);
                s_axi_wvalid <= 1'b0;
            end
        join

        // Wait for write response
        wait (s_axi_bvalid);
        @(posedge aclk);
        s_axi_bready <= 1'b0;
    endtask

    // -------------------------------------------------------
    // AXI Read task
    // -------------------------------------------------------
    task axi_read(
        input  logic [ADDR_WIDTH-1:0]  addr,
        output logic [DATA_WIDTH-1:0]  data
    );
        @(posedge aclk);
        s_axi_araddr  <= addr;
        s_axi_arprot  <= 3'b000;
        s_axi_arvalid <= 1'b1;
        s_axi_rready  <= 1'b1;

        // Wait for AR handshake
        wait (s_axi_arready && s_axi_arvalid);
        @(posedge aclk);
        s_axi_arvalid <= 1'b0;

        // Wait for read data
        wait (s_axi_rvalid);
        data = s_axi_rdata;
        @(posedge aclk);
        s_axi_rready <= 1'b0;
    endtask

    // -------------------------------------------------------
    // Signal initialization
    // -------------------------------------------------------
    task init_signals();
        s_axi_awaddr  = '0;
        s_axi_awprot  = '0;
        s_axi_awvalid = 1'b0;
        s_axi_wdata   = '0;
        s_axi_wstrb   = '0;
        s_axi_wvalid  = 1'b0;
        s_axi_bready  = 1'b0;
        s_axi_araddr  = '0;
        s_axi_arprot  = '0;
        s_axi_arvalid = 1'b0;
        s_axi_rready  = 1'b0;
    endtask

    // -------------------------------------------------------
    // Test variables
    // -------------------------------------------------------
    logic [DATA_WIDTH-1:0] rd_data;
    int pass_count;
    int fail_count;

    // -------------------------------------------------------
    // Main test sequence
    // -------------------------------------------------------
    initial begin
        $dumpfile("tb_axi_lite_slave.vcd");
        $dumpvars(0, tb_axi_lite_slave);

        pass_count = 0;
        fail_count = 0;

        init_signals();
        aresetn = 1'b0;
        repeat (5) @(posedge aclk);
        aresetn = 1'b1;
        repeat (2) @(posedge aclk);

        // ===========================================================
        // Test 1: Write & Read-back all 10 registers
        // ===========================================================
        $display("\n[TEST 1] Write & Read-back all %0d registers", NUM_REGS);
        for (int i = 0; i < NUM_REGS; i++) begin
            axi_write(i * 4, 32'hA000_0000 + i);
        end

        for (int i = 0; i < NUM_REGS; i++) begin
            axi_read(i * 4, rd_data);
            if (rd_data === 32'(32'hA000_0000 + i)) begin
                $display("  REG[%0d] PASS: read 0x%08X", i, rd_data);
                pass_count++;
            end else begin
                $display("  REG[%0d] FAIL: expected 0x%08X, got 0x%08X", i, 32'hA000_0000 + i, rd_data);
                fail_count++;
            end
        end

        // ===========================================================
        // Test 2: Byte-strobe partial write
        // ===========================================================
        $display("\n[TEST 2] Byte-strobe partial write on REG[0]");

        // Write full word first
        axi_write(6'h00, 32'h1234_5678, 4'hF);

        // Overwrite upper 2 bytes only (strobe = 4'b1100)
        axi_write(6'h00, 32'hAABB_0000, 4'hC);

        axi_read(6'h00, rd_data);
        if (rd_data === 32'hAABB_5678) begin
            $display("  PASS: read 0x%08X (expected 0xAABB5678)", rd_data);
            pass_count++;
        end else begin
            $display("  FAIL: read 0x%08X (expected 0xAABB5678)", rd_data);
            fail_count++;
        end

        // ===========================================================
        // Test 3: reg_out port check
        // ===========================================================
        $display("\n[TEST 3] reg_out output port check");
        axi_write(6'h08, 32'hDEAD_CAFE, 4'hF); // REG[2]
        repeat (2) @(posedge aclk);

        if (reg_out[2] === 32'hDEAD_CAFE) begin
            $display("  PASS: reg_out[2] = 0x%08X", reg_out[2]);
            pass_count++;
        end else begin
            $display("  FAIL: reg_out[2] = 0x%08X (expected 0xDEADCAFE)", reg_out[2]);
            fail_count++;
        end

        // ===========================================================
        // Test 4: Out-of-range address read
        // ===========================================================
        $display("\n[TEST 4] Out-of-range address read");
        axi_read(6'h3C, rd_data); // addr 60 = reg index 15 (out of range)
        if (rd_data === 32'hDEAD_BEEF) begin
            $display("  PASS: read 0x%08X (expected 0xDEADBEEF)", rd_data);
            pass_count++;
        end else begin
            $display("  FAIL: read 0x%08X (expected 0xDEADBEEF)", rd_data);
            fail_count++;
        end

        // ===========================================================
        // Test 5: Back-to-back writes then reads
        // ===========================================================
        $display("\n[TEST 5] Back-to-back write then read");
        for (int i = 0; i < NUM_REGS; i++) begin
            axi_write(i * 4, 32'hFF00_0000 | (i << 8));
        end

        for (int i = 0; i < NUM_REGS; i++) begin
            axi_read(i * 4, rd_data);
            if (rd_data === 32'(32'hFF00_0000 | (i << 8))) begin
                pass_count++;
            end else begin
                $display("  REG[%0d] FAIL: expected 0x%08X, got 0x%08X", i, 32'hFF00_0000 | (i << 8), rd_data);
                fail_count++;
            end
        end
        $display("  All back-to-back checks done");

        // ===========================================================
        // Summary
        // ===========================================================
        $display("\n========================================");
        $display(" TEST SUMMARY: %0d PASSED, %0d FAILED", pass_count, fail_count);
        $display("========================================\n");

        if (fail_count == 0)
            $display(">>> ALL TESTS PASSED <<<\n");
        else
            $display(">>> SOME TESTS FAILED <<<\n");

        #100;
        $finish;
    end

    // Timeout watchdog
    initial begin
        #100_000;
        $display("ERROR: Simulation timed out!");
        $finish;
    end

endmodule
