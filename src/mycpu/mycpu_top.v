`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer:
//
// Create Date: 2025/03/26 16:33:49
// Design Name: 顺序双发射流水线CPU
// Module Name: my_cputop
// Project Name:
// Target Devices:
// Tool Versions:
// Description:
//   顺序双发射流水线CPU，具有五阶段：取码译码、发射、执行、访存、写回。
//   每周期可同时处理两条指令，但保持程序顺序语义。
//   采用异步SRAM。
// Dependencies:
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
//
//////////////////////////////////////////////////////////////////////////////////

module mycpu_top(
    input  wire        clk,
    input  wire        resetn,
    input  wire        fetch_stall,
    input  wire        IOstall,
    input  wire        inst_ready,
    output wire        request_frozen,
    output wire        request_flush,
    // output wire [31:0]debug1,
    // output wire [31:0]debug2,
    // output wire [31:0]debug3,
    // output wire [31:0]debug4,
    // output wire [31:0]debug5,
    // output wire [31:0]debug6,
    // output wire [31:0]debug7,
    // output wire [31:0]debug8,
    
    output wire [31:0] inst_addr,
    input  wire [127:0] inst_data,  // 改为双向数据端口
    // 数据存储器接口 - 统一数据端口
    output wire        data_rd_en,  // 读使能，低有效
    output wire        data_wr_en,  // 写使能，低有效
    output wire mem_be_n, // 控制字信号
    output wire [31:0] data_addr,
    output wire [31:0] data_data_out,
    input  wire [31:0] data_data_in
  );
  
// --- 内部复位信号定义 ---
  wire resetn_pipeline;    
  wire resetn_pipeline2;    
  wire resetn_regfile;     
  wire resetn_fifo;        
  
// 复位缓冲器 - 减少扇出
  reg resetn_buf1, resetn_buf2, resetn_buf3, resetn_buf4;
  
  always @(posedge clk) begin
    resetn_buf1 <= resetn;
    resetn_buf2 <= resetn;
    resetn_buf3 <= resetn;
    resetn_buf4 <= resetn;
  end
  
  assign resetn_pipeline = resetn_buf1;
  assign resetn_pipeline2 = resetn_buf2;
  assign resetn_regfile = resetn_buf3;
  assign resetn_fifo = resetn_buf4;
  
// ========================= 流水线寄存器定义 =========================
  // PC寄存器采用EX阶段分支决策结果更新
  reg [31:0] PC;
  
  // // IF阶段内部状态
  // reg fetch_state; // 0 for inst1, 1 for inst2
  // reg [31:0] fetched_inst1_buffer;


  // // ---------- IF/ID 流水线寄存器 ----------
  // reg [31:0] IF_ID_inst1;       // 指令1
  // reg [31:0] IF_ID_PC1;         // 指令1的PC
  // reg [31:0] IF_ID_inst2;       // 指令2
  // reg [31:0] IF_ID_PC2;         // 指令2的PC
  wire [31:0] IF_ID_inst1;
  wire [31:0] IF_ID_inst2;
  wire [31:0] IF_ID_PC1;
  wire [31:0] IF_ID_PC2;
  wire IF_ID_predicted_taken1;
  wire IF_ID_predicted_taken2;
// ---------- ID/IS 流水线寄存器 (原 ID/IS) ----------
  reg [31:0] ID_IS_inst1;
  reg [31:0] ID_IS_PC1;
  reg ID_IS_valid1;
  reg [31:0] ID_IS_inst2;
  reg [31:0] ID_IS_PC2;
  reg ID_IS_valid2;

// 译码和寄存器文件读取后的信号
  reg [31:0] ID_IS_regdata1_1;
  reg [31:0] ID_IS_regdata2_1;
  reg [31:0] ID_IS_sign_ext1;
  reg [14:0] ID_IS_ALUop1;
  reg        ID_IS_ALUsrc1_1;
  reg        ID_IS_ALUsrc2_1;
  reg        ID_IS_RD_1;
  reg        ID_IS_PCsrc1;
  reg        ID_IS_BrEqual1;
  reg [1:0]  ID_IS_RegWdata1;
  reg        ID_IS_MemWrite1;
  reg        ID_IS_MemRead1;
  reg        ID_IS_RegWrite1;
  reg        ID_IS_Mem_be1;
  reg        ID_IS_BrCon1;
  reg        ID_IS_BrAdd1;
  reg        ID_IS_predicted_taken1;
  reg        ID_IS_jirl1;
  reg [4:0]  ID_IS_rs1_1;
  reg [4:0]  ID_IS_rs2_1;
  reg [4:0]  ID_IS_RegDst1;

  reg [31:0] ID_IS_regdata1_2;
  reg [31:0] ID_IS_regdata2_2;
  reg [31:0] ID_IS_sign_ext2;
  reg [14:0] ID_IS_ALUop2;
  reg        ID_IS_ALUsrc1_2;
  reg        ID_IS_ALUsrc2_2;
  reg        ID_IS_RD_2;
  reg        ID_IS_PCsrc2;
  reg        ID_IS_BrEqual2;
  reg [1:0]  ID_IS_RegWdata2;
  reg        ID_IS_MemWrite2;
  reg        ID_IS_MemRead2;
  reg        ID_IS_RegWrite2;
  reg        ID_IS_Mem_be2;
  reg        ID_IS_BrCon2;
  reg        ID_IS_BrAdd2;
  reg        ID_IS_predicted_taken2;
  reg        ID_IS_jirl2;
  reg [4:0]  ID_IS_rs1_2;
  reg [4:0]  ID_IS_rs2_2;
  reg [4:0]  ID_IS_RegDst2;

  reg        ID_IS_use_latched_A1; // 标志指令1的操作数A应使用锁存的旁路数据
  reg        ID_IS_use_latched_B1; // 标志指令1的操作数B应使用锁存的旁路数据
  reg        ID_IS_use_latched_A2; // 标志指令2的操作数A应使用锁存的旁路数据
  reg        ID_IS_use_latched_B2; // 标志指令2的操作数B应使用锁存的旁路数据
  reg [31:0] latched_forward_data_A1; // 锁存发射失败时，指令1的操作数A的旁路数据
  reg [31:0] latched_forward_data_B1; // 锁存发射失败时，指令1的操作数B的旁路数据
  reg [31:0] latched_forward_data_A2; // 锁存发射失败时，指令2的操作数A的旁路数据
  reg [31:0] latched_forward_data_B2; // 锁存发射失败时，指令2的操作数B的旁路数据

// ---------- 发射阶段寄存器 (IS阶段) ----------
  reg        IS_EX_valid1;
  reg        IS_EX_valid2;

  reg [31:0] IS_EX_PC1;
  reg [31:0] IS_EX_regdata1_1;
  reg [31:0] IS_EX_regdata2_1;
  reg [31:0] IS_EX_sign_ext1;
  reg [14:0] IS_EX_ALUop1;
  reg        IS_EX_ALUsrc1_1;
  reg        IS_EX_ALUsrc2_1;
  reg        IS_EX_PCsrc1;
  reg        IS_EX_BrEqual1;
  reg [1:0]  IS_EX_RegWdata1;
  reg        IS_EX_MemWrite1;
  reg        IS_EX_MemRead1;
  reg        IS_EX_RegWrite1;
  reg        IS_EX_BrCon1;
  reg        IS_EX_BrAdd1;
  reg        IS_EX_Mem_be1;
  reg        IS_EX_predicted_taken1;
  reg        IS_EX_jirl1;
  reg [4:0]  IS_EX_RegDst1;

  reg [31:0] IS_EX_PC2;
  reg [31:0] IS_EX_regdata1_2;
  reg [31:0] IS_EX_regdata2_2;
  reg [31:0] IS_EX_sign_ext2;
  reg [14:0] IS_EX_ALUop2;
  reg        IS_EX_ALUsrc1_2;
  reg        IS_EX_ALUsrc2_2;
  reg        IS_EX_PCsrc2;
  reg        IS_EX_BrEqual2;
  reg [1:0]  IS_EX_RegWdata2;
  reg        IS_EX_MemRead2;
  reg        IS_EX_MemWrite2;
  reg        IS_EX_RegWrite2;
  reg        IS_EX_BrCon2;
  reg        IS_EX_BrAdd2;
  reg        IS_EX_Mem_be2;
  reg        IS_EX_predicted_taken2;
  reg        IS_EX_jirl2;
  reg [4:0]  IS_EX_RegDst2;

  reg mul_state; // 乘法器状态寄存器，0表示空闲，1表示正在执行乘法

  wire [31:0] alu_src1_1, alu_src2_1;
  wire [31:0] alu_src1_2, alu_src2_2;
  wire [31:0] alu_result2;
  wire [31:0] alu_result1;
  wire [31:0] mult_result1, mult_result2;
  wire mul_op;
  wire [31:0] final_result1, final_result2;
  wire alu_sign1;
  wire alu_sign2;

// ---------- 执行/访存阶段寄存器 (EX/MEM阶段) ----------
  reg        EX_MEM_valid1;
  reg        EX_MEM_valid2;

  reg [31:0] EX_MEM_PC1;
  reg [31:0] EX_MEM_alu_result1;
  reg [31:0] EX_MEM_write_data1;
  reg        EX_MEM_MemWrite1;
  reg        EX_MEM_MemRead1;
  reg [1:0]  EX_MEM_RegWdata1;
  reg        EX_MEM_RegWrite1;
  reg        EX_MEM_Mem_be1;
  reg        EX_MEM_is_read1; // 标记指令1是否为最终执行的读操作
  reg [4:0]  EX_MEM_RegDst1;

  reg [31:0] EX_MEM_PC2;
  reg [31:0] EX_MEM_alu_result2;
  reg [31:0] EX_MEM_write_data2;
  reg        EX_MEM_MemWrite2;
  reg        EX_MEM_MemRead2;
  reg [1:0]  EX_MEM_RegWdata2;
  reg        EX_MEM_RegWrite2;
  reg        EX_MEM_Mem_be2;
  reg        EX_MEM_is_read2; // 标记指令2是否为最终执行的读操作
  reg [4:0]  EX_MEM_RegDst2;

  reg [31:0] correct_PC_reg; // 用于存储正确的PC值（分支预测失败时使用）
  reg branch_mispredicted_reg; // 分支预测失败标志
  reg isjirl_reg; // 标记当前指令是否为JIRL指令
  reg actual_taken_reg; // 标记当前指令是否为实际执行的指令
  reg [31:0] br_PC_reg;

// ---------- 访存/写回阶段寄存器 (MEM/WB阶段) ----------
  reg        MEM_WB_valid1;
  reg        MEM_WB_valid2;

  reg [31:0] MEM_WB_PC1;
  reg [31:0] MEM_WB_alu_result1;
  reg [31:0] MEM_WB_mem_data1;
  reg [1:0]  MEM_WB_RegWdata1;
  reg        MEM_WB_RegWrite1;
  reg [4:0]  MEM_WB_RegDst1;

  reg [31:0] MEM_WB_PC2;
  reg [31:0] MEM_WB_alu_result2;
  reg [31:0] MEM_WB_mem_data2;
  reg [1:0]  MEM_WB_RegWdata2;
  reg        MEM_WB_RegWrite2;
  reg [4:0]  MEM_WB_RegDst2;
  //流水线控制信号声明
// ========================= 声明暂停信号 =========================
  wire load_use_stall; // 由Hazard Unit产生的load-use暂停
  wire mul_stall;
  wire [3:0] stall_pipeline; 
  wire not_stall_pipeline; // 用于判断流水线是否暂停
  wire flush_pipeline; // 提前声明流水线冲刷信号
  wire IS_failure;
  // ========================= 分支预测相关信号提前声明 =========================
  // 这些信号在EX阶段计算，但PC更新在IF阶段的末尾（逻辑上），需要提前声明
  wire branch_mispredicted;
  wire actual_taken;
  wire isjirl; // 是否为JIRL指令
  wire [31:0] br_PC;
  wire [31:0] br_addr;
// ====================暂停信号定义===================================
  assign stall_pipeline[3] = IOstall;
  assign stall_pipeline[2] = !IOstall&&mul_stall;
  assign stall_pipeline[1] = !IOstall&&!mul_stall&&load_use_stall;
  assign stall_pipeline[0] = !IOstall&&!mul_stall&&!load_use_stall&&IS_failure;
  assign not_stall_pipeline = ~(|stall_pipeline); // 只要有一个暂停信号为1，则流水线暂停
  //stall_pipeline=3'b111;io设备访问阻塞，阻塞所有阶段
  //stall_pipeline=3'b110;乘法器访问阻塞，阻塞MEM段之前所有阶段
  //stall_pipeline=3'b101;load-use数据冒险阻塞，阻塞EX段之前所有阶段,EX段插入气泡
  //stall_pipeline=3'b100;指令发射失败，阻塞IS段之前所有阶段
  //stall_pipeline=3'b011;取指阶段阻塞，阻塞ID段之前所有阶段
  //stall_pipeline=3'b000;不阻塞

// ====================旁路控制信号定义===================================
  // 4'b0000: 不旁路 (No forwarding)
  // 4'b0001: 从当前EX阶段的第二条指令旁路 (Current EX inst2)
  // 4'b0010: 从当前EX阶段的第一条指令旁路 (Current EX inst1)
  // 4'b0011: 从EX/MEM阶段的第二条指令旁路 (EX/MEM inst2)
  // 4'b0100: 从EX/MEM阶段的第一条指令旁路 (EX/MEM inst1)
  // 4'b0101: 从MEM/WB阶段的第二条指令旁路 (MEM/WB inst2)
  // 4'b0110: 从MEM/WB阶段的第一条指令旁路 (MEM/WB inst1)
  // 4'b0111: 从MEM1/MEM2阶段的第一条指令旁路 (MEM1/MEM2 inst1)
  // 4'b1000: 从MEM1/MEM2阶段的第二条指令旁路 (MEM1/MEM2 inst2)

  wire IS_A1_useforward;
  wire IS_B1_useforward;
  wire IS_A2_useforward;
  wire IS_B2_useforward;

  wire [31:0] IS_forwarded_opA1_data;
  wire [31:0] IS_forwarded_opB1_data;
  wire [31:0] IS_forwarded_opA2_data;
  wire [31:0] IS_forwarded_opB2_data;

  // MEM/WB阶段可用于转发的数据
  // 如果MEM/WB阶段的指令是jal/jalr (RegWdata == 2'd2)，则转发PC+4
  // 如果是load指令 (RegWdata == 2'd1)，则转发从内存读取的数据 (MEM_WB_mem_data1/2)
  // 否则，转发ALU的计算结果 (MEM_WB_alu_result1/2)
  wire [31:0] MEM_WB_forward_data1_val; // MEM/WB第一条指令的可转发数据
  wire [31:0] MEM_WB_forward_data2_val; // MEM/WB第二条指令的可转发数据

  // 当前EX阶段可用于转发的数据 (ALU输出或PC+4)
  // 注意: alu_result1 和 alu_result2 (ALU模块的输出) 必须在此逻辑之前声明或定义。
  // 这些是当前在EX阶段的指令的组合逻辑结果。
  // 如果当前EX阶段的指令是jal/jalr (IS_EX_RegWdata1/2 == 2'd2)，则转发PC+4
  // 否则 (对于算术逻辑指令)，转发ALU的计算结果 (alu_result1/2)
  // 注意：load指令的结果在MEM阶段才有效，所以这里不转发load指令从内存读的数据
  wire [31:0] EX_current_forward_data1_val; // 当前EX阶段第一条指令的可转发数据
  wire [31:0] EX_current_forward_data2_val; // 当前EX阶段第二条指令的可转发数据

  // EX/MEM阶段可用于转发的数据 (来自上一周期的EX阶段的ALU输出或PC+4)
  // Load指令的数据不会从EX/MEM阶段转发 (转发逻辑中的 EX_MEM_RegWdataX != 2'd1 条件会处理这一点)
  // 如果EX/MEM阶段的指令是jal/jalr (EX_MEM_RegWdata1/2 == 2'd2)，则转发PC+4
  // 否则 (对于算术逻辑指令)，转发ALU的计算结果 (EX_MEM_alu_result1/2)
  wire [31:0] EX_MEM_forward_data1_val; // EX/MEM第一条指令的可转发数据
  wire [31:0] EX_MEM_forward_data2_val; // EX/MEM第二条指令的可转发数据


  wire data_debug;
  wire control_debug;
  wire resource_debug;
  wire load_use_debug;

// ========================= 第一阶段：取码译码阶段 =========================

  
//   // PC更新逻辑
// always @(posedge clk or posedge resetn_pipeline)
//   begin
//     if(resetn_pipeline)
//       PC <= 32'h80000000;
//     else if (branch_mispredicted) // 分支预测失败时直接更新为正确PC
//       PC <= correct_PC;
//     else if (!stall_pipeline && (fetch_state == 1'b1)) // 只有在完成两条指令取指且无暂停时才更新PC
//       PC <= PC+32'h8;
//   end 
 // output declaration of module fifo_cache
  wire [3:0] line_first_idx;
  wire [3:0] keep_mask;
  wire [31:0] line_first_tgt;
  wire line_any_taken;
  wire upd_en;
  wire [31:0] upd_pc;
  wire upd_taken;
  wire [31:0] upd_target;

  wire [39:0] dout;
  wire full;
  wire empty;
  wire cachedata_fifo_rd_en;
  wire cachedata_fifo_wr_en;
  wire [39:0] cachedata_fifo_in;
  assign request_frozen = fifo_full;
  assign request_flush = flush_pipeline;
  wire [31:0] PC_next;
  wire [31:0] PC_plus_4;
  wire [31:0] PC_plus_8;
  wire [31:0] PC_plus_c;
  wire [31:0] PC_plus_10;
  assign PC_plus_4 = PC + 32'h4;
  assign PC_plus_8 = PC + 32'h8;
  assign PC_plus_c = PC + 32'hc;
  assign PC_plus_10 = PC + 32'h10;
  assign PC_next = line_any_taken ? line_first_tgt : 
  (PC[3:2] == 2'b11) ? PC_plus_4 :
  (PC[3:2] == 2'b10) ? PC_plus_8 :
  (PC[3:2] == 2'b01) ? PC_plus_c :
  PC_plus_10;
 // PC更新逻辑
  always @(posedge clk)
    begin
      if(resetn_pipeline)
        PC <= 32'h80000000;
      else if (flush_pipeline) // 分支预测失败时直接更新为正确PC
        PC <= correct_PC_reg;
      else if (!fetch_stall&&!fifo_full) // 只有在完成两条指令取指且无暂停时才更新PC
        PC <= PC_next;
    end
  // 指令存储器接口 - 统一数据端口控制
  assign inst_addr = PC ;
  branch_predictor branch_predictor_inst (
    .clk(clk),
    .resetn(resetn_pipeline),
    .if_pc(PC),

    .line_any_taken(line_any_taken),
    .line_first_idx(line_first_idx),
    .line_first_tgt(line_first_tgt),
    .keep_mask(keep_mask),

    .upd_en(upd_en),
    .upd_pc(upd_pc),
    .upd_taken(upd_taken),
    .upd_target(upd_target)
  );
  assign upd_en = flush_pipeline&&!isjirl_reg;
  assign upd_pc = br_PC_reg; // 使用EX阶段计算的正确PC
  assign upd_taken = actual_taken_reg; // 使用EX阶段的实际执行结果
  assign upd_target = correct_PC_reg; // 使用EX阶段计算的分支目标地址
  // ========================= 第二阶段：取指(IF) & 译码(ID) =========================
  assign cachedata_fifo_wr_en = !fetch_stall&&!flush_pipeline&&!fifo_full;
  assign cachedata_fifo_rd_en = inst_ready&&!flush_pipeline&&!fetch_stall&&!fifo_full;
  assign cachedata_fifo_in = {line_first_idx,keep_mask,PC};
  fifo_fwft_4x32 cachedata_fifo(
    .clk   	(clk    ),
    .rst  	(resetn_fifo|flush_pipeline  ),
    .din   	(cachedata_fifo_in),
    .wr_en 	(cachedata_fifo_wr_en),
    .rd_en 	(cachedata_fifo_rd_en ),
    .dout  	(dout   ),
    .full  	(full   ),
    .empty 	(empty  )

  );
  
  //  always @(posedge clk or posedge resetn_pipeline)
  //   begin
  //     if (resetn_pipeline)
  //     begin
  //       fetch_state <= 1'b0;
  //       fetched_inst1_buffer <= 32'b0;
  //     end
  //     else if (flush_pipeline != 1'b0) // 当有任何冲刷信号时
  //     begin
  //       // 分支预测失败或只发射单条指令时，重置取指状态机
  //       fetch_state <= 1'b0;
  //       fetched_inst1_buffer <= 32'b0;
  //     end
  //     else if (!stall_pipeline) // 关键修改：仅当流水线没有暂停时，才允许取指状态机推进
  //     begin
  //       if (fetch_state == 1'b0)
  //       begin
  //         // 取第一条指令 - 从双向端口读取
  //         fetched_inst1_buffer <= inst_data;
  //         fetch_state <= 1'b1;
  //         // 注意：此时流水线会在下一个周期暂停，等待第二条指令
  //       end
  //       else // fetch_state == 1'b1
  //       begin
  //         // 取第二条指令完成，准备推进到下一对指令
  //         fetch_state <= 1'b0;
  //       end
  //     end
  //     // 如果 stall_pipeline 为高，则状态机和buffer保持不变，实现暂停
  //   end


  // // ---------- IF阶段：从SRAM获取指令 ----------
  //   // 更新取码译码/发射阶段寄存器
  // always @(posedge clk or posedge resetn_pipeline)
  //   begin
  //     if (resetn_pipeline)
  //     begin
  //       // 复位时清空寄存器
  //       IF_ID_inst1 <= 32'b0;
  //       IF_ID_PC1   <= 32'b0;
  //       IF_ID_inst2 <= 32'b0;
  //       IF_ID_PC2   <= 32'b0;
  //     end
  //     else if (flush_pipeline||(!stall_pipeline &&fetch_state==1'b0)||stall_pipeline==3'b011) // 冲刷优先
  //     begin
  //       IF_ID_inst1 <= 32'b0;
  //       IF_ID_PC1   <= 32'b0;
  //       IF_ID_inst2 <= 32'b0;
  //       IF_ID_PC2   <= 32'b0;
  //     end
  //     else if (!stall_pipeline && (fetch_state == 1'b1))
  //     begin // 确保取指完成且流水线未暂停
  //       // 当两条指令都取到时更新
  //       IF_ID_inst1 <= fetched_inst1_buffer;
  //       IF_ID_PC1   <= PC; // 使用当前的PC
  //       IF_ID_inst2 <= inst_data;
  //       IF_ID_PC2   <= PC + 32'd4; // 使用当前的PC + 4
  //     end
  //   end
  // 打包数据
  wire [31:0] dout_first = {dout[31:4], 4'b0}; // 保持对齐
  wire [31:0] dout_second = {dout[31:4], 4'b0100}; // 保持对齐
  wire [31:0] dout_third = {dout[31:4], 4'b1000}; // 保持对齐
  wire [31:0] dout_fourth = {dout[31:4], 4'b1100}; // 保持对齐

  wire [259:0] fifo_write_data;
  wire [129:0] fifo_read_data;

  assign fifo_write_data[259:228] = dout[35] ? inst_data[127:96] : 32'b0; // inst1
  assign fifo_write_data[227:196] = dout[35] ? dout_first : 32'b0;  // inst1_PC
  assign fifo_write_data[195] = dout[39]; // inst1_predict

  assign fifo_write_data[194:163] = dout[34] ? inst_data[95:64] : 32'b0; // inst2
  assign fifo_write_data[162:131] = dout[34] ? dout_second : 32'b0; // inst2_PC
  assign fifo_write_data[130] = dout[38]; // inst2_predict

  assign fifo_write_data[129:98] = dout[33] ? inst_data[63:32] : 32'b0; // inst3
  assign fifo_write_data[97:66] = dout[33] ? dout_third : 32'b0; // inst3_PC
  assign fifo_write_data[65] = dout[37]; // inst3_predict

  assign fifo_write_data[64:33] = dout[32] ? inst_data[31:0] : 32'b0; // inst4
  assign fifo_write_data[32:1] = dout[32] ? dout_fourth : 32'b0; // inst4_PC
  assign fifo_write_data[0] = dout[36]; // inst4_predict

  // assign fifo_write_data = (dout[3:2] == 2'b11) ?
  // {inst_data[31:0], dout,192'h0} :
  // (dout[3:2] == 2'b10) ?
  // {inst_data[63:32], dout,inst_data[31:0], dout+32'h4,128'h0} :
  // (dout[3:2] == 2'b01) ?
  // {inst_data[95:64], dout,inst_data[63:32], dout+32'h4,inst_data[31:0], dout+32'h8,64'h0} :
  // {inst_data[127:96],dout,inst_data[95:64], dout+32'h4,inst_data[63:32], dout+32'h8,inst_data[31:0], dout+32'hc}; 

  // FIFO写入
  assign fifo_write_en = !fifo_full &&  !fetch_stall&& inst_ready&&!flush_pipeline;

  // FIFO读出
  assign fifo_read_en = !fifo_empty && not_stall_pipeline &&!flush_pipeline;

  fifo_generator_0 inst_queue1 (
    .clk(clk),
    .srst(resetn_fifo|flush_pipeline),
    .din(fifo_write_data),
    .wr_en(fifo_write_en),
    .rd_en(fifo_read_en),
    .dout(fifo_read_data),
    .full(fifo_full),
    .empty(fifo_empty)
  );

  assign IF_ID_inst1 = (fifo_read_en)? fifo_read_data[129:98]:32'b0;
  assign IF_ID_PC1 = (fifo_read_en)? fifo_read_data[97:66]:32'b0;
  assign IF_ID_predicted_taken1 = (fifo_read_en)? fifo_read_data[65]:1'b0;
  assign IF_ID_inst2 = (fifo_read_en)? fifo_read_data[64:33]:32'b0;
  assign IF_ID_PC2 = (fifo_read_en)? fifo_read_data[32:1]:32'b0;
  assign IF_ID_predicted_taken2 = (fifo_read_en)? fifo_read_data[0]:1'b0;


// ---------- ID阶段：指令译码和读寄存器堆 ----------
 // 译码阶段信号定义
  wire Fvalid;
  wire FRegDst,FRegWrite, FALUsrc1, FALUsrc2, FPCsrc, FBrEqual,FMemRead, FMemWrite, FMem_be,FBrCon,FBrAdd,Fjirl;
  wire [1:0] FRegWdata;
  wire [14:0] FALUop;
  wire [6:0] typejudge1;
  wire [31:0] regdata1, regdata2;
  wire [31:0] sign_extended1;
  wire [4:0] raddr1_judged;
  wire [4:0] raddr2_judged;
  wire [4:0] FRegDstT;

  wire Lvalid;
  wire LRegDst,LRegWrite, LALUsrc1, LALUsrc2, LPCsrc, LBrEqual, LMemRead, LMemWrite, LMem_be,LBrCon,LBrAdd,Ljirl;
  wire [1:0] LRegWdata;
  wire [14:0] LALUop;
  wire [6:0] typejudge2; 
  wire [31:0] regdata3, regdata4;
  wire [31:0] sign_extended2;
  wire [4:0] raddr3_judged;
  wire [4:0] raddr4_judged;
  wire [4:0] LRegDstT;

  wire [4:0] Frs1, Frs2, Lrs1, Lrs2;
  wire [31:0] regwdata1, regwdata2;




  // 控制单元
  CU cu1(
       .opcode(IF_ID_inst1[31:15]),
       .RegDst(FRegDst),
       .RegWrite(FRegWrite),
       .ALUsrc1(FALUsrc1),
       .ALUsrc2(FALUsrc2),
       .PCsrc(FPCsrc),
       .BrEqual(FBrEqual),
       .Memread(FMemRead),
       .MemWrite(FMemWrite),
       .RegWdata(FRegWdata),
       .typejudge(typejudge1),
       .Mem_be(FMem_be),
       .isjirl(Fjirl),
       .ALUop(FALUop),
       .BrCon(FBrCon),
       .BrAdd(FBrAdd)
     );

  CU cu2(
       .opcode(IF_ID_inst2[31:15]),
       .RegDst(LRegDst),
       .RegWrite(LRegWrite),
       .ALUsrc1(LALUsrc1),
       .ALUsrc2(LALUsrc2),
       .PCsrc(LPCsrc),
       .BrEqual(LBrEqual),
       .Memread(LMemRead),
       .MemWrite(LMemWrite),
       .RegWdata(LRegWdata),
       .typejudge(typejudge2),
       .Mem_be(LMem_be),
       .isjirl(Ljirl),
       .ALUop(LALUop),
       .BrCon(LBrCon),
       .BrAdd(LBrAdd)
     );

assign raddr1_judged = (typejudge1[4]||typejudge1[5])?5'b00000:IF_ID_inst1[9:5];
assign raddr2_judged = FRegDst ?  IF_ID_inst1[4:0]: (typejudge1[4]||typejudge1[5])?0:IF_ID_inst1[14:10];
assign raddr3_judged = (typejudge2[4]||typejudge2[5])?5'b00000:IF_ID_inst2[9:5];
assign raddr4_judged = LRegDst ?  IF_ID_inst2[4:0]: (typejudge2[4]||typejudge2[5])?0:IF_ID_inst2[14:10];
 
// 寄存器堆访问
  wire [4:0] debug_reg_addr;
  wire [31:0] debug_reg_value;
  assign debug_reg_addr = 5'h4;
  regfile regfile1(
            .clk(clk),
            .resetn(resetn_regfile),
            .wen1(MEM_WB_RegWrite1),
            .wen2(MEM_WB_RegWrite2),
            .raddr1(raddr1_judged),
            .raddr2(raddr2_judged),
            .raddr3(raddr3_judged),
            .raddr4(raddr4_judged),
            .waddr1(MEM_WB_RegDst1),
            .waddr2(MEM_WB_RegDst2),
            .rdata1(regdata1),
            .rdata2(regdata2),
            .rdata3(regdata3),
            .rdata4(regdata4),
            .wdata1(regwdata1),
            .wdata2(regwdata2),
            .debug_reg_addr(debug_reg_addr),
            .debug_reg_value(debug_reg_value)
          );

  // 符号扩展
  sign_extend sign1(
                .im_value(IF_ID_inst1[25:0]),
                .typejudge(typejudge1),
                .signextended(sign_extended1)
              );

  // 符号扩展
  sign_extend sign2(
                .im_value(IF_ID_inst2[25:0]),
                .typejudge(typejudge2),
                .signextended(sign_extended2)
              );
  // 源寄存器 
  assign Frs1 = raddr1_judged;
  assign Frs2 = raddr2_judged; 
  assign Lrs1 = raddr3_judged;   
  assign Lrs2 = raddr4_judged; 

  assign FRegDstT = FRegDst ? ((typejudge1[5])?5'h1:5'h0 ):IF_ID_inst1[4:0] ;
  assign LRegDstT = LRegDst ? ((typejudge2[5])?5'h1:5'h0 ):IF_ID_inst2[4:0] ;     

  assign Fvalid = |IF_ID_inst1;
  assign Lvalid = |IF_ID_inst2;
  // ID/IS 流水线寄存器更新
  always @(posedge clk) begin
    if (resetn_pipeline) begin
      // ... (reset logic for all ID_IS registers)
      ID_IS_inst1 <= 32'b0;
      ID_IS_PC1 <= 32'b0;
      ID_IS_valid1 <= 1'b0;
      ID_IS_inst2 <= 32'b0;
      ID_IS_PC2 <= 32'b0;
      ID_IS_valid2 <= 1'b0;
      ID_IS_regdata1_1  <= 32'b0;
      ID_IS_regdata2_1  <= 32'b0;
      ID_IS_sign_ext1   <= 32'b0;
      ID_IS_ALUop1      <= 15'b0;
      ID_IS_ALUsrc1_1   <= 1'b0;
      ID_IS_ALUsrc2_1   <= 1'b0;
      ID_IS_RD_1        <= 1'b0;
      ID_IS_PCsrc1      <= 1'b0;
      ID_IS_BrEqual1    <= 1'b0;
      ID_IS_RegWdata1   <= 2'b0;
      ID_IS_MemWrite1   <= 1'b0;
      ID_IS_MemRead1    <= 1'b0;
      ID_IS_RegWrite1   <= 1'b0;
      ID_IS_Mem_be1     <= 1'b0;
      ID_IS_BrCon1      <= 1'b0;
      ID_IS_BrAdd1      <= 1'b0;
      ID_IS_predicted_taken1 <= 1'b0;
      ID_IS_jirl1       <= 1'b0;
      ID_IS_rs1_1      <= 5'b0;
      ID_IS_rs2_1      <= 5'b0;
      ID_IS_RegDst1     <= 5'b0;

      ID_IS_regdata1_2  <= 32'b0;
      ID_IS_regdata2_2  <= 32'b0;
      ID_IS_sign_ext2   <= 32'b0;
      ID_IS_ALUop2      <= 15'b0;
      ID_IS_ALUsrc1_2   <= 1'b0;
      ID_IS_ALUsrc2_2   <= 1'b0;
      ID_IS_RD_2        <= 1'b0;
      ID_IS_PCsrc2      <= 1'b0;
      ID_IS_BrEqual2    <= 1'b0;
      ID_IS_RegWdata2   <= 2'b0;
      ID_IS_MemRead2   <= 1'b0;
      ID_IS_MemWrite2   <= 1'b0;
      ID_IS_RegWrite2   <= 1'b0;
      ID_IS_Mem_be2     <= 1'b0;
      ID_IS_BrCon2      <= 1'b0;
      ID_IS_BrAdd2      <= 1'b0;
      ID_IS_predicted_taken2 <= 1'b0;
      ID_IS_jirl2       <= 1'b0;
      ID_IS_rs1_2      <= 5'b0;
      ID_IS_rs2_2      <= 5'b0;
      ID_IS_RegDst2     <= 5'b0;
    end else if (flush_pipeline) begin // 仅在分支预测失败时冲刷
      ID_IS_inst1 <= 32'b0;
      ID_IS_PC1 <= 32'b0;
      ID_IS_valid1 <= 1'b0;

      ID_IS_inst2 <= 32'b0;
      ID_IS_PC2 <= 32'b0;
      ID_IS_valid2 <= 1'b0;

      ID_IS_regdata1_1  <= 32'b0;
      ID_IS_regdata2_1  <= 32'b0;
      ID_IS_sign_ext1   <= 32'b0;
      ID_IS_ALUop1      <= 15'b0;
      ID_IS_ALUsrc1_1   <= 1'b0;
      ID_IS_ALUsrc2_1   <= 1'b0;
      ID_IS_RD_1        <= 1'b0;
      ID_IS_PCsrc1      <= 1'b0;
      ID_IS_BrEqual1    <= 1'b0;
      ID_IS_RegWdata1   <= 2'b0;
      ID_IS_MemWrite1   <= 1'b0;
      ID_IS_MemRead1    <= 1'b0;
      ID_IS_RegWrite1   <= 1'b0;
      ID_IS_BrCon1      <= 1'b0;
      ID_IS_BrAdd1      <= 1'b0;
      ID_IS_Mem_be1     <= 1'b0;
      ID_IS_predicted_taken1 <= 1'b0;
      ID_IS_jirl1       <= 1'b0;
      ID_IS_rs1_1      <= 5'b0;
      ID_IS_rs2_1      <= 5'b0;
      ID_IS_RegDst1     <= 5'b0;

      ID_IS_regdata1_2  <= 32'b0;
      ID_IS_regdata2_2  <= 32'b0;
      ID_IS_sign_ext2   <= 32'b0;
      ID_IS_ALUop2      <= 15'b0;
      ID_IS_ALUsrc1_2   <= 1'b0;
      ID_IS_ALUsrc2_2   <= 1'b0;
      ID_IS_RD_2        <= 1'b0;
      ID_IS_PCsrc2      <= 1'b0;
      ID_IS_BrEqual2    <= 1'b0;
      ID_IS_RegWdata2   <= 2'b0;
      ID_IS_MemRead2   <= 1'b0;
      ID_IS_MemWrite2   <= 1'b0;
      ID_IS_RegWrite2   <= 1'b0;
      ID_IS_BrCon2      <= 1'b0;
      ID_IS_BrAdd2      <= 1'b0;
      ID_IS_Mem_be2     <= 1'b0;
      ID_IS_predicted_taken2 <= 1'b0;
      ID_IS_jirl2       <= 1'b0;
      ID_IS_rs1_2      <= 5'b0;
      ID_IS_rs2_2      <= 5'b0;
      ID_IS_RegDst2     <= 5'b0;
    end
    else if (stall_pipeline[0])begin // 当发射失败时，前端暂停，但ID/IS需要更新
        // 将第二条指令移到第一条的位置，并清空第二条指令
        ID_IS_inst1     <= ID_IS_inst2;
        ID_IS_PC1       <= ID_IS_PC2;
        ID_IS_valid1    <= ID_IS_valid2;
        ID_IS_regdata1_1<= ID_IS_regdata1_2;
        ID_IS_regdata2_1<= ID_IS_regdata2_2;
        ID_IS_sign_ext1 <= ID_IS_sign_ext2;
        ID_IS_ALUop1    <= ID_IS_ALUop2;
        ID_IS_ALUsrc1_1 <= ID_IS_ALUsrc1_2;
        ID_IS_ALUsrc2_1 <= ID_IS_ALUsrc2_2;
        ID_IS_RD_1      <= ID_IS_RD_2;
        ID_IS_PCsrc1    <= ID_IS_PCsrc2;
        ID_IS_BrEqual1  <= ID_IS_BrEqual2;
        ID_IS_RegWdata1 <= ID_IS_RegWdata2;
        ID_IS_MemWrite1 <= ID_IS_MemWrite2;
        ID_IS_MemRead1  <= ID_IS_MemRead2;
        ID_IS_RegWrite1 <= ID_IS_RegWrite2;
        ID_IS_BrCon1   <= ID_IS_BrCon2;
        ID_IS_BrAdd1   <= ID_IS_BrAdd2;
        ID_IS_Mem_be1   <= ID_IS_Mem_be2;
        ID_IS_predicted_taken1 <= ID_IS_predicted_taken2;
        ID_IS_jirl1     <= ID_IS_jirl2;
        ID_IS_rs1_1     <= ID_IS_rs1_2;
        ID_IS_rs2_1     <= ID_IS_rs2_2;
        ID_IS_RegDst1   <= ID_IS_RegDst2;
        
        // 清空第二条指令槽位
        ID_IS_inst2     <= 32'b0;
        ID_IS_PC2       <= 32'b0;
        ID_IS_valid2    <= 1'b0;
        ID_IS_regdata1_2<= 32'b0;
        ID_IS_regdata2_2<= 32'b0;
        ID_IS_sign_ext2 <= 32'b0;
        ID_IS_ALUop2    <= 15'b0;
        ID_IS_ALUsrc1_2 <= 1'b0;
        ID_IS_ALUsrc2_2 <= 1'b0;
        ID_IS_RD_2      <= 1'b0;
        ID_IS_PCsrc2    <= 1'b0;
        ID_IS_BrEqual2  <= 1'b0;
        ID_IS_RegWdata2 <= 2'b0;
        ID_IS_MemWrite2 <= 1'b0;
        ID_IS_MemRead2  <= 1'b0;
        ID_IS_RegWrite2 <= 1'b0;
        ID_IS_BrCon2   <= 1'b0;
        ID_IS_BrAdd2   <= 1'b0;
        ID_IS_Mem_be2   <= 1'b0;
        ID_IS_predicted_taken2 <= 1'b0;
        ID_IS_jirl2     <= 1'b0;
        ID_IS_rs1_2     <= 5'b0;
        ID_IS_rs2_2     <= 5'b0;
        ID_IS_RegDst2   <= 5'b0;
    end else if (not_stall_pipeline) begin
        ID_IS_inst1 <= IF_ID_inst1;
        ID_IS_PC1   <= IF_ID_PC1;
        ID_IS_valid1 <= Fvalid;
        ID_IS_regdata1_1 <= regdata1;
        ID_IS_regdata2_1 <= regdata2;
        ID_IS_sign_ext1 <= sign_extended1;
        ID_IS_ALUop1    <= FALUop;
        ID_IS_ALUsrc1_1 <= FALUsrc1;
        ID_IS_ALUsrc2_1 <= FALUsrc2;
        ID_IS_RD_1      <= FRegDst;
        ID_IS_PCsrc1    <= FPCsrc;
        ID_IS_BrEqual1  <= FBrEqual;
        ID_IS_RegWdata1 <= FRegWdata;
        ID_IS_MemWrite1 <= FMemWrite;
        ID_IS_MemRead1  <= FMemRead;
        ID_IS_RegWrite1 <= FRegWrite;
        ID_IS_BrCon1   <= FBrCon;
        ID_IS_BrAdd1   <= FBrAdd;
        ID_IS_Mem_be1   <= FMem_be;
        ID_IS_predicted_taken1 <= IF_ID_predicted_taken1;
        ID_IS_jirl1     <= Fjirl;
        ID_IS_rs1_1     <= Frs1;
        ID_IS_rs2_1     <= Frs2;
        ID_IS_RegDst1   <= FRegDstT;

        ID_IS_inst2 <= IF_ID_inst2;
        ID_IS_PC2   <= IF_ID_PC2;
        ID_IS_valid2 <= Lvalid;
        ID_IS_regdata1_2 <= regdata3;
        ID_IS_regdata2_2 <= regdata4;
        ID_IS_sign_ext2 <= sign_extended2;
        ID_IS_ALUop2    <= LALUop;
        ID_IS_ALUsrc1_2 <= LALUsrc1;
        ID_IS_ALUsrc2_2 <= LALUsrc2;
        ID_IS_RD_2      <= LRegDst;
        ID_IS_PCsrc2    <= LPCsrc;
        ID_IS_BrEqual2  <= LBrEqual;
        ID_IS_RegWdata2 <= LRegWdata;
        ID_IS_MemWrite2 <= LMemWrite;
        ID_IS_MemRead2  <= LMemRead;
        ID_IS_RegWrite2 <= LRegWrite;
        ID_IS_BrCon2   <= LBrCon;
        ID_IS_BrAdd2   <= LBrAdd;
        ID_IS_Mem_be2   <= LMem_be;
        ID_IS_predicted_taken2 <= IF_ID_predicted_taken2;
        ID_IS_jirl2     <= Ljirl;
        ID_IS_rs1_2     <= Lrs1;
        ID_IS_rs2_2     <= Lrs2;
        ID_IS_RegDst2   <= LRegDstT;
    end
  end
  
  // ========================= 第三阶段：发射阶段 (IS) =========================

  // ========================= IS阶段旁路逻辑 =========================

  assign EX_current_forward_data1_val = final_result1; // IS/EX第一条指令的可转发数据
  assign EX_current_forward_data2_val = final_result2; // IS/EX第二条指令的可转发数据
  assign MEM_WB_forward_data1_val = (MEM_WB_RegWdata1[0]) ? MEM_WB_mem_data1 : MEM_WB_alu_result1; // MEM/WB第一条指令的可转发数据
  assign MEM_WB_forward_data2_val = (MEM_WB_RegWdata2[0]) ? MEM_WB_mem_data2 : MEM_WB_alu_result2; // MEM/WB第二条指令的可转发数据

  assign EX_MEM_forward_data1_val = EX_MEM_alu_result1; // EX/MEM第一条指令的可转发数据
  assign EX_MEM_forward_data2_val = EX_MEM_alu_result2; // EX/MEM第二条指令的可转发数据
  

ForwardingUnit forwarding_unit_inst(

    .IS_EX_valid1(IS_EX_valid1),
    .IS_EX_valid2(IS_EX_valid2),
    .EX_MEM_valid1(EX_MEM_valid1),
    .EX_MEM_valid2(EX_MEM_valid2),
    .MEM_WB_valid1(MEM_WB_valid1),
    .MEM_WB_valid2(MEM_WB_valid2),

    .IS_EX_RegDst1(IS_EX_RegDst1),
    .IS_EX_RegDst2(IS_EX_RegDst2),
    .EX_MEM_RegDst1(EX_MEM_RegDst1),
    .EX_MEM_RegDst2(EX_MEM_RegDst2),
    .MEM_WB_RegDst1(MEM_WB_RegDst1),
    .MEM_WB_RegDst2(MEM_WB_RegDst2),

    .IS_EX_RegWrite1(IS_EX_RegWrite1),
    .IS_EX_RegWrite2(IS_EX_RegWrite2),
    .EX_MEM_RegWrite1(EX_MEM_RegWrite1),
    .EX_MEM_RegWrite2(EX_MEM_RegWrite2),
    .MEM_WB_RegWrite1(MEM_WB_RegWrite1),
    .MEM_WB_RegWrite2(MEM_WB_RegWrite2),
    
    .IS_EX_RegWdata1(IS_EX_RegWdata1),
    .IS_EX_RegWdata2(IS_EX_RegWdata2),
    .EX_MEM_RegWdata1(EX_MEM_RegWdata1),
    .EX_MEM_RegWdata2(EX_MEM_RegWdata2),
    .MEM_WB_RegWdata1(MEM_WB_RegWdata1),
    .MEM_WB_RegWdata2(MEM_WB_RegWdata2),

    .ID_IS_rs1_1(ID_IS_rs1_1),
    .ID_IS_rs2_1(ID_IS_rs2_1),
    .ID_IS_rs1_2(ID_IS_rs1_2),
    .ID_IS_rs2_2(ID_IS_rs2_2),
    .ID_IS_use_latched_A1(ID_IS_use_latched_A1),
    .ID_IS_use_latched_B1(ID_IS_use_latched_B1),
    .ID_IS_use_latched_A2(ID_IS_use_latched_A2),
    .ID_IS_use_latched_B2(ID_IS_use_latched_B2),
    .latched_forward_data_A1(latched_forward_data_A1),
    .latched_forward_data_B1(latched_forward_data_B1),
    .latched_forward_data_A2(latched_forward_data_A2),
    .latched_forward_data_B2(latched_forward_data_B2),
    .ID_IS_regdata1_1(ID_IS_regdata1_1),
    .ID_IS_regdata2_1(ID_IS_regdata2_1),
    .ID_IS_regdata1_2(ID_IS_regdata1_2),
    .ID_IS_regdata2_2(ID_IS_regdata2_2),

    .EX_current_forward_data1_val(EX_current_forward_data1_val),
    .EX_current_forward_data2_val(EX_current_forward_data2_val),
    .EX_MEM_forward_data1_val(EX_MEM_forward_data1_val),
    .EX_MEM_forward_data2_val(EX_MEM_forward_data2_val),
    .MEM_WB_forward_data1_val(MEM_WB_forward_data1_val),
    .MEM_WB_forward_data2_val(MEM_WB_forward_data2_val),

    .IS_A1_useforward(IS_A1_useforward),
    .IS_B1_useforward(IS_B1_useforward),
    .IS_A2_useforward(IS_A2_useforward),
    .IS_B2_useforward(IS_B2_useforward),
    .IS_forwarded_opA1_data(IS_forwarded_opA1_data),
    .IS_forwarded_opB1_data(IS_forwarded_opB1_data),
    .IS_forwarded_opA2_data(IS_forwarded_opA2_data),
    .IS_forwarded_opB2_data(IS_forwarded_opB2_data)
);


// ========================= Hazard Detection Unit =========================
  HazardDetectionUnit hazard_unit (
    .ID_IS_valid1(ID_IS_valid1),
    .ID_IS_valid2(ID_IS_valid2),
    .ID_IS_rs1_1(ID_IS_rs1_1),
    .ID_IS_rs2_1(ID_IS_rs2_1),
    .ID_IS_RegWrite1(ID_IS_RegWrite1),
    .ID_IS_RegDst1(ID_IS_RegDst1),
    .ID_IS_is_branch1(ID_IS_PCsrc1),     
    .ID_IS_is_imm_operand_for_rs2_inst1(ID_IS_ALUsrc2_1&&!ID_IS_RD_1),
    .ID_IS_is_mem_op1((ID_IS_MemWrite1||ID_IS_MemRead1)), 

    .ID_IS_rs1_2(ID_IS_rs1_2),
    .ID_IS_rs2_2(ID_IS_rs2_2),
    .ID_IS_RegWrite2(ID_IS_RegWrite2),
    .ID_IS_RegDst2(ID_IS_RegDst2),
    .ID_IS_is_imm_operand_for_rs2_inst2(ID_IS_ALUsrc2_2&&!ID_IS_RD_2),
    .ID_IS_is_mem_op2((ID_IS_MemWrite2 || ID_IS_MemRead2)), 

    // Inputs from IS_EX stage
    .IS_EX_valid1(IS_EX_valid1),
    .IS_EX_MemRead1(IS_EX_MemRead1),
    .IS_EX_RegDst1(IS_EX_RegDst1), 

    .IS_EX_valid2(IS_EX_valid2),
    .IS_EX_MemRead2(IS_EX_MemRead2),
    .IS_EX_RegDst2(IS_EX_RegDst2), 

    // Inputs from EX_MEM stage
    .EX_MEM_valid1(EX_MEM_valid1),
    .EX_MEM_MemRead1(EX_MEM_MemRead1),
    .EX_MEM_RegDst1(EX_MEM_RegDst1),

    .EX_MEM_valid2(EX_MEM_valid2),
    .EX_MEM_MemRead2(EX_MEM_MemRead2),
    .EX_MEM_RegDst2(EX_MEM_RegDst2),
    .EX_MEM_ram_inst_select(EX_MEM_ram_inst_select),
    // Outputs
    .o_issue_only_inst1(IS_failure),
    .o_stall_pipeline_due_to_load_use(load_use_stall), 
    
    // Debug outputs (可选，可以连接到调试端口)
    .o_debug_data_hazard(data_debug),      // 暂时悬空
    .o_debug_control_hazard(control_debug),   // 暂时悬空
    .o_debug_resource_hazard(resource_debug),  // 暂时悬空
    .o_debug_load_use_hazard(load_use_debug)   // 暂时悬空
);

always @(posedge clk) begin
    if (resetn_pipeline) begin
        latched_forward_data_A1 <= 32'b0;
        latched_forward_data_B1 <= 32'b0;
        latched_forward_data_A2 <= 32'b0;
        latched_forward_data_B2 <= 32'b0;
        ID_IS_use_latched_A1 <= 1'b0;
        ID_IS_use_latched_B1 <= 1'b0;
        ID_IS_use_latched_A2 <= 1'b0;
        ID_IS_use_latched_B2 <= 1'b0;
    end else if (flush_pipeline) begin
        latched_forward_data_A1 <= 32'b0;
        latched_forward_data_B1 <= 32'b0;
        latched_forward_data_A2 <= 32'b0;
        latched_forward_data_B2 <= 32'b0;
        ID_IS_use_latched_A1 <= 1'b0;
        ID_IS_use_latched_B1 <= 1'b0;
        ID_IS_use_latched_A2 <= 1'b0;
        ID_IS_use_latched_B2 <= 1'b0;
    end else if (!not_stall_pipeline) begin
      if (stall_pipeline[2] | stall_pipeline[1]) begin // IO设备访问阻塞
            ID_IS_use_latched_A1 <= 1'b1;
            ID_IS_use_latched_B1 <= 1'b1;
            ID_IS_use_latched_A2 <= 1'b1;
            ID_IS_use_latched_B2 <= 1'b1;
            latched_forward_data_A1 <= IS_forwarded_opA1_data;
            latched_forward_data_B1 <= IS_forwarded_opB1_data;
            latched_forward_data_A2 <= IS_forwarded_opA2_data;
            latched_forward_data_B2 <= IS_forwarded_opB2_data;
        end
        if(stall_pipeline[0]) begin
          // 当发射失败时，锁存第二条指令本应收到的旁路数据
          latched_forward_data_A1 <= IS_forwarded_opA2_data;
          latched_forward_data_B1 <= IS_forwarded_opB2_data;
          latched_forward_data_A2 <= 32'b0; // 清空第二条指令的锁存数据
          latched_forward_data_B2 <= 32'b0; // 清空第二条指令的锁存数据
          ID_IS_use_latched_A1 <= IS_A2_useforward;
          ID_IS_use_latched_B1 <= IS_B2_useforward;
          ID_IS_use_latched_A2 <= 1'b0; // 发射失败时，第二条指令不需要使用寄存器
          ID_IS_use_latched_B2 <= 1'b0; // 发射失败时，第二条指令不需要使用寄存器
        end
    end else begin
          latched_forward_data_A1 <= 32'b0;
          latched_forward_data_B1 <= 32'b0;
          latched_forward_data_A2 <= 32'b0;
          latched_forward_data_B2 <= 32'b0;
          ID_IS_use_latched_A1 <= 1'b0;
          ID_IS_use_latched_B1 <= 1'b0;
          ID_IS_use_latched_A2 <= 1'b0;
          ID_IS_use_latched_B2 <= 1'b0;
    end
end
  // 发射逻辑：处理所有情况
always @(posedge clk)begin
      if (resetn_pipeline)
      begin
        // 复位时清空IS/EX寄存器
        IS_EX_valid1      <= 1'b0;
        IS_EX_valid2      <= 1'b0;
        IS_EX_PC1         <= 32'b0;
        IS_EX_regdata1_1  <= 32'b0; 
        IS_EX_regdata2_1  <= 32'b0; 
        IS_EX_sign_ext1   <= 32'b0;
        IS_EX_ALUop1      <= 15'b0;
        IS_EX_ALUsrc1_1   <= 1'b0;
        IS_EX_ALUsrc2_1   <= 1'b0;
        IS_EX_PCsrc1      <= 1'b0;
        IS_EX_BrEqual1    <= 1'b0; 
        IS_EX_RegWdata1   <= 2'b0;
        IS_EX_MemWrite1   <= 1'b0;
        IS_EX_MemRead1    <= 1'b0;
        IS_EX_RegWrite1   <= 1'b0;
        IS_EX_BrCon1      <= 1'b0;
        IS_EX_BrAdd1      <= 1'b0;
        IS_EX_predicted_taken1 <= 1'b0;
        IS_EX_jirl1       <= 1'b0;
        IS_EX_RegDst1     <= 5'b0;

        IS_EX_PC2         <= 32'b0;
        IS_EX_regdata1_2  <= 32'b0; 
        IS_EX_regdata2_2  <= 32'b0; 
        IS_EX_sign_ext2   <= 32'b0;
        IS_EX_ALUop2      <= 15'b0;
        IS_EX_ALUsrc1_2   <= 1'b0;
        IS_EX_ALUsrc2_2   <= 1'b0;
        IS_EX_PCsrc2      <= 1'b0;
        IS_EX_BrEqual2    <= 1'b0;
        IS_EX_RegWdata2   <= 2'b0;
        IS_EX_MemRead2    <= 1'b0;
        IS_EX_MemWrite2   <= 1'b0;
        IS_EX_RegWrite2   <= 1'b0;
        IS_EX_Mem_be2     <= 1'b0;
        IS_EX_BrCon2      <= 1'b0;
        IS_EX_BrAdd2      <= 1'b0;
        IS_EX_predicted_taken2 <= 1'b0;
        IS_EX_jirl2       <= 1'b0;
        IS_EX_RegDst2     <= 5'b0;
      end
    else if (flush_pipeline) 
      begin
        // 复位时清空IS/EX寄存器
        IS_EX_valid1      <= 1'b0;
        IS_EX_valid2      <= 1'b0;
        IS_EX_PC1         <= 32'b0;
        IS_EX_regdata1_1  <= 32'b0; 
        IS_EX_regdata2_1  <= 32'b0; 
        IS_EX_sign_ext1   <= 32'b0;
        IS_EX_ALUop1      <= 15'b0;
        IS_EX_ALUsrc1_1   <= 1'b0;
        IS_EX_ALUsrc2_1   <= 1'b0;
        IS_EX_PCsrc1      <= 1'b0;
        IS_EX_BrEqual1    <= 1'b0; 
        IS_EX_RegWdata1   <= 2'b0;
        IS_EX_MemWrite1   <= 1'b0;
        IS_EX_MemRead1    <= 1'b0;
        IS_EX_RegWrite1   <= 1'b0;
        IS_EX_BrCon1      <= 1'b0;
        IS_EX_BrAdd1      <= 1'b0;
        IS_EX_predicted_taken1 <= 1'b0;
        IS_EX_jirl1       <= 1'b0;
        IS_EX_RegDst1     <= 5'b0;
        
        IS_EX_PC2         <= 32'b0;
        IS_EX_regdata1_2  <= 32'b0; 
        IS_EX_regdata2_2  <= 32'b0; 
        IS_EX_sign_ext2   <= 32'b0;
        IS_EX_ALUop2      <= 15'b0;
        IS_EX_ALUsrc1_2   <= 1'b0;
        IS_EX_ALUsrc2_2   <= 1'b0;
        IS_EX_PCsrc2      <= 1'b0;
        IS_EX_BrEqual2    <= 1'b0;
        IS_EX_RegWdata2   <= 2'b0;
        IS_EX_MemRead2    <= 1'b0;
        IS_EX_MemWrite2   <= 1'b0;
        IS_EX_RegWrite2   <= 1'b0;
        IS_EX_Mem_be2     <= 1'b0;
        IS_EX_BrCon2      <= 1'b0;
        IS_EX_BrAdd2      <= 1'b0;
        IS_EX_predicted_taken2 <= 1'b0;
        IS_EX_jirl2       <= 1'b0;
        IS_EX_RegDst2     <= 5'b0;
      end 
      else if(!not_stall_pipeline) begin
        if(stall_pipeline[1]) begin
          IS_EX_valid1      <= 1'b0;
          IS_EX_valid2      <= 1'b0;
          IS_EX_PC1         <= 32'b0;
          IS_EX_regdata1_1  <= 32'b0; 
          IS_EX_regdata2_1  <= 32'b0; 
          IS_EX_sign_ext1   <= 32'b0;
          IS_EX_ALUop1      <= 15'b0;
          IS_EX_ALUsrc1_1   <= 1'b0;
          IS_EX_ALUsrc2_1   <= 1'b0;
          IS_EX_PCsrc1      <= 1'b0;
          IS_EX_BrEqual1    <= 1'b0; 
          IS_EX_RegWdata1   <= 2'b0;
          IS_EX_MemWrite1   <= 1'b0;
          IS_EX_MemRead1    <= 1'b0;
          IS_EX_RegWrite1   <= 1'b0;
          IS_EX_BrCon1      <= 1'b0;
          IS_EX_BrAdd1      <= 1'b0;
          IS_EX_predicted_taken1 <= 1'b0;
          IS_EX_jirl1       <= 1'b0;
          IS_EX_RegDst1     <= 5'b0;

          IS_EX_PC2         <= 32'b0;
          IS_EX_regdata1_2  <= 32'b0; 
          IS_EX_regdata2_2  <= 32'b0; 
          IS_EX_sign_ext2   <= 32'b0;
          IS_EX_ALUop2      <= 15'b0;
          IS_EX_ALUsrc1_2   <= 1'b0;
          IS_EX_ALUsrc2_2   <= 1'b0;
          IS_EX_PCsrc2      <= 1'b0;
          IS_EX_BrEqual2    <= 1'b0;
          IS_EX_RegWdata2   <= 2'b0;
          IS_EX_MemRead2    <= 1'b0;
          IS_EX_MemWrite2   <= 1'b0;
          IS_EX_RegWrite2   <= 1'b0;
          IS_EX_Mem_be2     <= 1'b0;
          IS_EX_BrCon2      <= 1'b0;
          IS_EX_BrAdd2      <= 1'b0;
          IS_EX_predicted_taken2 <= 1'b0;
          IS_EX_jirl2       <= 1'b0;
          IS_EX_RegDst2     <= 5'b0;
          end else if(stall_pipeline[0]) begin
          // 如果有周期内RAW依赖、控制依赖或资源冲突，只发射第一条指令，第二条无效
          IS_EX_valid1      <= ID_IS_valid1; // 假设 NOP 为全0
          IS_EX_valid2      <= 1'b0;
          // 第一条指令推进
          IS_EX_PC1         <= ID_IS_PC1;
          IS_EX_regdata1_1  <= IS_forwarded_opA1_data; // 使用旁路后的数据
          IS_EX_regdata2_1  <= IS_forwarded_opB1_data; // 使用旁路后的数据
          IS_EX_sign_ext1   <= ID_IS_sign_ext1;
          IS_EX_ALUop1      <= ID_IS_ALUop1;
          IS_EX_ALUsrc1_1   <= ID_IS_ALUsrc1_1;
          IS_EX_ALUsrc2_1   <= ID_IS_ALUsrc2_1;
          IS_EX_PCsrc1      <= ID_IS_PCsrc1;
          IS_EX_BrEqual1    <= ID_IS_BrEqual1;
          IS_EX_RegWdata1   <= ID_IS_RegWdata1;
          IS_EX_MemRead1    <= ID_IS_MemRead1;
          IS_EX_MemWrite1   <= ID_IS_MemWrite1;
          IS_EX_RegWrite1   <= ID_IS_RegWrite1;
          IS_EX_BrCon1      <= ID_IS_BrCon1;
          IS_EX_BrAdd1      <= ID_IS_BrAdd1;
          IS_EX_Mem_be1     <= ID_IS_Mem_be1;
          IS_EX_predicted_taken1 <= ID_IS_predicted_taken1;
          IS_EX_jirl1       <= ID_IS_jirl1;
          IS_EX_RegDst1     <= ID_IS_RegDst1;

          // 第二条指令无效
          IS_EX_PC2         <= 32'b0;
          IS_EX_regdata1_2  <= 32'b0; 
          IS_EX_regdata2_2  <= 32'b0; 
          IS_EX_sign_ext2   <= 32'b0;
          IS_EX_ALUop2      <= 15'b0;
          IS_EX_ALUsrc1_2   <= 1'b0;
          IS_EX_ALUsrc2_2   <= 1'b0;
          IS_EX_PCsrc2      <= 1'b0;
          IS_EX_BrEqual2    <= 1'b0;
          IS_EX_RegWdata2   <= 2'b0;
          IS_EX_MemWrite2   <= 1'b0;
          IS_EX_MemRead2   <= 1'b0;
          IS_EX_RegWrite2   <= 1'b0;
          IS_EX_BrCon2      <= 1'b0;
          IS_EX_BrAdd2      <= 1'b0;
          IS_EX_Mem_be2     <= 1'b0;
          IS_EX_predicted_taken2 <= 1'b0;
          IS_EX_jirl2       <= 1'b0;
          IS_EX_RegDst2     <= 5'b0;
          end
        end else begin
          // 正常推进，两条指令都发射
          // 修复：IS_EX_valid1/2 应基于 ID_IS_inst1/2 是否为 NOP
          IS_EX_valid1      <= ID_IS_valid1; // 假设 NOP 为全0
          IS_EX_valid2      <= ID_IS_valid2; // 假设 NOP 为全0
          // 第一条指令
          IS_EX_PC1         <= ID_IS_PC1;
          IS_EX_regdata1_1  <= IS_forwarded_opA1_data; // 使用旁路后的数据
          IS_EX_regdata2_1  <= IS_forwarded_opB1_data; // 使用旁路后的数据
          IS_EX_sign_ext1   <= ID_IS_sign_ext1;
          IS_EX_ALUop1      <= ID_IS_ALUop1;
          IS_EX_ALUsrc1_1   <= ID_IS_ALUsrc1_1;
          IS_EX_ALUsrc2_1   <= ID_IS_ALUsrc2_1;
          IS_EX_PCsrc1      <= ID_IS_PCsrc1;
          IS_EX_BrEqual1    <= ID_IS_BrEqual1;
          IS_EX_RegWdata1   <= ID_IS_RegWdata1;
          IS_EX_MemRead1    <= ID_IS_MemRead1;
          IS_EX_MemWrite1   <= ID_IS_MemWrite1;
          IS_EX_RegWrite1   <= ID_IS_RegWrite1;
          IS_EX_BrCon1      <= ID_IS_BrCon1;
          IS_EX_BrAdd1      <= ID_IS_BrAdd1;
          IS_EX_Mem_be1     <= ID_IS_Mem_be1;
          IS_EX_predicted_taken1 <= ID_IS_predicted_taken1;
          IS_EX_jirl1       <= ID_IS_jirl1;
          IS_EX_RegDst1     <= ID_IS_RegDst1;

      // 第二条指令 (仅当有效时才传递数据)
      if (ID_IS_valid2) begin
          IS_EX_PC2         <= ID_IS_PC2;
          IS_EX_regdata1_2  <= IS_forwarded_opA2_data; // 使用旁路后的数据
          IS_EX_regdata2_2  <= IS_forwarded_opB2_data; // 使用旁路后的数据
          IS_EX_sign_ext2   <= ID_IS_sign_ext2;
          IS_EX_ALUop2      <= ID_IS_ALUop2;
          IS_EX_ALUsrc1_2   <= ID_IS_ALUsrc1_2;
          IS_EX_ALUsrc2_2   <= ID_IS_ALUsrc2_2;
          IS_EX_PCsrc2      <= ID_IS_PCsrc2;
          IS_EX_BrEqual2    <= ID_IS_BrEqual2;
          IS_EX_RegWdata2   <= ID_IS_RegWdata2;
          IS_EX_MemRead2    <= ID_IS_MemRead2;
          IS_EX_MemWrite2   <= ID_IS_MemWrite2;
          IS_EX_RegWrite2   <= ID_IS_RegWrite2;
          IS_EX_BrCon2      <= ID_IS_BrCon2;
          IS_EX_BrAdd2      <= ID_IS_BrAdd2;
          IS_EX_Mem_be2     <= ID_IS_Mem_be2;
          IS_EX_predicted_taken2 <= ID_IS_predicted_taken2;
          IS_EX_jirl2       <= ID_IS_jirl2;
          IS_EX_RegDst2     <= ID_IS_RegDst2;
        end else begin // 如果第二条指令无效，则清零其EX阶段的输入
          IS_EX_PC2         <= 32'b0;
          IS_EX_regdata1_2  <= 32'b0;
          IS_EX_regdata2_2  <= 32'b0;
          IS_EX_sign_ext2   <= 32'b0;
          IS_EX_ALUop2      <= 15'b0;
          IS_EX_ALUsrc1_2   <= 1'b0;
          IS_EX_ALUsrc2_2   <= 1'b0;
          IS_EX_PCsrc2      <= 1'b0;
          IS_EX_BrEqual2    <= 1'b0;
          IS_EX_RegWdata2   <= 2'b0;
          IS_EX_MemRead2    <= 1'b0;
          IS_EX_MemWrite2   <= 1'b0;
          IS_EX_RegWrite2   <= 1'b0;
          IS_EX_BrCon2      <= 1'b0;
          IS_EX_BrAdd2      <= 1'b0;
          IS_EX_Mem_be2     <= 1'b0;
          IS_EX_predicted_taken2 <= 1'b0;
          IS_EX_jirl2       <= 1'b0;
          IS_EX_RegDst2     <= 5'b0;
      end
    end
  end
// ========================= 第三阶段：执行阶段 =========================

  // ---------- 第一条指令执行 ----------

  // ALU操作数选择（使用旁路后的数据）
  
  assign alu_src1_1 = IS_EX_ALUsrc1_1 ? IS_EX_PC1 : IS_EX_regdata1_1; // IS_EX_regdata1_1 is already forwarded
  assign alu_src2_1 = IS_EX_ALUsrc2_1 ? IS_EX_sign_ext1 : IS_EX_regdata2_1;   // IS_EX_regdata2_1 is already forwarded

  // ALU运算
  ALU alu1(
        .alucontrol(IS_EX_ALUop1[13:0]),
        .alusource1(alu_src1_1),
        .alusource2(alu_src2_1),
        .alu_result(alu_result1),
        .sign(alu_sign1)
      );


  // ---------- 第二条指令执行 ----------

  // ALU操作数选择（使用旁路后的数据）
  assign alu_src1_2 = IS_EX_ALUsrc1_2 ? IS_EX_PC2 : IS_EX_regdata1_2; // IS_EX_regdata1_2 is already forwarded
  assign alu_src2_2 = IS_EX_ALUsrc2_2 ? IS_EX_sign_ext2 : IS_EX_regdata2_2;   // IS_EX_regdata2_2 is already forwarded

  // ALU运算
  ALU alu2(
        .alucontrol(IS_EX_ALUop2[13:0]),
        .alusource1(alu_src1_2),
        .alusource2(alu_src2_2),
        .alu_result(alu_result2),
        .sign(alu_sign2)    
      );

  Memoryaccess MA1(
      .valid1(IS_EX_valid1),
      .valid2(IS_EX_valid2),
      .Memread1(IS_EX_MemRead1),
      .MemWrite1(IS_EX_MemWrite1),
      .Memread2(IS_EX_MemRead2),
      .MemWrite2(IS_EX_MemWrite2),
      .Mem_be1(IS_EX_Mem_be1),
      .Mem_be2(IS_EX_Mem_be2),
      .regdata1_1(IS_EX_regdata1_1),
      .regdata2_1(IS_EX_regdata2_1),
      .regdata1_2(IS_EX_regdata1_2),
      .regdata2_2(IS_EX_regdata2_2),
      .sign_ext1(IS_EX_sign_ext1),
      .sign_ext2(IS_EX_sign_ext2),
      .data_rd_en(data_rd_en),
      .data_wr_en(data_wr_en),
      .data_addr(data_addr),
      .mem_be_n(mem_be_n),
      .data_data(data_data_out)
  );

  br_unit br1(
  .br_judge_en1(IS_EX_valid1&&IS_EX_PCsrc1),
  .br_judge_en2(IS_EX_valid2&&IS_EX_PCsrc2 ),
  .br_data_in1(alu_src1_1),
  .br_data_in2(alu_src2_1),
  .br_data_in3(alu_src1_2),
  .br_data_in4(alu_src2_2),
  .BrEqual1(IS_EX_BrEqual1),
  .BrEqual2(IS_EX_BrEqual2),
  .BrCon1(IS_EX_BrCon1),
  .BrCon2(IS_EX_BrCon2),
  .BrAdd1(IS_EX_BrAdd1),
  .BrAdd2(IS_EX_BrAdd2),
  .predicted_taken1(IS_EX_predicted_taken1),
  .predicted_taken2(IS_EX_predicted_taken2),
  .isjirl1(IS_EX_jirl1),
  .isjirl2(IS_EX_jirl2),

  .IS_EX_PC1(IS_EX_PC1),
  .IS_EX_PC2(IS_EX_PC2),
  .IS_EX_regdata1_1(IS_EX_regdata1_1),
  .IS_EX_regdata1_2(IS_EX_regdata1_2),
  .IS_EX_sign_ext1(IS_EX_sign_ext1),
  .IS_EX_sign_ext2(IS_EX_sign_ext2),
  .branch_mispredicted(branch_mispredicted),
  .actual_taken(actual_taken),
  .isjirl(isjirl),
  .br_PC(br_PC),
  .br_addr(br_addr)
  );
  //乘法器实例化
  mult_gen_0 mult_gen_inst1 (
    .CLK(clk),
    .SCLR(resetn_pipeline2),
    .A(alu_src1_1),
    .B(alu_src2_1),
    .P(mult_result1)
  );

  mult_gen_0 mult_gen_inst2 (
    .CLK(clk),
    .SCLR(resetn_pipeline2),
    .A(alu_src1_2),
    .B(alu_src2_2),
    .P(mult_result2)
  );

  always@(posedge clk)begin
    if (resetn_pipeline2) begin
      mul_state <= 1'b0;
    end else if (mul_op) begin
      mul_state <= 1'b1;
    end else begin
      mul_state <= 1'b0;
    end
  end
  wire [31:0]jresult1= IS_EX_PC1+32'h4;
  wire [31:0]jresult2= IS_EX_PC2+32'h4;
  // 如果是乘法操作，使用乘法结果
  assign final_result1 = IS_EX_ALUop1[14] ? mult_result1 : 
  IS_EX_RegWdata1[1] ? jresult1 : alu_result1; // 如果是乘法操作，使用乘法结果
  assign final_result2 = IS_EX_ALUop2[14] ? mult_result2 : 
  IS_EX_RegWdata2[1] ? jresult2 : alu_result2; // 如果是乘法操作，使用乘法结果
  assign mul_op=(IS_EX_ALUop1[14]&&IS_EX_valid1)||(IS_EX_ALUop2[14]&&IS_EX_valid2); // 检测是否有乘法操作
  assign mul_stall=mul_op && !mul_state; // 如果有乘法操作且当前状态不是正在执行乘法，则需要等待
  // 添加流水线冲刷信号
  assign flush_pipeline = branch_mispredicted_reg&&!stall_pipeline[3];

always @(posedge clk)
  begin
    if (resetn_pipeline2)
    begin
      // 复位时清空EX/MEM寄存器
      EX_MEM_valid1     <= 1'b0;
      EX_MEM_valid2     <= 1'b0;
      EX_MEM_PC1        <= 32'b0;
      EX_MEM_alu_result1 <= 32'b0;
      EX_MEM_write_data1 <= 32'b0;
      EX_MEM_MemWrite1  <= 1'b0;
      EX_MEM_MemRead1   <= 1'b0;
      EX_MEM_RegWdata1  <= 2'b0;
      EX_MEM_RegWrite1  <= 1'b0;
      EX_MEM_Mem_be1    <= 4'b0;
      EX_MEM_RegDst1    <= 5'b0;
      EX_MEM_PC2        <= 32'b0;
      EX_MEM_alu_result2 <= 32'b0;
      EX_MEM_write_data2 <= 32'b0;
      EX_MEM_MemWrite2  <= 1'b0;
      EX_MEM_MemRead2   <= 1'b0;
      EX_MEM_RegWdata2  <= 2'b0;
      EX_MEM_RegWrite2  <= 1'b0;
      EX_MEM_Mem_be2    <= 1'b0;
      EX_MEM_RegDst2    <= 5'b0;
      branch_mispredicted_reg <= 1'b0;
      isjirl_reg <= 1'b0;
      actual_taken_reg <= 1'b0;
      br_PC_reg <= 1'b0;
      correct_PC_reg <= 1'b0;

      EX_MEM_is_read1 <= 1'b0;
      EX_MEM_is_read2 <= 1'b0;
    end
    else if (flush_pipeline||stall_pipeline[2])
      begin
        // 复位时清空EX/MEM寄存器
        EX_MEM_valid1     <= 1'b0;
        EX_MEM_valid2     <= 1'b0;
        EX_MEM_PC1        <= 32'b0;
        EX_MEM_alu_result1 <= 32'b0;
        EX_MEM_write_data1 <= 32'b0;
        EX_MEM_MemWrite1  <= 1'b0;
        EX_MEM_MemRead1   <= 1'b0;
        EX_MEM_RegWdata1  <= 2'b0;
        EX_MEM_RegWrite1  <= 1'b0;
        EX_MEM_Mem_be1    <= 4'b0;
        EX_MEM_RegDst1    <= 5'b0;
        EX_MEM_PC2        <= 32'b0;
        EX_MEM_alu_result2 <= 32'b0;
        EX_MEM_write_data2 <= 32'b0;
        EX_MEM_MemWrite2  <= 1'b0;
        EX_MEM_MemRead2   <= 1'b0;
        EX_MEM_RegWdata2  <= 2'b0;
        EX_MEM_RegWrite2  <= 1'b0;
        EX_MEM_Mem_be2    <= 1'b0;
        EX_MEM_RegDst2    <= 5'b0;

        branch_mispredicted_reg <= 1'b0;
        isjirl_reg <= 1'b0;
        actual_taken_reg <= 1'b0;
        br_PC_reg <= 32'b0;
        correct_PC_reg <= 1'b0;

        EX_MEM_is_read1 <= 1'b0;
        EX_MEM_is_read2 <= 1'b0;
      end
      else if(!stall_pipeline[3])begin
      // 正常流水线推进
      EX_MEM_valid1     <= IS_EX_valid1;
      EX_MEM_PC1        <= IS_EX_PC1;
      EX_MEM_alu_result1 <= final_result1; // 使用最终结果（可能是乘法结果）
      EX_MEM_MemWrite1  <= IS_EX_MemWrite1;
      EX_MEM_MemRead1   <= IS_EX_MemRead1;
      EX_MEM_RegWdata1  <= IS_EX_RegWdata1;
      EX_MEM_RegWrite1  <= IS_EX_RegWrite1;
      EX_MEM_Mem_be1    <= IS_EX_Mem_be1;
      EX_MEM_RegDst1    <= IS_EX_RegDst1;

      EX_MEM_valid2     <= IS_EX_valid2;
      EX_MEM_PC2        <= IS_EX_PC2;
      EX_MEM_alu_result2 <= final_result2; // 使用最终结果（可能是乘法结果）
      EX_MEM_MemWrite2  <= IS_EX_MemWrite2;
      EX_MEM_MemRead2   <= IS_EX_MemRead2;
      EX_MEM_RegWdata2  <= IS_EX_RegWdata2;
      EX_MEM_RegWrite2  <= IS_EX_RegWrite2;
      EX_MEM_Mem_be2    <= IS_EX_Mem_be2;
      EX_MEM_RegDst2    <= IS_EX_RegDst2;

      correct_PC_reg <= br_addr;
      isjirl_reg <= isjirl;
      actual_taken_reg <= actual_taken;
      br_PC_reg <= br_PC;
      branch_mispredicted_reg <= branch_mispredicted; // 锁存分支预测失败状态
       // 锁存哪条指令实际在读内存
      EX_MEM_is_read1 <= IS_EX_valid1 && IS_EX_MemRead1;
      EX_MEM_is_read2 <= IS_EX_valid2 && IS_EX_MemRead2;
    end
  end

// ========================= 第四阶段：访存阶段 (MEM - SRAM访问) =========================

  // 访存/写回阶段寄存器 (MEM/WB) 更新
always @(posedge clk)
  begin
    if (resetn_pipeline2)
    begin
      // 复位时清空MEM/WB寄存器
      MEM_WB_valid1     <= 1'b0;
      MEM_WB_valid2     <= 1'b0;
      MEM_WB_PC1        <= 32'b0;
      MEM_WB_alu_result1 <= 32'b0;
      MEM_WB_mem_data1  <= 32'b0;
      MEM_WB_RegWdata1  <= 2'b0;
      MEM_WB_RegWrite1  <= 1'b0;
      MEM_WB_RegDst1    <= 5'b0;
      MEM_WB_PC2        <= 32'b0;
      MEM_WB_alu_result2 <= 32'b0;
      MEM_WB_mem_data2  <= 32'b0;
      MEM_WB_RegWdata2  <= 2'b0;
      MEM_WB_RegWrite2  <= 1'b0;
      MEM_WB_RegDst2    <= 5'b0;
    end
    else if(!stall_pipeline[3])
    begin
      // 从 MEM1/MEM2 寄存器获取数据
      MEM_WB_valid1     <= EX_MEM_valid1;
      MEM_WB_PC1        <= EX_MEM_PC1;
      MEM_WB_alu_result1 <= EX_MEM_alu_result1;
      MEM_WB_mem_data1  <= EX_MEM_is_read1 ? data_data_in : 32'b0; // 捕获读出的数据
      MEM_WB_RegWdata1  <= EX_MEM_RegWdata1;
      MEM_WB_RegWrite1  <= EX_MEM_RegWrite1;
      MEM_WB_RegDst1    <= EX_MEM_RegDst1;

      MEM_WB_valid2     <= EX_MEM_valid2;
      MEM_WB_PC2        <= EX_MEM_PC2;
      MEM_WB_alu_result2 <= EX_MEM_alu_result2;
      MEM_WB_mem_data2  <= EX_MEM_is_read2 ? data_data_in : 32'b0; // 捕获读出的数据
      MEM_WB_RegWdata2  <= EX_MEM_RegWdata2;
      MEM_WB_RegWrite2  <= EX_MEM_RegWrite2;
      MEM_WB_RegDst2    <= EX_MEM_RegDst2;
    end
  end
// ========================= 第五阶段：写回阶段 =========================

  // 第一条指令写回数据计算（使用MEM_WB寄存器）
  assign regwdata1 = (MEM_WB_RegWdata1 == 2'd2) ? (MEM_WB_PC1 + 32'h4) :
         (MEM_WB_RegWdata1 == 2'd1) ? MEM_WB_mem_data1 : MEM_WB_alu_result1;

  // 第二条指令写回数据计算
  assign regwdata2 = (MEM_WB_RegWdata2 == 2'd2) ? (MEM_WB_PC2 + 32'h4) :
         (MEM_WB_RegWdata2 == 2'd1) ? MEM_WB_mem_data2 : MEM_WB_alu_result2;




  // The always block for IS_EX registers follows this.
// assign debug1 = ID_IS_inst1;
// assign debug2 = ID_IS_inst2;
// assign debug3 = MEM1_MEM2_PC1;
// assign debug4 = MEM1_MEM2_PC2;

// assign debug5 = EX_MEM_PC1;
// assign debug6 = EX_MEM_PC2;
// assign debug7 = stall_pipeline;
// assign debug8 = EX_MEM_MemRead1;


endmodule

