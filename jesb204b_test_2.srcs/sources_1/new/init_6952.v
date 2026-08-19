`timescale 1ns / 1ps


module ltc6952_init(
    input  wire        clk,     //10MHz
    input  wire        locked,             // FPGA锁相环locked输出，锁定后输出高电平

    // 用户控制接口
    input  wire        wr_req,             // 上升沿有效，单个字节写请求
    input  wire        rd_req,             // 上升沿有效，单个字节读请求
    input  wire        init_req,           // 上升沿有效，初始化请求，连续写70个数据，从0x00地址递增
    input  wire [6:0]  addr,               // 7位寄存器地址
    input  wire [7:0]  wdata,              // 8位写入数据（写操作有效）
    output reg  [7:0]  rdata,              // 8位读取数据（读操作有效）

    // SPI 物理接口（连接至 LTC6952 芯片）

    output reg         ltc6952_spi_sd_n = 'd1,
    output reg         ltc6952_spi_srq  = 'd0,

    output wire        ltc6952_spi_cs_n,
    output wire        ltc6952_spi_sclk,
    output wire        ltc6952_spi_sdi,
    input  wire        ltc6952_spi_sdo     // 已修正为 input (LTC6952 的 SDO 输出作为 FPGA 的输入)
);

    // 内部控制信号
    wire        busy;
    wire        done;
    
    // 多路复用后供给底层的控制信号
    reg         spi_wr_req;
    reg         spi_rd_req;
    reg  [6:0]  spi_addr;
    reg  [7:0]  spi_wdata;
    wire [7:0]  spi_rdata;


//初始化寄存器数据表 (ROM)
    reg [14:0] init_rom [0:69];
    integer i;
    



// 2. 外部脉冲上升沿检测逻辑
    reg wr_req_d1,   wr_req_d2;
    reg rd_req_d1,   rd_req_d2;
    reg init_req_d1, init_req_d2;
    always @(posedge clk or negedge locked) begin
        if (!locked) begin
            wr_req_d1   <= 1'b0;
            wr_req_d2   <= 1'b0;
            rd_req_d1   <= 1'b0;
            rd_req_d2   <= 1'b0;
            init_req_d1 <= 1'b0;
            init_req_d2 <= 1'b0;
        end else begin
            wr_req_d1   <= wr_req;
            wr_req_d2   <= wr_req_d1;
            rd_req_d1   <= rd_req;
            rd_req_d2   <= rd_req_d1;
            init_req_d1 <= init_req;
            init_req_d2 <= init_req_d1;
        end
    end
    // 检测到上升沿时产生一个时钟周期的高电平脉冲
    wire wr_edge   = wr_req_d1   && !wr_req_d2;
    wire rd_edge   = rd_req_d1   && !rd_req_d2;
    wire init_edge = init_req_d1 && !init_req_d2;


// 3. 顶层状态机控制

    localparam STATE_IDLE      = 3'd0;
    localparam STATE_SINGLE_WR = 3'd1;
    localparam STATE_SINGLE_RD = 3'd2;
    localparam STATE_INIT_REQ  = 3'd3;
    localparam STATE_INIT_WAIT = 3'd4;

    reg [2:0] state;
    reg [6:0] init_addr_cnt; // 用于初始化过程中的地址递增计数器

    always @(posedge clk or negedge locked) begin
        if (!locked) begin
            state         <= STATE_IDLE;
            init_addr_cnt <= 7'd0;
            spi_wr_req    <= 1'b0;
            spi_rd_req    <= 1'b0;
            spi_addr      <= 7'd0;
            spi_wdata     <= 8'd0;
            rdata         <= 8'd0;
        end else begin
            case (state)
                STATE_IDLE: begin
                    spi_wr_req <= 1'b0;
                    spi_rd_req <= 1'b0;
                    
                    if (init_edge) begin
                        init_addr_cnt <= 7'd0;
                        state         <= STATE_INIT_REQ;
                    end else if (wr_edge) begin
                        spi_wr_req    <= 1'b1;
                        spi_addr      <= addr;
                        spi_wdata     <= wdata;
                        state         <= STATE_SINGLE_WR;
                    end else if (rd_edge) begin
                        spi_rd_req    <= 1'b1;
                        spi_addr      <= addr;
                        state         <= STATE_SINGLE_RD;
                    end
                end

                // 处理单字节写操作
                STATE_SINGLE_WR: begin
                    spi_wr_req <= 1'b0; // 维持一个时钟周期后拉低
                    if (done) begin
                        state <= STATE_IDLE;
                    end
                end

                // 处理单字节读操作
                STATE_SINGLE_RD: begin
                    spi_rd_req <= 1'b0; // 维持一个时钟周期后拉低
                    if (done) begin
                        rdata <= spi_rdata; // 锁存读回的数据
                        state <= STATE_IDLE;
                    end
                end

                // 初始化：发出写请求
                STATE_INIT_REQ: begin
                    spi_wr_req <= 1'b1;
                    spi_addr   <= init_rom[init_addr_cnt][14:8];
                    spi_wdata  <= init_rom[init_addr_cnt][7:0];
                    state      <= STATE_INIT_WAIT;
                end

                // 初始化：等待当前字节写入完成
                STATE_INIT_WAIT: begin
                    spi_wr_req <= 1'b0;
                    if (done) begin
                        if (init_addr_cnt == 7'd69) begin // 70个数据写完（0~69）
                            state <= STATE_IDLE;
                        end else begin
                            init_addr_cnt <= init_addr_cnt + 1'b1;
                            state         <= STATE_INIT_REQ;
                        end
                    end
                end

                default: state <= STATE_IDLE;
            endcase
        end
    end


    ltc6952_spi #(
        .CLK_DIV(16)                        // 分频系数可根据您的系统时钟进行调整
    ) u_ltc6952_spi (
        .clk        (clk),
        .rst_n      (locked),               // 将PLL的锁定信号作为高有效的复位释放信号
        .wr_req     (spi_wr_req),
        .rd_req     (spi_rd_req),
        .addr       (spi_addr),
        .wdata      (spi_wdata),
        .rdata      (spi_rdata),
        .busy       (busy),
        .done       (done),
        
        .spi_cs_n   (ltc6952_spi_cs_n),
        .spi_sclk   (ltc6952_spi_sclk),
        .spi_sdi    (ltc6952_spi_sdi),
        .spi_sdo    (ltc6952_spi_sdo)
    );



initial begin

    
        init_rom[0 ]  = 15'h0000; 
        init_rom[1 ]  = 15'h0110;
        init_rom[2 ]  = 15'h0208; 
        init_rom[3 ]  = 15'h0300;
        init_rom[4 ]  = 15'h0400; 
        init_rom[5 ]  = 15'h0500;
        init_rom[6 ]  = 15'h060c; 
        init_rom[7 ]  = 15'h0701;
        init_rom[8 ]  = 15'h0800; 
        init_rom[9 ]  = 15'h0919;
        init_rom[10]  = 15'h0a13; 
        init_rom[11]  = 15'h0b00;
        init_rom[12]  = 15'h0c9c; 
        init_rom[13]  = 15'h0d80;
        init_rom[14]  = 15'h0e00; 
        init_rom[15]  = 15'h0f00;
        init_rom[16]  = 15'h1038; 
        init_rom[17]  = 15'h1180;
        init_rom[18]  = 15'h1200; 
        init_rom[19]  = 15'h1300;
        init_rom[20]  = 15'h149c; 
        init_rom[21]  = 15'h1580;
        init_rom[22]  = 15'h1600; 
        init_rom[23]  = 15'h1700;
        init_rom[24]  = 15'h1838; 
        init_rom[25]  = 15'h1980;
        init_rom[26]  = 15'h1a00; 
        init_rom[27]  = 15'h1b00;
        init_rom[28]  = 15'h1c00; 
        init_rom[29]  = 15'h1d00;
        init_rom[30]  = 15'h1e00; 
        init_rom[31]  = 15'h1f00;
        init_rom[32]  = 15'h2000; 
        init_rom[33]  = 15'h2100;
        init_rom[34]  = 15'h2200; 
        init_rom[35]  = 15'h2300;
        init_rom[36]  = 15'h2400; 
        init_rom[37]  = 15'h2500;
        init_rom[38]  = 15'h2600; 
        init_rom[39]  = 15'h2700;
        init_rom[40]  = 15'h2800; 
        init_rom[41]  = 15'h2900;
        init_rom[42]  = 15'h2a00; 
        init_rom[43]  = 15'h2b00;
        init_rom[44]  = 15'h2c00; 
        init_rom[45]  = 15'h2d00;
        init_rom[46]  = 15'h2e00; 
        init_rom[47]  = 15'h2f00;
        init_rom[48]  = 15'h3000; 
        init_rom[49]  = 15'h3100;
        init_rom[50]  = 15'h3200; 
        init_rom[51]  = 15'h3300;
        init_rom[52]  = 15'h3400; 
        init_rom[53]  = 15'h3500;
        init_rom[54]  = 15'h3600; 
        init_rom[55]  = 15'h3700;
        init_rom[56]  = 15'h3802; 

        
        init_rom[57]  = 15'h3802;
        init_rom[58]  = 15'h3802; 
        init_rom[59]  = 15'h3802;
        init_rom[60]  = 15'h3802; 
        init_rom[61]  = 15'h3802;
        init_rom[62]  = 15'h3802; 
        init_rom[63]  = 15'h3802;
        init_rom[64]  = 15'h3802; 
        init_rom[65]  = 15'h3802;
        init_rom[66]  = 15'h3802; 
        init_rom[67]  = 15'h3802;
        init_rom[68]  = 15'h3802; 
        init_rom[69]  = 15'h3802;

end










  




















endmodule
