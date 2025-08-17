module branch_predictor #(
  parameter INDEX_BITS = 5  // 32 项
)(
  input  wire        clk,
  input  wire        resetn,

  // 查询：仅需一条基址 PC（本拍取指起点）
  input  wire [31:0] if_pc,

  // 预测器已内部完成 4-slot 判断与优先级选择
  output wire        line_any_taken,   // 是否存在预测taken的slot（命中且taken）
  output wire [3:0]  line_first_idx,   // 最早taken的slot索引（0..3）
  output wire [31:0] line_first_tgt,   // 该slot的预测目标
  output wire [3:0]  keep_mask,        // 封包用保留掩码 bit0对应slot0 ... bit3对应slot3

  // 每slot的原始查询结果（可选用于随指令携带元数据）
  output wire        if_hit0, output wire if_taken0, output wire [31:0] if_tgt0,
  output wire        if_hit1, output wire if_taken1, output wire [31:0] if_tgt1,
  output wire        if_hit2, output wire if_taken2, output wire [31:0] if_tgt2,
  output wire        if_hit3, output wire if_taken3, output wire [31:0] if_tgt3,

  // 更新：EX阶段确认后
  input  wire        upd_en,
  input  wire [31:0] upd_pc,
  input  wire        upd_taken,
  input  wire [31:0] upd_target
);
  localparam ENTRIES=(1<<INDEX_BITS);

  // 32 项 BTB/BHT
  reg        btb_valid [0:ENTRIES-1];
  reg [15:0] btb_tag   [0:ENTRIES-1];
  reg [31:0] btb_tgt   [0:ENTRIES-1];
  reg [1:0]  bht       [0:ENTRIES-1]; // 2 位饱和计数器

  // 生成 4 个 slot 的 PC
  wire [31:0] slot_pc0 = {if_pc[31:4], 2'b11,if_pc[1:0]};
  wire [31:0] slot_pc1 = {if_pc[31:4], 2'b10,if_pc[1:0]};
  wire [31:0] slot_pc2 = {if_pc[31:4], 2'b01,if_pc[1:0]};
  wire [31:0] slot_pc3 = {if_pc[31:4], 2'b00,if_pc[1:0]};

  // 查询侧索引/标签
  wire [INDEX_BITS-1:0] if_idx0 = slot_pc0[INDEX_BITS+1:2];
  wire [INDEX_BITS-1:0] if_idx1 = slot_pc1[INDEX_BITS+1:2];
  wire [INDEX_BITS-1:0] if_idx2 = slot_pc2[INDEX_BITS+1:2];
  wire [INDEX_BITS-1:0] if_idx3 = slot_pc3[INDEX_BITS+1:2];
  wire [15:0]           if_tag0 = slot_pc0[INDEX_BITS+17:INDEX_BITS+2];
  wire [15:0]           if_tag1 = slot_pc1[INDEX_BITS+17:INDEX_BITS+2];
  wire [15:0]           if_tag2 = slot_pc2[INDEX_BITS+17:INDEX_BITS+2];
  wire [15:0]           if_tag3 = slot_pc3[INDEX_BITS+17:INDEX_BITS+2];

  // 命中判断与读出
  wire hit0 = btb_valid[if_idx0] && (btb_tag[if_idx0] == if_tag0);
  wire hit1 = btb_valid[if_idx1] && (btb_tag[if_idx1] == if_tag1);
  wire hit2 = btb_valid[if_idx2] && (btb_tag[if_idx2] == if_tag2);
  wire hit3 = btb_valid[if_idx3] && (btb_tag[if_idx3] == if_tag3);

  assign if_hit0   = hit0; assign if_tgt0 = btb_tgt[if_idx0]; assign if_taken0 = bht[if_idx0][1];
  assign if_hit1   = hit1; assign if_tgt1 = btb_tgt[if_idx1]; assign if_taken1 = bht[if_idx1][1];
  assign if_hit2   = hit2; assign if_tgt2 = btb_tgt[if_idx2]; assign if_taken2 = bht[if_idx2][1];
  assign if_hit3   = hit3; assign if_tgt3 = btb_tgt[if_idx3]; assign if_taken3 = bht[if_idx3][1];

  // 本拍有效slot（由起始PC的低2位决定）
  wire [1:0] start_idx = if_pc[3:2];
  wire v0 = 1'b1;
  wire v1 = (start_idx <= 2'd2);
  wire v2 = (start_idx <= 2'd1);
  wire v3 = (start_idx == 2'd0);

  // 仅在“BTB命中且BHT预测taken且slot有效”时认定为可用预测
  wire h0 = v0 && if_hit0 && if_taken0;
  wire h1 = v1 && if_hit1 && if_taken1;
  wire h2 = v2 && if_hit2 && if_taken2;
  wire h3 = v3 && if_hit3 && if_taken3;

  assign line_any_taken = h0 | h1 | h2 | h3;

  // 最早taken的索引与目标
  assign line_first_idx[0] = !h3 && !h2 && !h1 && h0; // slot 0
  assign line_first_idx[1] = !h3 && !h2 &&  h1; // slot 1
  assign line_first_idx[2] = !h3 &&  h2; // slot 2
  assign line_first_idx[3] =  h3; // slot 3

  assign line_first_tgt = line_first_idx[0] ? if_tgt0 :
                          line_first_idx[1] ? if_tgt1 :
                          line_first_idx[2] ? if_tgt2 : if_tgt3;

  // keep_mask：屏蔽“最早taken之后的更年轻slot”
  wire keep0 = v0 && !line_first_idx[3:1];
  wire keep1 = v1 && !line_first_idx[3:2];
  wire keep2 = v2 && !line_first_idx[3];
  wire keep3 = v3;
  assign keep_mask = {keep3, keep2, keep1, keep0};

  // 更新侧索引/标签
  wire [INDEX_BITS-1:0] up_idx = upd_pc[INDEX_BITS+1:2];
  wire [15:0]           up_tag = upd_pc[INDEX_BITS+17:INDEX_BITS+2];

  integer i;
  always @(posedge clk) begin
    if (resetn) begin
      for (i=0;i<ENTRIES;i=i+1) begin
        btb_valid[i] <= 1'b0;
        btb_tag[i]   <= 16'h0;
        btb_tgt[i]   <= 32'h0;
        bht[i]       <= 2'b01; // 弱不取
      end
    end else if (upd_en) begin
      // BHT：2位饱和加/减
      if (upd_taken) begin
        if (bht[up_idx] != 2'b11) bht[up_idx] <= bht[up_idx] + 2'b01;
      end else begin
        if (bht[up_idx] != 2'b00) bht[up_idx] <= bht[up_idx] - 2'b01;
      end
      // BTB（仅 taken 时写入/刷新）
      if (upd_taken) begin
        btb_valid[up_idx] <= 1'b1;
        btb_tag[up_idx]   <= up_tag;
        btb_tgt[up_idx]   <= upd_target;
      end else begin
        btb_valid[up_idx] <= 1'b0;
        btb_tag[up_idx]   <= 16'h0;
        btb_tgt[up_idx]   <= 32'h0;
      end
    end
  end
endmodule