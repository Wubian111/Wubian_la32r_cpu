// 优化后的并行转发单元
module ForwardingUnit(
    // 保持你原有的接口不变
    input  wire        IS_EX_valid1,
    input  wire        IS_EX_valid2,
    input  wire        EX_MEM_valid1,
    input  wire        EX_MEM_valid2,
    input  wire        MEM_WB_valid1,
    input  wire        MEM_WB_valid2,
    
    input  wire [4:0]  IS_EX_RegDst1,
    input  wire [4:0]  IS_EX_RegDst2,
    input  wire [4:0]  EX_MEM_RegDst1,
    input  wire [4:0]  EX_MEM_RegDst2,
    input  wire [4:0]  MEM_WB_RegDst1,
    input  wire [4:0]  MEM_WB_RegDst2,

    input  wire        IS_EX_RegWrite1,
    input  wire        IS_EX_RegWrite2,
    input  wire        EX_MEM_RegWrite1,
    input  wire        EX_MEM_RegWrite2,
    input  wire        MEM_WB_RegWrite1,
    input  wire        MEM_WB_RegWrite2,

    input  wire [1:0]  IS_EX_RegWdata1,
    input  wire [1:0]  IS_EX_RegWdata2,
    input  wire [1:0]  EX_MEM_RegWdata1,
    input  wire [1:0]  EX_MEM_RegWdata2,
    input  wire [1:0]  MEM_WB_RegWdata1,
    input  wire [1:0]  MEM_WB_RegWdata2,

    input  wire [4:0]  ID_IS_rs1_1,
    input  wire [4:0]  ID_IS_rs2_1,
    input  wire [4:0]  ID_IS_rs1_2,
    input  wire [4:0]  ID_IS_rs2_2,
    input  wire        ID_IS_use_latched_A1,
    input  wire        ID_IS_use_latched_B1,
    input  wire        ID_IS_use_latched_A2,
    input  wire        ID_IS_use_latched_B2,
    input  wire [31:0] latched_forward_data_A1,
    input  wire [31:0] latched_forward_data_B1,
    input  wire [31:0] latched_forward_data_A2,
    input  wire [31:0] latched_forward_data_B2,

    input  wire [31:0] ID_IS_regdata1_1,
    input  wire [31:0] ID_IS_regdata2_1,
    input  wire [31:0] ID_IS_regdata1_2,
    input  wire [31:0] ID_IS_regdata2_2,
    input  wire [31:0] EX_current_forward_data1_val,
    input  wire [31:0] EX_current_forward_data2_val,
    input  wire [31:0] EX_MEM_forward_data1_val,
    input  wire [31:0] EX_MEM_forward_data2_val,
    input  wire [31:0] MEM_WB_forward_data1_val,
    input  wire [31:0] MEM_WB_forward_data2_val,
    
    output wire IS_A1_useforward,
    output wire IS_B1_useforward,
    output wire IS_A2_useforward,
    output wire IS_B2_useforward,
    output wire [31:0] IS_forwarded_opA1_data,
    output wire [31:0] IS_forwarded_opB1_data,
    output wire [31:0] IS_forwarded_opA2_data,
    output wire [31:0] IS_forwarded_opB2_data
);

// ==================== 关键优化1：预计算有效信号 ====================
// 将复杂的有效性判断分解为更简单的并行信号
wire src5_valid = IS_EX_valid2 && IS_EX_RegWrite2 && !IS_EX_RegWdata2[0];
wire src4_valid = IS_EX_valid1 && IS_EX_RegWrite1 && !IS_EX_RegWdata1[0];
wire src3_valid = EX_MEM_valid2 && EX_MEM_RegWrite2 && !EX_MEM_RegWdata2[0];
wire src2_valid = EX_MEM_valid1 && EX_MEM_RegWrite1 && !EX_MEM_RegWdata1[0];
wire src1_valid = MEM_WB_valid2 && MEM_WB_RegWrite2;
wire src0_valid = MEM_WB_valid1 && MEM_WB_RegWrite1;

