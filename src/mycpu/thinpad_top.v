`default_nettype none

module thinpad_top(
    input wire clk_50M,           //50MHz 时钟输入
    input wire clk_11M0592,       //11.0592MHz 时钟输入（备用，可不用）

    input wire clock_btn,         //BTN5手动时钟按钮开关，带消抖电路，按下时为1
    input wire reset_btn,         //BTN6手动复位按钮开关，带消抖电路，按下时为1

    input  wire[3:0]  touch_btn,  //BTN1~BTN4，轻触开关，按下时为1
    input  wire[31:0] dip_sw,     //32位拨码开关，拨到“ON”时为1
    output wire[15:0] leds,       //16位LED，输出时1点亮
    output wire[7:0]  dpy0,       //数码管低位信号，包括小数点，输出1点亮
    output wire[7:0]  dpy1,       //数码管高位信号，包括小数点，输出1点亮
 
    // output wire [31:0]debug1,
    // output wire [31:0]debug2,
    // output wire [31:0]debug3,
    // output wire [31:0]debug4,
    // // 新增的调试接口
    // output wire [31:0]debug5,
    // output wire [31:0]debug6,
    // output wire [31:0]debug7,
    // output wire [31:0]debug8,

    // output wire [31:0]debug9,
    // output wire [31:0]debug10,
    // output wire [31:0]debug11,
    // output wire [31:0]debug12,
    // output wire [31:0]debug13,
    // output wire [31:0]debug14,

    //BaseRAM信号
    inout wire[31:0] base_ram_data,  //BaseRAM数据，低8位与CPLD串口控制器共用
    output wire[19:0] base_ram_addr, //BaseRAM地址
    output wire[3:0] base_ram_be_n,  //BaseRAM字节使能，低有效。如果不使用字节使能，请保持为0
    output wire base_ram_ce_n,       //BaseRAM片选，低有效
    output wire base_ram_oe_n,       //BaseRAM读使能，低有效
    output wire base_ram_we_n,       //BaseRAM写使能，低有效

    //ExtRAM信号
    inout wire[31:0] ext_ram_data,  //ExtRAM数据
    output wire[19:0] ext_ram_addr, //ExtRAM地址
    output wire[3:0] ext_ram_be_n,  //ExtRAM字节使能，低有效。如果不使用字节使能，请保持为0
    output wire ext_ram_ce_n,       //ExtRAM片选，低有效
    output wire ext_ram_oe_n,       //ExtRAM读使能，低有效
    output wire ext_ram_we_n,       //ExtRAM写使能，低有效

    //直连串口信号
    output wire txd,  //直连串口发送端
    input  wire rxd,  //直连串口接收端

    //Flash存储器信号，参考 JS28F640 芯片手册
    output wire [22:0]flash_a,      //Flash地址，a0仅在8bit模式有效，16bit模式无意义
    inout  wire [15:0]flash_d,      //Flash数据
    output wire flash_rp_n,         //Flash复位信号，低有效
    output wire flash_vpen,         //Flash写保护信号，低电平时不能擦除、烧写
    output wire flash_ce_n,         //Flash片选信号，低有效
    output wire flash_oe_n,         //Flash读使能信号，低有效
    output wire flash_we_n,         //Flash写使能信号，低有效
    output wire flash_byte_n       //Flash 8bit模式选择，低有效。在使用flash的16位模式时请置为1

    // //图像输出信号
    // output wire[2:0] video_red,    //红色像素（3位）
    // output wire[2:0] video_green,  //绿色像素（3位）
    // output wire[1:0] video_blue,   //蓝色像素（2位）
    // output wire video_hsync,       //行同步（水平同步）信号
    // output wire video_vsync,       //场同步（垂直同步）信号
    // output wire video_clk,         //像素时钟输出
    // output wire video_de           //行数据有效信号，用于区分消隐区
);
    
// --- CPU 实例化开始 ---
wire [127:0] inst_data;
wire [31:0] inst_addr;
wire inst_ready;
wire data_rd_en;
wire data_wr_en;
wire [31:0] data_addr;
wire [31:0] data_data_in;
wire [31:0] data_data_out;
wire mem_be_n;
wire fetch_stall; // 从MemoryIO引出的重定向标志
wire IOstall;
wire request_flush; // 从CPU引出的请求刷新指令缓存的信号
wire request_frozen;

// --- IO控制器连接线 ---
wire io_wr;
wire io_rd;
wire io_status_rd;
wire [7:0] io_wdata;
wire [31:0] io_rdata;
wire io_stall;



/* =========== Demo code begin =========== */
reg resetn;
// PLL分频示例
wire locked, clk_10M, clk_20M;
pll_example clock_gen
 (
  // Clock in ports
  .clk_in1(clk_50M),  // 外部时钟输入
  // Clock out ports
  .clk_out1(clk_10M), // 时钟输出1，频率在IP配置界面里设置
  .clk_out2(clk_20M), // 时钟输出2，频率在IP配置界面里设置
  // Status and control signals
  .reset(reset_btn), // PLL复位输入
  .locked(locked)    // PLL锁定指示输出，"1"表示时钟稳定
                     // 后级电路复位信号应当由它生成（见下文）
 );

reg reset_of_clk10M;
// 异步复位，同步释放，将locked信号作为后级电路的复位reset_of_clk10M
always@(posedge clk_10M or negedge locked) begin
    if(~locked) reset_of_clk10M <= 1'b1;
    else        reset_of_clk10M <= 1'b0;
end

always@(posedge clk_10M or posedge reset_of_clk10M) begin
    if(reset_of_clk10M)begin
        // Your Code
        resetn <= 1'b1;
    end
    else begin
        resetn <= 1'b0;
        // Your Code
    end
end



/*
// 不使用内存、串口时，禁用其使能信号
assign base_ram_ce_n = 1'b1;
assign base_ram_oe_n = 1'b1;
assign base_ram_we_n = 1'b1;

assign ext_ram_ce_n = 1'b1;
assign ext_ram_oe_n = 1'b1;
assign ext_ram_we_n = 1'b1;
*/

// 数码管连接关系示意图，dpy1同理
// p=dpy0[0] // ---a---
// c=dpy0[1] // |     |
// d=dpy0[2] // f     b
// e=dpy0[3] // |     |
// b=dpy0[4] // ---g---
// a=dpy0[5] // |     |
// f=dpy0[6] // e     c
// g=dpy0[7] // |     |
//           // ---d---  p

// 7段数码管译码器演示，将number以16进制显示在数码管上。
wire[7:0] number;
SEG7_LUT segL(.oSEG1(dpy0), .iDIG(number[3:0])); //dpy0为低位数码管
SEG7_LUT segH(.oSEG1(dpy1), .iDIG(number[7:4])); //dpy1为高位数码管

reg[15:0] led_bits;
assign leds = led_bits;

always@(posedge clock_btn or posedge reset_btn) begin
    if(reset_btn)begin //复位按下，设置LED为初始值
        led_bits <= 16'h1;
    end
    else begin //每次按下时钟按钮，LED灯循环左移
        led_bits <= {led_bits[14:0],led_bits[15]};
    end
end

//直连串口信号由async_controller内部处理
//wire [7:0] ext_uart_rx;
//wire  [7:0] ext_uart_tx;
//wire ext_uart_ready, ext_uart_clear, ext_uart_busy;
//wire ext_uart_start;





// 串口接收器和发送器已移至async_controller内部实例化



/*
// --- 串口缓冲管理逻辑 ---
// 逻辑1: 数据入队 (写入缓冲区)，带异步复位
// 只有当缓冲区为空时，才允许写入新数据。CPU写入的优先级更高。
always @(posedge clk_50M or posedge reset_of_clk10M) begin
    if (reset_of_clk10M) begin
        ext_uart_buffer <= 8'h00;
        ext_uart_avai   <= 1'b0;
    end else begin
        if (!ext_uart_avai) begin 
            if (cpu_uart_wr) begin 
                ext_uart_buffer <= serial_data;
                buffer_w_r <= 1'b1;
                ext_uart_avai   <= 1'b1;          
                $display("Time %0t: CPU writes to UART: 0x%02x", $time, serial_data);
            end else if (ext_uart_ready) begin 
                ext_uart_buffer <= ext_uart_rx;
                buffer_w_r <= 1'b0;
                ext_uart_avai   <= 1'b1;
            end
        end
    end
end

// 逻辑2: 数据出队 (从缓冲区读取并发送)，带异步复位
// 当发送器空闲且缓冲区有数据时，启动发送。
always @(posedge clk_50M or posedge reset_of_clk10M) begin
    if (reset_of_clk10M) begin
        ext_uart_tx    <= 8'h00;
        ext_uart_start <= 1'b0;
    end else begin
        if (!ext_uart_busy && ext_uart_avai && buffer_w_r) begin
            ext_uart_tx    <= ext_uart_buffer; // 从缓冲区加载数据到发送寄存器
            ext_uart_start <= 1'b1; 
            ext_uart_avai <= 1'b0;
            ext_uart_buffer <= 8'h00;      // 启动发送
        end else if(cpu_uart_rd&&ext_uart_avai && !buffer_w_r) begin
            ext_uart_start <= 1'b0;
            ext_uart_avai <= 1'b0;
            ext_uart_buffer <= 8'h00;
        end else ext_uart_start <= 1'b0;
    end
end
*/

// 串口发送器已移至async_controller内部实例化

//图像输出演示，分辨率800x600@75Hz，像素时钟为50MHz
// wire [11:0] hdata;
// assign video_red = hdata < 266 ? 3'b111 : 0; //红色竖条
// assign video_green = hdata < 532 && hdata >= 266 ? 3'b111 : 0; //绿色竖条
// assign video_blue = hdata >= 532 ? 2'b11 : 0; //蓝色竖条
// assign video_clk = clk_50M;
// vga #(12, 800, 856, 976, 1040, 600, 637, 643, 666, 1, 1) vga800x600at75 (
//     .clk(clk_50M),
//     .hdata(hdata), //横坐标
//     .vdata(),      //纵坐标
//     .hsync(video_hsync),
//     .vsync(video_vsync),
//     .data_enable(video_de)
// );
/* =========== Demo code end =========== */

// 实例化您的 CPU 模块 mycpu_top
mycpu_top u_mycpu (
  .clk(clk_10M),
  .resetn(resetn),
  .fetch_stall(fetch_stall),
  .IOstall(IOstall),
  .inst_ready(inst_ready),
  .request_frozen(request_frozen),
  .request_flush(request_flush),
  // output wire [31:0]debug1,
    // output wire [31:0]debug2,
    // output wire [31:0]debug3,
    // output wire [31:0]debug4,
    // output wire [31:0]debug5,
    // output wire [31:0]debug6,
    // output wire [31:0]debug7,
    // output wire [31:0]debug8,

    .inst_addr(inst_addr),
    .inst_data(inst_data),
    // 数据存储器接口 - 统一数据端口
    .data_rd_en(data_rd_en),
    .data_wr_en(data_wr_en),
    .mem_be_n(mem_be_n),
    .data_addr(data_addr),
    .data_data_in(data_data_in),
    .data_data_out(data_data_out)
);


MemoryIO u_MemoryIO(
    // 时钟与复位
    .clk_cpu(clk_10M),
    .clk_uart(clk_50M),
    .reset(resetn),

    // CPU侧接口
    .inst_addr_o(inst_addr),
    .data_addr_o(data_addr),
    .cpu_data_rd_en(data_rd_en),
    .cpu_data_wr_en(data_wr_en),
    .cpu_mem_be_n(mem_be_n),
    .cpu_data_in(data_data_out),
    .request_flush(request_flush),
    .request_frozen(request_frozen),
    // 物理RAM侧接口
    .base_ram_addr(base_ram_addr),
    .base_ram_ce_n(base_ram_ce_n),
    .base_ram_be_n(base_ram_be_n),
    .base_ram_oe_n(base_ram_oe_n),
    .base_ram_we_n(base_ram_we_n),
    .ext_ram_addr(ext_ram_addr),
    .ext_ram_ce_n(ext_ram_ce_n),
    .ext_ram_be_n(ext_ram_be_n),
    .ext_ram_oe_n(ext_ram_oe_n),
    .ext_ram_we_n(ext_ram_we_n),

    // IO控制器接口
    .txd(txd),
    .rxd(rxd),

    // 数据总线
    .base_ram_data(base_ram_data),
    .ext_ram_data(ext_ram_data),
    .cpu_data_out(data_data_in),
    .cpu_inst_data(inst_data),

    // 控制信号
    .fetch_stall(fetch_stall),
    .inst_cache_ready(inst_ready),
    .cpu_stall(IOstall)
);



// --- CPU 实例化结束 ---
// assign debug9=ext_uart_start;
// assign debug10=ext_uart_busy;
// assign debug11=cpu_data;
// assign debug12=serial_data;
// assign debug13=ext_uart_buffer;
// assign debug14=ext_uart_avai;
endmodule
