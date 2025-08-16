////////////////////////////////////////////////////////
// RS-232 RX and TX module
// RS-232 接收和发送模块
// (c) fpga4fun.com & KNJN LLC - 2003 to 2016

// The RS-232 settings are fixed
// RS-232 设置是固定的
// TX: 8-bit data, 2 stop, no-parity
// 发送: 8位数据, 2个停止位, 无校验
// RX: 8-bit data, 1 stop, no-parity (the receiver can accept more stop bits of course)
// 接收: 8位数据, 1个停止位, 无校验 (接收器当然可以接受更多的停止位)

//`define SIMULATION   // in this mode, TX outputs one bit per clock cycle
                       // and RX receives one bit per clock cycle (for fast simulations)
                       //`define SIMULATION   // 在此模式下，TX 每个时钟周期输出一位
                       // 并且 RX 每个时钟周期接收一位 (用于快速仿真)

////////////////////////////////////////////////////////

module async_transmitter(
	input wire clk,
	input wire TxD_start,
	input wire [7:0] TxD_data,
	output wire TxD,
	output wire TxD_busy
);

// Assert TxD_start for (at least) one clock cycle to start transmission of TxD_data
// 将 TxD_start 置为高电平（至少）一个时钟周期以开始传输 TxD_data
// TxD_data is latched so that it doesn't have to stay valid while it is being sent
// TxD_data 被锁存，因此在发送过程中不必保持有效

parameter ClkFrequency = 25000000;	// 25MHz
parameter Baud = 115200;

// generate
// 	if(ClkFrequency<Baud*8 && (ClkFrequency % Baud!=0)) ASSERTION_ERROR PARAMETER_OUT_OF_RANGE("Frequency incompatible with requested Baud rate");
// endgenerate

////////////////////////////////
`ifdef SIMULATION
wire BitTick = 1'b1;  // output one bit per clock cycle // 每个时钟周期输出一位
`else
wire BitTick;
BaudTickGen #(ClkFrequency, Baud) tickgen(.clk(clk), .enable(TxD_busy), .tick(BitTick));
`endif

reg [3:0] TxD_state = 0;
wire TxD_ready = (TxD_state==0);
assign TxD_busy = ~TxD_ready;

reg [7:0] TxD_shift = 0;
always @(posedge clk)
begin
	if(TxD_ready & TxD_start)
		TxD_shift <= TxD_data;
	else
	if(TxD_state[3] & BitTick)
		TxD_shift <= (TxD_shift >> 1);

	case(TxD_state)
		4'b0000: if(TxD_start) TxD_state <= 4'b0100;
		4'b0100: if(BitTick) TxD_state <= 4'b1000;  // start bit // 开始位
		4'b1000: if(BitTick) TxD_state <= 4'b1001;  // bit 0 // 数据位 0
		4'b1001: if(BitTick) TxD_state <= 4'b1010;  // bit 1 // 数据位 1
		4'b1010: if(BitTick) TxD_state <= 4'b1011;  // bit 2 // 数据位 2
		4'b1011: if(BitTick) TxD_state <= 4'b1100;  // bit 3 // 数据位 3
		4'b1100: if(BitTick) TxD_state <= 4'b1101;  // bit 4 // 数据位 4
		4'b1101: if(BitTick) TxD_state <= 4'b1110;  // bit 5 // 数据位 5
		4'b1110: if(BitTick) TxD_state <= 4'b1111;  // bit 6 // 数据位 6
		4'b1111: if(BitTick) TxD_state <= 4'b0010;  // bit 7 // 数据位 7
		4'b0010: if(BitTick) TxD_state <= 4'b0000;  // stop1 // 停止位1
		//4'b0011: if(BitTick) TxD_state <= 4'b0000;  // stop2 // 停止位2
		default: if(BitTick) TxD_state <= 4'b0000;
	endcase
end

assign TxD = (TxD_state<4) | (TxD_state[3] & TxD_shift[0]);  // put together the start, data and stop bits // 将起始位、数据位和停止位组合在一起
endmodule


////////////////////////////////////////////////////////
module async_receiver(
	input wire clk,
	input wire RxD,
	output reg RxD_data_ready,
	input wire RxD_clear,
	output reg [7:0] RxD_data  // data received, valid only (for one clock cycle) when RxD_data_ready is asserted
	                           // 接收到的数据，仅当 RxD_data_ready 被断言时（在一个时钟周期内）有效
);

parameter ClkFrequency = 25000000; // 25MHz
parameter Baud = 115200;

parameter Oversampling = 8;  // needs to be a power of 2 // 需要是2的幂
// we oversample the RxD line at a fixed rate to capture each RxD data bit at the "right" time
// 我们以固定速率对 RxD 线进行过采样，以便在“正确”的时间捕获每个 RxD 数据位
// 8 times oversampling by default, use 16 for higher quality reception
// 默认为8倍过采样，使用16倍以获得更高质量的接收

// generate
// 	if(ClkFrequency<Baud*Oversampling) ASSERTION_ERROR PARAMETER_OUT_OF_RANGE("Frequency too low for current Baud rate and oversampling");
// 	if(Oversampling<8 || ((Oversampling & (Oversampling-1))!=0)) ASSERTION_ERROR PARAMETER_OUT_OF_RANGE("Invalid oversampling value");
// endgenerate

////////////////////////////////

// We also detect if a gap occurs in the received stream of characters
// 我们还检测接收到的字符流中是否出现间隙
// That can be useful if multiple characters are sent in burst
// 如果多个字符以突发方式发送，这可能很有用
//  so that multiple characters can be treated as a "packet"
// 这样多个字符就可以被视为一个“数据包”
wire RxD_idle;  // asserted when no data has been received for a while // 当一段时间没有接收到数据时断言
reg RxD_endofpacket; // asserted for one clock cycle when a packet has been detected (i.e. RxD_idle is going high)
                     // 当检测到数据包时（即 RxD_idle 变为高电平），断言一个时钟周期


reg [3:0] RxD_state = 0;

`ifdef SIMULATION
wire RxD_bit = RxD;
wire sampleNow = 1'b1;  // receive one bit per clock cycle // 每个时钟周期接收一位

