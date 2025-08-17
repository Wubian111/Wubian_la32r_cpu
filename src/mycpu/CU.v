`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// 公司：
// 工程师：
//
// 创建日期：2025/03/25 14:53:52
// 设计名称：
// 模块名称：CU
// 项目名称：
// 目标器件：
// 工具版本：
// 描述：
//
// 依赖项：
//
// 修订：
// 修订 0.01 - 文件创建
// 附加注释：
//
//////////////////////////////////////////////////////////////////////////////////

module CU(
    input [16:0]opcode,
    output RegDst,
    output RegWrite,
    output ALUsrc1,
    output ALUsrc2,
    output PCsrc,
    output BrEqual,
    output Memread,
    output MemWrite,
    output BrCon,
    output BrAdd,
    output Mem_be,//操作字类型
    output isjirl,
    output [1:0]RegWdata,
    output [6:0]typejudge,
    output [14:0]ALUop
  );

  wire inst_add_w, inst_sub_w, inst_and, inst_or, inst_xor, inst_mul_w,
       inst_LU12i_w,
       inst_slli_w, inst_srli_w, inst_srai_w,
       inst_sll_w, inst_srl_w, inst_sra_w, 
       inst_slt, inst_sltu, inst_slti, inst_sltui, 
       inst_beq, inst_bne, inst_blt, inst_bltu, inst_bge, inst_bgeu,  
       inst_ld_w, inst_st_w, inst_ld_b, inst_st_b,
       inst_b, inst_bl, inst_jirl,
       inst_addi_w, inst_andi, inst_ori,
       inst_PCaddu12i,inst_unknown;



  localparam OPC_ADD_W_PATT   = 17'b000000000_00100000;
  localparam OPC_SUB_W_PATT   = 17'b000000000_00100010;
  localparam OPC_AND_PATT     = 17'b000000000_00101001;
  localparam OPC_OR_PATT      = 17'b000000000_00101010;
  localparam OPC_XOR_PATT     = 17'b000000000_00101011;
  localparam OPC_MUL_W_SIG    = 17'b000000000_00111000;         
   
  localparam OPC_SLLI_W_PATT  = 17'b000000000_10000001;
  localparam OPC_SRLI_W_PATT  = 17'b000000000_10001001;

 
  localparam OPC_ADDI_W_SIG  = 10'b0000001010;
  localparam OPC_ANDI_SIG    = 10'b0000001101;

  localparam OPC_ORI_SIG     = 10'b0000001110;

  localparam OPC_LU12I_W_SIG = 7'b0001010;

  localparam OPC_BEQ_SIG     = 6'b010110;
  localparam OPC_BNE_SIG     = 6'b010111;
  localparam OPC_B_SIG       = 6'b010100;
  localparam OPC_BL_SIG      = 6'b010101;
  localparam OPC_JIRL_SIG    = 6'b010011;

  // 示例：LD.W (ISA 10位 `0010100010`)
  // 假设这10位在 opcode[16:7]
  localparam OPC_LD_W_SIG    = 10'b0010100010;
  localparam OPC_ST_W_SIG    = 10'b0010100110;
  localparam OPC_LD_B_SIG    = 10'b0010100000;
  localparam OPC_ST_B_SIG    = 10'b0010100100;

  // 示例：PCADDU12I (ISA 7位 `0001110`)
  // 假设这7位在 opcode[16:10]
  localparam OPC_PCADDU12I_SIG = 7'b0001110;

  //添加更多指令的操作码定义
  localparam OPC_SLL_W_PATT   = 17'b000000000_00101110;  // SLL.W
  localparam OPC_SRL_W_PATT   = 17'b000000000_00101111;  // SRL.W
  localparam OPC_SRA_W_PATT   = 17'b000000000_00110000;  // SRA.W
  localparam OPC_SRAI_W_PATT  = 17'b000000000_10010001;  // SRAI.W
  
  localparam OPC_SLT_PATT     = 17'b000000000_00100100;  // SLT
  localparam OPC_SLTU_PATT    = 17'b000000000_00100101;  // SLTU
  localparam OPC_SLTI_SIG     = 10'b0000001000;          // SLTI (10位)
  localparam OPC_SLTUI_SIG    = 10'b0000001001;          // SLTUI (10位)
  
  localparam OPC_BLT_SIG      = 6'b011000;               // BLT (6位)
  localparam OPC_BLTU_SIG     = 6'b011010;               // BLTU (6位)
  localparam OPC_BGE_SIG      = 6'b011001;               // BGE (6位)
  localparam OPC_BGEU_SIG     = 6'b011011;               // BGEU (6位)

  // R-型指令 
  assign inst_add_w   = (opcode == OPC_ADD_W_PATT);
  assign inst_sub_w   = (opcode == OPC_SUB_W_PATT);
  assign inst_and     = (opcode == OPC_AND_PATT);
  assign inst_or      = (opcode == OPC_OR_PATT);
  assign inst_xor     = (opcode == OPC_XOR_PATT);
  assign inst_mul_w   = (opcode == OPC_MUL_W_SIG);
  assign inst_slt      = (opcode == OPC_SLT_PATT);
  assign inst_sltu     = (opcode == OPC_SLTU_PATT);
  assign inst_slti     = (opcode[16:7] == OPC_SLTI_SIG);
  assign inst_sltui    = (opcode[16:7] == OPC_SLTUI_SIG);
  // 移位指令 
  assign inst_slli_w  = (opcode == OPC_SLLI_W_PATT);
  assign inst_srli_w  = (opcode == OPC_SRLI_W_PATT);
  assign inst_sll_w   = (opcode == OPC_SLL_W_PATT);
  assign inst_srl_w   = (opcode == OPC_SRL_W_PATT);
  assign inst_sra_w   = (opcode == OPC_SRA_W_PATT);
  assign inst_srai_w  = (opcode == OPC_SRAI_W_PATT);
  
  // I-型, J-型等，比较重要位
  assign inst_addi_w  = (opcode[16:7] == OPC_ADDI_W_SIG);
  assign inst_andi    = (opcode[16:7] == OPC_ANDI_SIG);
  assign inst_ori     = (opcode[16:7] == OPC_ORI_SIG);

  assign inst_LU12i_w = (opcode[16:10] == OPC_LU12I_W_SIG);

  assign inst_beq     = (opcode[16:11] == OPC_BEQ_SIG);
  assign inst_bne     = (opcode[16:11] == OPC_BNE_SIG);
  assign inst_blt     = (opcode[16:11] == OPC_BLT_SIG);
  assign inst_bltu    = (opcode[16:11] == OPC_BLTU_SIG);
  assign inst_bge     = (opcode[16:11] == OPC_BGE_SIG);
  assign inst_bgeu    = (opcode[16:11] == OPC_BGEU_SIG);
  assign inst_b       = (opcode[16:11] == OPC_B_SIG);   
  assign inst_bl      = (opcode[16:11] == OPC_BL_SIG);  
  assign inst_jirl    = (opcode[16:11] == OPC_JIRL_SIG);

  assign inst_ld_w    = (opcode[16:7] == OPC_LD_W_SIG);
  assign inst_st_w    = (opcode[16:7] == OPC_ST_W_SIG);
  assign inst_ld_b    = (opcode[16:7] == OPC_LD_B_SIG);
  assign inst_st_b    = (opcode[16:7] == OPC_ST_B_SIG);

  assign inst_PCaddu12i = (opcode[16:10] == OPC_PCADDU12I_SIG);
  assign inst_unknown = ~(inst_add_w||inst_addi_w||inst_and||inst_or||inst_xor
  ||inst_slt||inst_sltu||inst_slti||inst_sltui||inst_PCaddu12i||inst_jirl
  ||inst_ld_w||inst_st_w||inst_ld_b||inst_st_b||inst_b||inst_bl||inst_blt||inst_bltu||inst_bge||inst_bgeu
  ||inst_beq||inst_bne||inst_LU12i_w||inst_slli_w||inst_srli_w||inst_srai_w
  ||inst_sll_w||inst_srl_w||inst_sra_w||inst_andi||inst_ori||inst_sub_w);

  // 独热码解码 
  assign ALUop[0] = inst_add_w || inst_ld_w || inst_st_w|| inst_ld_b || inst_st_b || inst_b || inst_bl || inst_jirl || inst_addi_w;
  assign ALUop[1] = inst_sub_w|| inst_beq || inst_bne;
  assign ALUop[2] = inst_and||inst_andi;
  assign ALUop[3] = inst_or||inst_ori;
  assign ALUop[4] = inst_xor;
  assign ALUop[5] = inst_LU12i_w;
  assign ALUop[6] = inst_slli_w||inst_sll_w;   
  assign ALUop[7] = inst_srli_w||inst_srl_w;   
  assign ALUop[8] = inst_PCaddu12i;  
  assign ALUop[9] = inst_srai_w||inst_sra_w;  
  assign ALUop[10] = inst_sltu || inst_sltui||inst_bltu;  
  assign ALUop[11] = inst_slt || inst_slti||inst_blt;    
  assign ALUop[12] = inst_bge;  
  assign ALUop[13] = inst_bgeu;  
  assign ALUop[14] = inst_mul_w;

  assign typejudge[0] = inst_add_w || inst_sub_w || inst_and || inst_or || inst_xor||inst_mul_w||
  inst_sll_w||inst_srl_w||inst_sra_w||inst_slt||inst_sltu;
  assign typejudge[1] = inst_slli_w || inst_srli_w||inst_srai_w;
  assign typejudge[2] = inst_ld_w || inst_st_w|| inst_ld_b || inst_st_b 
  || inst_addi_w||inst_slti||inst_sltui;
  assign typejudge[3] = inst_beq||inst_bne || inst_jirl||inst_blt||inst_bltu||inst_bge||inst_bgeu;
  assign typejudge[4] = inst_LU12i_w||inst_PCaddu12i;
  assign typejudge[5] = inst_b || inst_bl;
  assign typejudge[6] = inst_ori||inst_andi;

  assign RegDst = (inst_st_w||inst_st_b||inst_beq||inst_bne||inst_b||inst_bl||inst_blt||inst_bltu||inst_bge||inst_bgeu) ? 1: 0;
  assign RegWrite = (inst_st_w||inst_st_b||inst_beq||inst_b||inst_bne||inst_blt||inst_bltu||inst_bge||inst_bgeu) ? 0: 1;
  assign ALUsrc1  = (inst_b || inst_bl || inst_jirl||inst_PCaddu12i) ? 1 : 0;
  assign ALUsrc2  = (inst_LU12i_w || inst_ld_w || inst_st_w || inst_ld_b || inst_st_b|| inst_slli_w || inst_srli_w 
  || inst_b || inst_bl || inst_jirl || inst_addi_w|| inst_andi|| inst_ori
  ||inst_srai_w||inst_slti||inst_sltui||inst_PCaddu12i) ? 1 : 0;
  assign PCsrc    = (inst_beq || inst_bne ||inst_b || inst_bl || inst_jirl
  ||inst_blt||inst_bltu||inst_bge||inst_bgeu) ? 1 : 0;
  assign BrEqual =  (inst_bne||inst_blt||inst_bge||inst_bltu||inst_bgeu)?1:0;
  assign Memread  = (inst_ld_w||inst_ld_b) ? 1 : 0;
  assign MemWrite = (inst_st_w||inst_st_b) ? 1 : 0;
  assign RegWdata = (inst_bl || inst_jirl) ? 2'd2 :
                    (inst_ld_w||inst_ld_b) ? 2'd1 : 2'd0;
  assign Mem_be = (inst_st_b||inst_ld_b) ? 1 : 0;
  assign BrCon = (inst_b || inst_bl || inst_jirl) ? 1 : 0;
  assign BrAdd = (inst_jirl) ? 1 : 0;
  assign isjirl = (inst_jirl) ? 1 : 0;
endmodule
