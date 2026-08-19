`timescale 1ns / 1ps

module ltc6952_spi #(
    parameter CLK_DIV = 16  // ��Ƶϵ����SCLK������ = ϵͳʱ������ * CLK_DIV
                            // ���磺ϵͳʱ�� 50MHz��CLK_DIV=10����SCLK������Ϊ200ns (SCLKƵ��Ϊ2.5MHz)
)(
    input  wire        clk,        // ϵͳʱ��
    input  wire        rst_n,      // �첽��λ���͵�ƽ��Ч��
    
    // �û����ƽӿ� (�Ѹ���)
    input  wire        wr_req,     // д�������壨�ߵ�ƽ��Ч������1��ϵͳʱ�����ڣ�
    input  wire        rd_req,     // ���������壨�ߵ�ƽ��Ч������1��ϵͳʱ�����ڣ�
    input  wire [6:0]  addr,       // 7λ�Ĵ�����ַ
    input  wire [7:0]  wdata,      // 8λд�����ݣ�д������Ч��
    output reg  [7:0]  rdata,      // 8λ��ȡ���ݣ���������Ч��
    output reg         busy,       // ģ��æ�ź�
    output reg         done,       // ������ɱ�־���ߵ�ƽ��Ч������1��ϵͳʱ�����ڣ�
    
    // SPI �����ӿڣ������� LTC6952��
    output reg         spi_cs_n,   // MASTER-CS#
    output wire        spi_sclk,   // MASTER-SCLK
    output reg         spi_sdi,    // MASTER-SDI
    input  wire        spi_sdo     // LTC6952-SDO
);

    // ״̬����
    localparam IDLE     = 2'b00;
    localparam TRANSMIT = 2'b01;
    localparam DONE     = 2'b10;

    reg [1:0]  state;
    reg [15:0] clk_cnt;            // �������� SCLK �ķ�Ƶ������
    reg [5:0]  step_cnt;           // ������������0 �� 32������ 32 �� SCLK �����ڣ�
    reg        sclk_reg;           // �ڲ� SCLK �Ĵ���

    // �Ĵ���������Ļ���Ĵ���
    reg [6:0]  addr_reg;
    reg        wr_rd_reg;          // �ڲ���д״̬��־��0-д��1-��
    reg [7:0]  wdata_reg;

    // SCLK ������ƣ����� TRANSMIT ״̬����Чʱ���ڼ����� SCLK ��ת
    assign spi_sclk = (state == TRANSMIT && step_cnt >= 6'd1 && step_cnt <= 6'd31) ? sclk_reg : 1'b0;

    // ��״̬����ʱ���߼�
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= IDLE;
            clk_cnt     <= 16'd0;
            step_cnt    <= 6'd0;
            sclk_reg    <= 1'b0;
            spi_cs_n    <= 1'b1;
            spi_sdi     <= 1'b0;
            rdata       <= 8'd0;
            busy        <= 1'b0;
            done        <= 1'b0;
            addr_reg    <= 7'd0;
            wr_rd_reg   <= 1'b0;
            wdata_reg   <= 8'd0;
        end else begin
            case (state)
                IDLE: begin
                    done <= 1'b0;
                    if (wr_req) begin
                        // ������Ӧд����
                        busy      <= 1'b1;
                        spi_cs_n  <= 1'b0;   // ����Ƭѡ
                        addr_reg  <= addr;
                        wr_rd_reg <= 1'b0;   // 0 = д���� (Write)
                        wdata_reg <= wdata;
                        state     <= TRANSMIT;
                        clk_cnt   <= 16'd0;
                        step_cnt  <= 6'd0;
                        sclk_reg  <= 1'b0;
                    end else if (rd_req) begin
                        // ��Ӧ������
                        busy      <= 1'b1;
                        spi_cs_n  <= 1'b0;   // ����Ƭѡ
                        addr_reg  <= addr;
                        wr_rd_reg <= 1'b1;   // 1 = ������ (Read)
                        wdata_reg <= 8'd0;
                        state     <= TRANSMIT;
                        clk_cnt   <= 16'd0;
                        step_cnt  <= 6'd0;
                        sclk_reg  <= 1'b0;
                    end else begin
                        busy     <= 1'b0;
                        spi_cs_n <= 1'b1;
                    end
                end

                TRANSMIT: begin
                    if (clk_cnt >= (CLK_DIV - 1)) begin
                        clk_cnt  <= 16'd0;
                        step_cnt <= step_cnt + 6'd1;
                        
                        // �ڱ߽紦��ת SCLK �Ĵ���
                        if (step_cnt < 6'd32) begin
                            sclk_reg <= ~sclk_reg;
                        end

                        // ״̬���������������16������ʱ������ + ����/����ʱ�䣩
                        if (step_cnt == 6'd32) begin
                            state <= DONE;
                        end
                    end else begin
                        clk_cnt <= clk_cnt + 16'd1;
                    end

                    // ==========================================
                    // SDI ��������߼� (�� SCLK �½��ظı�����)
                    // ==========================================
                    if (clk_cnt == 16'd0) begin
                        // ż������step_cnt = 0, 2, 4...����Ӧ SCLK �ĵ͵�ƽ�ڼ䣬�ڴ��ڼ���� SDI
                        if (step_cnt[0] == 1'b0) begin
                            if (step_cnt <= 6'd12) begin
                                // ���� 0, 2, 4, 6, 8, 10, 12 �ֱ��� A6 �� A0
                                spi_sdi <= addr_reg[6 - (step_cnt >> 1)];
                            end else if (step_cnt == 6'd14) begin
                                // ���� 14 ���Ͷ�/дָʾλ (0 = Write, 1 = Read)
                                spi_sdi <= wr_rd_reg;
                            end else if (step_cnt >= 6'd16 && step_cnt <= 6'd30) begin
                                // ���� 16, 18 ... 30 ��Ӧ�� 8 ��ʱ������
                                if (wr_rd_reg == 1'b0) begin
                                    // д����������д������ D7 �� D0
                                    spi_sdi <= wdata_reg[15 - (step_cnt >> 1)];
                                end else begin
                                    // ��������SDI ����Ϊ 0
                                    spi_sdi <= 1'b0;
                                end
                            end
                        end
                    end

                    // ==========================================
                    // SDO ���ݲ����߼� (�� SCLK �����ز�������)
                    // ==========================================
                    // ��������step_cnt = 17, 19 ... 31����Ӧ�� 9~16 ��ʱ�ӵ�������
                    if (clk_cnt == 16'd0 && step_cnt[0] == 1'b1 && step_cnt >= 6'd17) begin
                        if (wr_rd_reg == 1'b1) begin
                            // ������������ SDO �����߲����� rdata �Ĵ���
                            rdata[15 - (step_cnt >> 1)] <= spi_sdo;
                        end
                    end
                end

                DONE: begin
                    spi_cs_n <= 1'b1;   // ����Ƭѡ��������
                    spi_sdi  <= 1'b0;
                    done     <= 1'b1;   // ���һ�����ڵĴ����������
                    busy     <= 1'b0;
                    state    <= IDLE;
                end



                

                default: state <= IDLE;
            endcase
        end
    end

endmodule