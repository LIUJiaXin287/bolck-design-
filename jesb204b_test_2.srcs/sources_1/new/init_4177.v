`timescale 1ns / 1ps

module gm4177_init (
    input  wire         clk,                        // 10MHz 时钟
    input  wire         locked,                     // FPGA 锁相环锁定信号，作为复位/使能条件

    // SPI 物理接口
    output wire         gm4177_spi_cs_n,
    output wire         gm4177_spi_sclk,
    inout  wire         gm4177_spi_sdio,
    output wire         gm4177_spi_sdio_debug,
    output wire         gm4177_spi_sdio_t_debug,
    input  wire         wr_req,
    input  wire         rd_req,
    input  wire         init_req,
    input  wire [14:0]  addr,
    input  wire [7:0]   wdata,
    output reg  [7:0]   rdata
);
    // --- 内部信号控制 ---
    reg  [14:0] spi_addr_reg;
    reg  [7:0]  spi_din_reg;
    reg         spi_start_reg;
    reg         spi_wr_rd_reg; // 0:写, 1:读
    wire [7:0]  spi_dout_wire;
    wire        spi_done_wire;

    // The physical SDIO IOBUF is instantiated once in this parent module.
    (* MARK_DEBUG = "TRUE", KEEP = "TRUE" *) wire gm4177_sdio_i;
    (* MARK_DEBUG = "TRUE", KEEP = "TRUE" *) wire gm4177_sdio_o;
    (* MARK_DEBUG = "TRUE", KEEP = "TRUE" *) wire gm4177_sdio_t;

    // 边沿检测
    reg wr_req_d, rd_req_d, init_req_d;
    wire wr_edge   = wr_req   && !wr_req_d;
    wire rd_edge   = rd_req   && !rd_req_d;
    wire init_edge = init_req && !init_req_d;

    always @(posedge clk or negedge locked) begin
        if (!locked) begin
            wr_req_d   <= 1'b0;
            rd_req_d   <= 1'b0;
            init_req_d <= 1'b0;
        end else begin
            wr_req_d   <= wr_req;
            rd_req_d   <= rd_req;
            init_req_d <= init_req;
        end
    end

    // 状态机定义
    localparam ST_IDLE      = 3'd0;
    localparam ST_INIT_NEXT = 3'd1; // 获取下一个配置步骤
    localparam ST_SPI_EXEC  = 3'd2; // 启动 SPI 传输
    localparam ST_SPI_WAIT  = 3'd3; // 等待 SPI 完成
    localparam ST_DELAY     = 3'd4; // 延时等待

    reg [2:0]  state;
    reg [6:0]  seq_idx;         // 步骤计数器
    reg [23:0] delay_timer;     // 延时计数器 (10MHz下，1,000,000周期=0.1s)
    reg        is_initializing;

    // 实例化底层的 SPI 模块
    gm4177_spi #(
        .CLK_DIV (5)
    ) u_spi_ctrl (
        .clk      (clk),
        .rst_n    (locked),        // 使用锁相环锁定信号作为复位信号
        .start    (spi_start_reg),
        .wr_rd    (spi_wr_rd_reg),
        .addr     (spi_addr_reg),
        .din      (spi_din_reg),
        .dout     (spi_dout_wire),
        .done     (spi_done_wire),
        .spi_csn  (gm4177_spi_cs_n),
        .spi_sclk (gm4177_spi_sclk),
        .spi_sdio_i (gm4177_sdio_i),
        .spi_sdio_o (gm4177_sdio_o),
        .spi_sdio_t (gm4177_sdio_t),
        .spi_sdio_debug(gm4177_spi_sdio_debug) // 可选调试输出


    );

    // --- 配置序列 ROM (基于您提供的文本) ---
    // 格式: {类型[31:30], 填充[29:24], 值/延时[23:0]}
    // 类型码: 2'b00 - 写寄存器, 2'b01 - 延时, 2'b10 - 序列结束
    reg [31:0] rom_data;
    always @(*) begin
        case(seq_idx)
            7'd0:  rom_data = {2'b00, 6'd0, 16'h0000, 8'h81};        //复位操作，自清零     
            7'd1:  rom_data = {2'b01, 30'd1000_0000}; // delay=0.1s

        //关闭pll
            7'd2:  rom_data = {2'b00, 6'd0, 16'h00AB, 8'h04};        
            7'd3:  rom_data = {2'b00, 6'd0, 16'h00AA, 8'h02};
            7'd4:  rom_data = {2'b00, 6'd0, 16'h00A9, 8'h10};
            7'd5:  rom_data = {2'b00, 6'd0, 16'h00AB, 8'h14};
            7'd6:  rom_data = {2'b00, 6'd0, 16'h00AB, 8'h04};
            7'd7:  rom_data = {2'b00, 6'd0, 16'h00AB, 8'h05};

            7'd8:  rom_data = {2'b00, 6'd0, 16'h00AB, 8'h04};
            7'd9:  rom_data = {2'b00, 6'd0, 16'h00AA, 8'h05};
            7'd10: rom_data = {2'b00, 6'd0, 16'h00A9, 8'h04};
            7'd11: rom_data = {2'b00, 6'd0, 16'h00AB, 8'h14};
            7'd12: rom_data = {2'b00, 6'd0, 16'h00AB, 8'h04};
            7'd13: rom_data = {2'b00, 6'd0, 16'h00AB, 8'h05};

            7'd14: rom_data = {2'b00, 6'd0, 16'h00AB, 8'h04};
            7'd15: rom_data = {2'b00, 6'd0, 16'h00AA, 8'h04};
            7'd16: rom_data = {2'b00, 6'd0, 16'h00A9, 8'h00};
            7'd17: rom_data = {2'b00, 6'd0, 16'h00AB, 8'h14};
            7'd18: rom_data = {2'b00, 6'd0, 16'h00AB, 8'h04};
            7'd19: rom_data = {2'b00, 6'd0, 16'h00AB, 8'h05};

            7'd20: rom_data = {2'b00, 6'd0, 16'h00AB, 8'h04};
            7'd21: rom_data = {2'b00, 6'd0, 16'h00AA, 8'h04};
            7'd22: rom_data = {2'b00, 6'd0, 16'h00A9, 8'hE0};
            7'd23: rom_data = {2'b00, 6'd0, 16'h00AB, 8'h14};
            7'd24: rom_data = {2'b00, 6'd0, 16'h00AB, 8'h04};
            7'd25: rom_data = {2'b00, 6'd0, 16'h00AB, 8'h05};

        //DLL 配置
            7'd26: rom_data = {2'b00, 6'd0, 16'h0070, 8'h02};
            7'd27: rom_data = {2'b00, 6'd0, 16'h0071, 8'h7A};
            7'd28: rom_data = {2'b01, 30'd1000_0000}; // delay=0.1s
            7'd29: rom_data = {2'b00, 6'd0, 16'h006F, 8'h03};
            7'd30: rom_data = {2'b00, 6'd0, 16'h0072, 8'h6B};
            7'd31: rom_data = {2'b00, 6'd0, 16'h0076, 8'h0A};
            7'd32: rom_data = {2'b00, 6'd0, 16'h0077, 8'h06};
            7'd33: rom_data = {2'b00, 6'd0, 16'h0078, 8'h1E};
            7'd34: rom_data = {2'b00, 6'd0, 16'h0070, 8'h41};
            7'd35: rom_data = {2'b01, 30'd2000_0000}; // delay=0.2s
            7'd36: rom_data = {2'b00, 6'd0, 16'h0070, 8'h41};
            7'd37: rom_data = {2'b00, 6'd0, 16'h0070, 8'h51};



        //数据通路选择与使能    
            7'd38: rom_data = {2'b00, 6'd0, 16'h0033, 8'h04};    //bypass 信道通路使用接口数据 JESD模式配置为B
            7'd39: rom_data = {2'b00, 6'd0, 16'h0034, 8'h14};    //信道通路直通，主通路四倍插值
            7'd40: rom_data = {2'b00, 6'd0, 16'h003F, 8'h50};    //信道通路 bypass，主通路使用接口数据的选择开关
            7'd41: rom_data = {2'b00, 6'd0, 16'h0040, 8'hFA};    //信道通路 bypass，主通路使用接口数据的选择开关

            7'd42: rom_data = {2'b00, 6'd0, 16'h0045, 8'hFF};    //主通路数据使能(全部使能)
            7'd43: rom_data = {2'b00, 6'd0, 16'h0046, 8'h45};    //物理DAC转换器选择主通道：   DAC0：Bit 6=1 (开启), Bits 5:4=0 (选择 mch0)。  DAC1：Bit 2=1 (开启), Bits 1:0=1 (选择 mch1)。
            7'd44: rom_data = {2'b00, 6'd0, 16'h0047, 8'h67};    //物理DAC转换器选择主通道：   DAC2：Bit 6=1 (开启), Bits 5:4=2 (选择 mch2)。  DAC3：Bit 2=1 (开启), Bits 1:0=3 (选择 mch3)。
            7'd45: rom_data = {2'b00, 6'd0, 16'h0048, 8'h12};    //DAC0 I路累加选择 mch0_i (0x1)；DAC1 I路累加选择 mch1_i (0x2)。
            7'd46: rom_data = {2'b00, 6'd0, 16'h0049, 8'h48};    //DAC2 I路累加选择 mch2_i (0x4)；DAC3 I路累加选择 mch3_i (0x8)。
            7'd47: rom_data = {2'b00, 6'd0, 16'h004A, 8'h00};    //DAC0 Q路累加选择 mch0_i (0x1)；DAC1 Q路累加选择 mch1_i (0x2)。
            7'd48: rom_data = {2'b00, 6'd0, 16'h004B, 8'h00};    //DAC2 Q路累加选择 mch2_i (0x4)；DAC3 Q路累加选择 mch3_i (0x8)。

            7'd49: rom_data = {2'b00, 6'd0, 16'h0482, 8'hAA};   //物理层参考电流配置
            7'd50: rom_data = {2'b00, 6'd0, 16'h0483, 8'hF3};   //物理层参考电流配置
            7'd51: rom_data = {2'b00, 6'd0, 16'h0484, 8'h09};   //物理层参考电流配置
            7'd52: rom_data = {2'b00, 6'd0, 16'h0486, 8'h00};   //物理层 CDR 阻抗配置
            7'd53: rom_data = {2'b00, 6'd0, 16'h0487, 8'h0C};   //物理层 CDR 增益控制


            7'd54: rom_data = {2'b00, 6'd0, 16'h0582, 8'hAA};   //物理层参考电流配置
            7'd55: rom_data = {2'b00, 6'd0, 16'h0583, 8'hF3};   //物理层参考电流配置
            7'd56: rom_data = {2'b00, 6'd0, 16'h0584, 8'h09};   //物理层参考电流配置
            7'd57: rom_data = {2'b00, 6'd0, 16'h0586, 8'h00};   //物理层 CDR 阻抗配置
            7'd58: rom_data = {2'b00, 6'd0, 16'h0587, 8'h0C};   //物理层 CDR 增益控制



                    //JESD配置相关
                    //JESD0-15的lane映射到VDAC0-7   由于接线的时候是按照顺序的，这里我们的配置可以保持默认
            7'd59: rom_data = {2'b00, 6'd0, 16'h03FD, 8'hFE};
            7'd60: rom_data = {2'b00, 6'd0, 16'h03FE, 8'hDC};
            7'd61: rom_data = {2'b00, 6'd0, 16'h03FF, 8'hBA};
            7'd62: rom_data = {2'b00, 6'd0, 16'h0400, 8'h98};
            7'd63: rom_data = {2'b00, 6'd0, 16'h0401, 8'h76};
            7'd64: rom_data = {2'b00, 6'd0, 16'h0402, 8'h54};
            7'd65: rom_data = {2'b00, 6'd0, 16'h0403, 8'h32};
            7'd66: rom_data = {2'b00, 6'd0, 16'h0404, 8'h10};


            7'd67: rom_data = {2'b00, 6'd0, 16'h0600, 8'h21};//JSED204B快速配置模式，振芯这里配置的是8-4-1-1；具体有哪些模式参考表5，我们用的是16-8-1-1  就是d33 == h21
            7'd68: rom_data = {2'b00, 6'd0, 16'h0625, 8'h0F};//控制是否加扰和链路 lane 数量，0000 表示 1lane    //不加扰
            7'd69: rom_data = {2'b00, 6'd0, 16'h0625, 8'h0F};//seq_idx按顺序，重复写入一次  
            7'd70: rom_data = {2'b00, 6'd0, 16'h0627, 8'h1F};

            7'd71: rom_data = {2'b00, 6'd0, 16'h0420, 8'h00};//保持一致
            7'd72: rom_data = {2'b00, 6'd0, 16'h0430, 8'h00};
            7'd73: rom_data = {2'b00, 6'd0, 16'h0431, 8'h60};

            //主通路 NCO 频率字
            7'd74: rom_data = {2'b00, 6'd0, 16'h0213, 8'h1E};
            7'd75: rom_data = {2'b00, 6'd0, 16'h0214, 8'hB8};
            7'd76: rom_data = {2'b00, 6'd0, 16'h0215, 8'h51};
            7'd77: rom_data = {2'b00, 6'd0, 16'h0216, 8'hEB};
            7'd78: rom_data = {2'b00, 6'd0, 16'h0217, 8'h85};
            7'd79: rom_data = {2'b00, 6'd0, 16'h0218, 8'h1E};
            7'd80: rom_data = {2'b00, 6'd0, 16'h020B, 8'h00};
            7'd81: rom_data = {2'b00, 6'd0, 16'h020B, 8'h01};


            //打开全部通道对应的输出使能开关
            7'd82: rom_data = {2'b00, 6'd0, 16'h0440, 8'h00};
            7'd83: rom_data = {2'b00, 6'd0, 16'h0441, 8'h00};
            7'd84: rom_data = {2'b00, 6'd0, 16'h0540, 8'h00};
            7'd85: rom_data = {2'b00, 6'd0, 16'h0541, 8'h00};
            7'd86: rom_data = {2'b01, 30'd2000_0000}; // delay=0.2s

            //高电平开启相应 link 的 lane 使能，振芯只用了8条lane，只开了低8位，我们用的是16-8-1-1，需要405、406全部设置为FF
            7'd87: rom_data = {2'b00, 6'd0, 16'h0405, 8'hFF};
            7'd88: rom_data = {2'b00, 6'd0, 16'h0406, 8'hFF};
            7'd89: rom_data = {2'b00, 6'd0, 16'h0409, 8'h01};//物理层输出使能
            7'd90: rom_data = {2'b01, 30'd1000_0000}; // delay=0.1s

            7'd91: rom_data = {2'b00, 6'd0, 16'h0050, 8'h03};
            7'd92: rom_data = {2'b01, 30'd5000_0000}; // delay=0.5s
            
            7'd93: rom_data = {2'b00, 6'd0, 16'h0209, 8'h50};     //原18
            7'd94: rom_data = {2'b00, 6'd0, 16'h0297, 8'h80};
            7'd95: rom_data = {2'b00, 6'd0, 16'h029F, 8'h04};
            7'd96: rom_data = {2'b00, 6'd0, 16'h029E, 8'h00};
            7'd97: rom_data = {2'b00, 6'd0, 16'h0296, 8'h02};
            7'd98: rom_data = {2'b00, 6'd0, 16'h02B0, 8'h20};
            default: rom_data = {2'b10, 30'd0}; // 序列结束
        endcase
    end

    // --- 主状态机逻辑 ---
    always @(posedge clk or negedge locked) begin
        if (!locked) begin
            state           <= ST_IDLE;
            seq_idx         <= 7'd0;
            delay_timer     <= 24'd0;
            is_initializing <= 1'b0;
            spi_start_reg   <= 1'b0;
            rdata           <= 8'd0;
        end else begin
            case (state)
                ST_IDLE: begin
                    spi_start_reg <= 1'b0;
                    if (init_edge) begin // 开始全序列初始化
                        seq_idx         <= 7'd0;
                        is_initializing <= 1'b1;
                        state           <= ST_INIT_NEXT;
                    end else if (wr_edge) begin // 单次写操作
                        spi_addr_reg    <= addr;
                        spi_din_reg     <= wdata;
                        spi_wr_rd_reg   <= 1'b0;
                        is_initializing <= 1'b0;
                        state           <= ST_SPI_EXEC;
                    end else if (rd_edge) begin // 单次读操作
                        spi_addr_reg    <= addr;
                        spi_wr_rd_reg   <= 1'b1;
                        is_initializing <= 1'b0;
                        state           <= ST_SPI_EXEC;
                    end
                end

                ST_INIT_NEXT: begin
                    if (rom_data[31:30] == 2'b00) begin      // 写寄存器步骤
                        spi_addr_reg  <= rom_data[22:8];
                        spi_din_reg   <= rom_data[7:0];
                        spi_wr_rd_reg <= 1'b0;
                        state         <= ST_SPI_EXEC;
                    end else if (rom_data[31:30] == 2'b01) begin // 延时步骤
                        delay_timer   <= rom_data[23:0];
                        state         <= ST_DELAY;
                    end else begin                           // 序列结束
                        is_initializing <= 1'b0;
                        state           <= ST_IDLE;
                    end
                end

                ST_SPI_EXEC: begin
                    spi_start_reg <= 1'b1; // 给底层模块一个 start 脉冲
                    state         <= ST_SPI_WAIT;
                end

                ST_SPI_WAIT: begin
                    spi_start_reg <= 1'b0;
                    if (spi_done_wire) begin
                        if (spi_wr_rd_reg == 1'b1) rdata <= spi_dout_wire; // 读操作回存数据
                        
                        if (is_initializing) begin
                            seq_idx <= seq_idx + 1'b1;
                            state   <= ST_INIT_NEXT;
                        end else begin
                            state   <= ST_IDLE;
                        end
                    end
                end

                ST_DELAY: begin
                    if (delay_timer == 24'd0) begin
                        seq_idx <= seq_idx + 1'b1;
                        state   <= ST_INIT_NEXT;
                    end else begin
                        delay_timer <= delay_timer - 1'b1;
                    end
                end

                default: state <= ST_IDLE;
            endcase
        end
    end


IOBUF u_gm4177_sdio_iobuf (
    .I(gm4177_sdio_o),   // FPGA 输出到 SDIO
    .O(gm4177_sdio_i),   // 从 SDIO 读取
    .T(gm4177_sdio_t),   // 1=高阻输入，0=驱动输出
    .IO(gm4177_spi_sdio) // 顶层 inout 引脚
);

assign gm4177_spi_sdio_t_debug = gm4177_sdio_t;


endmodule
