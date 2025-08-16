// 模块功能: 异步串口控制器
// 负责处理CPU与物理UART之间的通信，使用异步FIFO处理跨时钟域问题
module async_controller (
    // --- 时钟与复位 ---
    input         clk_cpu,
    input         clk_uart,
    input         reset,

    // --- 来自 MemoryIO 的CPU请求 ---
    input         cpu_uart_wr,      // CPU 写 UART 数据寄存器
    input         cpu_uart_rd,      // CPU 读 UART 数据寄存器
    input         cpu_status_rd,    // CPU 读 UART 状态寄存器
    input  [7:0]  cpu_wdata,        // CPU 写入的数据

    // --- 送回 MemoryIO 的数据和状态 ---
    output [31:0] cpu_rdata,        // 返回给CPU的数据 (状态或接收字节)
    output        cpu_stall,        // 暂停CPU的请求

    // --- UART物理层接口 ---
    output        txd,              // 直连串口发送端
    input         rxd               // 直连串口接收端
);

    // --- UART物理层信号 ---
    wire          uart_busy;
    wire          ext_uart_ready;
    wire [7:0]    ext_uart_rx;
    wire [7:0]    ext_uart_tx;
    wire          ext_uart_start;
    wire          ext_uart_clear;

    // --- FIFO信号定义 ---
    // TX FIFO (CPU -> UART)
    wire tx_fifo_full;
    wire tx_fifo_empty;
    wire [7:0] tx_fifo_dout;
    wire [5:0] tx_wr_data_count, tx_rd_data_count;
    wire tx_wr_rst_busy, tx_rd_rst_busy;

    // RX FIFO (UART -> CPU)
    wire rx_fifo_full;
    wire rx_fifo_empty;
    wire [7:0] rx_fifo_dout;
    wire [5:0] rx_wr_data_count, rx_rd_data_count;
    wire rx_wr_rst_busy, rx_rd_rst_busy;
    reg rx_fifo_rd_en;
    reg [7:0] rx_data;
    reg rx_data_ready;
    
    reg [1:0] rx_state;  // 状态机
     // 状态定义
    localparam RX_IDLE = 2'b00;    // 空闲状态
    localparam RX_READ = 2'b01;    // 发起读请求
    localparam RX_WAIT = 2'b10;    // 等待数据
    localparam RX_SEND = 2'b11;    // 发送数据
    // TX FIFO控制寄存器
    reg tx_fifo_rd_en_reg;
    reg [7:0] tx_data_reg;
    reg tx_data_valid_reg;
    reg [1:0] tx_state;  // 状态机

    reg [7:0]  ext_uart_tx_reg; // 串口缓冲区
    reg ext_uart_start_reg;         // 串口缓冲区是否有数据

    // 状态定义
    localparam TX_IDLE = 2'b00;    // 空闲状态
    localparam TX_READ = 2'b01;    // 发起读请求
    localparam TX_WAIT = 2'b10;    // 等待数据
    localparam TX_SEND = 2'b11;    // 发送数据

    // --- 实例化串口接收器 ---
    async_receiver #(.ClkFrequency(50000000),.Baud(9600)) ext_uart_r(
        .clk(clk_uart),                     // 外部时钟信号
        .RxD(rxd),                          // 外部串行信号输入
        .RxD_data_ready(ext_uart_ready),    // 数据接收到标志
        .RxD_clear(ext_uart_clear),         // 清除接收标志
        .RxD_data(ext_uart_rx)              // 接收到的一字节数据
    );

    assign ext_uart_clear = ext_uart_ready; // 收到数据的同时，清除标志

    // --- 实例化串口发送器 ---
    async_transmitter #(.ClkFrequency(50000000),.Baud(9600)) ext_uart_t(
        .clk(clk_uart),                     // 外部时钟信号
        .TxD(txd),                          // 串行信号输出
        .TxD_busy(uart_busy),               // 发送器忙状态指示
        .TxD_start(ext_uart_start),         // 开始发送信号
        .TxD_data(ext_uart_tx)              // 待发送的数据
    );

    // --- 实例化TX FIFO (CPU写入，UART读取) ---
    fifo_uart tx_fifo (
        // FIFO_WRITE端口 (CPU时钟域)
        .wr_clk(clk_cpu),
        .wr_rst_busy(tx_wr_rst_busy),
        .wr_en(cpu_uart_wr && !tx_fifo_full),
        .din(cpu_wdata),
        .full(tx_fifo_full),
        .wr_data_count(tx_wr_data_count),
        
        // FIFO_READ端口 (UART时钟域)
        .rd_clk(clk_uart),
        .rd_rst_busy(tx_rd_rst_busy),
        .rd_en(tx_fifo_rd_en_reg),  // 使用寄存器控制读使能
        .dout(tx_fifo_dout),
        .empty(tx_fifo_empty),
        .rd_data_count(tx_rd_data_count),
        
        // 复位
        .rst(reset)
    );

    // --- 实例化RX FIFO (UART写入，CPU读取) ---
    fifo_uart rx_fifo (
        // FIFO_WRITE端口 (UART时钟域)
        .wr_clk(clk_uart),
        .wr_rst_busy(rx_wr_rst_busy),
        .wr_en(ext_uart_ready && !rx_fifo_full),
        .din(ext_uart_rx),
        .full(rx_fifo_full),
        .wr_data_count(rx_wr_data_count),
        
        // FIFO_READ端口 (CPU时钟域)
        .rd_clk(clk_cpu),
        .rd_rst_busy(rx_rd_rst_busy),
        .rd_en(rx_fifo_rd_en),
        .dout(rx_fifo_dout),
        .empty(rx_fifo_empty),
        .rd_data_count(rx_rd_data_count),
        
        // 复位
        .rst(reset)
    );

    // --- UART发送控制逻辑 (UART时钟域) ---
    always @(posedge clk_uart or posedge reset) begin
        if (reset) begin
            ext_uart_tx_reg <= 8'h00;
            ext_uart_start_reg <= 1'b0;
            tx_fifo_rd_en_reg <= 1'b0;
            tx_data_reg <= 8'h00;
            tx_data_valid_reg <= 1'b0;
            tx_state <= TX_IDLE;
        end else begin
            // 默认情况下不启动发送
            ext_uart_start_reg <= 1'b0;
            tx_fifo_rd_en_reg <= 1'b0;
            
            case (tx_state)
                TX_IDLE: begin
                    // 空闲状态：检查是否需要发送
                    if (!uart_busy && !tx_fifo_empty) begin
                        tx_state <= TX_READ;
                        tx_fifo_rd_en_reg <= 1'b1;
                    end
                end
                
                TX_READ: begin
                    tx_fifo_rd_en_reg <= 1'b0;
                    tx_state <= TX_WAIT;
                end
                
                TX_WAIT: begin
                    // 等待2个周期让数据出现在dout
                    tx_data_reg <= tx_fifo_dout;
                    tx_state <= TX_SEND;
                end
                
                TX_SEND: begin
                    // 发送数据
                    if (!uart_busy) begin
                        ext_uart_tx_reg <= tx_data_reg;
                        ext_uart_start_reg <= 1'b1;
                        tx_state <= TX_IDLE;
                    end
                end
            endcase
        end
    end
    assign ext_uart_tx = ext_uart_tx_reg; // 将寄存器值输出到发送器
    assign ext_uart_start = ext_uart_start_reg; // 将寄存器值输出到发送器
    //UART接收控制逻辑(cpu时钟域)
    always @(posedge clk_cpu or posedge reset) begin
        if (reset) begin
            rx_data <= 8'h00;
            rx_state <= RX_IDLE;
            rx_data_ready <= 1'b0;
            rx_fifo_rd_en <= 1'b0;
        end else begin
            // 默认情况下不读取数据
            rx_fifo_rd_en <= 1'b0;
            // 状态机处理接收数据
            case (rx_state)
                RX_IDLE: begin
                    // 当FIFO不为空且没有准备好数据时，发起读请求
                    if (!rx_fifo_empty && !rx_data_ready) begin
                        rx_fifo_rd_en <= 1'b1;
                        rx_state <= RX_READ;
                    end
                end

                RX_READ: begin
                    rx_fifo_rd_en <= 1'b0;
                    rx_state <= RX_WAIT;
                end

                RX_WAIT: begin
                    // 等待2个周期让数据出现在dout
                    rx_data <= rx_fifo_dout;
                    rx_data_ready <= 1'b1;
                    rx_state <= RX_IDLE; // 回到空闲状态
                end
            endcase
            // 当CPU读取数据时，清除ready标志
            if (cpu_uart_rd && rx_data_ready) begin
                rx_data_ready <= 1'b0;
            end
        end
    end

    // --- CPU暂停逻辑 (CPU时钟域) ---
    // 当CPU试图写满的FIFO或读空的FIFO时，暂停CPU
    assign cpu_stall = (cpu_uart_wr && tx_fifo_full) ||
                       (cpu_uart_rd && !rx_data_ready);

    // --- 状态信号定义 ---
    wire uart_tx_idle = ~uart_busy;

    // --- 数据输出到CPU (CPU时钟域) ---
    assign cpu_rdata = (cpu_status_rd) ? {30'h0, rx_data_ready, uart_tx_idle} :
                       (cpu_uart_rd)   ? {24'h0, rx_data} :
                       32'bz;

endmodule


