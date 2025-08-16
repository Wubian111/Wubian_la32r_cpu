module Memoryaccess(
    input valid1,
    input valid2,
    input Memread1,
    input MemWrite1,
    input Memread2,
    input MemWrite2,
    input Mem_be1,
    input Mem_be2,
    input [31:0]regdata1_1,
    input [31:0]regdata2_1,
    input [31:0]regdata1_2,
    input [31:0]regdata2_2,
    input [31:0]sign_ext1,
    input [31:0]sign_ext2,
    output data_rd_en,
    output data_wr_en,
    output [31:0] data_addr,
    output mem_be_n,
    output [31:0] data_data
);

wire [31:0] access_addr1;
wire [31:0] access_addr2;
wire [31:0] mem1_write_value;
assign access_addr1 = regdata1_1 + sign_ext1;
assign access_addr2 = regdata1_2 + sign_ext2;

// 内存访问仲裁逻辑
  assign data_wr_en = (valid1 && MemWrite1) || (valid2 && MemWrite2);

  assign data_rd_en = (valid1 && Memread1) || (valid2 && Memread2);

  assign data_addr = (valid1 && (MemWrite1 || Memread1)) ?
                               access_addr1 : access_addr2;

  assign mem1_write_value = (valid1 && MemWrite1) ?
                                 regdata2_1 : (valid2 && MemWrite2) ? regdata2_2 : 32'h0; // 使用三态逻辑

  assign data_data = data_wr_en ? mem1_write_value : 32'h0; // 使用三态逻辑

  assign mem_be_n = valid1 ? Mem_be1 : (valid2 ? Mem_be2 : 0);

endmodule