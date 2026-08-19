`timescale 1ns / 1ps

// -----------------------------------------------------------------------------
// One-outstanding-read / one-outstanding-write AXI4-Lite master for a VIO.
//
// A transaction starts on the rising edge of wr_req or rd_req.  The VIO user
// must return that request bit to zero before starting the next transaction.
// The address/data/strb values are sampled only at that rising edge, so they
// may safely be changed while a previous transaction is completing.
// -----------------------------------------------------------------------------
module axi_lite_vio_master (
    input  wire        aclk,
    input  wire        aresetn,

    input  wire        wr_req,
    input  wire [13:0] wr_addr,
    input  wire [31:0] wr_data,
    input  wire [3:0]  wr_strb,
    input  wire        rd_req,
    input  wire [13:0] rd_addr,

    output reg  [13:0] m_axi_awaddr,
    output reg         m_axi_awvalid,
    input  wire        m_axi_awready,
    output reg  [31:0] m_axi_wdata,
    output reg  [3:0]  m_axi_wstrb,
    output reg         m_axi_wvalid,
    input  wire        m_axi_wready,
    input  wire [1:0]  m_axi_bresp,
    input  wire        m_axi_bvalid,
    output reg         m_axi_bready,

    output reg  [13:0] m_axi_araddr,
    output reg         m_axi_arvalid,
    input  wire        m_axi_arready,
    input  wire [31:0] m_axi_rdata,
    input  wire [1:0]  m_axi_rresp,
    input  wire        m_axi_rvalid,
    output reg         m_axi_rready,

    output reg  [31:0] rd_data,
    output reg  [1:0]  wr_resp,
    output reg  [1:0]  rd_resp,
    output reg         wr_busy,
    output reg         rd_busy,
    output reg         wr_done_toggle,
    output reg         rd_done_toggle
);

    reg wr_req_d;
    reg rd_req_d;

    wire wr_start = wr_req && !wr_req_d && !wr_busy;
    wire rd_start = rd_req && !rd_req_d && !rd_busy;

    always @(posedge aclk) begin
        if (!aresetn) begin
            wr_req_d       <= 1'b0;
            rd_req_d       <= 1'b0;

            m_axi_awaddr   <= 14'd0;
            m_axi_awvalid  <= 1'b0;
            m_axi_wdata    <= 32'd0;
            m_axi_wstrb    <= 4'd0;
            m_axi_wvalid   <= 1'b0;
            m_axi_bready   <= 1'b0;

            m_axi_araddr   <= 14'd0;
            m_axi_arvalid  <= 1'b0;
            m_axi_rready   <= 1'b0;

            rd_data        <= 32'd0;
            wr_resp        <= 2'b00;
            rd_resp        <= 2'b00;
            wr_busy        <= 1'b0;
            rd_busy        <= 1'b0;
            wr_done_toggle <= 1'b0;
            rd_done_toggle <= 1'b0;
        end else begin
            wr_req_d <= wr_req;
            rd_req_d <= rd_req;

            // Write address and write data channels may handshake independently.
            if (wr_start) begin
                m_axi_awaddr  <= wr_addr;
                m_axi_awvalid <= 1'b1;
                m_axi_wdata   <= wr_data;
                m_axi_wstrb   <= wr_strb;
                m_axi_wvalid  <= 1'b1;
                wr_busy       <= 1'b1;
            end

            if (m_axi_awvalid && m_axi_awready)
                m_axi_awvalid <= 1'b0;

            if (m_axi_wvalid && m_axi_wready)
                m_axi_wvalid <= 1'b0;

            // Request the response only after both write requests are accepted.
            if (wr_busy && !m_axi_awvalid && !m_axi_wvalid)
                m_axi_bready <= 1'b1;

            if (m_axi_bready && m_axi_bvalid) begin
                m_axi_bready   <= 1'b0;
                wr_resp        <= m_axi_bresp;
                wr_busy        <= 1'b0;
                wr_done_toggle <= ~wr_done_toggle;
            end

            if (rd_start) begin
                m_axi_araddr  <= rd_addr;
                m_axi_arvalid <= 1'b1;
                rd_busy       <= 1'b1;
            end

            if (m_axi_arvalid && m_axi_arready) begin
                m_axi_arvalid <= 1'b0;
                m_axi_rready  <= 1'b1;
            end

            if (m_axi_rready && m_axi_rvalid) begin
                m_axi_rready    <= 1'b0;
                rd_data         <= m_axi_rdata;
                rd_resp         <= m_axi_rresp;
                rd_busy         <= 1'b0;
                rd_done_toggle  <= ~rd_done_toggle;
            end
        end
    end

endmodule

