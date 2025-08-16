// =============================================================================
// LoongArch双发射超标量流水线冒险检测单元
// =============================================================================
// 功能描述：
//   1. 检测双发射指令间的各类数据相关（RAW、控制相关、资源相关）
//   2. 检测Load-Use数据相关并控制流水线暂停
//   3. 支持立即数操作数的特殊处理
//   4. 实现零寄存器（r0）的特殊处理逻辑
// 
// 数据相关类型：
//   - 真数据相关（RAW）：指令1写寄存器，指令2读同一寄存器
//   - Load-Use相关：加载指令结果被紧接着的指令使用
//   - 控制相关：分支指令影响后续指令执行
//   - 资源相关：两条指令竞争同一硬件资源（如内存端口）
// =============================================================================

module HazardDetectionUnit (
    // =========================== ID S阶段输入信号 ===========================
    input wire ID_IS_valid1 ,         // ID S阶段第一条指令槽是否有效
    input wire ID_IS_valid2 ,         // ID S阶段第二条指令槽是否有效

    // ID S阶段指令1控制信号
    input wire [4:0]  ID_IS_rs1_1,  // ID S阶段第一条指令源寄存器1
    input wire [4:0]  ID_IS_rs2_1,  // ID S阶段第一条指令源寄存器2
    input wire ID_IS_RegWrite1,        // 指令1是否写寄存器
    input wire [4:0] ID_IS_RegDst1,    // 指令1的目标寄存器号
    input wire ID_IS_is_branch1,       // 指令1是否为分支指令（来自PCsrc信号）
    input wire ID_IS_is_imm_operand_for_rs2_inst1, // 指令1的rs2是否为立即数操作数
    input wire ID_IS_is_mem_op1,       // 指令1是否为内存操作（加载/存储）
    
    // ID S阶段指令2控制信号
    input wire [4:0]  ID_IS_rs1_2,  // ID S阶段第二条指令源寄存器1
    input wire [4:0]  ID_IS_rs2_2,  // ID S阶段第二条指令源寄存器2
    input wire ID_IS_RegWrite2,        // 指令2是否写寄存器
    input wire [4:0] ID_IS_RegDst2,    // 指令2的目标寄存器号
    input wire ID_IS_is_imm_operand_for_rs2_inst2, // 指令2的rs2是否为立即数操作数
    input wire ID_IS_is_mem_op2,       // 指令2是否为内存操作（加载/存储）    
     // =========================== IS_EX阶段输入信号 ===========================
    input wire IS_EX_valid1,         // IS_EX阶段指令1是否有效
    input wire IS_EX_MemRead1,      // IS_EX阶段指令1是否为内存读操作
    input wire [4:0] IS_EX_RegDst1,        // IS_EX阶段指令1的目标寄存器号

    input wire IS_EX_valid2,         // IS_EX阶段指令2是否有效
    input wire IS_EX_MemRead2,      // IS_EX阶段指令2是否为内存读操作
    input wire [4:0] IS_EX_RegDst2,        // IS_EX阶段指令2的目标寄存器号

    // =========================== EX/MEM阶段输入信号 ==========================
    input wire EX_MEM_valid1,        // EX_MEM阶段指令1是否有效
    input wire EX_MEM_MemRead1,      // EX_MEM阶段指令1是否为内存读操作
    input wire [4:0] EX_MEM_RegDst1, // EX_MEM阶段指令1的目标寄存器号

    input wire EX_MEM_valid2,        // EX_MEM阶段指令2是否有效
    input wire EX_MEM_MemRead2,      // EX_MEM阶段指令2是否为内存读操作
    input wire [4:0] EX_MEM_RegDst2, // EX_MEM阶段指令2的目标寄存器号

    input wire [1:0] EX_MEM_ram_inst_select, // MEM1/MEM2阶段访问的RAM指令
    // ============================ 输出控制信号 ============================
    output wire o_stall_pipeline_due_to_load_use, // 由于load-use冲突而暂停流水线
    output wire o_issue_only_inst1,               // 只发射第一条指令（存在数据相关时）
    
    // ============================ 调试输出信号 ============================
    output wire o_debug_data_hazard,    // 调试：检测到数据相关
    output wire o_debug_control_hazard, // 调试：检测到控制相关
    output wire o_debug_resource_hazard,// 调试：检测到资源相关
    output wire o_debug_load_use_hazard // 调试：检测到Load-Use相关
);    // =============================================================================
    // 第一部分：译码阶段（ID S）数据相关检测
    // =============================================================================
    // 检测同一周期内两条指令之间的数据相关，用于控制指令发射

   
    // ----------------------------- 真数据相关（RAW）检测 -----------------------------
    // 条件：指令1写寄存器 && 目标寄存器非零 && 指令2读同一寄存器
    
    // 指令1写入的寄存器被指令2的rs1读取
    wire raw_hazard_rs1 = ID_IS_valid1 && ID_IS_valid2 &&      // 两条指令都有效
                          ID_IS_RegWrite1 &&                        // 指令1写寄存器
                          (ID_IS_RegDst1 != 5'd0) &&               // 目标寄存器非零（避免写入r0）
                          (ID_IS_RegDst1 == ID_IS_rs1_2);      // 寄存器号匹配

    // 指令1写入的寄存器被指令2的rs2读取（考虑立即数情况）
    wire raw_hazard_rs2 = ID_IS_valid1 && ID_IS_valid2 &&      // 两条指令都有效
                          ID_IS_RegWrite1 &&                       // 指令1写寄存器
                          (ID_IS_RegDst1 != 5'd0) &&               // 目标寄存器非零
                          (ID_IS_RegDst1 == ID_IS_rs2_2);      // 寄存器号匹配 

    //  // ----------------------------- 输出相关（WAW）检测 -----------------------------
    // // 条件：指令1写寄存器 && 目标寄存器非零 && 指令2写同一寄存器
    // wire waw_hazard = ID_IS_valid1 && ID_IS_valid2 &&      // 两条指令都有效
    //                   ID_IS_RegWrite1 &&                       // 指令1写寄存器
    //                   (ID_IS_RegDst1 != 5'd0) &&               // 目标寄存器非零（避免写入r0）
    //                   (ID_IS_RegDst1 == ID_IS_RegDst2);       // 寄存器号匹配
    // // ----------------------------- 反相关（WAR）检测 -----------------------------
    // wire war_hazard_rs1 = ID_IS_valid1 && ID_IS_valid2 &&      // 两条指令都有效
    //                   ID_IS_RegWrite2 &&                        // 指令2写寄存器
    //                   (ID_IS_RegDst2 != 5'd0) &&               // 目标寄存器非零（避免写入r0）
    //                   (ID_IS_RegDst2 == ID_IS_rs1_1 ); // 寄存器号匹配

    // wire war_hazard_rs2 = ID_IS_valid1 && ID_IS_valid2 &&      // 两条指令都有效
    //                   ID_IS_RegWrite2 &&                        // 指令2写寄存器
    //                   (ID_IS_RegDst2 != 5'd0) &&               // 目标寄存器非零（避免写入r0）
    //                   (ID_IS_RegDst2 == ID_IS_rs2_1 ); // 寄存器号匹配

    // 综合数据相关检测
    wire data_hazard = raw_hazard_rs1 || raw_hazard_rs2;

    // ----------------------------- 控制相关检测 -----------------------------
    // 当指令1为分支指令时，指令2的执行可能受影响
    wire control_hazard = ID_IS_valid1 && ID_IS_valid2 &&      // 两条指令都有效
                         ID_IS_is_branch1;                         // 指令1是分支指令
    
    // ----------------------------- 资源相关检测 -----------------------------
    // 当两条指令都要访问内存时产生资源竞争
    wire resource_hazard = ID_IS_valid1 && ID_IS_valid2 &&     // 两条指令都有效
                          ID_IS_is_mem_op1 && ID_IS_is_mem_op2;    // 都是内存操作
    
    // =============================================================================
    // 第二部分：Load-Use数据相关检测
    // =============================================================================
    // 检测后续流水线中的加载指令结果是否被ID S阶段的指令使用。
    // 只要Load指令还未完成MEM2阶段，就必须暂停流水线。
    // --- 子部分 2.1: IS/EX vs ID/IS (暂停条件3) ---
    // EX阶段的Load指令，其结果被ID/IS阶段的指令使用 -> 暂停
    wire load_use_is_ex_1_to_id_is_1_rs1 = IS_EX_valid1  && IS_EX_MemRead1  && (IS_EX_RegDst1  != 5'd0) && (IS_EX_RegDst1  == ID_IS_rs1_1 );
    wire load_use_is_ex_1_to_id_is_1_rs2 = IS_EX_valid1  && IS_EX_MemRead1  && (IS_EX_RegDst1  != 5'd0) && (IS_EX_RegDst1  == ID_IS_rs2_1 )&& !ID_IS_is_imm_operand_for_rs2_inst1;
    wire load_use_is_ex_1_to_id_is_2_rs1 = IS_EX_valid1  && IS_EX_MemRead1  && (IS_EX_RegDst1  != 5'd0) && (IS_EX_RegDst1  == ID_IS_rs1_2 );
    wire load_use_is_ex_1_to_id_is_2_rs2 = IS_EX_valid1  && IS_EX_MemRead1  && (IS_EX_RegDst1  != 5'd0) && (IS_EX_RegDst1  == ID_IS_rs2_2 ) && !ID_IS_is_imm_operand_for_rs2_inst2;

    wire load_use_is_ex_2_to_id_is_1_rs1 = IS_EX_valid2  && IS_EX_MemRead2  && (IS_EX_RegDst2  != 5'd0) && (IS_EX_RegDst2  == ID_IS_rs1_1 );
    wire load_use_is_ex_2_to_id_is_1_rs2 = IS_EX_valid2  && IS_EX_MemRead2  && (IS_EX_RegDst2  != 5'd0) && (IS_EX_RegDst2  == ID_IS_rs2_1 )&& !ID_IS_is_imm_operand_for_rs2_inst1;
    wire load_use_is_ex_2_to_id_is_2_rs1 = IS_EX_valid2  && IS_EX_MemRead2  && (IS_EX_RegDst2  != 5'd0) && (IS_EX_RegDst2  == ID_IS_rs1_2 );
    wire load_use_is_ex_2_to_id_is_2_rs2 = IS_EX_valid2  && IS_EX_MemRead2  && (IS_EX_RegDst2  != 5'd0) && (IS_EX_RegDst2  == ID_IS_rs2_2 ) && !ID_IS_is_imm_operand_for_rs2_inst2;

    // --- 子部分 2.2: EX/MEM vs ID/IS (暂停条件2) ---
    // MEM1阶段的Load指令，其结果被ID/IS阶段的指令使用 -> 暂停
    wire load_use_ex_mem_1_to_id_is_1_rs1 = EX_MEM_valid1  && EX_MEM_MemRead1  && (EX_MEM_RegDst1  != 5'd0) && (EX_MEM_RegDst1  == ID_IS_rs1_1 );
    wire load_use_ex_mem_1_to_id_is_1_rs2 = EX_MEM_valid1  && EX_MEM_MemRead1  && (EX_MEM_RegDst1  != 5'd0) && (EX_MEM_RegDst1  == ID_IS_rs2_1 )&& !ID_IS_is_imm_operand_for_rs2_inst1;
    wire load_use_ex_mem_1_to_id_is_2_rs1 = EX_MEM_valid1  && EX_MEM_MemRead1  && (EX_MEM_RegDst1  != 5'd0) && (EX_MEM_RegDst1  == ID_IS_rs1_2 );
    wire load_use_ex_mem_1_to_id_is_2_rs2 = EX_MEM_valid1  && EX_MEM_MemRead1  && (EX_MEM_RegDst1  != 5'd0) && (EX_MEM_RegDst1  == ID_IS_rs2_2 ) && !ID_IS_is_imm_operand_for_rs2_inst2;
    
    wire load_use_ex_mem_2_to_id_is_1_rs1 = EX_MEM_valid2  && EX_MEM_MemRead2  && (EX_MEM_RegDst2  != 5'd0) && (EX_MEM_RegDst2  == ID_IS_rs1_1 );
    wire load_use_ex_mem_2_to_id_is_1_rs2 = EX_MEM_valid2  && EX_MEM_MemRead2  && (EX_MEM_RegDst2  != 5'd0) && (EX_MEM_RegDst2  == ID_IS_rs2_1 )&& !ID_IS_is_imm_operand_for_rs2_inst1;
    wire load_use_ex_mem_2_to_id_is_2_rs1 = EX_MEM_valid2  && EX_MEM_MemRead2  && (EX_MEM_RegDst2  != 5'd0) && (EX_MEM_RegDst2  == ID_IS_rs1_2 );
    wire load_use_ex_mem_2_to_id_is_2_rs2 = EX_MEM_valid2  && EX_MEM_MemRead2  && (EX_MEM_RegDst2  != 5'd0) && (EX_MEM_RegDst2  == ID_IS_rs2_2 ) && !ID_IS_is_imm_operand_for_rs2_inst2;


    // 综合所有Load-Use冲突检测
    wire load_use_hazard = 
        load_use_is_ex_1_to_id_is_1_rs1 || load_use_is_ex_1_to_id_is_1_rs2 ||
        load_use_is_ex_1_to_id_is_2_rs1 || load_use_is_ex_1_to_id_is_2_rs2 ||
        load_use_is_ex_2_to_id_is_1_rs1 || load_use_is_ex_2_to_id_is_1_rs2 ||
        load_use_is_ex_2_to_id_is_2_rs1 || load_use_is_ex_2_to_id_is_2_rs2 ||
        load_use_ex_mem_1_to_id_is_1_rs1 || load_use_ex_mem_1_to_id_is_1_rs2 ||
        load_use_ex_mem_1_to_id_is_2_rs1 || load_use_ex_mem_1_to_id_is_2_rs2 ||
        load_use_ex_mem_2_to_id_is_1_rs1 || load_use_ex_mem_2_to_id_is_1_rs2 ||
        load_use_ex_mem_2_to_id_is_2_rs1 || load_use_ex_mem_2_to_id_is_2_rs2;

    // =============================================================================
    // 第三部分：输出信号赋值
    // =============================================================================
    
    // 当存在任何load-use冲突时暂停流水线
    assign o_stall_pipeline_due_to_load_use = load_use_hazard;
    
    // 当存在数据相关、控制相关或资源相关时，只发射第一条指令
    assign o_issue_only_inst1 = (data_hazard || control_hazard || resource_hazard)&&!load_use_hazard;

    // =============================================================================
    // 第四部分：调试信号输出
    // =============================================================================
    
    // 调试输出：各类相关的检测结果
    assign o_debug_data_hazard    = data_hazard;      // 真数据相关（RAW）
    assign o_debug_control_hazard = control_hazard;   // 控制相关
    assign o_debug_resource_hazard = resource_hazard; // 资源相关
    assign o_debug_load_use_hazard = load_use_hazard; // Load-Use相关
endmodule
