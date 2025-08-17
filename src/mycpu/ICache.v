`timescale 1ns / 1ps
module ICache(
    input clk,
    input reset,
    input resetn_ICache_pipeline,
    input [19:0] addr,
    input [127:0] data_in,
    input write_en,
    input read_en,
    input ram_ready, 
    input request_flush,
    input request_frozen,
    output [127:0] data_out,
    output data_ready,
    output fetch_stall,
    // SRAM接口
    inout  [31:0] ram_data,
    output [19:0] ram_addr
);

// ===================== 变量声明 =====================
// Cache元数据
reg valid[1:0][63:0];
reg [10:0] tag[1:0][63:0];
reg [1:0] lru[63:0];
reg [1:0] sram_wait_cnt; // 新增：SRAM等待计数器

// 地址分解
wire [5:0] index ;
wire [11:0] tag_in;

// BRAM端口信号
wire [5:0] addra_0, addra_1, addrb_0, addrb_1;
wire [127:0] dina_0, dina_1, dinb_0, dinb_1;
wire [127:0] douta_0, douta_1, doutb_0, doutb_1;
wire ena_0, ena_1, enb_0, enb_1;
wire wea_0, wea_1, web_0, web_1;

// 一级流水线寄存器
reg [19:0] CR_LP_addr;
reg [127:0] CR_LP_data_in;
reg CR_LP_write_en, CR_LP_read_en;
// 二级流水线寄存器
reg [19:0] LP_MP_addr;
reg [127:0] LP_MP_data_in;
reg LP_MP_write_en, LP_MP_read_en;
reg LP_MP_way0_hit, LP_MP_way1_hit, LP_MP_cache_hit;

// miss拼接相关
reg miss_wait;
reg [2:0] miss_cnt;
reg [127:0] miss_data_buf;
reg [19:0] miss_addr_buf;
reg miss_is_write;
reg [127:0] write_data_buf;
reg [10:0] miss_tag;
reg [5:0] miss_index;
reg miss_way_sel;

wire way0_hit;
wire way1_hit;
wire cache_hit;
wire miss_detected;
wire miss_writeback;


// ===================== BRAM实例化 =====================
blk_mem_gen_0 way0 (
    .clka(clk), .wea(wea_0), .ena(ena_0), .addra(addra_0), .dina(dina_0), .douta(douta_0),
    .clkb(clk), .web(web_0), .enb(enb_0), .addrb(addrb_0), .dinb(dinb_0), .doutb(doutb_0)
);
blk_mem_gen_0 way1 (
    .clka(clk), .wea(wea_1), .ena(ena_1), .addra(addra_1), .dina(dina_1), .douta(douta_1),
    .clkb(clk), .web(web_1), .enb(enb_1), .addrb(addrb_1), .dinb(dinb_1), .doutb(doutb_1)
);

// ===================== 主流水线操作 =====================
// 主流水线操作（流水线推进）
always @(posedge clk) begin
    if (resetn_ICache_pipeline) begin
        CR_LP_addr <= 0; CR_LP_data_in <= 0; CR_LP_write_en <= 0; CR_LP_read_en <= 0;
    end else if (request_flush) begin
        CR_LP_addr <= 0; CR_LP_data_in <= 0; CR_LP_write_en <= 0; CR_LP_read_en <= 0;
    end else if (!fetch_stall&&!request_frozen) begin
        // 一级流水线锁存新请求
        CR_LP_addr <= addr;
        CR_LP_data_in <= data_in;
        CR_LP_write_en <= write_en;
        CR_LP_read_en <= read_en;
    end
end
assign index = CR_LP_addr[7:2];
assign tag_in = CR_LP_addr[19:8];
// 命中判断
assign way0_hit = valid[0][index] && (tag[0][index] == tag_in);
assign way1_hit = valid[1][index] && (tag[1][index] == tag_in);
assign cache_hit = (way0_hit || way1_hit)&&!miss_wait&&(CR_LP_read_en||CR_LP_write_en);
assign miss_detected = (CR_LP_read_en || CR_LP_write_en) && !cache_hit && !miss_wait;
assign miss_writeback = (miss_cnt==3'd4) ;

// BRAM端口信号分配同步到流水线
assign addra_0 = index;
assign addra_1 = index;
assign dina_0 = CR_LP_data_in;
assign dina_1 = CR_LP_data_in;
assign ena_0 = (CR_LP_read_en||CR_LP_write_en)&&!request_frozen;
assign ena_1 = (CR_LP_read_en||CR_LP_write_en)&&!request_frozen;
assign wea_0 = 1'b0; 
assign wea_1 = 1'b0;
// B端口：miss拼接写回
assign addrb_0 = miss_writeback ? (miss_way_sel?0:miss_index):0;
assign dinb_0  = miss_writeback ? (miss_way_sel?0:miss_data_buf):0;
assign enb_0   = miss_writeback ? (miss_way_sel?1'b0:1'b1):1'b0;
assign web_0   = miss_writeback ? (miss_way_sel?1'b0:1'b1):1'b0;
assign addrb_1 = miss_writeback ? (miss_way_sel?miss_index:0):0;
assign dinb_1  = miss_writeback ? (miss_way_sel?miss_data_buf:0):0;
assign enb_1   = miss_writeback ? (miss_way_sel?1'b1:1'b0):1'b0;
assign web_1   = miss_writeback ? (miss_way_sel?1'b1:1'b0):1'b0;

always @(posedge clk) begin
    if (resetn_ICache_pipeline) begin
    LP_MP_addr <= 0; LP_MP_data_in <= 0; LP_MP_write_en <= 0; LP_MP_read_en <= 0;
    LP_MP_way0_hit <= 0; LP_MP_way1_hit <= 0; LP_MP_cache_hit <= 0;
    end else if (request_flush) begin
    LP_MP_addr <= 0; LP_MP_data_in <= 0; LP_MP_write_en <= 0; LP_MP_read_en <= 0;
    LP_MP_way0_hit <= 0; LP_MP_way1_hit <= 0; LP_MP_cache_hit <= 0;
    end else if (!fetch_stall&&!request_frozen) begin
// 二级流水线推进
    LP_MP_addr <= CR_LP_addr;
    LP_MP_data_in <= CR_LP_data_in;
    LP_MP_write_en <= CR_LP_write_en;
    LP_MP_read_en <= CR_LP_read_en;
    LP_MP_way0_hit <= way0_hit;
    LP_MP_way1_hit <= way1_hit;
    LP_MP_cache_hit <= cache_hit;
    end
end
assign ram_addr = miss_addr_buf; 
assign fetch_stall = miss_wait ;
// 命中判断和数据输出
assign data_ready = LP_MP_cache_hit || (miss_writeback);
assign data_out = LP_MP_cache_hit ? (LP_MP_way0_hit ?douta_0 : douta_1) :
                  (miss_writeback ? miss_data_buf : 128'b0);
// ===================== BRAM元数据同步流水级 =====================
integer i, j;
always @(posedge clk) begin
    if (reset) begin
        for (i = 0; i < 2; i = i + 1)
            for (j = 0; j < 64; j = j + 1) begin
                valid[i][j] <= 0;
                tag[i][j] <= 0;
                lru[j] <= 0;
            end
    end else begin
        // 命中写入逻辑同步到流水线第二级
        if (LP_MP_cache_hit && LP_MP_write_en && !miss_wait) begin
            if (LP_MP_way0_hit) begin
                valid[0][LP_MP_addr[7:2]] <= 1'b1;
                tag[0][LP_MP_addr[7:2]] <= LP_MP_addr[19:8];
                lru[LP_MP_addr[7:2]] <= 2'b10;
            end
            if (LP_MP_way1_hit) begin
                valid[1][LP_MP_addr[7:2]] <= 1'b1;
                tag[1][LP_MP_addr[7:2]] <= LP_MP_addr[19:8];
                lru[LP_MP_addr[7:2]] <= 2'b01;
            end
        end
        // miss拼接写回（保持原样）
        if (miss_writeback) begin
            valid[miss_way_sel][miss_index] <= 1'b1;
            tag[miss_way_sel][miss_index] <= miss_tag;
            lru[miss_index] <= miss_way_sel?2'b01:2'b10;
        end
    end
end
// ===================== miss拼接流水级 =====================
always @(posedge clk) begin
    if (resetn_ICache_pipeline) begin
        miss_wait <= 0;
        miss_cnt <= 0;
        miss_data_buf <= 0;
        miss_addr_buf <= 0;
        miss_is_write <= 0;
        write_data_buf <= 0;
        miss_tag <= 0;
        miss_index <= 0;
        miss_way_sel <= 0;
        sram_wait_cnt <= 0;
    end else if (request_flush) begin
        miss_wait <= 0;
        miss_cnt <= 0;
        miss_data_buf <= 0;
        miss_addr_buf <= 0;
        miss_is_write <= 0;
        write_data_buf <= 0;
        miss_tag <= 0;
        miss_index <= 0;
        miss_way_sel <= 0;
        sram_wait_cnt <= 0;
    end else if (miss_wait) begin
        if(ram_ready)begin
        if (sram_wait_cnt < 2) begin
            sram_wait_cnt <= sram_wait_cnt + 1;
        end else begin
            // 等待2周期后采样SRAM数据
            miss_data_buf <= {miss_data_buf[95:0], ram_data};
            miss_addr_buf <= miss_addr_buf + 1;
            miss_cnt <= miss_cnt + 1;
            sram_wait_cnt <= 0;
            if (miss_cnt == 3'd3&&sram_wait_cnt==2) begin
                miss_wait <= 0;
            end 
        end
        end else begin
            sram_wait_cnt <= 0; // 如果没有ready信号，重置等待计数器
        end
    end else if (miss_detected) begin
        miss_wait <= 1;
        miss_cnt <= 0;
        miss_data_buf <= 0;
        miss_addr_buf <= {CR_LP_addr[19:2], 2'b00}; // 取块首地址
        miss_is_write <= CR_LP_write_en;
        write_data_buf <= CR_LP_data_in;
        miss_tag <= CR_LP_addr[19:8];
        miss_index <= CR_LP_addr[7:2];
        miss_way_sel <= (lru[CR_LP_addr[7:2]]==2'b01)?0:1;
        sram_wait_cnt <= 0;
    end 
end





endmodule