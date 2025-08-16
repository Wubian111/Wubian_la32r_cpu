`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer:
//
// Create Date: 2025/03/06 16:43:15
// Design Name:
// Module Name: regfile
// Project Name:
// Target Devices:
// Tool Versions:
// Description:
//   支持双发射流水线的寄存器堆
//   - 四个读端口（每条指令读取两个操作数）
//   - 两个写端口（每条指令写回一个结果）
//   (已移除 regfilebottom 子模块，功能直接实现)
//   修改：写操作对同周期的异步读立即可见 (内部转发)
//
// Dependencies:
//
// Revision:
// Revision 0.03 - Implemented read-after-write forwarding for same cycle
// Revision 0.02 - Removed regfilebottom, direct implementation
// Revision 0.01 - File Created
// Additional Comments:
//
//////////////////////////////////////////////////////////////////////////////////

module regfile(
    input clk,
    input resetn,
    input wen1,              // 第一条指令写使能信号
    input wen2,              // 第二条指令写使能信号
    input [4:0] raddr1,      // 第一条指令读地址1
    input [4:0] raddr2,      // 第一条指令读地址2
    input [4:0] raddr3,      // 第二条指令读地址1
    input [4:0] raddr4,      // 第二条指令读地址2
    input [4:0] waddr1,      // 第一条指令写地址
    input [4:0] waddr2,      // 第二条指令写地址
    input [31:0] wdata1,     // 第一条指令写数据
    input [31:0] wdata2,     // 第二条指令写数据
    output [31:0] rdata1,    // 第一条指令读数据1
    output [31:0] rdata2,    // 第一条指令读数据2
    output [31:0] rdata3,    // 第二条指令读数据1
    output [31:0] rdata4,    // 第二条指令读数据2
    // 新增调试接口
    input [4:0] debug_reg_addr, // 要观察的寄存器地址
    output [31:0] debug_reg_value // 观察到的寄存器值
);

    // 寄存器堆：32个寄存器，每个32位宽
    reg [31:0] rf[31:0];

    // 声明变量在模块级别
    integer i;
    
    // 写逻辑：同步写操作
    // 支持两个并发写。如果waddr1 == waddr2，则wdata2优先。
    // 寄存器0 (rf[0]) 不可写，始终为0。
    always @(posedge clk) begin
        if(resetn)begin
            for (i = 0; i < 32; i = i + 1) begin
                rf[i] <= 32'b0;
            end
        end
        else begin
            if (wen1 && waddr1 != 5'b0) begin
                rf[waddr1] <= wdata1;
            end
            if (wen2 && waddr2 != 5'b0) begin
                rf[waddr2] <= wdata2; // 如果 waddr1 == waddr2，此赋值将覆盖上面的赋值
            end
        end
    end

    // 读逻辑：异步读操作，带内部转发
    // 如果读地址与当前周期的写地址匹配，则转发写数据。
    // 寄存器0 (rf[0]) 始终读为0。
    // 写端口2 (wdata2) 的转发优先于写端口1 (wdata1)，与写逻辑一致。

    assign rdata1 = (raddr1 == 5'b0) ? 32'b0 :                                  // 读零号寄存器
                    (wen2 && waddr2 != 5'b0 && waddr2 == raddr1) ? wdata2 :     // 从写端口2转发
                    (wen1 && waddr1 != 5'b0 && waddr1 == raddr1) ? wdata1 :     // 从写端口1转发
                    rf[raddr1];                                                // 从物理寄存器读取

    assign rdata2 = (raddr2 == 5'b0) ? 32'b0 :                                  // 读零号寄存器
                    (wen2 && waddr2 != 5'b0 && waddr2 == raddr2) ? wdata2 :     // 从写端口2转发
                    (wen1 && waddr1 != 5'b0 && waddr1 == raddr2) ? wdata1 :     // 从写端口1转发
                    rf[raddr2];                                                // 从物理寄存器读取

    assign rdata3 = (raddr3 == 5'b0) ? 32'b0 :                                  // 读零号寄存器
                    (wen2 && waddr2 != 5'b0 && waddr2 == raddr3) ? wdata2 :     // 从写端口2转发
                    (wen1 && waddr1 != 5'b0 && waddr1 == raddr3) ? wdata1 :     // 从写端口1转发
                    rf[raddr3];                                                // 从物理寄存器读取

    assign rdata4 = (raddr4 == 5'b0) ? 32'b0 :                                  // 读零号寄存器
                    (wen2 && waddr2 != 5'b0 && waddr2 == raddr4) ? wdata2 :     // 从写端口2转发
                    (wen1 && waddr1 != 5'b0 && waddr1 == raddr4) ? wdata1 :     // 从写端口1转发
                    rf[raddr4];                                                // 从物理寄存器读取

    // 调试端口读逻辑 (与rdata类似，包含转发)
    assign debug_reg_value = (debug_reg_addr == 5'b0) ? 32'b0 :                                  // 读零号寄存器
                             (wen2 && waddr2 != 5'b0 && waddr2 == debug_reg_addr) ? wdata2 :     // 从写端口2转发
                             (wen1 && waddr1 != 5'b0 && waddr1 == debug_reg_addr) ? wdata1 :     // 从写端口1转发
                             rf[debug_reg_addr];                                                // 从物理寄存器读取

    // 可选: 用于仿真的寄存器初始化 (通常不可综合为RAM初始化，或由综合工具处理)
    // integer i;
    // initial begin
    //     rf[0] = 32'b0; // 确保 R0 初始化为0
    //     for (i = 1; i < 32; i = i + 1) begin
    //         rf[i] = 32'h0; // 或者其他默认值
    //     end
    // end

endmodule
