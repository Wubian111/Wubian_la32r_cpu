module sync_flop #(
    parameter WIDTH = 1,
    parameter STAGES = 2
) (
    input clk,
    input [WIDTH-1:0] din,
    output [WIDTH-1:0] dout
);
    reg [WIDTH-1:0] sync_reg [STAGES-1:0];
    integer i;

    always @(posedge clk) begin
        sync_reg[0] <= din;
        for (i = 1; i < STAGES; i = i + 1) begin
            sync_reg[i] <= sync_reg[i-1];
        end
    end

    assign dout = sync_reg[STAGES-1];
endmodule