module axi_lite_slave #(
    parameter int NUM_REGS    = 10,
    parameter int DATA_WIDTH  = 32,
    parameter int ADDR_WIDTH  = 6   // ceil(log2(NUM_REGS * 4))
) (
    input  logic                    aclk,
    input  logic                    aresetn,

    // Write address channel
    input  logic [ADDR_WIDTH-1:0]   s_axi_awaddr,
    input  logic [2:0]              s_axi_awprot,
    input  logic                    s_axi_awvalid,
    output logic                    s_axi_awready,

    // Write data channel
    input  logic [DATA_WIDTH-1:0]   s_axi_wdata,
    input  logic [DATA_WIDTH/8-1:0] s_axi_wstrb,
    input  logic                    s_axi_wvalid,
    output logic                    s_axi_wready,

    // Write response channel
    output logic [1:0]              s_axi_bresp,
    output logic                    s_axi_bvalid,
    input  logic                    s_axi_bready,

    // Read address channel
    input  logic [ADDR_WIDTH-1:0]   s_axi_araddr,
    input  logic [2:0]              s_axi_arprot,
    input  logic                    s_axi_arvalid,
    output logic                    s_axi_arready,

    // Read data channel
    output logic [DATA_WIDTH-1:0]   s_axi_rdata,
    output logic [1:0]              s_axi_rresp,
    output logic                    s_axi_rvalid,
    input  logic                    s_axi_rready,

    // Register interface
    output logic [DATA_WIDTH-1:0]   reg_out [NUM_REGS]
);

    // -------------------------------------------------------
    // Internal signals
    // -------------------------------------------------------
    localparam int ADDR_LSB = $clog2(DATA_WIDTH / 8); // 2 for 32-bit

    logic [DATA_WIDTH-1:0] slv_reg [NUM_REGS];

    logic                  aw_en;
    logic [ADDR_WIDTH-1:0] awaddr_latched;
    logic [ADDR_WIDTH-1:0] araddr_latched;

    // -------------------------------------------------------
    // Write address ready & latch
    // -------------------------------------------------------
    always_ff @(posedge aclk or negedge aresetn) begin
        if (!aresetn) begin
            s_axi_awready  <= 1'b0;
            aw_en          <= 1'b1;
            awaddr_latched <= '0;
        end else begin
            if (~s_axi_awready && s_axi_awvalid && s_axi_wvalid && aw_en) begin
                s_axi_awready  <= 1'b1;
                aw_en          <= 1'b0;
                awaddr_latched <= s_axi_awaddr;
            end else if (s_axi_bready && s_axi_bvalid) begin
                s_axi_awready <= 1'b0;
                aw_en         <= 1'b1;
            end else begin
                s_axi_awready <= 1'b0;
            end
        end
    end

    // -------------------------------------------------------
    // Write data ready
    // -------------------------------------------------------
    always_ff @(posedge aclk or negedge aresetn) begin
        if (!aresetn)
            s_axi_wready <= 1'b0;
        else begin
            if (~s_axi_wready && s_axi_wvalid && s_axi_awvalid && aw_en)
                s_axi_wready <= 1'b1;
            else
                s_axi_wready <= 1'b0;
        end
    end

    // -------------------------------------------------------
    // Register write (with byte strobe)
    // -------------------------------------------------------
    logic [ADDR_WIDTH-1-ADDR_LSB:0] wr_reg_idx;
    assign wr_reg_idx = awaddr_latched[ADDR_WIDTH-1:ADDR_LSB];

    always_ff @(posedge aclk or negedge aresetn) begin
        if (!aresetn) begin
            for (int i = 0; i < NUM_REGS; i++)
                slv_reg[i] <= '0;
        end else begin
            if (s_axi_awready && s_axi_awvalid && s_axi_wready && s_axi_wvalid) begin
                if (wr_reg_idx < NUM_REGS) begin
                    for (int byte_idx = 0; byte_idx < (DATA_WIDTH / 8); byte_idx++) begin
                        if (s_axi_wstrb[byte_idx])
                            slv_reg[wr_reg_idx][byte_idx*8 +: 8] <= s_axi_wdata[byte_idx*8 +: 8];
                    end
                end
            end
        end
    end

    // -------------------------------------------------------
    // Write response
    // -------------------------------------------------------
    always_ff @(posedge aclk or negedge aresetn) begin
        if (!aresetn) begin
            s_axi_bvalid <= 1'b0;
            s_axi_bresp  <= 2'b00;
        end else begin
            if (s_axi_awready && s_axi_awvalid && s_axi_wready && s_axi_wvalid && ~s_axi_bvalid) begin
                s_axi_bvalid <= 1'b1;
                s_axi_bresp  <= 2'b00; // OKAY
            end else if (s_axi_bready && s_axi_bvalid) begin
                s_axi_bvalid <= 1'b0;
            end
        end
    end

    // -------------------------------------------------------
    // Read address ready & latch
    // -------------------------------------------------------
    always_ff @(posedge aclk or negedge aresetn) begin
        if (!aresetn) begin
            s_axi_arready  <= 1'b0;
            araddr_latched <= '0;
        end else begin
            if (~s_axi_arready && s_axi_arvalid) begin
                s_axi_arready  <= 1'b1;
                araddr_latched <= s_axi_araddr;
            end else begin
                s_axi_arready <= 1'b0;
            end
        end
    end

    // -------------------------------------------------------
    // Read data & response
    // -------------------------------------------------------
    logic [ADDR_WIDTH-1-ADDR_LSB:0] rd_reg_idx;
    assign rd_reg_idx = araddr_latched[ADDR_WIDTH-1:ADDR_LSB];

    always_ff @(posedge aclk or negedge aresetn) begin
        if (!aresetn) begin
            s_axi_rvalid <= 1'b0;
            s_axi_rresp  <= 2'b00;
            s_axi_rdata  <= '0;
        end else begin
            if (s_axi_arready && s_axi_arvalid && ~s_axi_rvalid) begin
                s_axi_rvalid <= 1'b1;
                s_axi_rresp  <= 2'b00; // OKAY
                if (rd_reg_idx < NUM_REGS)
                    s_axi_rdata <= slv_reg[rd_reg_idx];
                else
                    s_axi_rdata <= 32'hDEAD_BEEF;
            end else if (s_axi_rvalid && s_axi_rready) begin
                s_axi_rvalid <= 1'b0;
            end
        end
    end

    // -------------------------------------------------------
    // Register output
    // -------------------------------------------------------
    always_comb begin
        for (int i = 0; i < NUM_REGS; i++)
            reg_out[i] = slv_reg[i];
    end

endmodule
