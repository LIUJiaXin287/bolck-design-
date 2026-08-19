`timescale 1ns / 1ps

// Clock and LTC6952 control wrapper.  The exported 100 MHz clock is used by
// the JESD204 PHY DRP/AXI-Lite domain in top.v.
module pll(
    input  wire sys_clk_100m_p,
    input  wire sys_clk_100m_n,
    output wire ltc6952_spi_sd_n,
    output wire ltc6952_spi_srq,
    output wire ltc6952_spi_cs_n,
    output wire ltc6952_spi_sclk,
    output wire ltc6952_spi_sdi,
    output reg  ltc6952_1V8_OE = 1'b1,
    input  wire ltc6952_spi_sdo,

    output wire clk_100m_o,
    output wire locked_o
);

    wire locked;
    wire clk_100m;
    wire clk_200m;
    wire clk_50m;
    wire clk_10m;

    assign clk_100m_o = clk_100m;
    assign locked_o   = locked;

    clk_wiz_0 u_clk_wiz (
        .clk_out1  (clk_100m),
        .clk_out2  (clk_200m),
        .clk_out3  (clk_50m),
        .clk_out4  (clk_10m),
        .locked    (locked),
        .clk_in1_p (sys_clk_100m_p),
        .clk_in1_n (sys_clk_100m_n)
    );

    wire       wr_req;
    wire       rd_req;
    wire       init_req;
    wire [6:0] addr;
    wire [7:0] wdata;
    wire [7:0] rdata;

    ltc6952_init u_ltc6952_init (
        .clk                (clk_10m),
        .locked             (locked),
        .wr_req             (wr_req),
        .rd_req             (rd_req),
        .init_req           (init_req),
        .addr               (addr),
        .wdata              (wdata),
        .rdata              (rdata),
        .ltc6952_spi_sd_n   (ltc6952_spi_sd_n),
        .ltc6952_spi_srq    (ltc6952_spi_srq),
        .ltc6952_spi_cs_n   (ltc6952_spi_cs_n),
        .ltc6952_spi_sclk   (ltc6952_spi_sclk),
        .ltc6952_spi_sdi    (ltc6952_spi_sdi),
        .ltc6952_spi_sdo    (ltc6952_spi_sdo)
    );

    ila_0 u_ila_ltc6952 (
        .clk    (clk_10m),
        .probe0 (wr_req),
        .probe1 (rd_req),
        .probe2 (init_req),
        .probe3 (ltc6952_spi_cs_n),
        .probe4 (ltc6952_spi_sclk),
        .probe5 (ltc6952_spi_sdi),
        .probe6 (ltc6952_spi_sdo)
    );

    vio_0 u_vio_ltc6952 (
        .clk        (clk_10m),
        .probe_in0  (rdata),
        .probe_out0 (wr_req),
        .probe_out1 (rd_req),
        .probe_out2 (init_req),
        .probe_out3 (addr),
        .probe_out4 (wdata)
    );

endmodule

