module br_unit (
  input br_judge_en1,
  input br_judge_en2,
  input [31:0]br_data_in1,
  input [31:0]br_data_in2,
  input [31:0]br_data_in3,
  input [31:0]br_data_in4,
  input BrEqual1,
  input BrEqual2,
  input BrCon1,
  input BrCon2,
  input BrAdd1,
  input BrAdd2,
  input predicted_taken1,
  input predicted_taken2,
  input isjirl1,
  input isjirl2,

  input [31:0] IS_EX_PC1,
  input [31:0] IS_EX_PC2,
  input [31:0] IS_EX_regdata1_1,
  input [31:0] IS_EX_regdata1_2,
  input [31:0] IS_EX_sign_ext1,
  input [31:0] IS_EX_sign_ext2,
  output branch_mispredicted,
  output actual_taken,
  output isjirl,
  output [31:0] br_PC,
  output [31:0] br_addr
);
wire [31:0]br_addr1;
wire [31:0]br_addr2;
wire [31:0]result1;
wire [31:0]result2;
wire branch_mispredicted1;
wire branch_mispredicted2;
wire [31:0] next_inst1;
wire [31:0] next_inst2;

assign br_addr1 = BrAdd1 ? (IS_EX_regdata1_1 + IS_EX_sign_ext1) :IS_EX_PC1 + IS_EX_sign_ext1 ; 
assign br_addr2 = BrAdd2 ? (IS_EX_regdata1_2 + IS_EX_sign_ext2) : IS_EX_PC2 + IS_EX_sign_ext2;
assign next_inst1 = IS_EX_PC1 + 32'h4; // 下一条指令地址
assign next_inst2 = IS_EX_PC2 + 32'h4; // 下一条指令地址

assign result1 = br_data_in1-br_data_in2;
assign result2 = br_data_in3-br_data_in4;

wire sign1=(!result1)?0:1;
wire sign2=(!result2)?0:1;

// 采用假定分支总失败策略，PC总是指向下一条顺序指令
  // wire [31:0] EX_nextPC; // 已提前声明
wire branch_taken1 =  ((BrEqual1~^sign1)||BrCon1); // 第一条指令是分支指令且跳转
wire branch_taken2 =  ((BrEqual2~^sign2)||BrCon2); // 第二条指令是分支指令且跳转

assign branch_mispredicted1 = br_judge_en1 && (branch_taken1^predicted_taken1);
assign branch_mispredicted2 = br_judge_en2 && (branch_taken2^predicted_taken2);

  // 假定分支总失败策略：总是取顺序下一条指令
  // 使用 IS_EX_PC1 作为基准计算下一顺序PC
  // 当IS_EX阶段无效时，EX_nextPC应使PC顺序前进 (PC + 8)，而不是取当前PC值

  // 添加分支预测失败检测逻辑 (当分支实际发生跳转时，预测失败)
  assign branch_mispredicted = branch_mispredicted1 || branch_mispredicted2;
  assign actual_taken = (br_judge_en1 && branch_taken1) || (br_judge_en2 && branch_taken2);

  // 分支预测失败时的正确PC值 (分支实际跳转的目标地址)
  assign br_addr = branch_mispredicted1 ? (branch_taken1 ? br_addr1 : next_inst1) :
       branch_mispredicted2 ? (branch_taken2 ? br_addr2 : next_inst2) :
       32'h0; // 默认值，避免悬空
  assign br_PC = branch_mispredicted1 ? IS_EX_PC1 :
       branch_mispredicted2 ? IS_EX_PC2 :
       32'h0; // 默认值，避免悬空
  assign isjirl = isjirl1 || isjirl2;
endmodule