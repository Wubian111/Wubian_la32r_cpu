module sign_extend(
    input [25:0] im_value,
    input [6:0] typejudge,
    output [31:0] signextended
  );

assign signextended = 
    typejudge[1] ? { {27{1'b0}}, im_value[14:10] } :
    typejudge[2] ? { {20{im_value[21]}}, im_value[21:10] } :
    typejudge[3] ? { {14{im_value[25]}}, im_value[25:10], 2'b0 } :
    typejudge[4] ? { {12{im_value[24]}}, im_value[24:5] } :
    typejudge[5] ? { {4{im_value[9]}}, im_value[9:0], im_value[25:10], 2'b0  } :
    typejudge[6] ? { {20{1'b0}}, im_value[21:10] } :
                   32'b0;

endmodule