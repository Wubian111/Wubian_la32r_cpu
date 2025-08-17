module MemoryIO (
    // --- ʱ���븴λ ---
    input         clk_cpu,
    input         clk_uart,
    input         reset,

    // --- CPU�������ź� ---
    input  [31:0] inst_addr_o,
    input  [31:0] data_addr_o,
    input cpu_data_rd_en,
    input cpu_data_wr_en,
    input         cpu_mem_be_n,
    input         request_flush,
    input         request_frozen,
    input [31:0] cpu_data_in,
    // --- ����RAM������ź�? ---
    output [19:0] base_ram_addr,
    output        base_ram_ce_n,
    output [3:0]  base_ram_be_n,
    output        base_ram_oe_n,
    output        base_ram_we_n,
    output [19:0] ext_ram_addr,
    output        ext_ram_ce_n,
    output [3:0]  ext_ram_be_n,
    output        ext_ram_oe_n,
    output        ext_ram_we_n,


    // --- ���ⲿIO����������UART���Ľӿ� ---
    output txd,              // ֱ�����ڷ��Ͷ�
    input  rxd,              // ֱ�����ڽ��ն�
    // --- ˫���������� ---
    inout [31:0]  base_ram_data,
    inout [31:0]  ext_ram_data,
    output [31:0]  cpu_data_out,
    output [127:0]  cpu_inst_data,

    // --- ��������ź�? ---
    output        fetch_stall,
    output        inst_cache_ready,
    output        cpu_stall
);
    //��λ��
    reg resetn_ICache,resetn_ICache_pipeline,resetn_async_controller,resetn_writebuffer,resetn_pipeline;
    always@(posedge clk_cpu)begin
        resetn_ICache <= reset;
        resetn_ICache_pipeline <= reset;
        resetn_async_controller <= reset;
        resetn_writebuffer <= reset;
        resetn_pipeline <= reset;
    end

   //IO�ź�
   wire io_wr, io_rd, io_status_rd;
   wire [7:0] io_wdata;
   wire [31:0] io_rdata;
   wire io_stall;
    
    // --- SRAM�����ڷ���״̬�� ---
    parameter SRAM_ACCESS_CYCLES = 2; // SRAM�������������ɸ�����Ҫ����
    reg [1:0] sram_state;
    reg [$clog2(SRAM_ACCESS_CYCLES):0] sram_access_counter;
    parameter STATE_IDLE = 2'b00;
    parameter STATE_ACCESS = 2'b01;
    
    wire sram_access_request;
    wire sram_access_done;

    //д�����й��źŶ���
    wire [31:0] writebuffer_mem_write_data;
    wire [19:0] writebuffer_mem_write_addr;
    wire writebuffer_mem_write_valid;
    wire writebuffer_mem_write_ram;
    wire writebuffer_mem_consumed;

    wire cpu_writebuffer_en;
    wire [19:0] cpu_writebuffer_addr;
    wire [31:0] cpu_writebuffer_data;
    wire cpu_writebuffer_ram;

    wire read_check_en;
    wire [19:0] read_addr;
    wire read_ram;
    wire bypass_hit;
    wire [31:0] bypass_data;
    wire full;
    //cache �й��źŶ���
    wire [19:0] cache_inst_ram_addr;
    // --- �Ĵ�����RAM�ӿ��ź� ---
    // Ϊ������������RAM���źŴ���reg���ͱ���
    reg [19:0] base_ram_addr_reg;
    reg        base_ram_ce_n_reg;
    reg [3:0]  base_ram_be_n_reg;
    reg        base_ram_oe_n_reg;
    reg        base_ram_we_n_reg;
    reg [31:0] base_ram_data_reg; // д���ݼĴ�

    reg [19:0] ext_ram_addr_reg;
    reg        ext_ram_ce_n_reg;
    reg [3:0]  ext_ram_be_n_reg;
    reg        ext_ram_oe_n_reg;
    reg        ext_ram_we_n_reg;
    reg [31:0] ext_ram_data_reg; // д���ݼĴ�

    reg [3:0] be_n_reg;

    reg io_read_reg;
    reg io_check_reg;
    reg [31:0] io_rdata_reg;

    reg inst_ram_ready_reg;
    reg writebuffer_write_base_ram_reg;
    reg writebuffer_write_ext_ram_reg;
    reg cpu_read_base_ram_reg;
    reg cpu_read_ext_ram_reg;
    reg [31:0] bypass_data_reg;
    reg bypass_hit_reg;
    // --- �ڲ��źŶ��� (����߼�����?) ---
    // ��ԭ����assignĿ���Ϊwire����
    wire [19:0] base_ram_addr_next;
    wire        base_ram_ce_n_next;
    wire [3:0]  base_ram_be_n_next;
    wire        base_ram_oe_n_next;
    wire        base_ram_we_n_next;
    wire [31:0] base_ram_data_next;

    wire [19:0] ext_ram_addr_next;
    wire        ext_ram_ce_n_next;
    wire [3:0]  ext_ram_be_n_next;
    wire        ext_ram_oe_n_next;
    wire        ext_ram_we_n_next;
    wire [31:0] ext_ram_data_next; 
    // --- �ڲ��źŶ��� ---
    wire io_check;
    wire io_read;
    wire io_write;
    wire io_operation;

    wire base_ram_operation;
    wire ext_ram_operation;

    wire cpu_read_base_ram;
    wire cpu_read_ext_ram;
    wire writebuffer_write_base_ram;
    wire writebuffer_write_ext_ram;

    wire MEM2_op_stall;

    wire [19:0] cpu_data_addr;
    wire [19:0] cpu_inst_addr;

    wire [3:0] be_n; // �ֽ�ʹ���ź�

    // --- ��ַ�����߼� ---
    assign io_check = (data_addr_o[31:28] == 4'hb) && (data_addr_o[3:0] == 4'hc) && cpu_data_rd_en;
    assign io_read = (data_addr_o[31:28] == 4'hb) && (data_addr_o[3:0] == 4'h8) && cpu_data_rd_en;
    assign io_write = (data_addr_o[31:28] == 4'hb) && (data_addr_o[3:0] == 4'h8) && cpu_data_wr_en;
    assign io_operation = io_check || io_read || io_write;

    assign base_ram_operation = (data_addr_o[31:28] == 4'h8) && (data_addr_o[23:20] <= 4'h3)&&(data_addr_o[23:20] >= 4'h0);
    assign ext_ram_operation = (data_addr_o[31:28] == 4'h8) && (data_addr_o[23:20] <= 4'h7)&&(data_addr_o[23:20] >= 4'h4);

    assign cpu_read_base_ram = base_ram_operation && cpu_data_rd_en;
    assign cpu_read_ext_ram = ext_ram_operation && cpu_data_rd_en;
    assign writebuffer_write_base_ram =writebuffer_mem_write_valid &&!writebuffer_mem_write_ram && !cpu_read_base_ram;
    assign writebuffer_write_ext_ram = writebuffer_mem_write_valid && writebuffer_mem_write_ram && !cpu_read_ext_ram;
    assign MEM2_op_stall = (sram_state != STATE_IDLE && !sram_access_done)&&(sram_access_request||cpu_read_base_ram_reg||cpu_read_ext_ram_reg);

    assign cpu_data_addr = data_addr_o[21:2];
    assign cpu_inst_addr = inst_addr_o[21:2];
    
    // --- ��ַ������ź��ٲ�? ---
    //baseRAM�����ź�
    assign base_ram_addr_next = (cpu_read_base_ram) ? cpu_data_addr[19:0] :
    writebuffer_write_base_ram ? writebuffer_mem_write_addr : 
    32'h0; // ���û��д����������ַ�?0
    assign base_ram_ce_n_next =1'b0;
    assign base_ram_be_n_next = cpu_read_base_ram  ?  be_n : 4'b0000;
    assign base_ram_oe_n_next = writebuffer_write_base_ram && !cpu_read_base_ram ? 1'b1 : 1'b0;
    assign base_ram_we_n_next = writebuffer_write_base_ram && !cpu_read_base_ram ? 1'b0 : 1'b1;
    //extRAM�����ź�
    assign ext_ram_addr_next = (cpu_read_ext_ram) ? cpu_data_addr[19:0] :
    (writebuffer_write_ext_ram) ? writebuffer_mem_write_addr :
    20'h0; // ���û��д����������ַ�?0
    assign ext_ram_ce_n_next = (writebuffer_write_ext_ram)||cpu_read_ext_ram ? 1'b0 : 1'b1;
    assign ext_ram_be_n_next = cpu_read_ext_ram  ? be_n : 4'b0000; // ֻ���ڶ�����ʱ��ʹ���ֽ�ʹ��
    assign ext_ram_oe_n_next = cpu_read_ext_ram  ? 1'b0 : 1'b1;
    assign ext_ram_we_n_next = writebuffer_write_ext_ram && !cpu_read_ext_ram ? 1'b0 : 1'b1;

    assign base_ram_data_next = writebuffer_write_base_ram && !cpu_read_base_ram ? writebuffer_mem_write_data : 32'hzzzzzzzz;
    assign ext_ram_data_next =  writebuffer_write_ext_ram && !cpu_read_ext_ram ? writebuffer_mem_write_data : 32'hzzzzzzzz;

    assign be_n = (cpu_mem_be_n)? ~(1'b1 <<data_addr_o[1:0]) : 4'b0000;

    //д����
    assign cpu_writebuffer_en = cpu_data_wr_en && !io_operation && !MEM2_op_stall;
    assign cpu_writebuffer_addr = cpu_data_addr;
    assign cpu_writebuffer_data = cpu_data_in;
    assign cpu_writebuffer_ram = (ext_ram_operation && cpu_data_wr_en) ? 1'b1 : 1'b0;

    assign read_check_en = cpu_data_rd_en && !io_operation;
    assign read_addr = cpu_data_addr;
    assign read_ram = (ext_ram_operation && cpu_data_rd_en) ? 1'b1 : 1'b0;

    assign writebuffer_mem_consumed = !MEM2_op_stall &&
    ((writebuffer_write_ext_ram)||
    (writebuffer_write_base_ram ));

    // --- IO�������� ---
    assign io_wr = io_write&& !MEM2_op_stall;
    assign io_rd = io_read&& !MEM2_op_stall;
    assign io_status_rd = io_check&& !MEM2_op_stall;
    assign io_wdata = cpu_data_in[7:0];

    // --- CPU��ͣ�߼� ---
    // ��д��������IO������SRAM���ڷ���ʱ����ͣCPU
    assign cpu_stall = full || ((io_check || io_read || io_write) && io_stall) || MEM2_op_stall;

    // --- ���������ٲ� ---
    wire [31:0]ram_read_data;
    wire [31:0] data_to_cpu_aligned;
    assign ram_read_data =(bypass_hit_reg) ? bypass_data_reg : (cpu_read_base_ram_reg ? base_ram_data : 
    (cpu_read_ext_ram_reg ? ext_ram_data : 32'hzzzzzzzz));
    // �����ֽ�ʹ�ܽ���Ч���ݶ��뵽��λ
    assign data_to_cpu_aligned =
        (be_n_reg == 4'b0000) ? ram_read_data :
        (be_n_reg == 4'b1110) ? {{24{ram_read_data[7]}}, ram_read_data[7:0]} :
        (be_n_reg == 4'b1101) ? {{24{ram_read_data[15]}}, ram_read_data[15:8]} :
        (be_n_reg == 4'b1011) ? {{24{ram_read_data[23]}}, ram_read_data[23:16]} :
        (be_n_reg == 4'b0111) ? {{24{ram_read_data[31]}}, ram_read_data[31:24]} :
        (be_n_reg == 4'b1100) ? {{16{ram_read_data[15]}}, ram_read_data[15:0]} :
        (be_n_reg == 4'b0011) ? {{16{ram_read_data[31]}}, ram_read_data[31:16]} :
        32'hdeadbeef;

    // ��������: ��RAM/IO��CPU (������)
    assign cpu_data_out=(cpu_read_base_ram_reg || cpu_read_ext_ram_reg) ? data_to_cpu_aligned :
                         (io_check_reg || io_read_reg) ? io_rdata_reg : 32'h0;

    // --- SRAM�������������? ---
    assign sram_access_request = cpu_read_base_ram || cpu_read_ext_ram ||
                                  writebuffer_write_base_ram || writebuffer_write_ext_ram;
    assign sram_access_done = (sram_state == STATE_ACCESS) && (sram_access_counter == SRAM_ACCESS_CYCLES - 1);

    // --- ��ˮ�Ĵ����������ٲý��? ---
    always @(posedge clk_cpu) begin
        if (resetn_pipeline) begin
            // ��λ���мĴ���
            base_ram_addr_reg <= 20'h0;
            base_ram_ce_n_reg <= 1'b1;
            base_ram_be_n_reg <= 4'b1111;
            base_ram_oe_n_reg <= 1'b1;
            base_ram_we_n_reg <= 1'b1;
            base_ram_data_reg <= 32'hzzzzzzzz;

            ext_ram_addr_reg <= 20'h0;
            ext_ram_ce_n_reg <= 1'b1;
            ext_ram_be_n_reg <= 4'b1111;
            ext_ram_oe_n_reg <= 1'b1;
            ext_ram_we_n_reg <= 1'b1;
            ext_ram_data_reg <= 32'hzzzzzzzz;
            be_n_reg <= 4'b0000;

            io_read_reg <= 1'b0;
            io_check_reg <= 1'b0;
            io_rdata_reg <= 32'h0;

            inst_ram_ready_reg <= 1'b1; // ��ʼָ��RAM׼����ȡ
            writebuffer_write_base_ram_reg <= 1'b0;
            writebuffer_write_ext_ram_reg <= 1'b0;
            cpu_read_base_ram_reg <= 1'b0;
            cpu_read_ext_ram_reg <= 1'b0;

            sram_state <= STATE_IDLE;
            sram_access_counter <= 0;
        end else begin
            // --- ״̬�������߼� (������cpu_stall) ---
            if (sram_access_request&&sram_state == STATE_IDLE) begin
                sram_state <= STATE_ACCESS;
                sram_access_counter <= 0;
            end else if (sram_state == STATE_ACCESS) begin
                sram_access_counter <= sram_access_counter + 1;
                if (sram_access_done&&sram_access_request) begin
                     sram_access_counter <= 0;
                end else if (sram_access_done) begin
                    sram_state <= STATE_IDLE;
                end
            end

            // --- ��ˮ�߼Ĵ��������߼� (��cpu_stall����) ---
            if (!cpu_stall || sram_access_done) begin // ��SRAM�������ʱ��Ҳ��������?
                // ��ÿ��ʱ��������������߼��Ľ��
                if (sram_access_request) begin
                    // �����һ�η��ʵ��ź�?
                    base_ram_addr_reg <= base_ram_addr_next;
                    base_ram_ce_n_reg <= base_ram_ce_n_next;
                    base_ram_be_n_reg <= base_ram_be_n_next;
                    base_ram_oe_n_reg <= base_ram_oe_n_next;
                    base_ram_we_n_reg <= base_ram_we_n_next;
                    base_ram_data_reg <= base_ram_data_next;

                    ext_ram_addr_reg <= ext_ram_addr_next;
                    ext_ram_ce_n_reg <= ext_ram_ce_n_next;
                    ext_ram_be_n_reg <= ext_ram_be_n_next;
                    ext_ram_oe_n_reg <= ext_ram_oe_n_next;
                    ext_ram_we_n_reg <= ext_ram_we_n_next;
                    ext_ram_data_reg <= ext_ram_data_next;
                    
                    writebuffer_write_base_ram_reg <= writebuffer_write_base_ram;
                    writebuffer_write_ext_ram_reg <= writebuffer_write_ext_ram;
                    cpu_read_base_ram_reg <= cpu_read_base_ram;
                    cpu_read_ext_ram_reg <= cpu_read_ext_ram;
                    be_n_reg <= be_n;
                end else if (sram_access_done) begin
                    // ���ʽ����󣬿��Խ�RAM�����źŻָ�������״̬
                    base_ram_ce_n_reg <= 1'b1;
                    base_ram_oe_n_reg <= 1'b1;
                    base_ram_we_n_reg <= 1'b1;
                    ext_ram_ce_n_reg <= 1'b1;
                    ext_ram_oe_n_reg <= 1'b1;
                    ext_ram_we_n_reg <= 1'b1;
                    writebuffer_write_base_ram_reg <= 1'b0;
                    writebuffer_write_ext_ram_reg <= 1'b0;
                    cpu_read_base_ram_reg <= 1'b0;
                    cpu_read_ext_ram_reg <= 1'b0;
                end

                // IO �������߼��ĸ���
                inst_ram_ready_reg <= !cpu_read_base_ram && !writebuffer_write_base_ram;

                bypass_hit_reg <= bypass_hit;
                bypass_data_reg <= bypass_data;

                io_read_reg <= io_read;
                io_check_reg <= io_check;
                if (io_read || io_check) begin
                    io_rdata_reg <= io_rdata; // ����IO��ȡ������
                end else begin
                    io_rdata_reg <= 32'h0; // ������Ƕ��������������
                end
            end
        end
    end

    // --- ���Ĵ����ź����ӵ�����RAM�˿� ---
    assign base_ram_addr = inst_ram_ready_reg?cache_inst_ram_addr:base_ram_addr_reg;
    assign base_ram_ce_n = inst_ram_ready_reg?1'b0:base_ram_ce_n_reg;
    assign base_ram_be_n = inst_ram_ready_reg?4'b0000:base_ram_be_n_reg;
    assign base_ram_oe_n = inst_ram_ready_reg?1'b0:base_ram_oe_n_reg;
    assign base_ram_we_n = inst_ram_ready_reg?1'b1:base_ram_we_n_reg;
    assign base_ram_data = base_ram_we_n_reg ? 32'hzzzzzzzz : base_ram_data_reg; // д����ʱ��������

    assign ext_ram_addr = ext_ram_addr_reg;
    assign ext_ram_ce_n = ext_ram_ce_n_reg;
    assign ext_ram_be_n = ext_ram_be_n_reg;
    assign ext_ram_oe_n = ext_ram_oe_n_reg;
    assign ext_ram_we_n = ext_ram_we_n_reg;
    assign ext_ram_data = ext_ram_we_n_reg ? 32'hzzzzzzzz : ext_ram_data_reg; // д����ʱ��������

ICache inst_Cache(
    .clk(clk_cpu),
    .reset(resetn_ICache),
    .resetn_ICache_pipeline(resetn_ICache_pipeline),
    .addr(cpu_inst_addr),
    .data_in(128'b0),
    .write_en(1'b0),
    .read_en(1'b1),
    .data_out(cpu_inst_data),
    .data_ready(inst_cache_ready),
    .fetch_stall(fetch_stall),
    .request_flush(request_flush),
    .request_frozen(request_frozen),

    .ram_data(base_ram_data),
    .ram_addr(cache_inst_ram_addr),
    .ram_ready(inst_ram_ready_reg) // RAM׼�������ź�
);


write_buffer_4way u_write_buffer_4way(
    .clk             	(clk_cpu              ),
    .rst             	(resetn_writebuffer           ),
    .write_en        	(cpu_writebuffer_en         ),
    .write_addr      	(cpu_writebuffer_addr       ),
    .write_data      	(cpu_writebuffer_data       ),
    .write_ram       	(cpu_writebuffer_ram        ),
    .write_mask      	(be_n       ),
    .mem_write_valid 	(writebuffer_mem_write_valid  ),
    .mem_write_addr  	(writebuffer_mem_write_addr   ),
    .mem_write_data  	(writebuffer_mem_write_data   ),
    .mem_write_ram   	(writebuffer_mem_write_ram    ),
    .mem_consumed    	(writebuffer_mem_consumed     ),
    .read_check_en   	(read_check_en    ),
    .read_addr       	(read_addr        ),
    .read_ram        	(read_ram         ),
    .bypass_hit      	(bypass_hit       ),
    .bypass_data     	(bypass_data      ),
    .full            	(full             )
);


// --- ʵ���� async_controller ģ�� ---
    async_controller async_ctrl (
        .clk_cpu(clk_cpu),
        .clk_uart(clk_uart),
        .reset(resetn_async_controller),
        .cpu_uart_wr(io_wr),
        .cpu_uart_rd(io_rd),
        .cpu_status_rd(io_status_rd),
        .cpu_wdata(io_wdata),
        .cpu_rdata(io_rdata),
        .cpu_stall(io_stall),
        .txd(txd),
        .rxd(rxd)
    );

endmodule
