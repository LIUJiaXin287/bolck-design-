`timescale 1ns / 1ps

//------------------------------------------------------------------------------
// Top-level RTL testbench
//
// The production design uses VIO cores for the GM4177 and LTC6952 control
// interfaces.  VIO simulation models drive zero, so this testbench uses
// hierarchical force/release on the VIO outputs to issue representative SPI
// write requests.  The two lightweight models below acknowledge the wire
// protocols and retain values written to their register maps.
//
// This is a control-plane simulation.  It checks clock start-up and both SPI
// write paths.  JESD204 link qualification requires a serial-link/DAC model
// and is deliberately outside the scope of this board-level smoke test.
//------------------------------------------------------------------------------
module top_tb;

    reg  sys_clk_100m_p;
    wire sys_clk_100m_n;
    reg  refclk_0_p;
    wire refclk_0_n;
    reg  refclk_1_p;
    wire refclk_1_n;
    reg  sysref_p;
    wire sysref_n;
    reg  sync_0_p;
    wire sync_0_n;
    reg  sync_1_p;
    wire sync_1_n;

    wire        gm4177_spi_csn;
    wire        gm4177_spi_sclk;
    tri         gm4177_spi_sdio;
    wire [15:0] jesd_txp;
    wire [15:0] jesd_txn;
    wire        gm4177_txen0;
    wire        gm4177_txen1;
    wire        gm4177_reset;

    wire ltc6952_1V8_OE;
    wire ltc6952_spi_sd_n;
    wire ltc6952_spi_srq;
    wire ltc6952_spi_cs_n;
    wire ltc6952_spi_sclk;
    wire ltc6952_spi_sdi;
    wire ltc6952_spi_sdo;

    reg gm4177_sdio_oe;
    reg gm4177_sdio_o;
    reg ltc6952_sdo_o;

    assign sys_clk_100m_n = ~sys_clk_100m_p;
    assign refclk_0_n     = ~refclk_0_p;
    assign refclk_1_n     = ~refclk_1_p;
    assign sysref_n       = ~sysref_p;
    assign sync_0_n       = ~sync_0_p;
    assign sync_1_n       = ~sync_1_p;
    assign gm4177_spi_sdio = gm4177_sdio_oe ? gm4177_sdio_o : 1'bz;
    assign ltc6952_spi_sdo = ltc6952_sdo_o;

    top dut (
        .sys_clk_100m_p   (sys_clk_100m_p),
        .sys_clk_100m_n   (sys_clk_100m_n),
        .gm4177_spi_csn   (gm4177_spi_csn),
        .gm4177_spi_sclk  (gm4177_spi_sclk),
        .gm4177_spi_sdio  (gm4177_spi_sdio),
        .refclk_0_p       (refclk_0_p),
        .refclk_0_n       (refclk_0_n),
        .refclk_1_p       (refclk_1_p),
        .refclk_1_n       (refclk_1_n),
        .sysref_p         (sysref_p),
        .sysref_n         (sysref_n),
        .sync_0_p         (sync_0_p),
        .sync_0_n         (sync_0_n),
        .sync_1_p         (sync_1_p),
        .sync_1_n         (sync_1_n),
        .jesd_txp         (jesd_txp),
        .jesd_txn         (jesd_txn),
        .gm4177_txen0     (gm4177_txen0),
        .gm4177_txen1     (gm4177_txen1),
        .gm4177_reset     (gm4177_reset),
        .ltc6952_1V8_OE   (ltc6952_1V8_OE),
        .ltc6952_spi_sd_n (ltc6952_spi_sd_n),
        .ltc6952_spi_srq  (ltc6952_spi_srq),
        .ltc6952_spi_cs_n (ltc6952_spi_cs_n),
        .ltc6952_spi_sclk (ltc6952_spi_sclk),
        .ltc6952_spi_sdi  (ltc6952_spi_sdi),
        .ltc6952_spi_sdo  (ltc6952_spi_sdo)
    );

    // 100 MHz system clock and two 312.5 MHz GT reference clocks.
    initial begin
        sys_clk_100m_p = 1'b0;
        forever #5 sys_clk_100m_p = ~sys_clk_100m_p;
    end

    initial begin
        refclk_0_p = 1'b0;
        forever #1.6 refclk_0_p = ~refclk_0_p;
    end

    initial begin
        refclk_1_p = 1'b0;
        forever #1.6 refclk_1_p = ~refclk_1_p;
    end

    // Periodic SYSREF and SYNC pulses.  They are intentionally independent
    // from the control-clock start-up sequence, as on the target board.
    initial begin
        sysref_p = 1'b0;
        forever begin
            #1000 sysref_p = 1'b1;
            #10   sysref_p = 1'b0;
        end
    end

    initial begin
        sync_0_p = 1'b0;
        sync_1_p = 1'b0;
        forever begin
            #750 sync_0_p = 1'b1;
            #10  sync_0_p = 1'b0;
            #240 sync_1_p = 1'b1;
            #10  sync_1_p = 1'b0;
        end
    end

    //-------------------------------------------------------------------------
    // GM4177 3-wire SPI model: 16-bit instruction followed by one data byte.
    //-------------------------------------------------------------------------
    reg [7:0]  gm4177_reg [0:32767];
    reg [23:0] gm4177_shift;
    integer    gm4177_bit_count;
    integer    gm4177_write_count;
    reg        test_done;

    always @(negedge gm4177_spi_csn) begin
        gm4177_shift     = 24'd0;
        gm4177_bit_count = 0;
        gm4177_sdio_oe   = 1'b0;
    end

    always @(posedge gm4177_spi_sclk) begin
        // Sample after the master has completed its nonblocking updates for
        // this clock edge; this avoids a zero-delay RTL scheduling race.
        #0.001;
        if (!gm4177_spi_csn) begin
            gm4177_shift = {gm4177_shift[22:0], gm4177_spi_sdio};

            // The GM4177 implementation in this project is exercised with
            // write commands.  Its instruction format is {R/W, A[14:0]}.
            if (gm4177_bit_count == 23) begin
                if (gm4177_shift[23] !== 1'b0) begin
                    $display("ERROR: GM4177 model received an unexpected read command at %0t", $time);
                end else begin
                    gm4177_reg[gm4177_shift[22:8]] = gm4177_shift[7:0];
                    gm4177_write_count = gm4177_write_count + 1;
                    $display("GM4177 SPI write: addr=0x%04h data=0x%02h at %0t",
                             gm4177_shift[22:8], gm4177_shift[7:0], $time);
                end
            end
            gm4177_bit_count = gm4177_bit_count + 1;
        end
    end

    always @(posedge gm4177_spi_csn)
        gm4177_sdio_oe = 1'b0;

    //-------------------------------------------------------------------------
    // LTC6952 SPI model: 7-bit address, R/W bit, then one data byte.
    //-------------------------------------------------------------------------
    reg [7:0]  ltc6952_reg [0:127];
    reg [15:0] ltc6952_shift;
    integer    ltc6952_bit_count;
    integer    ltc6952_write_count;

    always @(negedge ltc6952_spi_cs_n) begin
        ltc6952_shift     = 16'd0;
        ltc6952_bit_count = 0;
    end

    always @(posedge ltc6952_spi_sclk) begin
        // See the equivalent GM4177 model comment above.
        #0.001;
        if (!ltc6952_spi_cs_n) begin
            ltc6952_shift = {ltc6952_shift[14:0], ltc6952_spi_sdi};
            if (ltc6952_bit_count == 15) begin
                if (ltc6952_shift[8] !== 1'b0) begin
                    $display("ERROR: LTC6952 model received an unexpected read command at %0t", $time);
                end else begin
                    ltc6952_reg[ltc6952_shift[15:9]] = ltc6952_shift[7:0];
                    ltc6952_write_count = ltc6952_write_count + 1;
                    $display("LTC6952 SPI write: addr=0x%02h data=0x%02h at %0t",
                             ltc6952_shift[15:9], ltc6952_shift[7:0], $time);
                end
            end
            ltc6952_bit_count = ltc6952_bit_count + 1;
        end
    end

    // VIO request helpers.  The force statements replace the inert VIO RTL
    // simulation model only; remove them when driving VIO interactively.
    task gm4177_write;
        input [14:0] address;
        input [7:0]  data;
        integer      baseline;
        integer      timeout;
        begin
            baseline = gm4177_write_count;
            force dut.vio_4177.probe_out3 = address;
            force dut.vio_4177.probe_out4 = data;
            force dut.vio_4177.probe_out0 = 1'b0;
            @(negedge dut.ctrl_clk);
            force dut.vio_4177.probe_out0 = 1'b1;
            @(negedge dut.ctrl_clk);
            force dut.vio_4177.probe_out0 = 1'b0;

            timeout = 0;
            while ((gm4177_write_count == baseline) && (timeout < 100000)) begin
                @(posedge dut.ctrl_clk);
                timeout = timeout + 1;
            end
            if (gm4177_write_count == baseline) begin
                $fatal(1, "Timed out waiting for GM4177 SPI write");
            end
        end
    endtask

    task ltc6952_write;
        input [6:0] address;
        input [7:0] data;
        integer     baseline;
        integer     timeout;
        begin
            baseline = ltc6952_write_count;
            force dut.u_pll.u_vio_ltc6952.probe_out3 = address;
            force dut.u_pll.u_vio_ltc6952.probe_out4 = data;
            force dut.u_pll.u_vio_ltc6952.probe_out0 = 1'b0;
            @(negedge dut.u_pll.clk_10m);
            force dut.u_pll.u_vio_ltc6952.probe_out0 = 1'b1;
            @(negedge dut.u_pll.clk_10m);
            force dut.u_pll.u_vio_ltc6952.probe_out0 = 1'b0;

            timeout = 0;
            while ((ltc6952_write_count == baseline) && (timeout < 100000)) begin
                @(posedge dut.ctrl_clk);
                timeout = timeout + 1;
            end
            if (ltc6952_write_count == baseline) begin
                $fatal(1, "Timed out waiting for LTC6952 SPI write");
            end
        end
    endtask

    initial begin
        gm4177_sdio_oe    = 1'b0;
        gm4177_sdio_o     = 1'b0;
        ltc6952_sdo_o     = 1'b0;
        gm4177_write_count = 0;
        ltc6952_write_count = 0;
        test_done = 1'b0;

        // The clock wizard drives the active-low resets in the two SPI paths.
        wait (dut.ctrl_locked === 1'b1);
        repeat (10) @(posedge dut.ctrl_clk);
        $display("Control clock locked at %0t", $time);

        gm4177_write(15'h1234, 8'hA5);
        if (gm4177_reg[15'h1234] !== 8'hA5)
            $fatal(1, "GM4177 register write mismatch");

        ltc6952_write(7'h2A, 8'h5C);
        if (ltc6952_reg[7'h2A] !== 8'h5C)
            $fatal(1, "LTC6952 register write mismatch");

        release dut.vio_4177.probe_out0;
        release dut.vio_4177.probe_out3;
        release dut.vio_4177.probe_out4;
        release dut.u_pll.u_vio_ltc6952.probe_out0;
        release dut.u_pll.u_vio_ltc6952.probe_out3;
        release dut.u_pll.u_vio_ltc6952.probe_out4;

        test_done = 1'b1;
        $display("TEST PASSED: clock start-up, GM4177 SPI write, and LTC6952 SPI write.");
        #100;
        $finish;
    end

    // A stopped input clock or a clock-wizard configuration problem should not
    // leave a batch simulation running indefinitely.
    initial begin
        #1000000;
        if (!test_done)
            $fatal(1, "Timed out waiting for test completion");
        else
            $finish;
    end

endmodule