// ==================== 关键优化2：简化寄存器匹配 ====================
// 使用更高效的比较器
wire a1_match5 = (IS_EX_RegDst2 == ID_IS_rs1_1) && src5_valid && (IS_EX_RegDst2 != 5'd0);
wire a1_match4 = (IS_EX_RegDst1 == ID_IS_rs1_1) && src4_valid && (IS_EX_RegDst1 != 5'd0);
wire a1_match3 = (EX_MEM_RegDst2 == ID_IS_rs1_1) && src3_valid && (EX_MEM_RegDst2 != 5'd0);
wire a1_match2 = (EX_MEM_RegDst1 == ID_IS_rs1_1) && src2_valid && (EX_MEM_RegDst1 != 5'd0);
wire a1_match1 = (MEM_WB_RegDst2 == ID_IS_rs1_1) && src1_valid && (MEM_WB_RegDst2 != 5'd0);
wire a1_match0 = (MEM_WB_RegDst1 == ID_IS_rs1_1) && src0_valid && (MEM_WB_RegDst1 != 5'd0);

wire b1_match5 = (IS_EX_RegDst2 == ID_IS_rs2_1) && src5_valid && (IS_EX_RegDst2 != 5'd0);
wire b1_match4 = (IS_EX_RegDst1 == ID_IS_rs2_1) && src4_valid && (IS_EX_RegDst1 != 5'd0);
wire b1_match3 = (EX_MEM_RegDst2 == ID_IS_rs2_1) && src3_valid && (EX_MEM_RegDst2 != 5'd0);
wire b1_match2 = (EX_MEM_RegDst1 == ID_IS_rs2_1) && src2_valid && (EX_MEM_RegDst1 != 5'd0);
wire b1_match1 = (MEM_WB_RegDst2 == ID_IS_rs2_1) && src1_valid && (MEM_WB_RegDst2 != 5'd0);
wire b1_match0 = (MEM_WB_RegDst1 == ID_IS_rs2_1) && src0_valid && (MEM_WB_RegDst1 != 5'd0);

wire a2_match5 = (IS_EX_RegDst2 == ID_IS_rs1_2) && src5_valid && (IS_EX_RegDst2 != 5'd0);
wire a2_match4 = (IS_EX_RegDst1 == ID_IS_rs1_2) && src4_valid && (IS_EX_RegDst1 != 5'd0);
wire a2_match3 = (EX_MEM_RegDst2 == ID_IS_rs1_2) && src3_valid && (EX_MEM_RegDst2 != 5'd0);
wire a2_match2 = (EX_MEM_RegDst1 == ID_IS_rs1_2) && src2_valid && (EX_MEM_RegDst1 != 5'd0);
wire a2_match1 = (MEM_WB_RegDst2 == ID_IS_rs1_2) && src1_valid && (MEM_WB_RegDst2 != 5'd0);
wire a2_match0 = (MEM_WB_RegDst1 == ID_IS_rs1_2) && src0_valid && (MEM_WB_RegDst1 != 5'd0);

wire b2_match5 = (IS_EX_RegDst2 == ID_IS_rs2_2) && src5_valid && (IS_EX_RegDst2 != 5'd0);
wire b2_match4 = (IS_EX_RegDst1 == ID_IS_rs2_2) && src4_valid && (IS_EX_RegDst1 != 5'd0);
wire b2_match3 = (EX_MEM_RegDst2 == ID_IS_rs2_2) && src3_valid && (EX_MEM_RegDst2 != 5'd0);
wire b2_match2 = (EX_MEM_RegDst1 == ID_IS_rs2_2) && src2_valid && (EX_MEM_RegDst1 != 5'd0);
wire b2_match1 = (MEM_WB_RegDst2 == ID_IS_rs2_2) && src1_valid && (MEM_WB_RegDst2 != 5'd0);
wire b2_match0 = (MEM_WB_RegDst1 == ID_IS_rs2_2) && src0_valid && (MEM_WB_RegDst1 != 5'd0);

// ==================== 关键优化3：扁平化优先级逻辑 ====================
// 避免深层嵌套，使用扁平的三元选择器
// 这是关键：将4层逻辑减少到2层！

// A1数据选择 - 扁平化优先级
assign IS_forwarded_opA1_data = 
    a1_match5 ? EX_current_forward_data2_val :
    a1_match4 ? EX_current_forward_data1_val :
    a1_match3 ? EX_MEM_forward_data2_val :
    a1_match2 ? EX_MEM_forward_data1_val :
    a1_match1 ? MEM_WB_forward_data2_val :
    a1_match0 ? MEM_WB_forward_data1_val :
    ID_IS_use_latched_A1 ? latched_forward_data_A1 :
    ID_IS_regdata1_1;

// B1数据选择
assign IS_forwarded_opB1_data = 
    b1_match5 ? EX_current_forward_data2_val :
    b1_match4 ? EX_current_forward_data1_val :
    b1_match3 ? EX_MEM_forward_data2_val :
    b1_match2 ? EX_MEM_forward_data1_val :
    b1_match1 ? MEM_WB_forward_data2_val :
    b1_match0 ? MEM_WB_forward_data1_val :
    ID_IS_use_latched_B1 ? latched_forward_data_B1 :
    ID_IS_regdata2_1;

// A2数据选择
assign IS_forwarded_opA2_data = 
    a2_match5 ? EX_current_forward_data2_val :
    a2_match4 ? EX_current_forward_data1_val :
    a2_match3 ? EX_MEM_forward_data2_val :
    a2_match2 ? EX_MEM_forward_data1_val :
    a2_match1 ? MEM_WB_forward_data2_val :
    a2_match0 ? MEM_WB_forward_data1_val :
    ID_IS_use_latched_A2 ? latched_forward_data_A2 :
    ID_IS_regdata1_2;

// B2数据选择
assign IS_forwarded_opB2_data = 
    b2_match5 ? EX_current_forward_data2_val :
    b2_match4 ? EX_current_forward_data1_val :
    b2_match3 ? EX_MEM_forward_data2_val :
    b2_match2 ? EX_MEM_forward_data1_val :
    b2_match1 ? MEM_WB_forward_data2_val :
    b2_match0 ? MEM_WB_forward_data1_val :
    ID_IS_use_latched_B2 ? latched_forward_data_B2 :
    ID_IS_regdata2_2;

// ==================== 关键优化4：并行转发标志检测 ====================
// 使用简单的OR逻辑
assign IS_A1_useforward = a1_match5 | a1_match4 | a1_match3 | a1_match2 | a1_match1 | a1_match0;
assign IS_B1_useforward = b1_match5 | b1_match4 | b1_match3 | b1_match2 | b1_match1 | b1_match0;
assign IS_A2_useforward = a2_match5 | a2_match4 | a2_match3 | a2_match2 | a2_match1 | a2_match0;
assign IS_B2_useforward = b2_match5 | b2_match4 | b2_match3 | b2_match2 | b2_match1 | b2_match0;

endmodule