`else
wire OversamplingTick;
BaudTickGen #(ClkFrequency, Baud, Oversampling) tickgen(.clk(clk), .enable(1'b1), .tick(OversamplingTick));

// synchronize RxD to our clk domain
// 将 RxD 同步到我们的时钟域
reg [1:0] RxD_sync = 2'b11;
always @(posedge clk) if(OversamplingTick) RxD_sync <= {RxD_sync[0], RxD};

// and filter it
// 并对其进行滤波
reg [1:0] Filter_cnt = 2'b11;
reg RxD_bit = 1'b1;

always @(posedge clk)
if(OversamplingTick)
begin
	if(RxD_sync[1]==1'b1 && Filter_cnt!=2'b11) Filter_cnt <= Filter_cnt + 1'd1;
	else 
	if(RxD_sync[1]==1'b0 && Filter_cnt!=2'b00) Filter_cnt <= Filter_cnt - 1'd1;

	if(Filter_cnt==2'b11) RxD_bit <= 1'b1;
	else
	if(Filter_cnt==2'b00) RxD_bit <= 1'b0;
end

// and decide when is the good time to sample the RxD line
// 并决定何时是采样 RxD 线的最佳时机
function integer log2(input integer v); begin log2=0; while(v>>log2) log2=log2+1; end endfunction
localparam l2o = log2(Oversampling);
reg [l2o-2:0] OversamplingCnt = 0;
always @(posedge clk) if(OversamplingTick) OversamplingCnt <= (RxD_state==0) ? 1'd0 : OversamplingCnt + 1'd1;
wire sampleNow = OversamplingTick && (OversamplingCnt==Oversampling/2-1);
`endif

