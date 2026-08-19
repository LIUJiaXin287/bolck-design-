`timescale 1ns / 1ps

// -----------------------------------------------------------------------------
// AD9177 / GM4177 3-wire SPI controller
//
// One transaction transfers a 16-bit instruction followed by one data byte:
//
//   write:  {1'b0, addr[14:0], din[7:0]}
//   read:   {1'b1, addr[14:0]}, then the DAC drives dout[7:0] on SDIO
//
// Data is changed on SCLK falling edges and sampled on rising edges (SPI mode 0).
// The AD9177 accepts MSB-first read transactions up to 15 MHz.  With the
// 10 MHz clock used by gm4177_init and the default CLK_DIV=1, SCLK is 5 MHz.
// -----------------------------------------------------------------------------
module gm4177_spi #(
    // Number of clk periods in each SCLK half period. Must be at least 1.
    parameter integer CLK_DIV = 1
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,
    input  wire        wr_rd,       // 0: write, 1: read
    input  wire [14:0] addr,
    input  wire [7:0]  din,
    output reg  [7:0]  dout,
    output reg         done,
    output reg         spi_csn,
    output reg         spi_sclk,
    input  wire        spi_sdio_i,
    output wire        spi_sdio_o,
    output wire        spi_sdio_t,
    output wire        spi_sdio_debug
);

    localparam ST_IDLE     = 2'd0;
    localparam ST_TRANSFER = 2'd1;
    localparam ST_FINISH   = 2'd2;

    reg [1:0]  state;
    reg [23:0] tx_word;
    reg [7:0]  rx_word;
    reg [5:0]  bit_count;          // Number of the current SCLK rising edge
    reg        last_bit_pending;
    reg        sdio_oe;
    reg        sdio_out;
    integer    div_count;

    // SDIO is driven for all write bits and for the 16-bit read instruction.
    // It is released immediately after the read-address trailing edge, before
    // the DAC begins returning the first data bit.
    // The physical IOBUF is instantiated by gm4177_init, the module that
    // owns the top-level FPGA pin.  T=0 drives; T=1 releases SDIO.
    assign spi_sdio_o     = sdio_out;
    assign spi_sdio_t     = ~sdio_oe;
    assign spi_sdio_debug = spi_sdio_i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state            <= ST_IDLE;
            tx_word          <= 24'd0;
            rx_word          <= 8'd0;
            dout             <= 8'd0;
            done             <= 1'b0;
            spi_csn          <= 1'b1;
            spi_sclk         <= 1'b0;
            bit_count        <= 6'd0;
            last_bit_pending <= 1'b0;
            sdio_oe          <= 1'b0;
            sdio_out         <= 1'b0;
            div_count        <= 0;
        end else begin
            done <= 1'b0;

            case (state)
                ST_IDLE: begin
                    spi_csn          <= 1'b1;
                    spi_sclk         <= 1'b0;
                    sdio_oe          <= 1'b0;
                    bit_count        <= 6'd0;
                    last_bit_pending <= 1'b0;
                    div_count        <= 0;

                    if (start) begin
                        // Drive the first bit while SCLK is low, then wait a
                        // complete clk period before the first rising edge.
                        tx_word  <= {wr_rd, addr, din};
                        rx_word  <= 8'd0;
                        spi_csn  <= 1'b0;
                        sdio_oe  <= 1'b1;
                        sdio_out <= wr_rd;
                        state    <= ST_TRANSFER;
                    end
                end

                ST_TRANSFER: begin
                    if (div_count == CLK_DIV - 1) begin
                        div_count <= 0;

                        if (!spi_sclk) begin
                            // Rising edge: the AD9177 captures command/write
                            // data here; read data is sampled on its last 8
                            // rising edges.
                            spi_sclk <= 1'b1;
                            if (tx_word[23] && (bit_count >= 6'd16))
                                rx_word <= {rx_word[6:0], spi_sdio_i};

                            if (bit_count == 6'd23)
                                last_bit_pending <= 1'b1;
                        end else begin
                            // Falling edge: prepare the next transmitted bit.
                            spi_sclk <= 1'b0;

                            if (last_bit_pending) begin
                                state <= ST_FINISH;
                            end else begin
                                if (tx_word[23] && (bit_count == 6'd15))
                                    sdio_oe <= 1'b0;
                                else if (!tx_word[23] || (bit_count < 6'd15))
                                    sdio_out <= tx_word[22 - bit_count];

                                bit_count <= bit_count + 1'b1;
                            end
                        end
                    end else begin
                        div_count <= div_count + 1;
                    end
                end

                ST_FINISH: begin
                    // Hold CSB low for one clk period after the final falling
                    // edge, exceeding the AD9177 SCLK-to-CSB hold requirement.
                    spi_csn <= 1'b1;
                    spi_sclk <= 1'b0;
                    sdio_oe <= 1'b0;
                    if (tx_word[23])
                        dout <= rx_word;
                    done  <= 1'b1;
                    state <= ST_IDLE;
                end

                default: state <= ST_IDLE;
            endcase
        end
    end

endmodule

