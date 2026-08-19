`timescale 1ns / 1ps


module top (
    input  wire        sys_clk_100m_p,
    input  wire        sys_clk_100m_n,

    output wire        gm4177_spi_csn,
    output wire        gm4177_spi_sclk,
    inout  wire        gm4177_spi_sdio,

    input  wire        refclk_0_p,
    input  wire        refclk_0_n,
    input  wire        refclk_1_p,
    input  wire        refclk_1_n,
    input  wire        sysref_p,
    input  wire        sysref_n,
    input  wire        sync_0_p,
    input  wire        sync_0_n,
    input  wire        sync_1_p,
    input  wire        sync_1_n,
    output wire [15:0] jesd_txp,
    output wire [15:0] jesd_txn,

    output wire        gm4177_txen0,
    output wire        gm4177_txen1,
    output wire        gm4177_reset,

    output wire        ltc6952_1V8_OE,
    output wire        ltc6952_spi_sd_n,
    output wire        ltc6952_spi_srq,
    output wire        ltc6952_spi_cs_n,
    output wire        ltc6952_spi_sclk,
    output wire        ltc6952_spi_sdi,
    input  wire        ltc6952_spi_sdo

);


    wire ctrl_clk;
    wire ctrl_locked;
    wire        gm4177_vio_wr_req;
    wire        gm4177_vio_rd_req;
    wire        gm4177_vio_init_req;
    wire [14:0] gm4177_vio_addr;
    wire [7:0]  gm4177_vio_wdata;
    wire [7:0]  gm4177_vio_rdata;
    wire        gm4177_sdio_sample;
    wire        gm4177_sdio_t;

    pll u_pll (
        .sys_clk_100m_p   (sys_clk_100m_p),
        .sys_clk_100m_n   (sys_clk_100m_n),
        .ltc6952_spi_sd_n (ltc6952_spi_sd_n),
        .ltc6952_spi_srq  (ltc6952_spi_srq),
        .ltc6952_spi_cs_n (ltc6952_spi_cs_n),
        .ltc6952_spi_sclk (ltc6952_spi_sclk),
        .ltc6952_spi_sdi  (ltc6952_spi_sdi),
        .ltc6952_1V8_OE   (ltc6952_1V8_OE),
        .ltc6952_spi_sdo  (ltc6952_spi_sdo),
        .clk_100m_o       (ctrl_clk),
        .locked_o         (ctrl_locked)
    );

    gm4177_init u_gm4177_init (
        .clk                        (ctrl_clk)              ,                  
        .locked                     (ctrl_locked)           ,               
        .gm4177_spi_cs_n            (gm4177_spi_csn)        ,
        .gm4177_spi_sclk            (gm4177_spi_sclk)       ,
        .gm4177_spi_sdio            (gm4177_spi_sdio)       ,
        .gm4177_spi_sdio_debug      (gm4177_sdio_sample)   ,
        .gm4177_spi_sdio_t_debug    (gm4177_sdio_t)        ,
        .wr_req                     (gm4177_vio_wr_req)    ,
        .rd_req                     (gm4177_vio_rd_req)    ,
        .init_req                   (gm4177_vio_init_req)  ,
        .addr                       (gm4177_vio_addr)      ,
        .wdata                      (gm4177_vio_wdata)     ,
        .rdata                      (gm4177_vio_rdata)
    );

    
    wire [1:0] gt_refclk;
    wire       sysref;
    wire       sync_0;
    wire       sync_1;

    IBUFDS_GTE4 u_refclk_0_ibuf (
        .I     (refclk_0_p),
        .IB    (refclk_0_n),
        .CEB   (1'b0),
        .O     (gt_refclk[0]),
        .ODIV2 ()
    );

    IBUFDS_GTE4 u_refclk_1_ibuf (
        .I     (refclk_1_p),
        .IB    (refclk_1_n),
        .CEB   (1'b0),
        .O     (gt_refclk[1]),
        .ODIV2 ()
    );

    IBUFDS u_sysref_ibuf (
        .I  (sysref_p),
        .IB (sysref_n),
        .O  (sysref)
    );

    IBUFDS u_sync_0_ibuf (
        .I  (sync_0_p),
        .IB (sync_0_n),
        .O  (sync_0)
    );

    IBUFDS u_sync_1_ibuf (
        .I  (sync_1_p),
        .IB (sync_1_n),
        .O  (sync_1)
    );

 
    vio_1 vio_4177 (
      .clk        (ctrl_clk),
      .probe_in0  (gm4177_vio_rdata),
      .probe_out0 (gm4177_vio_wr_req),
      .probe_out1 (gm4177_vio_rd_req),
      .probe_out2 (gm4177_vio_init_req),
      .probe_out3 (gm4177_vio_addr),
      .probe_out4 (gm4177_vio_wdata)
    );


    ila_4177 ila_4177 (
    	.clk    (ctrl_clk),
    	.probe0 (gm4177_spi_csn),
    	.probe1 (gm4177_spi_sclk),
    	.probe2 (gm4177_sdio_sample),
    	.probe3 (gm4177_sdio_t)
    );

    design_1_wrapper u_design_1_wrapper (
        .ACLK_0             (ctrl_clk),
        .drpclk_0           (ctrl_clk),
        .gt_prbssel_0       (4'b0000),
        .qpll_refclk        (gt_refclk[0]),
        .rx_core_clk_0      (),
        .rx_reset_gt_0      (1'b0),
        .rx_sys_reset_0     (1'b0),
        .rxencommaalign_0   (1'b0),
        .rxn_in_0           (),
        .rxoutclk_0         (),
        .rxoutclk_1         (),
        .rxp_in_0           (jesd_txp[7:0]),
        .s_axis_tx_0_tdata  ({8{32'hdeadbeef}}),
        .s_axis_tx_0_tready (),
        .s_axis_tx_1_tdata  ({8{32'hdeadbeef}}),
        .s_axis_tx_1_tready (),
        .tx_core_clk_0      (ctrl_clk),
        .tx_sync_0          (sync_0),
        .tx_sysref_0        (sysref),
        .txn_out_0          (jesd_txn[7:0]),
        .txn_out_1          (jesd_txn[15:8]),
        .txoutclk_0         (),
        .txoutclk_1         (),
        .txp_out_0          (jesd_txp[7:0]),
        .txp_out_1          (jesd_txp[15:8])
    );


endmodule
