module fifo_fwft_4x32 (
    input wire clk,
    input wire rst,
    input wire [39:0] din,
    input wire wr_en,
    input wire rd_en,
    output wire [39:0] dout,
    output wire full,
    output wire empty
);

    // 4个32位寄存器，直接移位
    reg [39:0] fifo_reg [3:0];
    reg [1:0] count;
    
    // 写入逻辑 - 移位
    always @(posedge clk) begin
        if (rst) begin
            count <= 2'b00;
        end else if(wr_en&&rd_en) begin
            fifo_reg[3] <= fifo_reg[2];
            fifo_reg[2] <= fifo_reg[1];
            fifo_reg[1] <= fifo_reg[0];
            fifo_reg[0] <= din; 
        end else if (wr_en && !full) begin
            // 数据移位
            fifo_reg[3] <= fifo_reg[2];
            fifo_reg[2] <= fifo_reg[1];
            fifo_reg[1] <= fifo_reg[0];
            fifo_reg[0] <= din; 
            count <= count + 1;
        end 
        else if (rd_en && !empty) begin
            fifo_reg[count-1] <= 32'b0;  // 最后一个清零
            count <= count - 1;
        end
    end
    
   
    
    // FWFT输出 - 始终输出最前面的数据
    assign dout = fifo_reg[count-1];  // 最前面的数据
    assign full = (count == 2'b11);  // 3个数据就满了
    assign empty = (count == 2'b00);

endmodule