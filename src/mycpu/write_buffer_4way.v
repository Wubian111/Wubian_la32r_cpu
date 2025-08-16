module write_buffer_4way (
    input  wire        clk,
    input  wire        rst,

    // 写入接口
    input  wire        write_en,
    input  wire [19:0] write_addr,
    input  wire [31:0] write_data,
    input  wire [3:0]  write_mask, // 4位字节掩码, 0有效
    input wire        write_ram, // 0 for base RAM, 1 for ext RAM

    // 主存写出接口（始终输出最旧项）
    output reg         mem_write_valid,
    output reg  [19:0] mem_write_addr,
    output reg  [31:0] mem_write_data,
    output reg  [3:0]  mem_write_mask, // 4位字节掩码, 0有效
    output reg         mem_write_ram, // 0 for base RAM, 1 for ext RAM
    input  wire        mem_consumed,      // 外部指示当前输出数据已被消费

    // Load 读旁路接口
    input  wire        read_check_en,
    input  wire [19:0] read_addr,
    input wire         read_ram,
    output reg         bypass_hit,
    output reg [31:0]  bypass_data,

    // 写缓冲满
    output wire        full
);

    localparam DEPTH = 4;

    reg        valid     [0:DEPTH-1];
    reg [19:0] addr      [0:DEPTH-1];
    reg [31:0] data      [0:DEPTH-1];
    reg [3:0]  mask      [0:DEPTH-1]; // 为每个条目增加掩码存储
    reg        ram    [0:DEPTH-1];

    integer i;
    reg inserted;
    // 输出当前最旧 valid 项
    reg [1:0] oldest_index;
    reg       found_first; // 增加一个标志位
    // 写入：不再使用掩码，加入 ram 选择
    wire hit_existing = |(valid[0] & (addr[0] == write_addr) |
                         valid[1] & (addr[1] == write_addr) |
                         valid[2] & (addr[2] == write_addr) |
                         valid[3] & (addr[3] == write_addr));

    
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            for (i = 0; i < DEPTH; i = i + 1)
                valid[i] <= 0;
        end else begin
            // 优先处理消费逻辑
            if (mem_write_valid && mem_consumed) begin
                valid[oldest_index] <= 0;
            end

            // 然后处理写入逻辑
            if (write_en) begin
                // 写合并（同地址则覆盖）
                for (i = 0; i < DEPTH; i = i + 1) begin
                    if (valid[i] && addr[i] == write_addr) begin
                        // 根据掩码合并数据
                        data[i][7:0]   <= write_mask[0] ? data[i][7:0]   : write_data[7:0];
                        data[i][15:8]  <= write_mask[1] ? data[i][15:8]  : write_data[15:8];
                        data[i][23:16] <= write_mask[2] ? data[i][23:16] : write_data[23:16];
                        data[i][31:24] <= write_mask[3] ? data[i][31:24] : write_data[31:24];
                        // 合并掩码 (0有效，所以用 AND)
                        mask[i]        <= mask[i] & write_mask;
                        ram[i]         <= write_ram;
                    end
                end
                // 若无命中则分配新项
                if (!hit_existing) begin
                    
                    inserted = 0;
                    for (i = 0; i < DEPTH; i = i + 1) begin
                        if (!valid[i] && !inserted) begin
                            valid[i]  <= 1;
                            addr[i]   <= write_addr;
                            data[i]   <= write_data;
                            mask[i]   <= write_mask; // 存储掩码
                            ram[i]    <= write_ram;
                            inserted  = 1;
                        end
                    end
                end
            end
        end
    end

    // 旁路逻辑
    always @(*) begin
        bypass_hit  = 0;
        bypass_data = 32'hxxxxxxxx;
        for (i = 0; i < DEPTH; i = i + 1) begin
            if (valid[i] && addr[i] == read_addr && read_check_en && read_ram == ram[i]) begin
                bypass_hit  = 1;
                bypass_data = data[i];
            end
        end
    end

    
    always @(*) begin
        mem_write_valid  = 0;
        mem_write_addr   = 20'hxxxxx;
        mem_write_data   = 32'hxxxxxxxx;
        mem_write_mask   = 4'b1111;
        mem_write_ram    = 1'bx;
        oldest_index     = 0;
        found_first      = 0; // 每次进入时重置标志位

        for (i = 0; i < DEPTH; i = i + 1) begin
            if (valid[i] && !found_first) begin // 找到第一个有效项
                mem_write_valid  = 1;
                mem_write_addr   = addr[i];
                mem_write_data   = data[i];
                mem_write_mask   = mask[i]; // 输出掩码
                mem_write_ram    = ram[i];
                oldest_index     = i[1:0];
                found_first      = 1; // 设置标志位，后续循环不再进入此if
            end
        end
    end

    // 判断缓冲区是否已满
    assign full = &valid[0] & &valid[1] & &valid[2] & &valid[3];

endmodule