// now we can accumulate the RxD bits in a shift-register
// 现在我们可以在移位寄存器中累积 RxD 位
always @(posedge clk)
case(RxD_state)
	4'b0000: if(~RxD_bit) RxD_state <= `ifdef SIMULATION 4'b1000 `else 4'b0001 `endif;  // start bit found? // 找到起始位?
	4'b0001: if(sampleNow) RxD_state <= 4'b1000;  // sync start bit to sampleNow // 将起始位与 sampleNow 同步
	4'b1000: if(sampleNow) RxD_state <= 4'b1001;  // bit 0 // 数据位 0
	4'b1001: if(sampleNow) RxD_state <= 4'b1010;  // bit 1 // 数据位 1
	4'b1010: if(sampleNow) RxD_state <= 4'b1011;  // bit 2 // 数据位 2
	4'b1011: if(sampleNow) RxD_state <= 4'b1100;  // bit 3 // 数据位 3
	4'b1100: if(sampleNow) RxD_state <= 4'b1101;  // bit 4 // 数据位 4
	4'b1101: if(sampleNow) RxD_state <= 4'b1110;  // bit 5 // 数据位 5
	4'b1110: if(sampleNow) RxD_state <= 4'b1111;  // bit 6 // 数据位 6
	4'b1111: if(sampleNow) RxD_state <= 4'b0010;  // bit 7 // 数据位 7
	4'b0010: if(sampleNow) RxD_state <= 4'b0000;  // stop bit // 停止位
	default: RxD_state <= 4'b0000;
endcase

always @(posedge clk)
if(sampleNow && RxD_state[3]) RxD_data <= {RxD_bit, RxD_data[7:1]};

//reg RxD_data_error = 0;
always @(posedge clk)
begin
	if(RxD_clear||RxD_state==4'b0000)
		RxD_data_ready <= 0;
	else
		RxD_data_ready <= RxD_data_ready | (sampleNow && RxD_state==4'b0010 && RxD_bit);  // make sure a stop bit is received // 确保接收到停止位
	//RxD_data_error <= (sampleNow && RxD_state==4'b0010 && ~RxD_bit);  // error if a stop bit is not received // 如果没有接收到停止位则报错
end

`ifdef SIMULATION
assign RxD_idle = 0;
`else
reg [l2o+1:0] GapCnt = 0;
always @(posedge clk) if (RxD_state!=0) GapCnt<=0; else if(OversamplingTick & ~GapCnt[log2(Oversampling)+1]) GapCnt <= GapCnt + 1'h1;
assign RxD_idle = GapCnt[l2o+1];
always @(posedge clk) RxD_endofpacket <= OversamplingTick & ~GapCnt[l2o+1] & &GapCnt[l2o:0];
`endif

endmodule


////////////////////////////////////////////////////////
// dummy module used to be able to raise an assertion in Verilog
// 用于在 Verilog 中引发断言的虚拟模块
module ASSERTION_ERROR();
endmodule


////////////////////////////////////////////////////////
module BaudTickGen(
	input  wire clk, enable,
	output wire tick  // generate a tick at the specified baud rate * oversampling
	                  // 以指定的波特率 * 过采样率生成一个 tick
);
parameter ClkFrequency = 25000000;
parameter Baud = 115200;
parameter Oversampling = 1;

function integer log2(input integer v); begin log2=0; while(v>>log2) log2=log2+1; end endfunction
localparam AccWidth = log2(ClkFrequency/Baud)+8;  // +/- 2% max timing error over a byte // 在一个字节内最大 +/- 2% 的时序误差
reg [AccWidth:0] Acc = 0;
localparam ShiftLimiter = log2(Baud*Oversampling >> (31-AccWidth));  // this makes sure Inc calculation doesn't overflow // 这确保了 Inc 计算不会溢出
localparam Inc = ((Baud*Oversampling << (AccWidth-ShiftLimiter))+(ClkFrequency>>(ShiftLimiter+1)))/(ClkFrequency>>ShiftLimiter);
always @(posedge clk) if(enable) Acc <= Acc[AccWidth-1:0] + Inc[AccWidth:0]; else Acc <= Inc[AccWidth:0];
assign tick = Acc[AccWidth];
endmodule


////////////////////////////////////////////////////////
