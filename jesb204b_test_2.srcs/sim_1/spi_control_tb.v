`timescale 1ns / 1ps

// Fast, IP-independent smoke test for the two SPI controllers used by top_tb.
// It is useful when only the control RTL needs to be tested, without compiling
// the JESD204 PHY and block-design simulation models.
module spi_control_tb;

    reg clk;
    reg rst_n;

    reg        gm_start;
    reg        gm_wr_rd;
    reg [14:0] gm_addr;
    reg [7:0]  gm_din;
    wire [7:0] gm_dout;
    wire       gm_done;
    wire       gm_csn;
    wire       gm_sclk;
    tri        gm_sdio;
    wire       gm_sdio_o;
    wire       gm_sdio_t;
    wire       gm_sdio_debug;

    reg        ltc_wr_req;
    reg        ltc_rd_req;
    reg [6:0]  ltc_addr;
    reg [7:0]  ltc_wdata;
    wire [7:0] ltc_rdata;
    wire       ltc_busy;
    wire       ltc_done;
    wire       ltc_csn;
    wire       ltc_sclk;
    wire       ltc_sdi;

    gm4177_spi #(.CLK_DIV(1)) u_gm4177_spi (
        .clk            (clk),
        .rst_n          (rst_n),
        .start          (gm_start),
        .wr_rd          (gm_wr_rd),
        .addr           (gm_addr),
        .din            (gm_din),
        .dout           (gm_dout),
        .done           (gm_done),
        .spi_csn        (gm_csn),
        .spi_sclk       (gm_sclk),
        .spi_sdio_i     (gm_sdio),
        .spi_sdio_o     (gm_sdio_o),
        .spi_sdio_t     (gm_sdio_t),
        .spi_sdio_debug (gm_sdio_debug)
    );

    assign gm_sdio = gm_sdio_t ? 1'bz : gm_sdio_o;

    ltc6952_spi #(.CLK_DIV(1)) u_ltc6952_spi (
        .clk      (clk),
        .rst_n    (rst_n),
        .wr_req   (ltc_wr_req),
        .rd_req   (ltc_rd_req),
        .addr     (ltc_addr),
        .wdata    (ltc_wdata),
        .rdata    (ltc_rdata),
        .busy     (ltc_busy),
        .done     (ltc_done),
        .spi_cs_n (ltc_csn),
        .spi_sclk (ltc_sclk),
        .spi_sdi  (ltc_sdi),
        .spi_sdo  (1'b0)
    );

    always begin
        #5 clk = ~clk;
    end

    reg [23:0] gm_shift;
    reg [15:0] ltc_shift;
    integer gm_bits;
    integer ltc_bits;
    integer gm_writes;
    integer ltc_writes;
    reg     test_done;

    always @(negedge gm_csn) begin
        gm_shift = 24'd0;
        gm_bits  = 0;
    end

    always @(posedge gm_sclk) begin
        // The SPI master updates the output data with nonblocking assignments
        // in the same simulation time slot as SCLK.  Delay by one precision
        // unit so this behavioral monitor observes the settled bus value.
        #0.001;
        if (!gm_csn) begin
            gm_shift = {gm_shift[22:0], gm_sdio};
            if (gm_bits == 23) begin
                if ((gm_shift[23] != 1'b0) || (gm_shift[22:8] != 15'h1234) ||
                    (gm_shift[7:0] != 8'hA5)) begin
                    $fatal(1, "GM4177 SPI frame mismatch: %h", gm_shift);
                end
                gm_writes = gm_writes + 1;
            end
            gm_bits = gm_bits + 1;
        end
    end

    always @(negedge ltc_csn) begin
        ltc_shift = 16'd0;
        ltc_bits  = 0;
    end

    always @(posedge ltc_sclk) begin
        // Match the settled-value sampling used by the GM4177 monitor.
        #0.001;
        if (!ltc_csn) begin
            ltc_shift = {ltc_shift[14:0], ltc_sdi};
            if (ltc_bits == 15) begin
                if ((ltc_shift[8] != 1'b0) || (ltc_shift[15:9] != 7'h2A) ||
                    (ltc_shift[7:0] != 8'h5C)) begin
                    $fatal(1, "LTC6952 SPI frame mismatch: %h", ltc_shift);
                end
                ltc_writes = ltc_writes + 1;
            end
            ltc_bits = ltc_bits + 1;
        end
    end

    initial begin
        clk        = 1'b0;
        rst_n      = 1'b0;
        gm_start   = 1'b0;
        gm_wr_rd   = 1'b0;
        gm_addr    = 15'd0;
        gm_din     = 8'd0;
        ltc_wr_req = 1'b0;
        ltc_rd_req = 1'b0;
        ltc_addr   = 7'd0;
        ltc_wdata  = 8'd0;
        gm_writes  = 0;
        ltc_writes = 0;
        test_done  = 1'b0;

        repeat (3) @(posedge clk);
        rst_n = 1'b1;

        @(negedge clk);
        gm_addr  = 15'h1234;
        gm_din   = 8'hA5;
        gm_wr_rd = 1'b0;
        gm_start = 1'b1;
        @(negedge clk);
        gm_start = 1'b0;
        @(posedge gm_done);
        if (gm_writes != 1)
            $fatal(1, "GM4177 SPI write was not observed");

        @(negedge clk);
        ltc_addr   = 7'h2A;
        ltc_wdata  = 8'h5C;
        ltc_wr_req = 1'b1;
        @(negedge clk);
        ltc_wr_req = 1'b0;
        @(posedge ltc_done);
        if (ltc_writes != 1)
            $fatal(1, "LTC6952 SPI write was not observed");

        test_done = 1'b1;
        $display("SPI CONTROL TEST PASSED");
        #20;
        $finish;
    end

    initial begin
        #10000;
        if (!test_done)
            $fatal(1, "SPI control test timed out");
        else
            $finish;
    end

endmodule
