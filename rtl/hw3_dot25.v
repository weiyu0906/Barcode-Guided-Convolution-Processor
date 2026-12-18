module hw3_precision4(input wire i_clk,i_rst_n,i_cfg,input wire[2:0]i_kernel,input wire i_w8,i_phase_high,input wire[3:0]i_valid,input wire[367:0]i_pixels,
    input wire i_weight_clear,i_weight_write,input wire[3:0]i_weight_word,
    input wire[31:0]i_weight_data,output wire[3:0]o_valid,output wire[47:0]o_addr,output wire[31:0]o_data,input wire i_phase_high_next,input wire[4:0]i_column_mask,output wire o_finish);

 wire core_rst_n=i_rst_n;
 reg w8,packed_mode,slow_mode;
 always @(posedge i_clk or negedge core_rst_n)
  if(!core_rst_n)begin w8<=0;packed_mode<=0;slow_mode<=0;end
  else if(i_cfg)begin w8<=i_w8;packed_mode<=i_w8&&i_kernel==3;slow_mode<=i_w8&&i_kernel!=3;end
 // Each 3-bit recoding window yields {negative, twice, once}.
 function [2:0] booth_digit;
  input [2:0] digit;
  begin
   case (digit)
    3'b001,3'b010: booth_digit=3'b001;
    3'b011: booth_digit=3'b010;
    3'b100: booth_digit=3'b110;
    3'b101,3'b110: booth_digit=3'b101;
    default: booth_digit=3'b000;
   endcase
  end
 endfunction
 function [5:0] booth_pair;
  input [4:0] bits;
  begin
   booth_pair={booth_digit(bits[4:2]),booth_digit(bits[2:0])};
  end
 endfunction
 reg [149:0] primary_code,secondary_code;
 reg [149:0] selected_code;
 function [1:0] booth_sign;
  input [4:0] bits;
  begin booth_sign={bits[4]&&!(bits[3]&&bits[2]),bits[2]&&!(bits[1]&&bits[0])}; end
 endfunction
 reg [19:0] selected_offset;
 wire select_high=slow_mode&&i_phase_high;
 // Decode each accepted word once. All raw coefficients are written before i_cfg.
 wire [6:0] write_k3w4,write_k3w8,write_k4,write_k5,write_k4w8,write_k5w8;
 wire [15:0] weight_nibbles;
 genvar word_idx,byte_idx,g;
 generate for(word_idx=0;word_idx<7;word_idx=word_idx+1)begin: WEIGHT_WORD
  wire write_word=i_weight_write&&(i_weight_word==word_idx);
  assign write_k3w4[word_idx]=write_word&&i_kernel==3&&!i_w8;
  assign write_k3w8[word_idx]=write_word&&i_kernel==3&&i_w8;
  assign write_k4[word_idx]=write_word&&i_kernel==4;
  assign write_k5[word_idx]=write_word&&i_kernel==5;
  assign write_k4w8[word_idx]=write_k4[word_idx]&&i_w8;
  assign write_k5w8[word_idx]=write_k5[word_idx]&&i_w8;
 end
 for(byte_idx=0;byte_idx<4;byte_idx=byte_idx+1)begin: WEIGHT_NIBBLE
  assign weight_nibbles[15-byte_idx*4 -:4]=i_w8
      ? i_weight_data[27-byte_idx*8 -:4] : i_weight_data[31-byte_idx*8 -:4];
 end endgenerate

 // Decode each input byte once, before the retained transaction banks.
 wire [23:0] primary_word_code,secondary_word_code;
 generate for(genvar decoded_byte=0;decoded_byte<4;decoded_byte=decoded_byte+1)begin: INGRESS_CODE
  assign primary_word_code[decoded_byte*6 +:6]=booth_pair({weight_nibbles[15-decoded_byte*4 -:4],1'b0});
  assign secondary_word_code[decoded_byte*6 +:6]=booth_pair(i_weight_data[31-decoded_byte*8 -:5]);
 end endgenerate

 wire primary_0_lane_0=write_k3w4[0] | write_k3w8[0];
 wire primary_0_lane_1=write_k4[0];
 wire primary_0_lane_2=write_k5[0];
 wire primary_0_hold=!(i_weight_clear | primary_0_lane_0 | primary_0_lane_1 | primary_0_lane_2);
 always @(posedge i_clk) primary_code[0 +:6] <= ({6{primary_0_hold}} & primary_code[0 +:6])
     | ({6{primary_0_lane_0}} & primary_word_code[0 +:6])
     | ({6{primary_0_lane_1}} & primary_word_code[6 +:6])
     | ({6{primary_0_lane_2}} & primary_word_code[12 +:6]);
 wire primary_1_lane_0=write_k3w8[0];
 wire primary_1_lane_1=write_k5[0];
 wire primary_1_hold=!(i_weight_clear | primary_1_lane_0 | primary_1_lane_1);
 always @(posedge i_clk) primary_code[6 +:6] <= ({6{primary_1_hold}} & primary_code[6 +:6])
     | ({6{primary_1_lane_0}} & secondary_word_code[0 +:6])
     | ({6{primary_1_lane_1}} & primary_word_code[0 +:6]);
 wire primary_2_lane_0=write_k3w4[0] | write_k3w8[0];
 wire primary_2_lane_1=write_k4[0];
 wire primary_2_lane_2=write_k5[0];
 wire primary_2_hold=!(i_weight_clear | primary_2_lane_0 | primary_2_lane_1 | primary_2_lane_2);
 always @(posedge i_clk) primary_code[12 +:6] <= ({6{primary_2_hold}} & primary_code[12 +:6])
     | ({6{primary_2_lane_0}} & primary_word_code[6 +:6])
     | ({6{primary_2_lane_1}} & primary_word_code[12 +:6])
     | ({6{primary_2_lane_2}} & primary_word_code[18 +:6]);
 wire primary_3_lane_0=write_k3w8[0];
 wire primary_3_lane_1=write_k4[0];
 wire primary_3_lane_2=write_k5[0];
 wire primary_3_hold=!(i_weight_clear | primary_3_lane_0 | primary_3_lane_1 | primary_3_lane_2);
 always @(posedge i_clk) primary_code[18 +:6] <= ({6{primary_3_hold}} & primary_code[18 +:6])
     | ({6{primary_3_lane_0}} & secondary_word_code[6 +:6])
     | ({6{primary_3_lane_1}} & primary_word_code[0 +:6])
     | ({6{primary_3_lane_2}} & primary_word_code[6 +:6]);
 wire primary_4_lane_0=write_k3w4[0] | write_k3w8[0];
 wire primary_4_lane_1=write_k4[0];
 wire primary_4_lane_2=write_k5[1];
 wire primary_4_hold=!(i_weight_clear | primary_4_lane_0 | primary_4_lane_1 | primary_4_lane_2);
 always @(posedge i_clk) primary_code[24 +:6] <= ({6{primary_4_hold}} & primary_code[24 +:6])
     | ({6{primary_4_lane_0}} & primary_word_code[12 +:6])
     | ({6{primary_4_lane_1}} & primary_word_code[18 +:6])
     | ({6{primary_4_lane_2}} & primary_word_code[0 +:6]);
 wire primary_5_lane_0=write_k3w8[0];
 wire primary_5_lane_1=write_k4[3] | write_k5[4];
 wire primary_5_hold=!(i_weight_clear | primary_5_lane_0 | primary_5_lane_1);
 always @(posedge i_clk) primary_code[30 +:6] <= ({6{primary_5_hold}} & primary_code[30 +:6])
     | ({6{primary_5_lane_0}} & secondary_word_code[12 +:6])
     | ({6{primary_5_lane_1}} & primary_word_code[18 +:6]);
 wire primary_6_lane_0=write_k3w4[0] | write_k3w8[0] | write_k5[1];
 wire primary_6_lane_1=write_k4[1];
 wire primary_6_hold=!(i_weight_clear | primary_6_lane_0 | primary_6_lane_1);
 always @(posedge i_clk) primary_code[36 +:6] <= ({6{primary_6_hold}} & primary_code[36 +:6])
     | ({6{primary_6_lane_0}} & primary_word_code[18 +:6])
     | ({6{primary_6_lane_1}} & primary_word_code[6 +:6]);
 wire primary_7_lane_0=write_k3w8[0];
 wire primary_7_lane_1=write_k5[1];
 wire primary_7_hold=!(i_weight_clear | primary_7_lane_0 | primary_7_lane_1);
 always @(posedge i_clk) primary_code[42 +:6] <= ({6{primary_7_hold}} & primary_code[42 +:6])
     | ({6{primary_7_lane_0}} & secondary_word_code[18 +:6])
     | ({6{primary_7_lane_1}} & primary_word_code[6 +:6]);
 wire primary_8_lane_0=write_k3w4[1] | write_k3w8[1] | write_k5[2];
 wire primary_8_lane_1=write_k4[1];
 wire primary_8_hold=!(i_weight_clear | primary_8_lane_0 | primary_8_lane_1);
 always @(posedge i_clk) primary_code[48 +:6] <= ({6{primary_8_hold}} & primary_code[48 +:6])
     | ({6{primary_8_lane_0}} & primary_word_code[0 +:6])
     | ({6{primary_8_lane_1}} & primary_word_code[12 +:6]);
 wire primary_9_lane_0=write_k3w8[1];
 wire primary_9_lane_1=write_k4[1];
 wire primary_9_lane_2=write_k5[1];
 wire primary_9_hold=!(i_weight_clear | primary_9_lane_0 | primary_9_lane_1 | primary_9_lane_2);
 always @(posedge i_clk) primary_code[54 +:6] <= ({6{primary_9_hold}} & primary_code[54 +:6])
     | ({6{primary_9_lane_0}} & secondary_word_code[0 +:6])
     | ({6{primary_9_lane_1}} & primary_word_code[0 +:6])
     | ({6{primary_9_lane_2}} & primary_word_code[12 +:6]);
 wire primary_10_lane_0=write_k3w4[1] | write_k3w8[1] | write_k5[2];
 wire primary_10_lane_1=write_k4[1];
 wire primary_10_hold=!(i_weight_clear | primary_10_lane_0 | primary_10_lane_1);
 always @(posedge i_clk) primary_code[60 +:6] <= ({6{primary_10_hold}} & primary_code[60 +:6])
     | ({6{primary_10_lane_0}} & primary_word_code[6 +:6])
     | ({6{primary_10_lane_1}} & primary_word_code[18 +:6]);
 wire primary_11_lane_0=write_k3w8[1];
 wire primary_11_lane_1=write_k5[6];
 wire primary_11_hold=!(i_weight_clear | primary_11_lane_0 | primary_11_lane_1);
 always @(posedge i_clk) primary_code[66 +:6] <= ({6{primary_11_hold}} & primary_code[66 +:6])
     | ({6{primary_11_lane_0}} & secondary_word_code[6 +:6])
     | ({6{primary_11_lane_1}} & primary_word_code[0 +:6]);
 wire primary_12_lane_0=write_k3w4[1] | write_k3w8[1];
 wire primary_12_lane_1=write_k4[2];
 wire primary_12_lane_2=write_k5[3];
 wire primary_12_hold=!(i_weight_clear | primary_12_lane_0 | primary_12_lane_1 | primary_12_lane_2);
 always @(posedge i_clk) primary_code[72 +:6] <= ({6{primary_12_hold}} & primary_code[72 +:6])
     | ({6{primary_12_lane_0}} & primary_word_code[12 +:6])
     | ({6{primary_12_lane_1}} & primary_word_code[6 +:6])
     | ({6{primary_12_lane_2}} & primary_word_code[0 +:6]);
 wire primary_13_lane_0=write_k3w8[1];
 wire primary_13_lane_1=write_k5[2];
 wire primary_13_hold=!(i_weight_clear | primary_13_lane_0 | primary_13_lane_1);
 always @(posedge i_clk) primary_code[78 +:6] <= ({6{primary_13_hold}} & primary_code[78 +:6])
     | ({6{primary_13_lane_0}} & secondary_word_code[12 +:6])
     | ({6{primary_13_lane_1}} & primary_word_code[12 +:6]);
 wire primary_14_lane_0=write_k3w4[1] | write_k3w8[1];
 wire primary_14_lane_1=write_k4[2];
 wire primary_14_lane_2=write_k5[3];
 wire primary_14_hold=!(i_weight_clear | primary_14_lane_0 | primary_14_lane_1 | primary_14_lane_2);
 always @(posedge i_clk) primary_code[84 +:6] <= ({6{primary_14_hold}} & primary_code[84 +:6])
     | ({6{primary_14_lane_0}} & primary_word_code[18 +:6])
     | ({6{primary_14_lane_1}} & primary_word_code[12 +:6])
     | ({6{primary_14_lane_2}} & primary_word_code[6 +:6]);
 wire primary_15_lane_0=write_k3w8[1];
 wire primary_15_lane_1=write_k4[2];
 wire primary_15_lane_2=write_k5[2];
 wire primary_15_hold=!(i_weight_clear | primary_15_lane_0 | primary_15_lane_1 | primary_15_lane_2);
 always @(posedge i_clk) primary_code[90 +:6] <= ({6{primary_15_hold}} & primary_code[90 +:6])
     | ({6{primary_15_lane_0}} & secondary_word_code[18 +:6])
     | ({6{primary_15_lane_1}} & primary_word_code[0 +:6])
     | ({6{primary_15_lane_2}} & primary_word_code[18 +:6]);
 wire primary_16_lane_0=write_k3w4[2] | write_k3w8[2];
 wire primary_16_lane_1=write_k4[2];
 wire primary_16_lane_2=write_k5[3];
 wire primary_16_hold=!(i_weight_clear | primary_16_lane_0 | primary_16_lane_1 | primary_16_lane_2);
 always @(posedge i_clk) primary_code[96 +:6] <= ({6{primary_16_hold}} & primary_code[96 +:6])
     | ({6{primary_16_lane_0}} & primary_word_code[0 +:6])
     | ({6{primary_16_lane_1}} & primary_word_code[18 +:6])
     | ({6{primary_16_lane_2}} & primary_word_code[12 +:6]);
 wire primary_17_lane_0=write_k3w8[2];
 wire primary_17_lane_1=write_k4[3] | write_k5[4];
 wire primary_17_hold=!(i_weight_clear | primary_17_lane_0 | primary_17_lane_1);
 always @(posedge i_clk) primary_code[102 +:6] <= ({6{primary_17_hold}} & primary_code[102 +:6])
     | ({6{primary_17_lane_0}} & secondary_word_code[0 +:6])
     | ({6{primary_17_lane_1}} & primary_word_code[6 +:6]);
 wire primary_18_lane_0=write_k5[3];
 wire primary_18_hold=!(i_weight_clear | primary_18_lane_0);
 always @(posedge i_clk) primary_code[108 +:6] <= ({6{primary_18_hold}} & primary_code[108 +:6])
     | ({6{primary_18_lane_0}} & primary_word_code[18 +:6]);
 wire primary_19_lane_0=write_k4[3] | write_k5[4];
 wire primary_19_hold=!(i_weight_clear | primary_19_lane_0);
 always @(posedge i_clk) primary_code[114 +:6] <= ({6{primary_19_hold}} & primary_code[114 +:6])
     | ({6{primary_19_lane_0}} & primary_word_code[0 +:6]);
 wire primary_20_lane_0=write_k4[3] | write_k5[4];
 wire primary_20_hold=!(i_weight_clear | primary_20_lane_0);
 always @(posedge i_clk) primary_code[120 +:6] <= ({6{primary_20_hold}} & primary_code[120 +:6])
     | ({6{primary_20_lane_0}} & primary_word_code[12 +:6]);
 wire primary_21_lane_0=write_k5[5];
 wire primary_21_hold=!(i_weight_clear | primary_21_lane_0);
 always @(posedge i_clk) primary_code[126 +:6] <= ({6{primary_21_hold}} & primary_code[126 +:6])
     | ({6{primary_21_lane_0}} & primary_word_code[0 +:6]);
 wire primary_22_lane_0=write_k5[5];
 wire primary_22_hold=!(i_weight_clear | primary_22_lane_0);
 always @(posedge i_clk) primary_code[132 +:6] <= ({6{primary_22_hold}} & primary_code[132 +:6])
     | ({6{primary_22_lane_0}} & primary_word_code[6 +:6]);
 wire primary_23_lane_0=write_k5[5];
 wire primary_23_hold=!(i_weight_clear | primary_23_lane_0);
 always @(posedge i_clk) primary_code[138 +:6] <= ({6{primary_23_hold}} & primary_code[138 +:6])
     | ({6{primary_23_lane_0}} & primary_word_code[12 +:6]);
 wire primary_24_lane_0=write_k5[5];
 wire primary_24_hold=!(i_weight_clear | primary_24_lane_0);
 always @(posedge i_clk) primary_code[144 +:6] <= ({6{primary_24_hold}} & primary_code[144 +:6])
     | ({6{primary_24_lane_0}} & primary_word_code[18 +:6]);
 wire secondary_0_lane_0=write_k4w8[0];
 wire secondary_0_lane_1=write_k5w8[0];
 wire secondary_0_hold=!(i_weight_clear | secondary_0_lane_0 | secondary_0_lane_1);
 always @(posedge i_clk) secondary_code[0 +:6] <= ({6{secondary_0_hold}} & secondary_code[0 +:6])
     | ({6{secondary_0_lane_0}} & secondary_word_code[6 +:6])
     | ({6{secondary_0_lane_1}} & secondary_word_code[12 +:6]);
 wire secondary_1_lane_0=write_k5w8[0];
 wire secondary_1_hold=!(i_weight_clear | secondary_1_lane_0);
 always @(posedge i_clk) secondary_code[6 +:6] <= ({6{secondary_1_hold}} & secondary_code[6 +:6])
     | ({6{secondary_1_lane_0}} & secondary_word_code[0 +:6]);
 wire secondary_2_lane_0=write_k4w8[0];
 wire secondary_2_lane_1=write_k5w8[0];
 wire secondary_2_hold=!(i_weight_clear | secondary_2_lane_0 | secondary_2_lane_1);
 always @(posedge i_clk) secondary_code[12 +:6] <= ({6{secondary_2_hold}} & secondary_code[12 +:6])
     | ({6{secondary_2_lane_0}} & secondary_word_code[12 +:6])
     | ({6{secondary_2_lane_1}} & secondary_word_code[18 +:6]);
 wire secondary_3_lane_0=write_k4w8[0];
 wire secondary_3_lane_1=write_k5w8[0];
 wire secondary_3_hold=!(i_weight_clear | secondary_3_lane_0 | secondary_3_lane_1);
 always @(posedge i_clk) secondary_code[18 +:6] <= ({6{secondary_3_hold}} & secondary_code[18 +:6])
     | ({6{secondary_3_lane_0}} & secondary_word_code[0 +:6])
     | ({6{secondary_3_lane_1}} & secondary_word_code[6 +:6]);
 wire secondary_4_lane_0=write_k4w8[0];
 wire secondary_4_lane_1=write_k5w8[1];
 wire secondary_4_hold=!(i_weight_clear | secondary_4_lane_0 | secondary_4_lane_1);
 always @(posedge i_clk) secondary_code[24 +:6] <= ({6{secondary_4_hold}} & secondary_code[24 +:6])
     | ({6{secondary_4_lane_0}} & secondary_word_code[18 +:6])
     | ({6{secondary_4_lane_1}} & secondary_word_code[0 +:6]);
 wire secondary_5_lane_0=write_k4w8[3] | write_k5w8[4];
 wire secondary_5_hold=!(i_weight_clear | secondary_5_lane_0);
 always @(posedge i_clk) secondary_code[30 +:6] <= ({6{secondary_5_hold}} & secondary_code[30 +:6])
     | ({6{secondary_5_lane_0}} & secondary_word_code[18 +:6]);
 wire secondary_6_lane_0=write_k4w8[1];
 wire secondary_6_lane_1=write_k5w8[1];
 wire secondary_6_hold=!(i_weight_clear | secondary_6_lane_0 | secondary_6_lane_1);
 always @(posedge i_clk) secondary_code[36 +:6] <= ({6{secondary_6_hold}} & secondary_code[36 +:6])
     | ({6{secondary_6_lane_0}} & secondary_word_code[6 +:6])
     | ({6{secondary_6_lane_1}} & secondary_word_code[18 +:6]);
 wire secondary_7_lane_0=write_k5w8[1];
 wire secondary_7_hold=!(i_weight_clear | secondary_7_lane_0);
 always @(posedge i_clk) secondary_code[42 +:6] <= ({6{secondary_7_hold}} & secondary_code[42 +:6])
     | ({6{secondary_7_lane_0}} & secondary_word_code[6 +:6]);
 wire secondary_8_lane_0=write_k4w8[1];
 wire secondary_8_lane_1=write_k5w8[2];
 wire secondary_8_hold=!(i_weight_clear | secondary_8_lane_0 | secondary_8_lane_1);
 always @(posedge i_clk) secondary_code[48 +:6] <= ({6{secondary_8_hold}} & secondary_code[48 +:6])
     | ({6{secondary_8_lane_0}} & secondary_word_code[12 +:6])
     | ({6{secondary_8_lane_1}} & secondary_word_code[0 +:6]);
 wire secondary_9_lane_0=write_k4w8[1];
 wire secondary_9_lane_1=write_k5w8[1];
 wire secondary_9_hold=!(i_weight_clear | secondary_9_lane_0 | secondary_9_lane_1);
 always @(posedge i_clk) secondary_code[54 +:6] <= ({6{secondary_9_hold}} & secondary_code[54 +:6])
     | ({6{secondary_9_lane_0}} & secondary_word_code[0 +:6])
     | ({6{secondary_9_lane_1}} & secondary_word_code[12 +:6]);
 wire secondary_10_lane_0=write_k4w8[1];
 wire secondary_10_lane_1=write_k5w8[2];
 wire secondary_10_hold=!(i_weight_clear | secondary_10_lane_0 | secondary_10_lane_1);
 always @(posedge i_clk) secondary_code[60 +:6] <= ({6{secondary_10_hold}} & secondary_code[60 +:6])
     | ({6{secondary_10_lane_0}} & secondary_word_code[18 +:6])
     | ({6{secondary_10_lane_1}} & secondary_word_code[6 +:6]);
 wire secondary_11_lane_0=write_k5w8[6];
 wire secondary_11_hold=!(i_weight_clear | secondary_11_lane_0);
 always @(posedge i_clk) secondary_code[66 +:6] <= ({6{secondary_11_hold}} & secondary_code[66 +:6])
     | ({6{secondary_11_lane_0}} & secondary_word_code[0 +:6]);
 wire secondary_12_lane_0=write_k4w8[2];
 wire secondary_12_lane_1=write_k5w8[3];
 wire secondary_12_hold=!(i_weight_clear | secondary_12_lane_0 | secondary_12_lane_1);
 always @(posedge i_clk) secondary_code[72 +:6] <= ({6{secondary_12_hold}} & secondary_code[72 +:6])
     | ({6{secondary_12_lane_0}} & secondary_word_code[6 +:6])
     | ({6{secondary_12_lane_1}} & secondary_word_code[0 +:6]);
 wire secondary_13_lane_0=write_k5w8[2];
 wire secondary_13_hold=!(i_weight_clear | secondary_13_lane_0);
 always @(posedge i_clk) secondary_code[78 +:6] <= ({6{secondary_13_hold}} & secondary_code[78 +:6])
     | ({6{secondary_13_lane_0}} & secondary_word_code[12 +:6]);
 wire secondary_14_lane_0=write_k4w8[2];
 wire secondary_14_lane_1=write_k5w8[3];
 wire secondary_14_hold=!(i_weight_clear | secondary_14_lane_0 | secondary_14_lane_1);
 always @(posedge i_clk) secondary_code[84 +:6] <= ({6{secondary_14_hold}} & secondary_code[84 +:6])
     | ({6{secondary_14_lane_0}} & secondary_word_code[12 +:6])
     | ({6{secondary_14_lane_1}} & secondary_word_code[6 +:6]);
 wire secondary_15_lane_0=write_k4w8[2];
 wire secondary_15_lane_1=write_k5w8[2];
 wire secondary_15_hold=!(i_weight_clear | secondary_15_lane_0 | secondary_15_lane_1);
 always @(posedge i_clk) secondary_code[90 +:6] <= ({6{secondary_15_hold}} & secondary_code[90 +:6])
     | ({6{secondary_15_lane_0}} & secondary_word_code[0 +:6])
     | ({6{secondary_15_lane_1}} & secondary_word_code[18 +:6]);
 wire secondary_16_lane_0=write_k4w8[2];
 wire secondary_16_lane_1=write_k5w8[3];
 wire secondary_16_hold=!(i_weight_clear | secondary_16_lane_0 | secondary_16_lane_1);
 always @(posedge i_clk) secondary_code[96 +:6] <= ({6{secondary_16_hold}} & secondary_code[96 +:6])
     | ({6{secondary_16_lane_0}} & secondary_word_code[18 +:6])
     | ({6{secondary_16_lane_1}} & secondary_word_code[12 +:6]);
 wire secondary_17_lane_0=write_k4w8[3] | write_k5w8[4];
 wire secondary_17_hold=!(i_weight_clear | secondary_17_lane_0);
 always @(posedge i_clk) secondary_code[102 +:6] <= ({6{secondary_17_hold}} & secondary_code[102 +:6])
     | ({6{secondary_17_lane_0}} & secondary_word_code[6 +:6]);
 wire secondary_18_lane_0=write_k5w8[3];
 wire secondary_18_hold=!(i_weight_clear | secondary_18_lane_0);
 always @(posedge i_clk) secondary_code[108 +:6] <= ({6{secondary_18_hold}} & secondary_code[108 +:6])
     | ({6{secondary_18_lane_0}} & secondary_word_code[18 +:6]);
 wire secondary_19_lane_0=write_k4w8[3] | write_k5w8[4];
 wire secondary_19_hold=!(i_weight_clear | secondary_19_lane_0);
 always @(posedge i_clk) secondary_code[114 +:6] <= ({6{secondary_19_hold}} & secondary_code[114 +:6])
     | ({6{secondary_19_lane_0}} & secondary_word_code[0 +:6]);
 wire secondary_20_lane_0=write_k4w8[3] | write_k5w8[4];
 wire secondary_20_hold=!(i_weight_clear | secondary_20_lane_0);
 always @(posedge i_clk) secondary_code[120 +:6] <= ({6{secondary_20_hold}} & secondary_code[120 +:6])
     | ({6{secondary_20_lane_0}} & secondary_word_code[12 +:6]);
 wire secondary_21_lane_0=write_k5w8[5];
 wire secondary_21_hold=!(i_weight_clear | secondary_21_lane_0);
 always @(posedge i_clk) secondary_code[126 +:6] <= ({6{secondary_21_hold}} & secondary_code[126 +:6])
     | ({6{secondary_21_lane_0}} & secondary_word_code[0 +:6]);
 wire secondary_22_lane_0=write_k5w8[5];
 wire secondary_22_hold=!(i_weight_clear | secondary_22_lane_0);
 always @(posedge i_clk) secondary_code[132 +:6] <= ({6{secondary_22_hold}} & secondary_code[132 +:6])
     | ({6{secondary_22_lane_0}} & secondary_word_code[6 +:6]);
 wire secondary_23_lane_0=write_k5w8[5];
 wire secondary_23_hold=!(i_weight_clear | secondary_23_lane_0);
 always @(posedge i_clk) secondary_code[138 +:6] <= ({6{secondary_23_hold}} & secondary_code[138 +:6])
     | ({6{secondary_23_lane_0}} & secondary_word_code[12 +:6]);
 wire secondary_24_lane_0=write_k5w8[5];
 wire secondary_24_hold=!(i_weight_clear | secondary_24_lane_0);
 always @(posedge i_clk) secondary_code[144 +:6] <= ({6{secondary_24_hold}} & secondary_code[144 +:6])
     | ({6{secondary_24_lane_0}} & secondary_word_code[18 +:6]);

 localparam [124:0] DIRECT_SLOTS={5'd23,5'd22,5'd21,5'd20,5'd18,5'd16,5'd15,5'd17,5'd14,5'd11,5'd13,5'd10,5'd12,5'd24,5'd9,5'd6,5'd8,5'd5,5'd7,5'd19,5'd4,5'd1,5'd3,5'd0,5'd2};
 generate for(g=0;g<25;g=g+1)begin: COEF
  // Zeroing magnitude enables exactly matches a zero pixel, including
  // the complemented negative PP bits and original global correction.
  localparam integer DIRECT_POS=DIRECT_SLOTS[g*5 +:5];
  localparam integer PACKED_POS=(g<18)?((g/2)/3)*5+(g/2)%3+2:0;
  wire tap_mask=packed_mode?i_column_mask[PACKED_POS%5]:i_column_mask[DIRECT_POS%5];
  wire [5:0] raw_code=select_high?secondary_code[g*6 +:6]:primary_code[g*6 +:6];
  always @(posedge i_clk) selected_code[g*6 +:6]<=
   {~raw_code[5],raw_code[4:3]&{2{tap_mask}},~raw_code[2],raw_code[1:0]&{2{tap_mask}}};
 end endgenerate

 // Accumulate the two Booth correction counts as each weight word arrives.
 function [2:0] count_four;
  input [3:0] flags;
  reg [1:0] first_pair,second_pair;
  begin
   first_pair={1'b0,flags[0]}+{1'b0,flags[1]};
   second_pair={1'b0,flags[2]}+{1'b0,flags[3]};
   count_four={1'b0,first_pair}+{1'b0,second_pair};
  end
 endfunction

 // K3 and K5 have one coefficient in their last word. K4 uses every byte.
 wire single_weight_word=write_k3w4[2]||write_k3w8[2]||write_k5[6];
 wire [3:0] low_once,low_twice,high_once,high_twice;
 generate for(genvar weight_byte=0;weight_byte<4;weight_byte=weight_byte+1)begin: INGRESS_SIGN
  wire used_byte=(weight_byte==0)||!single_weight_word;
  wire [1:0] low_sign=booth_sign({weight_nibbles[15-weight_byte*4 -:4],1'b0});
  wire [1:0] high_sign=booth_sign(i_weight_data[31-weight_byte*8 -:5]);
  assign low_once[weight_byte]=used_byte&&low_sign[0];
  assign low_twice[weight_byte]=used_byte&&low_sign[1];
  assign high_once[weight_byte]=used_byte&&high_sign[0];
  assign high_twice[weight_byte]=used_byte&&high_sign[1];
 end endgenerate

 reg correction_word_pending;
 reg [4:0] low_word_weight,high_word_weight;
 reg [6:0] low_sign_count,high_sign_count;
 always @(posedge i_clk or negedge core_rst_n)
  if(!core_rst_n) correction_word_pending<=1'b0;
  else correction_word_pending<=i_weight_write;

 always @(posedge i_clk)begin
  low_word_weight<={count_four(low_twice),2'b0}+{2'b0,count_four(low_once)};
  high_word_weight<={count_four(high_twice),2'b0}+{2'b0,count_four(high_once)};
  if(i_weight_clear)begin
   low_sign_count<=7'd0;
   high_sign_count<=7'd0;
  end else if(correction_word_pending)begin
   low_sign_count<=low_sign_count+{2'b0,low_word_weight};
   high_sign_count<=high_sign_count+{2'b0,high_word_weight};
  end
 end

 // The final staged count is available by i_cfg. Pipeline its packed form
 // and select the original phase on the same edge as the old operand_high.
 reg [9:0] packed_sign_count,selected_sign_weight;
 wire use_low_count=!packed_mode&&!select_high;
 wire [10:0] offset_hi={10'b0,selected_sign_weight[9]}-{1'b0,selected_sign_weight};
 always @(posedge i_clk)begin
  // A packed K3 transaction has nine weights, so high_sign_count is <=45.
  packed_sign_count<={3'b0,low_sign_count}+{high_sign_count[5:0],4'b0};
  selected_sign_weight<=({10{packed_mode}}&packed_sign_count)
                      |({10{select_high}}&{3'b0,high_sign_count})
                      |({10{use_low_count}}&{3'b0,low_sign_count});
  selected_offset<={offset_hi,selected_sign_weight[8:0]};
 end

 // Valid and phase are common to the four lanes. Only the address state is shared.
 wire [3:0] lane_retire;
 wire retire_address=lane_retire[0];
 reg [9:0] address_state;
 reg address_started,address_low_full,address_finished;
 wire advance_upper=slow_mode||address_state[0];
 wire upper_full=address_low_full&&(&address_state[9:5]);
 assign o_finish=address_finished;
 always @(posedge i_clk or negedge core_rst_n)begin
  if(!core_rst_n)begin
   address_state<=0;address_started<=0;address_low_full<=0;address_finished<=0;
  end else if(retire_address)begin
   if(address_started&&(slow_mode ? address_state==10'd1021 : address_state==10'd1022))address_finished<=1;
    if(!address_started)address_started<=1;
    else begin
     if(!slow_mode||upper_full)address_state[0]<=~address_state[0];
     if(advance_upper)begin
      address_state[4:1]<=address_state[4:1]+1'b1;
      if(address_low_full)address_state[9:5]<=address_state[9:5]+1'b1;
      address_low_full<=address_state[4:1]==4'd14;
     end
    end
  end
 end

 // Share sites with the same direct and packed source.
 wire [367:0] shared_pixels=i_pixels;
 localparam [599:0] LANE_SITES={6'd44,6'd43,6'd42,6'd41,6'd39,6'd37,6'd36,6'd38,6'd35,6'd30,6'd33,6'd29,6'd32,6'd45,6'd28,6'd23,6'd26,6'd22,6'd25,6'd40,6'd21,6'd16,6'd19,6'd15,6'd18,6'd39,6'd38,6'd37,6'd36,6'd33,6'd30,6'd29,6'd31,6'd28,6'd23,6'd26,6'd22,6'd25,6'd40,6'd21,6'd16,6'd19,6'd15,6'd18,6'd34,6'd14,6'd11,6'd13,6'd10,6'd12,6'd33,6'd32,6'd30,6'd29,6'd26,6'd23,6'd22,6'd24,6'd21,6'd16,6'd19,6'd15,6'd18,6'd34,6'd14,6'd11,6'd13,6'd10,6'd12,6'd27,6'd9,6'd6,6'd8,6'd5,6'd7,6'd26,6'd25,6'd23,6'd22,6'd19,6'd16,6'd15,6'd17,6'd14,6'd11,6'd13,6'd10,6'd12,6'd27,6'd9,6'd6,6'd8,6'd5,6'd7,6'd20,6'd4,6'd1,6'd3,6'd0,6'd2};
 generate
 for(g=0;g<4;g=g+1)begin: LANE
  wire [199:0] lane_pixels;
  for(genvar slot=0;slot<25;slot=slot+1)begin: VIEW_SLOT
   localparam integer SITE=LANE_SITES[(g*25+slot)*6 +:6];
   assign lane_pixels[slot*8 +:8]=shared_pixels[SITE*8 +:8];
  end

  localparam [1:0] LANE_ID=g;
  wire [1:0] lane_address_tag=LANE_ID&{2{address_started}};
  assign o_addr[g*12 +:12]={address_state[9:6],lane_address_tag,address_state[5:0]};
  hw3_mp25 u_dot(i_clk,core_rst_n,w8,packed_mode,slow_mode,i_phase_high,i_valid[g],lane_pixels,selected_code,selected_offset,o_valid[g],o_data[g*8 +:8],lane_retire[g]);
 end endgenerate
endmodule
// Exact weight-nibble decomposition. Configuration is stable for a transaction.
module hw3_mp25 (
 input wire i_clk,i_rst_n,i_w8,i_packed,i_slow,i_phase_high,i_valid,
 input wire [199:0] i_pixels,
 input wire [149:0] i_selected_code,
 input wire [19:0] i_selected_offset,
 output reg o_valid,output reg [7:0] o_data,output wire o_retire
);
 reg signed [19:0] level5;
 reg signed [12:0] low_saved;
 reg signed [16:0] full_sum;
 reg [10:0] valid_pipe,phase_pipe;
 wire retire=valid_pipe[10]&&(!i_slow||phase_pipe[10]);
 assign o_retire=retire;
 reg [8:0] pp[0:49];
 genvar g,b;
 generate for(g=0;g<25;g=g+1)begin: PARTIAL
  localparam integer PW=8;
  wire [7:0] pixel=i_pixels[g*8 +:8];
  wire [5:0] booth=i_selected_code[g*6 +:6];
  wire [9:0] padded_pixel={1'b0,pixel,1'b0};
  for(b=0;b<9;b=b+1)begin: BOOTH_BIT
   always @(posedge i_clk) pp[2*g][b]<=((padded_pixel[b+1]&booth[0])|(padded_pixel[b]&booth[1]))~^booth[2];
   always @(posedge i_clk) pp[2*g+1][b]<=((padded_pixel[b+1]&booth[3])|(padded_pixel[b]&booth[4]))~^booth[5];
  end
 end endgenerate
 // Fixed weighted-column CSA. Packed high terms align after cut 4.

 wire booth_l1_odd_0_0_c;
 wire booth_l1_odd_0_1_s=pp[14][0]^pp[18][0]^pp[22][0];
 wire booth_l1_odd_0_1_c=(pp[14][0]&pp[18][0])|(pp[14][0]&pp[22][0])|(pp[18][0]&pp[22][0]);
 wire booth_l1_odd_0_2_s=pp[26][0]^pp[30][0]^pp[34][0];
 wire booth_l1_odd_0_2_c=(pp[26][0]&pp[30][0])|(pp[26][0]&pp[34][0])|(pp[30][0]&pp[34][0]);

 wire booth_l1_odd_1_0_c;
 wire booth_l1_odd_1_1_s=pp[14][1]^pp[18][1]^pp[22][1];
 wire booth_l1_odd_1_1_c=(pp[14][1]&pp[18][1])|(pp[14][1]&pp[22][1])|(pp[18][1]&pp[22][1]);
 wire booth_l1_odd_1_2_s=pp[26][1]^pp[30][1]^pp[34][1];
 wire booth_l1_odd_1_2_c=(pp[26][1]&pp[30][1])|(pp[26][1]&pp[34][1])|(pp[30][1]&pp[34][1]);

 wire booth_l1_odd_2_0_c;
 wire booth_l1_odd_2_1_s=pp[7][0]^pp[10][2]^pp[11][0];
 wire booth_l1_odd_2_1_c=(pp[7][0]&pp[10][2])|(pp[7][0]&pp[11][0])|(pp[10][2]&pp[11][0]);
 wire booth_l1_odd_2_2_s=pp[14][2]^pp[15][0]^pp[18][2];
 wire booth_l1_odd_2_2_c=(pp[14][2]&pp[15][0])|(pp[14][2]&pp[18][2])|(pp[15][0]&pp[18][2]);

 wire booth_l1_odd_2_3_c;
 wire booth_l1_odd_2_4_s=pp[26][2]^pp[27][0]^pp[30][2];
 wire booth_l1_odd_2_4_c=(pp[26][2]&pp[27][0])|(pp[26][2]&pp[30][2])|(pp[27][0]&pp[30][2]);
 wire booth_l1_odd_2_5_s=pp[31][0]^pp[34][2]^pp[35][0];
 wire booth_l1_odd_2_5_c=(pp[31][0]&pp[34][2])|(pp[31][0]&pp[35][0])|(pp[34][2]&pp[35][0]);

 wire booth_l1_odd_3_0_c;
 wire booth_l1_odd_3_1_s=pp[7][1]^pp[10][3]^pp[11][1];
 wire booth_l1_odd_3_1_c=(pp[7][1]&pp[10][3])|(pp[7][1]&pp[11][1])|(pp[10][3]&pp[11][1]);
 wire booth_l1_odd_3_2_s=pp[14][3]^pp[15][1]^pp[18][3];
 wire booth_l1_odd_3_2_c=(pp[14][3]&pp[15][1])|(pp[14][3]&pp[18][3])|(pp[15][1]&pp[18][3]);

 wire booth_l1_odd_3_3_c;
 wire booth_l1_odd_3_4_s=pp[26][3]^pp[27][1]^pp[30][3];
 wire booth_l1_odd_3_4_c=(pp[26][3]&pp[27][1])|(pp[26][3]&pp[30][3])|(pp[27][1]&pp[30][3]);
 wire booth_l1_odd_3_5_s=pp[31][1]^pp[34][3]^pp[35][1];
 wire booth_l1_odd_3_5_c=(pp[31][1]&pp[34][3])|(pp[31][1]&pp[35][1])|(pp[34][3]&pp[35][1]);

 wire booth_l1_odd_4_0_c;
 wire booth_l1_odd_4_1_s=pp[7][2]^pp[10][4]^pp[11][2];
 wire booth_l1_odd_4_1_c=(pp[7][2]&pp[10][4])|(pp[7][2]&pp[11][2])|(pp[10][4]&pp[11][2]);
 wire booth_l1_odd_4_2_s=pp[14][4]^pp[15][2]^pp[18][4];
 wire booth_l1_odd_4_2_c=(pp[14][4]&pp[15][2])|(pp[14][4]&pp[18][4])|(pp[15][2]&pp[18][4]);

 wire booth_l1_odd_4_3_c;
 wire booth_l1_odd_4_4_s=pp[26][4]^pp[27][2]^pp[30][4];
 wire booth_l1_odd_4_4_c=(pp[26][4]&pp[27][2])|(pp[26][4]&pp[30][4])|(pp[27][2]&pp[30][4]);
 wire booth_l1_odd_4_5_s=pp[31][2]^pp[34][4]^pp[35][2];
 wire booth_l1_odd_4_5_c=(pp[31][2]&pp[34][4])|(pp[31][2]&pp[35][2])|(pp[34][4]&pp[35][2]);

 wire booth_l1_odd_5_0_c;
 wire booth_l1_odd_5_1_s=pp[7][3]^pp[10][5]^pp[11][3];
 wire booth_l1_odd_5_1_c=(pp[7][3]&pp[10][5])|(pp[7][3]&pp[11][3])|(pp[10][5]&pp[11][3]);
 wire booth_l1_odd_5_2_s=pp[14][5]^pp[15][3]^pp[18][5];
 wire booth_l1_odd_5_2_c=(pp[14][5]&pp[15][3])|(pp[14][5]&pp[18][5])|(pp[15][3]&pp[18][5]);

 wire booth_l1_odd_5_3_c;
 wire booth_l1_odd_5_4_s=pp[26][5]^pp[27][3]^pp[30][5];
 wire booth_l1_odd_5_4_c=(pp[26][5]&pp[27][3])|(pp[26][5]&pp[30][5])|(pp[27][3]&pp[30][5]);
 wire booth_l1_odd_5_5_s=pp[31][3]^pp[34][5]^pp[35][3];
 wire booth_l1_odd_5_5_c=(pp[31][3]&pp[34][5])|(pp[31][3]&pp[35][3])|(pp[34][5]&pp[35][3]);

 wire booth_l1_odd_6_0_c;
 wire booth_l1_odd_6_1_s=pp[7][4]^pp[10][6]^pp[11][4];
 wire booth_l1_odd_6_1_c=(pp[7][4]&pp[10][6])|(pp[7][4]&pp[11][4])|(pp[10][6]&pp[11][4]);
 wire booth_l1_odd_6_2_s=pp[14][6]^pp[15][4]^pp[18][6];
 wire booth_l1_odd_6_2_c=(pp[14][6]&pp[15][4])|(pp[14][6]&pp[18][6])|(pp[15][4]&pp[18][6]);

 wire booth_l1_odd_6_3_c;
 wire booth_l1_odd_6_4_s=pp[26][6]^pp[27][4]^pp[30][6];
 wire booth_l1_odd_6_4_c=(pp[26][6]&pp[27][4])|(pp[26][6]&pp[30][6])|(pp[27][4]&pp[30][6]);
 wire booth_l1_odd_6_5_s=pp[31][4]^pp[34][6]^pp[35][4];
 wire booth_l1_odd_6_5_c=(pp[31][4]&pp[34][6])|(pp[31][4]&pp[35][4])|(pp[34][6]&pp[35][4]);

 wire booth_l1_odd_7_0_c;
 wire booth_l1_odd_7_1_s=pp[7][5]^pp[10][7]^pp[11][5];
 wire booth_l1_odd_7_1_c=(pp[7][5]&pp[10][7])|(pp[7][5]&pp[11][5])|(pp[10][7]&pp[11][5]);
 wire booth_l1_odd_7_2_s=pp[14][7]^pp[15][5]^pp[18][7];
 wire booth_l1_odd_7_2_c=(pp[14][7]&pp[15][5])|(pp[14][7]&pp[18][7])|(pp[15][5]&pp[18][7]);

 wire booth_l1_odd_7_3_c;
 wire booth_l1_odd_7_4_s=pp[26][7]^pp[27][5]^pp[30][7];
 wire booth_l1_odd_7_4_c=(pp[26][7]&pp[27][5])|(pp[26][7]&pp[30][7])|(pp[27][5]&pp[30][7]);
 wire booth_l1_odd_7_5_s=pp[31][5]^pp[34][7]^pp[35][5];
 wire booth_l1_odd_7_5_c=(pp[31][5]&pp[34][7])|(pp[31][5]&pp[35][5])|(pp[34][7]&pp[35][5]);

 wire booth_l1_odd_8_0_c;
 wire booth_l1_odd_8_1_s=pp[7][6]^pp[10][8]^pp[11][6];
 wire booth_l1_odd_8_1_c=(pp[7][6]&pp[10][8])|(pp[7][6]&pp[11][6])|(pp[10][8]&pp[11][6]);
 wire booth_l1_odd_8_2_s=pp[14][8]^pp[15][6]^pp[18][8];
 wire booth_l1_odd_8_2_c=(pp[14][8]&pp[15][6])|(pp[14][8]&pp[18][8])|(pp[15][6]&pp[18][8]);

 wire booth_l1_odd_8_3_c;
 wire booth_l1_odd_8_4_s=pp[26][8]^pp[27][6]^pp[30][8];
 wire booth_l1_odd_8_4_c=(pp[26][8]&pp[27][6])|(pp[26][8]&pp[30][8])|(pp[27][6]&pp[30][8]);
 wire booth_l1_odd_8_5_s=pp[31][6]^pp[34][8]^pp[35][6];
 wire booth_l1_odd_8_5_c=(pp[31][6]&pp[34][8])|(pp[31][6]&pp[35][6])|(pp[34][8]&pp[35][6]);

 wire booth_l1_odd_9_0_c;
 wire booth_l1_odd_9_1_s=pp[15][7]^pp[19][7]^pp[23][7];
 wire booth_l1_odd_9_1_c=(pp[15][7]&pp[19][7])|(pp[15][7]&pp[23][7])|(pp[19][7]&pp[23][7]);
 wire booth_l1_odd_9_2_s=pp[27][7]^pp[31][7]^pp[35][7];
 wire booth_l1_odd_9_2_c=(pp[27][7]&pp[31][7])|(pp[27][7]&pp[35][7])|(pp[31][7]&pp[35][7]);

 wire booth_l1_odd_10_0_c;
 wire booth_l1_odd_10_1_s=pp[15][8]^pp[19][8]^pp[23][8];
 wire booth_l1_odd_10_1_c=(pp[15][8]&pp[19][8])|(pp[15][8]&pp[23][8])|(pp[19][8]&pp[23][8]);
 wire booth_l1_odd_10_2_s=pp[27][8]^pp[31][8]^pp[35][8];
 wire booth_l1_odd_10_2_c=(pp[27][8]&pp[31][8])|(pp[27][8]&pp[35][8])|(pp[31][8]&pp[35][8]);

 wire booth_l1_other_0_0_c;
 wire booth_l1_other_0_1_s=pp[12][0]^pp[16][0]^pp[20][0];
 wire booth_l1_other_0_1_c=(pp[12][0]&pp[16][0])|(pp[12][0]&pp[20][0])|(pp[16][0]&pp[20][0]);
 wire booth_l1_other_0_2_s=pp[24][0]^pp[28][0]^pp[32][0];
 wire booth_l1_other_0_2_c=(pp[24][0]&pp[28][0])|(pp[24][0]&pp[32][0])|(pp[28][0]&pp[32][0]);

 wire booth_l1_other_0_3_c;
 wire booth_l1_other_0_4_s=pp[42][0]^pp[44][0]^pp[46][0];
 wire booth_l1_other_0_4_c=(pp[42][0]&pp[44][0])|(pp[42][0]&pp[46][0])|(pp[44][0]&pp[46][0]);

 wire booth_l1_other_1_0_c;

 wire booth_l1_other_1_1_c;
 wire booth_l1_other_1_2_s=pp[24][1]^pp[28][1]^pp[32][1];
 wire booth_l1_other_1_2_c=(pp[24][1]&pp[28][1])|(pp[24][1]&pp[32][1])|(pp[28][1]&pp[32][1]);
 wire booth_l1_other_1_3_s=pp[36][1]^pp[38][1]^pp[40][1];
 wire booth_l1_other_1_3_c=(pp[36][1]&pp[38][1])|(pp[36][1]&pp[40][1])|(pp[38][1]&pp[40][1]);

 wire booth_l1_other_1_4_c;

 wire booth_l1_other_2_0_c;

 wire booth_l1_other_2_1_c;
 wire booth_l1_other_2_2_s=pp[12][2]^pp[13][0]^pp[16][2];
 wire booth_l1_other_2_2_c=(pp[12][2]&pp[13][0])|(pp[12][2]&pp[16][2])|(pp[13][0]&pp[16][2]);
 wire booth_l1_other_2_3_s=pp[17][0]^pp[20][2]^pp[21][0];
 wire booth_l1_other_2_3_c=(pp[17][0]&pp[20][2])|(pp[17][0]&pp[21][0])|(pp[20][2]&pp[21][0]);

 wire booth_l1_other_2_4_c;
 wire booth_l1_other_2_5_s=pp[29][0]^pp[32][2]^pp[33][0];
 wire booth_l1_other_2_5_c=(pp[29][0]&pp[32][2])|(pp[29][0]&pp[33][0])|(pp[32][2]&pp[33][0]);
 wire booth_l1_other_2_6_s=pp[36][2]^pp[37][0]^pp[38][2];
 wire booth_l1_other_2_6_c=(pp[36][2]&pp[37][0])|(pp[36][2]&pp[38][2])|(pp[37][0]&pp[38][2]);

 wire booth_l1_other_2_7_c;
 wire booth_l1_other_2_8_s=pp[42][2]^pp[43][0]^pp[44][2];
 wire booth_l1_other_2_8_c=(pp[42][2]&pp[43][0])|(pp[42][2]&pp[44][2])|(pp[43][0]&pp[44][2]);
 wire booth_l1_other_2_9_s=pp[45][0]^pp[46][2]^pp[47][0];
 wire booth_l1_other_2_9_c=(pp[45][0]&pp[46][2])|(pp[45][0]&pp[47][0])|(pp[46][2]&pp[47][0]);
 wire booth_l1_other_2_10_s=pp[48][2]^pp[49][0]^i_selected_offset[2];
 wire booth_l1_other_2_10_c=(pp[48][2]&pp[49][0])|(pp[48][2]&i_selected_offset[2])|(pp[49][0]&i_selected_offset[2]);

 wire booth_l1_other_3_0_c;

 wire booth_l1_other_3_1_c;
 wire booth_l1_other_3_2_s=pp[12][3]^pp[13][1]^pp[16][3];
 wire booth_l1_other_3_2_c=(pp[12][3]&pp[13][1])|(pp[12][3]&pp[16][3])|(pp[13][1]&pp[16][3]);
 wire booth_l1_other_3_3_s=pp[17][1]^pp[20][3]^pp[21][1];
 wire booth_l1_other_3_3_c=(pp[17][1]&pp[20][3])|(pp[17][1]&pp[21][1])|(pp[20][3]&pp[21][1]);

 wire booth_l1_other_3_4_c;
 wire booth_l1_other_3_5_s=pp[29][1]^pp[32][3]^pp[33][1];
 wire booth_l1_other_3_5_c=(pp[29][1]&pp[32][3])|(pp[29][1]&pp[33][1])|(pp[32][3]&pp[33][1]);
 wire booth_l1_other_3_6_s=pp[36][3]^pp[37][1]^pp[38][3];
 wire booth_l1_other_3_6_c=(pp[36][3]&pp[37][1])|(pp[36][3]&pp[38][3])|(pp[37][1]&pp[38][3]);

 wire booth_l1_other_3_7_c;
 wire booth_l1_other_3_8_s=pp[42][3]^pp[43][1]^pp[44][3];
 wire booth_l1_other_3_8_c=(pp[42][3]&pp[43][1])|(pp[42][3]&pp[44][3])|(pp[43][1]&pp[44][3]);
 wire booth_l1_other_3_9_s=pp[45][1]^pp[46][3]^pp[47][1];
 wire booth_l1_other_3_9_c=(pp[45][1]&pp[46][3])|(pp[45][1]&pp[47][1])|(pp[46][3]&pp[47][1]);
 wire booth_l1_other_3_10_s=pp[48][3]^pp[49][1]^i_selected_offset[3];
 wire booth_l1_other_3_10_c=(pp[48][3]&pp[49][1])|(pp[48][3]&i_selected_offset[3])|(pp[49][1]&i_selected_offset[3]);

 wire booth_l1_other_4_0_c;

 wire booth_l1_other_4_1_c;
 wire booth_l1_other_4_2_s=pp[12][4]^pp[13][2]^pp[16][4];
 wire booth_l1_other_4_2_c=(pp[12][4]&pp[13][2])|(pp[12][4]&pp[16][4])|(pp[13][2]&pp[16][4]);
 wire booth_l1_other_4_3_s=pp[17][2]^pp[20][4]^pp[21][2];
 wire booth_l1_other_4_3_c=(pp[17][2]&pp[20][4])|(pp[17][2]&pp[21][2])|(pp[20][4]&pp[21][2]);

 wire booth_l1_other_4_4_c;
 wire booth_l1_other_4_5_s=pp[29][2]^pp[32][4]^pp[33][2];
 wire booth_l1_other_4_5_c=(pp[29][2]&pp[32][4])|(pp[29][2]&pp[33][2])|(pp[32][4]&pp[33][2]);
 wire booth_l1_other_4_6_s=pp[36][4]^pp[37][2]^pp[38][4];
 wire booth_l1_other_4_6_c=(pp[36][4]&pp[37][2])|(pp[36][4]&pp[38][4])|(pp[37][2]&pp[38][4]);

 wire booth_l1_other_4_7_c;
 wire booth_l1_other_4_8_s=pp[42][4]^pp[43][2]^pp[44][4];
 wire booth_l1_other_4_8_c=(pp[42][4]&pp[43][2])|(pp[42][4]&pp[44][4])|(pp[43][2]&pp[44][4]);
 wire booth_l1_other_4_9_s=pp[45][2]^pp[46][4]^pp[47][2];
 wire booth_l1_other_4_9_c=(pp[45][2]&pp[46][4])|(pp[45][2]&pp[47][2])|(pp[46][4]&pp[47][2]);
 wire booth_l1_other_4_10_s=pp[48][4]^pp[49][2]^i_selected_offset[4];
 wire booth_l1_other_4_10_c=(pp[48][4]&pp[49][2])|(pp[48][4]&i_selected_offset[4])|(pp[49][2]&i_selected_offset[4]);

 wire booth_l1_other_5_0_c;

 wire booth_l1_other_5_1_c;
 wire booth_l1_other_5_2_s=pp[12][5]^pp[13][3]^pp[16][5];
 wire booth_l1_other_5_2_c=(pp[12][5]&pp[13][3])|(pp[12][5]&pp[16][5])|(pp[13][3]&pp[16][5]);
 wire booth_l1_other_5_3_s=pp[17][3]^pp[20][5]^pp[21][3];
 wire booth_l1_other_5_3_c=(pp[17][3]&pp[20][5])|(pp[17][3]&pp[21][3])|(pp[20][5]&pp[21][3]);

 wire booth_l1_other_5_4_c;
 wire booth_l1_other_5_5_s=pp[29][3]^pp[32][5]^pp[33][3];
 wire booth_l1_other_5_5_c=(pp[29][3]&pp[32][5])|(pp[29][3]&pp[33][3])|(pp[32][5]&pp[33][3]);
 wire booth_l1_other_5_6_s=pp[36][5]^pp[37][3]^pp[38][5];
 wire booth_l1_other_5_6_c=(pp[36][5]&pp[37][3])|(pp[36][5]&pp[38][5])|(pp[37][3]&pp[38][5]);

 wire booth_l1_other_5_7_c;
 wire booth_l1_other_5_8_s=pp[42][5]^pp[43][3]^pp[44][5];
 wire booth_l1_other_5_8_c=(pp[42][5]&pp[43][3])|(pp[42][5]&pp[44][5])|(pp[43][3]&pp[44][5]);
 wire booth_l1_other_5_9_s=pp[45][3]^pp[46][5]^pp[47][3];
 wire booth_l1_other_5_9_c=(pp[45][3]&pp[46][5])|(pp[45][3]&pp[47][3])|(pp[46][5]&pp[47][3]);
 wire booth_l1_other_5_10_s=pp[48][5]^pp[49][3]^i_selected_offset[5];
 wire booth_l1_other_5_10_c=(pp[48][5]&pp[49][3])|(pp[48][5]&i_selected_offset[5])|(pp[49][3]&i_selected_offset[5]);

 wire booth_l1_other_6_0_c;

 wire booth_l1_other_6_1_c;
 wire booth_l1_other_6_2_s=pp[12][6]^pp[13][4]^pp[16][6];
 wire booth_l1_other_6_2_c=(pp[12][6]&pp[13][4])|(pp[12][6]&pp[16][6])|(pp[13][4]&pp[16][6]);
 wire booth_l1_other_6_3_s=pp[17][4]^pp[20][6]^pp[21][4];
 wire booth_l1_other_6_3_c=(pp[17][4]&pp[20][6])|(pp[17][4]&pp[21][4])|(pp[20][6]&pp[21][4]);

 wire booth_l1_other_6_4_c;
 wire booth_l1_other_6_5_s=pp[29][4]^pp[32][6]^pp[33][4];
 wire booth_l1_other_6_5_c=(pp[29][4]&pp[32][6])|(pp[29][4]&pp[33][4])|(pp[32][6]&pp[33][4]);
 wire booth_l1_other_6_6_s=pp[36][6]^pp[37][4]^pp[38][6];
 wire booth_l1_other_6_6_c=(pp[36][6]&pp[37][4])|(pp[36][6]&pp[38][6])|(pp[37][4]&pp[38][6]);

 wire booth_l1_other_6_7_c;
 wire booth_l1_other_6_8_s=pp[42][6]^pp[43][4]^pp[44][6];
 wire booth_l1_other_6_8_c=(pp[42][6]&pp[43][4])|(pp[42][6]&pp[44][6])|(pp[43][4]&pp[44][6]);
 wire booth_l1_other_6_9_s=pp[45][4]^pp[46][6]^pp[47][4];
 wire booth_l1_other_6_9_c=(pp[45][4]&pp[46][6])|(pp[45][4]&pp[47][4])|(pp[46][6]&pp[47][4]);
 wire booth_l1_other_6_10_s=pp[48][6]^pp[49][4]^i_selected_offset[6];
 wire booth_l1_other_6_10_c=(pp[48][6]&pp[49][4])|(pp[48][6]&i_selected_offset[6])|(pp[49][4]&i_selected_offset[6]);

 wire booth_l1_other_7_0_c;

 wire booth_l1_other_7_1_c;
 wire booth_l1_other_7_2_s=pp[12][7]^pp[13][5]^pp[16][7];
 wire booth_l1_other_7_2_c=(pp[12][7]&pp[13][5])|(pp[12][7]&pp[16][7])|(pp[13][5]&pp[16][7]);
 wire booth_l1_other_7_3_s=pp[17][5]^pp[20][7]^pp[21][5];
 wire booth_l1_other_7_3_c=(pp[17][5]&pp[20][7])|(pp[17][5]&pp[21][5])|(pp[20][7]&pp[21][5]);

 wire booth_l1_other_7_4_c;
 wire booth_l1_other_7_5_s=pp[29][5]^pp[32][7]^pp[33][5];
 wire booth_l1_other_7_5_c=(pp[29][5]&pp[32][7])|(pp[29][5]&pp[33][5])|(pp[32][7]&pp[33][5]);
 wire booth_l1_other_7_6_s=pp[36][7]^pp[37][5]^pp[38][7];
 wire booth_l1_other_7_6_c=(pp[36][7]&pp[37][5])|(pp[36][7]&pp[38][7])|(pp[37][5]&pp[38][7]);

 wire booth_l1_other_7_7_c;
 wire booth_l1_other_7_8_s=pp[42][7]^pp[43][5]^pp[44][7];
 wire booth_l1_other_7_8_c=(pp[42][7]&pp[43][5])|(pp[42][7]&pp[44][7])|(pp[43][5]&pp[44][7]);
 wire booth_l1_other_7_9_s=pp[45][5]^pp[46][7]^pp[47][5];
 wire booth_l1_other_7_9_c=(pp[45][5]&pp[46][7])|(pp[45][5]&pp[47][5])|(pp[46][7]&pp[47][5]);
 wire booth_l1_other_7_10_s=pp[48][7]^pp[49][5]^i_selected_offset[7];
 wire booth_l1_other_7_10_c=(pp[48][7]&pp[49][5])|(pp[48][7]&i_selected_offset[7])|(pp[49][5]&i_selected_offset[7]);

 wire booth_l1_other_8_0_c;

 wire booth_l1_other_8_1_c;
 wire booth_l1_other_8_2_s=pp[12][8]^pp[13][6]^pp[16][8];
 wire booth_l1_other_8_2_c=(pp[12][8]&pp[13][6])|(pp[12][8]&pp[16][8])|(pp[13][6]&pp[16][8]);
 wire booth_l1_other_8_3_s=pp[17][6]^pp[20][8]^pp[21][6];
 wire booth_l1_other_8_3_c=(pp[17][6]&pp[20][8])|(pp[17][6]&pp[21][6])|(pp[20][8]&pp[21][6]);

 wire booth_l1_other_8_4_c;
 wire booth_l1_other_8_5_s=pp[29][6]^pp[32][8]^pp[33][6];
 wire booth_l1_other_8_5_c=(pp[29][6]&pp[32][8])|(pp[29][6]&pp[33][6])|(pp[32][8]&pp[33][6]);
 wire booth_l1_other_8_6_s=pp[36][8]^pp[37][6]^pp[38][8];
 wire booth_l1_other_8_6_c=(pp[36][8]&pp[37][6])|(pp[36][8]&pp[38][8])|(pp[37][6]&pp[38][8]);

 wire booth_l1_other_8_7_c;
 wire booth_l1_other_8_8_s=pp[42][8]^pp[43][6]^pp[44][8];
 wire booth_l1_other_8_8_c=(pp[42][8]&pp[43][6])|(pp[42][8]&pp[44][8])|(pp[43][6]&pp[44][8]);
 wire booth_l1_other_8_9_s=pp[45][6]^pp[46][8]^pp[47][6];
 wire booth_l1_other_8_9_c=(pp[45][6]&pp[46][8])|(pp[45][6]&pp[47][6])|(pp[46][8]&pp[47][6]);
 wire booth_l1_other_8_10_s=pp[48][8]^pp[49][6]^i_selected_offset[8];
 wire booth_l1_other_8_10_c=(pp[48][8]&pp[49][6])|(pp[48][8]&i_selected_offset[8])|(pp[49][6]&i_selected_offset[8]);

 wire booth_l1_other_9_0_c;

 wire booth_l1_other_9_1_c;
 wire booth_l1_other_9_2_s=pp[25][7]^pp[29][7]^pp[33][7];
 wire booth_l1_other_9_2_c=(pp[25][7]&pp[29][7])|(pp[25][7]&pp[33][7])|(pp[29][7]&pp[33][7]);
 wire booth_l1_other_9_3_s=pp[37][7]^pp[39][7]^pp[41][7];
 wire booth_l1_other_9_3_c=(pp[37][7]&pp[39][7])|(pp[37][7]&pp[41][7])|(pp[39][7]&pp[41][7]);

 wire booth_l1_other_9_4_c;

 wire booth_l1_other_10_0_c;

 wire booth_l1_other_10_1_c;
 wire booth_l1_other_10_2_s=pp[25][8]^pp[29][8]^pp[33][8];
 wire booth_l1_other_10_2_c=(pp[25][8]&pp[29][8])|(pp[25][8]&pp[33][8])|(pp[29][8]&pp[33][8]);
 wire booth_l1_other_10_3_s=pp[37][8]^pp[39][8]^pp[41][8];
 wire booth_l1_other_10_3_c=(pp[37][8]&pp[39][8])|(pp[37][8]&pp[41][8])|(pp[39][8]&pp[41][8]);

 wire booth_l1_other_10_4_c;
 wire booth_l2_odd_0_0_s;
 wire booth_l2_odd_0_0_c;
 CMPR42X1 Q42_FUSE_000 (.A(pp[2][0]), .B(pp[6][0]), .C(pp[10][0]), .D(booth_l1_odd_0_1_s), .ICI(booth_l1_odd_0_2_s), .ICO(booth_l1_odd_0_0_c), .CO(booth_l2_odd_0_0_c), .S(booth_l2_odd_0_0_s));
 wire booth_l2_odd_1_0_s=booth_l1_odd_0_0_c^booth_l1_odd_0_1_c^booth_l1_odd_0_2_c;
 wire booth_l2_odd_1_0_c=(booth_l1_odd_0_0_c&booth_l1_odd_0_1_c)|(booth_l1_odd_0_0_c&booth_l1_odd_0_2_c)|(booth_l1_odd_0_1_c&booth_l1_odd_0_2_c);
 wire booth_l2_odd_1_1_s;
 wire booth_l2_odd_1_1_c;
 CMPR42X1 Q42_FUSE_001 (.A(pp[2][1]), .B(pp[6][1]), .C(pp[10][1]), .D(booth_l1_odd_1_1_s), .ICI(booth_l1_odd_1_2_s), .ICO(booth_l1_odd_1_0_c), .CO(booth_l2_odd_1_1_c), .S(booth_l2_odd_1_1_s));
 wire booth_l2_odd_2_0_s=booth_l1_odd_1_0_c^booth_l1_odd_1_1_c^booth_l1_odd_1_2_c;
 wire booth_l2_odd_2_0_c=(booth_l1_odd_1_0_c&booth_l1_odd_1_1_c)|(booth_l1_odd_1_0_c&booth_l1_odd_1_2_c)|(booth_l1_odd_1_1_c&booth_l1_odd_1_2_c);
 wire booth_l2_odd_2_1_s;
 wire booth_l2_odd_2_1_c;
 CMPR42X1 Q42_FUSE_002 (.A(pp[2][2]), .B(pp[3][0]), .C(pp[6][2]), .D(booth_l1_odd_2_1_s), .ICI(booth_l1_odd_2_2_s), .ICO(booth_l1_odd_2_0_c), .CO(booth_l2_odd_2_1_c), .S(booth_l2_odd_2_1_s));
 wire booth_l2_odd_2_2_s;
 wire booth_l2_odd_2_2_c;
 CMPR42X1 Q42_FUSE_003 (.A(pp[19][0]), .B(pp[22][2]), .C(pp[23][0]), .D(booth_l1_odd_2_4_s), .ICI(booth_l1_odd_2_5_s), .ICO(booth_l1_odd_2_3_c), .CO(booth_l2_odd_2_2_c), .S(booth_l2_odd_2_2_s));
 wire booth_l2_odd_3_0_s=booth_l1_odd_2_0_c^booth_l1_odd_2_1_c^booth_l1_odd_2_2_c;
 wire booth_l2_odd_3_0_c=(booth_l1_odd_2_0_c&booth_l1_odd_2_1_c)|(booth_l1_odd_2_0_c&booth_l1_odd_2_2_c)|(booth_l1_odd_2_1_c&booth_l1_odd_2_2_c);
 wire booth_l2_odd_3_1_s=booth_l1_odd_2_3_c^booth_l1_odd_2_4_c^booth_l1_odd_2_5_c;
 wire booth_l2_odd_3_1_c=(booth_l1_odd_2_3_c&booth_l1_odd_2_4_c)|(booth_l1_odd_2_3_c&booth_l1_odd_2_5_c)|(booth_l1_odd_2_4_c&booth_l1_odd_2_5_c);
 wire booth_l2_odd_3_2_s;
 wire booth_l2_odd_3_2_c;
 CMPR42X1 Q42_FUSE_004 (.A(pp[2][3]), .B(pp[3][1]), .C(pp[6][3]), .D(booth_l1_odd_3_1_s), .ICI(booth_l1_odd_3_2_s), .ICO(booth_l1_odd_3_0_c), .CO(booth_l2_odd_3_2_c), .S(booth_l2_odd_3_2_s));
 wire booth_l2_odd_3_3_s;
 wire booth_l2_odd_3_3_c;
 CMPR42X1 Q42_FUSE_005 (.A(pp[19][1]), .B(pp[22][3]), .C(pp[23][1]), .D(booth_l1_odd_3_4_s), .ICI(booth_l1_odd_3_5_s), .ICO(booth_l1_odd_3_3_c), .CO(booth_l2_odd_3_3_c), .S(booth_l2_odd_3_3_s));
 wire booth_l2_odd_4_0_s=booth_l1_odd_3_0_c^booth_l1_odd_3_1_c^booth_l1_odd_3_2_c;
 wire booth_l2_odd_4_0_c=(booth_l1_odd_3_0_c&booth_l1_odd_3_1_c)|(booth_l1_odd_3_0_c&booth_l1_odd_3_2_c)|(booth_l1_odd_3_1_c&booth_l1_odd_3_2_c);
 wire booth_l2_odd_4_1_s=booth_l1_odd_3_3_c^booth_l1_odd_3_4_c^booth_l1_odd_3_5_c;
 wire booth_l2_odd_4_1_c=(booth_l1_odd_3_3_c&booth_l1_odd_3_4_c)|(booth_l1_odd_3_3_c&booth_l1_odd_3_5_c)|(booth_l1_odd_3_4_c&booth_l1_odd_3_5_c);
 wire booth_l2_odd_4_2_s;
 wire booth_l2_odd_4_2_c;
 CMPR42X1 Q42_FUSE_006 (.A(pp[2][4]), .B(pp[3][2]), .C(pp[6][4]), .D(booth_l1_odd_4_1_s), .ICI(booth_l1_odd_4_2_s), .ICO(booth_l1_odd_4_0_c), .CO(booth_l2_odd_4_2_c), .S(booth_l2_odd_4_2_s));
 wire booth_l2_odd_4_3_s;
 wire booth_l2_odd_4_3_c;
 CMPR42X1 Q42_FUSE_007 (.A(pp[19][2]), .B(pp[22][4]), .C(pp[23][2]), .D(booth_l1_odd_4_4_s), .ICI(booth_l1_odd_4_5_s), .ICO(booth_l1_odd_4_3_c), .CO(booth_l2_odd_4_3_c), .S(booth_l2_odd_4_3_s));
 wire booth_l2_odd_5_0_s=booth_l1_odd_4_0_c^booth_l1_odd_4_1_c^booth_l1_odd_4_2_c;
 wire booth_l2_odd_5_0_c=(booth_l1_odd_4_0_c&booth_l1_odd_4_1_c)|(booth_l1_odd_4_0_c&booth_l1_odd_4_2_c)|(booth_l1_odd_4_1_c&booth_l1_odd_4_2_c);
 wire booth_l2_odd_5_1_s=booth_l1_odd_4_3_c^booth_l1_odd_4_4_c^booth_l1_odd_4_5_c;
 wire booth_l2_odd_5_1_c=(booth_l1_odd_4_3_c&booth_l1_odd_4_4_c)|(booth_l1_odd_4_3_c&booth_l1_odd_4_5_c)|(booth_l1_odd_4_4_c&booth_l1_odd_4_5_c);
 wire booth_l2_odd_5_2_s;
 wire booth_l2_odd_5_2_c;
 CMPR42X1 Q42_FUSE_008 (.A(pp[2][5]), .B(pp[3][3]), .C(pp[6][5]), .D(booth_l1_odd_5_1_s), .ICI(booth_l1_odd_5_2_s), .ICO(booth_l1_odd_5_0_c), .CO(booth_l2_odd_5_2_c), .S(booth_l2_odd_5_2_s));
 wire booth_l2_odd_5_3_s;
 wire booth_l2_odd_5_3_c;
 CMPR42X1 Q42_FUSE_009 (.A(pp[19][3]), .B(pp[22][5]), .C(pp[23][3]), .D(booth_l1_odd_5_4_s), .ICI(booth_l1_odd_5_5_s), .ICO(booth_l1_odd_5_3_c), .CO(booth_l2_odd_5_3_c), .S(booth_l2_odd_5_3_s));
 wire booth_l2_odd_6_0_s=booth_l1_odd_5_0_c^booth_l1_odd_5_1_c^booth_l1_odd_5_2_c;
 wire booth_l2_odd_6_0_c=(booth_l1_odd_5_0_c&booth_l1_odd_5_1_c)|(booth_l1_odd_5_0_c&booth_l1_odd_5_2_c)|(booth_l1_odd_5_1_c&booth_l1_odd_5_2_c);
 wire booth_l2_odd_6_1_s=booth_l1_odd_5_3_c^booth_l1_odd_5_4_c^booth_l1_odd_5_5_c;
 wire booth_l2_odd_6_1_c=(booth_l1_odd_5_3_c&booth_l1_odd_5_4_c)|(booth_l1_odd_5_3_c&booth_l1_odd_5_5_c)|(booth_l1_odd_5_4_c&booth_l1_odd_5_5_c);
 wire booth_l2_odd_6_2_s;
 wire booth_l2_odd_6_2_c;
 CMPR42X1 Q42_FUSE_010 (.A(pp[2][6]), .B(pp[3][4]), .C(pp[6][6]), .D(booth_l1_odd_6_1_s), .ICI(booth_l1_odd_6_2_s), .ICO(booth_l1_odd_6_0_c), .CO(booth_l2_odd_6_2_c), .S(booth_l2_odd_6_2_s));
 wire booth_l2_odd_6_3_s;
 wire booth_l2_odd_6_3_c;
 CMPR42X1 Q42_FUSE_011 (.A(pp[19][4]), .B(pp[22][6]), .C(pp[23][4]), .D(booth_l1_odd_6_4_s), .ICI(booth_l1_odd_6_5_s), .ICO(booth_l1_odd_6_3_c), .CO(booth_l2_odd_6_3_c), .S(booth_l2_odd_6_3_s));
 wire booth_l2_odd_7_0_s=booth_l1_odd_6_0_c^booth_l1_odd_6_1_c^booth_l1_odd_6_2_c;
 wire booth_l2_odd_7_0_c=(booth_l1_odd_6_0_c&booth_l1_odd_6_1_c)|(booth_l1_odd_6_0_c&booth_l1_odd_6_2_c)|(booth_l1_odd_6_1_c&booth_l1_odd_6_2_c);
 wire booth_l2_odd_7_1_s=booth_l1_odd_6_3_c^booth_l1_odd_6_4_c^booth_l1_odd_6_5_c;
 wire booth_l2_odd_7_1_c=(booth_l1_odd_6_3_c&booth_l1_odd_6_4_c)|(booth_l1_odd_6_3_c&booth_l1_odd_6_5_c)|(booth_l1_odd_6_4_c&booth_l1_odd_6_5_c);
 wire booth_l2_odd_7_2_s;
 wire booth_l2_odd_7_2_c;
 CMPR42X1 Q42_FUSE_012 (.A(pp[2][7]), .B(pp[3][5]), .C(pp[6][7]), .D(booth_l1_odd_7_1_s), .ICI(booth_l1_odd_7_2_s), .ICO(booth_l1_odd_7_0_c), .CO(booth_l2_odd_7_2_c), .S(booth_l2_odd_7_2_s));
 wire booth_l2_odd_7_3_s;
 wire booth_l2_odd_7_3_c;
 CMPR42X1 Q42_FUSE_013 (.A(pp[19][5]), .B(pp[22][7]), .C(pp[23][5]), .D(booth_l1_odd_7_4_s), .ICI(booth_l1_odd_7_5_s), .ICO(booth_l1_odd_7_3_c), .CO(booth_l2_odd_7_3_c), .S(booth_l2_odd_7_3_s));
 wire booth_l2_odd_8_0_s=booth_l1_odd_7_0_c^booth_l1_odd_7_1_c^booth_l1_odd_7_2_c;
 wire booth_l2_odd_8_0_c=(booth_l1_odd_7_0_c&booth_l1_odd_7_1_c)|(booth_l1_odd_7_0_c&booth_l1_odd_7_2_c)|(booth_l1_odd_7_1_c&booth_l1_odd_7_2_c);
 wire booth_l2_odd_8_1_s=booth_l1_odd_7_3_c^booth_l1_odd_7_4_c^booth_l1_odd_7_5_c;
 wire booth_l2_odd_8_1_c=(booth_l1_odd_7_3_c&booth_l1_odd_7_4_c)|(booth_l1_odd_7_3_c&booth_l1_odd_7_5_c)|(booth_l1_odd_7_4_c&booth_l1_odd_7_5_c);
 wire booth_l2_odd_8_2_s;
 wire booth_l2_odd_8_2_c;
 CMPR42X1 Q42_FUSE_014 (.A(pp[2][8]), .B(pp[3][6]), .C(pp[6][8]), .D(booth_l1_odd_8_1_s), .ICI(booth_l1_odd_8_2_s), .ICO(booth_l1_odd_8_0_c), .CO(booth_l2_odd_8_2_c), .S(booth_l2_odd_8_2_s));
 wire booth_l2_odd_8_3_s;
 wire booth_l2_odd_8_3_c;
 CMPR42X1 Q42_FUSE_015 (.A(pp[19][6]), .B(pp[22][8]), .C(pp[23][6]), .D(booth_l1_odd_8_4_s), .ICI(booth_l1_odd_8_5_s), .ICO(booth_l1_odd_8_3_c), .CO(booth_l2_odd_8_3_c), .S(booth_l2_odd_8_3_s));
 wire booth_l2_odd_9_0_s=booth_l1_odd_8_0_c^booth_l1_odd_8_1_c^booth_l1_odd_8_2_c;
 wire booth_l2_odd_9_0_c=(booth_l1_odd_8_0_c&booth_l1_odd_8_1_c)|(booth_l1_odd_8_0_c&booth_l1_odd_8_2_c)|(booth_l1_odd_8_1_c&booth_l1_odd_8_2_c);
 wire booth_l2_odd_9_1_s=booth_l1_odd_8_3_c^booth_l1_odd_8_4_c^booth_l1_odd_8_5_c;
 wire booth_l2_odd_9_1_c=(booth_l1_odd_8_3_c&booth_l1_odd_8_4_c)|(booth_l1_odd_8_3_c&booth_l1_odd_8_5_c)|(booth_l1_odd_8_4_c&booth_l1_odd_8_5_c);
 wire booth_l2_odd_9_2_s;
 wire booth_l2_odd_9_2_c;
 CMPR42X1 Q42_FUSE_016 (.A(pp[3][7]), .B(pp[7][7]), .C(pp[11][7]), .D(booth_l1_odd_9_1_s), .ICI(booth_l1_odd_9_2_s), .ICO(booth_l1_odd_9_0_c), .CO(booth_l2_odd_9_2_c), .S(booth_l2_odd_9_2_s));
 wire booth_l2_odd_10_0_s=booth_l1_odd_9_0_c^booth_l1_odd_9_1_c^booth_l1_odd_9_2_c;
 wire booth_l2_odd_10_0_c=(booth_l1_odd_9_0_c&booth_l1_odd_9_1_c)|(booth_l1_odd_9_0_c&booth_l1_odd_9_2_c)|(booth_l1_odd_9_1_c&booth_l1_odd_9_2_c);
 wire booth_l2_odd_10_1_s;
 wire booth_l2_odd_10_1_c;
 CMPR42X1 Q42_FUSE_017 (.A(pp[3][8]), .B(pp[7][8]), .C(pp[11][8]), .D(booth_l1_odd_10_1_s), .ICI(booth_l1_odd_10_2_s), .ICO(booth_l1_odd_10_0_c), .CO(booth_l2_odd_10_1_c), .S(booth_l2_odd_10_1_s));
 wire booth_l2_odd_11_0_s=booth_l1_odd_10_0_c^booth_l1_odd_10_1_c^booth_l1_odd_10_2_c;
 wire booth_l2_odd_11_0_c=(booth_l1_odd_10_0_c&booth_l1_odd_10_1_c)|(booth_l1_odd_10_0_c&booth_l1_odd_10_2_c)|(booth_l1_odd_10_1_c&booth_l1_odd_10_2_c);
 reg [0:0] booth_cut2_odd_0;
 always @(posedge i_clk) booth_cut2_odd_0<={booth_l2_odd_0_0_s};
 reg [2:0] booth_cut2_odd_1;
 always @(posedge i_clk) booth_cut2_odd_1<={booth_l2_odd_1_1_s,booth_l2_odd_1_0_s,booth_l2_odd_0_0_c};
 reg [4:0] booth_cut2_odd_2;
 always @(posedge i_clk) booth_cut2_odd_2<={booth_l2_odd_2_2_s,booth_l2_odd_2_1_s,booth_l2_odd_2_0_s,booth_l2_odd_1_1_c,booth_l2_odd_1_0_c};
 reg [6:0] booth_cut2_odd_3;
 always @(posedge i_clk) booth_cut2_odd_3<={booth_l2_odd_3_3_s,booth_l2_odd_3_2_s,booth_l2_odd_3_1_s,booth_l2_odd_3_0_s,booth_l2_odd_2_2_c,booth_l2_odd_2_1_c,booth_l2_odd_2_0_c};
 reg [7:0] booth_cut2_odd_4;
 always @(posedge i_clk) booth_cut2_odd_4<={booth_l2_odd_4_3_s,booth_l2_odd_4_2_s,booth_l2_odd_4_1_s,booth_l2_odd_4_0_s,booth_l2_odd_3_3_c,booth_l2_odd_3_2_c,booth_l2_odd_3_1_c,booth_l2_odd_3_0_c};
 reg [7:0] booth_cut2_odd_5;
 always @(posedge i_clk) booth_cut2_odd_5<={booth_l2_odd_5_3_s,booth_l2_odd_5_2_s,booth_l2_odd_5_1_s,booth_l2_odd_5_0_s,booth_l2_odd_4_3_c,booth_l2_odd_4_2_c,booth_l2_odd_4_1_c,booth_l2_odd_4_0_c};
 reg [7:0] booth_cut2_odd_6;
 always @(posedge i_clk) booth_cut2_odd_6<={booth_l2_odd_6_3_s,booth_l2_odd_6_2_s,booth_l2_odd_6_1_s,booth_l2_odd_6_0_s,booth_l2_odd_5_3_c,booth_l2_odd_5_2_c,booth_l2_odd_5_1_c,booth_l2_odd_5_0_c};
 reg [7:0] booth_cut2_odd_7;
 always @(posedge i_clk) booth_cut2_odd_7<={booth_l2_odd_7_3_s,booth_l2_odd_7_2_s,booth_l2_odd_7_1_s,booth_l2_odd_7_0_s,booth_l2_odd_6_3_c,booth_l2_odd_6_2_c,booth_l2_odd_6_1_c,booth_l2_odd_6_0_c};
 reg [7:0] booth_cut2_odd_8;
 always @(posedge i_clk) booth_cut2_odd_8<={booth_l2_odd_8_3_s,booth_l2_odd_8_2_s,booth_l2_odd_8_1_s,booth_l2_odd_8_0_s,booth_l2_odd_7_3_c,booth_l2_odd_7_2_c,booth_l2_odd_7_1_c,booth_l2_odd_7_0_c};
 reg [6:0] booth_cut2_odd_9;
 always @(posedge i_clk) booth_cut2_odd_9<={booth_l2_odd_9_2_s,booth_l2_odd_9_1_s,booth_l2_odd_9_0_s,booth_l2_odd_8_3_c,booth_l2_odd_8_2_c,booth_l2_odd_8_1_c,booth_l2_odd_8_0_c};
 reg [4:0] booth_cut2_odd_10;
 always @(posedge i_clk) booth_cut2_odd_10<={booth_l2_odd_10_1_s,booth_l2_odd_10_0_s,booth_l2_odd_9_2_c,booth_l2_odd_9_1_c,booth_l2_odd_9_0_c};
 reg [2:0] booth_cut2_odd_11;
 always @(posedge i_clk) booth_cut2_odd_11<={booth_l2_odd_11_0_s,booth_l2_odd_10_1_c,booth_l2_odd_10_0_c};
 reg [0:0] booth_cut2_odd_12;
 always @(posedge i_clk) booth_cut2_odd_12<={booth_l2_odd_11_0_c};
 wire booth_l2_other_0_0_s;
 wire booth_l2_other_0_0_c;
 CMPR42X1 Q42_FUSE_018 (.A(pp[0][0]), .B(pp[4][0]), .C(pp[8][0]), .D(booth_l1_other_0_1_s), .ICI(booth_l1_other_0_2_s), .ICO(booth_l1_other_0_0_c), .CO(booth_l2_other_0_0_c), .S(booth_l2_other_0_0_s));
 wire booth_l2_other_0_1_s;
 wire booth_l2_other_0_1_c;
 CMPR42X1 Q42_FUSE_019 (.A(pp[36][0]), .B(pp[38][0]), .C(pp[40][0]), .D(booth_l1_other_0_4_s), .ICI(pp[48][0]), .ICO(booth_l1_other_0_3_c), .CO(booth_l2_other_0_1_c), .S(booth_l2_other_0_1_s));
 wire booth_l2_other_1_0_s=booth_l1_other_0_0_c^booth_l1_other_0_1_c^booth_l1_other_0_2_c;
 wire booth_l2_other_1_0_c=(booth_l1_other_0_0_c&booth_l1_other_0_1_c)|(booth_l1_other_0_0_c&booth_l1_other_0_2_c)|(booth_l1_other_0_1_c&booth_l1_other_0_2_c);
 wire booth_l2_other_1_1_s;
 wire booth_l2_other_1_1_c;
 CMPR42X1 Q42_FUSE_020 (.A(pp[0][1]), .B(pp[4][1]), .C(pp[8][1]), .D(booth_l1_other_0_3_c), .ICI(booth_l1_other_0_4_c), .ICO(booth_l1_other_1_0_c), .CO(booth_l2_other_1_1_c), .S(booth_l2_other_1_1_s));
 wire booth_l2_other_1_2_s;
 wire booth_l2_other_1_2_c;
 CMPR42X1 Q42_FUSE_021 (.A(pp[12][1]), .B(pp[16][1]), .C(pp[20][1]), .D(booth_l1_other_1_2_s), .ICI(booth_l1_other_1_3_s), .ICO(booth_l1_other_1_1_c), .CO(booth_l2_other_1_2_c), .S(booth_l2_other_1_2_s));
 wire booth_l2_other_1_3_s;
 wire booth_l2_other_1_3_c;
 CMPR42X1 Q42_FUSE_022 (.A(pp[42][1]), .B(pp[44][1]), .C(pp[46][1]), .D(pp[48][1]), .ICI(i_selected_offset[1]), .ICO(booth_l1_other_1_4_c), .CO(booth_l2_other_1_3_c), .S(booth_l2_other_1_3_s));
 wire booth_l2_other_2_0_s=booth_l1_other_1_0_c^booth_l1_other_1_1_c^booth_l1_other_1_2_c;
 wire booth_l2_other_2_0_c=(booth_l1_other_1_0_c&booth_l1_other_1_1_c)|(booth_l1_other_1_0_c&booth_l1_other_1_2_c)|(booth_l1_other_1_1_c&booth_l1_other_1_2_c);
 wire booth_l2_other_2_1_s;
 wire booth_l2_other_2_1_c;
 CMPR42X1 Q42_FUSE_023 (.A(pp[0][2]), .B(pp[1][0]), .C(pp[4][2]), .D(booth_l1_other_1_3_c), .ICI(booth_l1_other_1_4_c), .ICO(booth_l1_other_2_0_c), .CO(booth_l2_other_2_1_c), .S(booth_l2_other_2_1_s));
 wire booth_l2_other_2_2_s;
 wire booth_l2_other_2_2_c;
 CMPR42X1 Q42_FUSE_024 (.A(pp[5][0]), .B(pp[8][2]), .C(pp[9][0]), .D(booth_l1_other_2_2_s), .ICI(booth_l1_other_2_3_s), .ICO(booth_l1_other_2_1_c), .CO(booth_l2_other_2_2_c), .S(booth_l2_other_2_2_s));
 wire booth_l2_other_2_3_s;
 wire booth_l2_other_2_3_c;
 CMPR42X1 Q42_FUSE_025 (.A(pp[24][2]), .B(pp[25][0]), .C(pp[28][2]), .D(booth_l1_other_2_5_s), .ICI(booth_l1_other_2_6_s), .ICO(booth_l1_other_2_4_c), .CO(booth_l2_other_2_3_c), .S(booth_l2_other_2_3_s));
 wire booth_l2_other_2_4_s;
 wire booth_l2_other_2_4_c;
 CMPR42X1 Q42_FUSE_026 (.A(pp[39][0]), .B(pp[40][2]), .C(pp[41][0]), .D(booth_l1_other_2_8_s), .ICI(booth_l1_other_2_9_s), .ICO(booth_l1_other_2_7_c), .CO(booth_l2_other_2_4_c), .S(booth_l2_other_2_4_s));
 wire booth_l2_other_3_0_s=booth_l1_other_2_0_c^booth_l1_other_2_1_c^booth_l1_other_2_2_c;
 wire booth_l2_other_3_0_c=(booth_l1_other_2_0_c&booth_l1_other_2_1_c)|(booth_l1_other_2_0_c&booth_l1_other_2_2_c)|(booth_l1_other_2_1_c&booth_l1_other_2_2_c);
 wire booth_l2_other_3_1_s=booth_l1_other_2_3_c^booth_l1_other_2_4_c^booth_l1_other_2_5_c;
 wire booth_l2_other_3_1_c=(booth_l1_other_2_3_c&booth_l1_other_2_4_c)|(booth_l1_other_2_3_c&booth_l1_other_2_5_c)|(booth_l1_other_2_4_c&booth_l1_other_2_5_c);
 wire booth_l2_other_3_2_s=booth_l1_other_2_6_c^booth_l1_other_2_7_c^booth_l1_other_2_8_c;
 wire booth_l2_other_3_2_c=(booth_l1_other_2_6_c&booth_l1_other_2_7_c)|(booth_l1_other_2_6_c&booth_l1_other_2_8_c)|(booth_l1_other_2_7_c&booth_l1_other_2_8_c);
 wire booth_l2_other_3_3_s;
 wire booth_l2_other_3_3_c;
 CMPR42X1 Q42_FUSE_027 (.A(pp[0][3]), .B(pp[1][1]), .C(pp[4][3]), .D(booth_l1_other_2_9_c), .ICI(booth_l1_other_2_10_c), .ICO(booth_l1_other_3_0_c), .CO(booth_l2_other_3_3_c), .S(booth_l2_other_3_3_s));
 wire booth_l2_other_3_4_s;
 wire booth_l2_other_3_4_c;
 CMPR42X1 Q42_FUSE_028 (.A(pp[5][1]), .B(pp[8][3]), .C(pp[9][1]), .D(booth_l1_other_3_2_s), .ICI(booth_l1_other_3_3_s), .ICO(booth_l1_other_3_1_c), .CO(booth_l2_other_3_4_c), .S(booth_l2_other_3_4_s));
 wire booth_l2_other_3_5_s;
 wire booth_l2_other_3_5_c;
 CMPR42X1 Q42_FUSE_029 (.A(pp[24][3]), .B(pp[25][1]), .C(pp[28][3]), .D(booth_l1_other_3_5_s), .ICI(booth_l1_other_3_6_s), .ICO(booth_l1_other_3_4_c), .CO(booth_l2_other_3_5_c), .S(booth_l2_other_3_5_s));
 wire booth_l2_other_3_6_s;
 wire booth_l2_other_3_6_c;
 CMPR42X1 Q42_FUSE_030 (.A(pp[39][1]), .B(pp[40][3]), .C(pp[41][1]), .D(booth_l1_other_3_8_s), .ICI(booth_l1_other_3_9_s), .ICO(booth_l1_other_3_7_c), .CO(booth_l2_other_3_6_c), .S(booth_l2_other_3_6_s));
 wire booth_l2_other_4_0_s=booth_l1_other_3_0_c^booth_l1_other_3_1_c^booth_l1_other_3_2_c;
 wire booth_l2_other_4_0_c=(booth_l1_other_3_0_c&booth_l1_other_3_1_c)|(booth_l1_other_3_0_c&booth_l1_other_3_2_c)|(booth_l1_other_3_1_c&booth_l1_other_3_2_c);
 wire booth_l2_other_4_1_s=booth_l1_other_3_3_c^booth_l1_other_3_4_c^booth_l1_other_3_5_c;
 wire booth_l2_other_4_1_c=(booth_l1_other_3_3_c&booth_l1_other_3_4_c)|(booth_l1_other_3_3_c&booth_l1_other_3_5_c)|(booth_l1_other_3_4_c&booth_l1_other_3_5_c);
 wire booth_l2_other_4_2_s=booth_l1_other_3_6_c^booth_l1_other_3_7_c^booth_l1_other_3_8_c;
 wire booth_l2_other_4_2_c=(booth_l1_other_3_6_c&booth_l1_other_3_7_c)|(booth_l1_other_3_6_c&booth_l1_other_3_8_c)|(booth_l1_other_3_7_c&booth_l1_other_3_8_c);
 wire booth_l2_other_4_3_s;
 wire booth_l2_other_4_3_c;
 CMPR42X1 Q42_FUSE_031 (.A(pp[0][4]), .B(pp[1][2]), .C(pp[4][4]), .D(booth_l1_other_3_9_c), .ICI(booth_l1_other_3_10_c), .ICO(booth_l1_other_4_0_c), .CO(booth_l2_other_4_3_c), .S(booth_l2_other_4_3_s));
 wire booth_l2_other_4_4_s;
 wire booth_l2_other_4_4_c;
 CMPR42X1 Q42_FUSE_032 (.A(pp[5][2]), .B(pp[8][4]), .C(pp[9][2]), .D(booth_l1_other_4_2_s), .ICI(booth_l1_other_4_3_s), .ICO(booth_l1_other_4_1_c), .CO(booth_l2_other_4_4_c), .S(booth_l2_other_4_4_s));
 wire booth_l2_other_4_5_s;
 wire booth_l2_other_4_5_c;
 CMPR42X1 Q42_FUSE_033 (.A(pp[24][4]), .B(pp[25][2]), .C(pp[28][4]), .D(booth_l1_other_4_5_s), .ICI(booth_l1_other_4_6_s), .ICO(booth_l1_other_4_4_c), .CO(booth_l2_other_4_5_c), .S(booth_l2_other_4_5_s));
 wire booth_l2_other_4_6_s;
 wire booth_l2_other_4_6_c;
 CMPR42X1 Q42_FUSE_034 (.A(pp[39][2]), .B(pp[40][4]), .C(pp[41][2]), .D(booth_l1_other_4_8_s), .ICI(booth_l1_other_4_9_s), .ICO(booth_l1_other_4_7_c), .CO(booth_l2_other_4_6_c), .S(booth_l2_other_4_6_s));
 wire booth_l2_other_5_0_s=booth_l1_other_4_0_c^booth_l1_other_4_1_c^booth_l1_other_4_2_c;
 wire booth_l2_other_5_0_c=(booth_l1_other_4_0_c&booth_l1_other_4_1_c)|(booth_l1_other_4_0_c&booth_l1_other_4_2_c)|(booth_l1_other_4_1_c&booth_l1_other_4_2_c);
 wire booth_l2_other_5_1_s=booth_l1_other_4_3_c^booth_l1_other_4_4_c^booth_l1_other_4_5_c;
 wire booth_l2_other_5_1_c=(booth_l1_other_4_3_c&booth_l1_other_4_4_c)|(booth_l1_other_4_3_c&booth_l1_other_4_5_c)|(booth_l1_other_4_4_c&booth_l1_other_4_5_c);
 wire booth_l2_other_5_2_s=booth_l1_other_4_6_c^booth_l1_other_4_7_c^booth_l1_other_4_8_c;
 wire booth_l2_other_5_2_c=(booth_l1_other_4_6_c&booth_l1_other_4_7_c)|(booth_l1_other_4_6_c&booth_l1_other_4_8_c)|(booth_l1_other_4_7_c&booth_l1_other_4_8_c);
 wire booth_l2_other_5_3_s;
 wire booth_l2_other_5_3_c;
 CMPR42X1 Q42_FUSE_035 (.A(pp[0][5]), .B(pp[1][3]), .C(pp[4][5]), .D(booth_l1_other_4_9_c), .ICI(booth_l1_other_4_10_c), .ICO(booth_l1_other_5_0_c), .CO(booth_l2_other_5_3_c), .S(booth_l2_other_5_3_s));
 wire booth_l2_other_5_4_s;
 wire booth_l2_other_5_4_c;
 CMPR42X1 Q42_FUSE_036 (.A(pp[5][3]), .B(pp[8][5]), .C(pp[9][3]), .D(booth_l1_other_5_2_s), .ICI(booth_l1_other_5_3_s), .ICO(booth_l1_other_5_1_c), .CO(booth_l2_other_5_4_c), .S(booth_l2_other_5_4_s));
 wire booth_l2_other_5_5_s;
 wire booth_l2_other_5_5_c;
 CMPR42X1 Q42_FUSE_037 (.A(pp[24][5]), .B(pp[25][3]), .C(pp[28][5]), .D(booth_l1_other_5_5_s), .ICI(booth_l1_other_5_6_s), .ICO(booth_l1_other_5_4_c), .CO(booth_l2_other_5_5_c), .S(booth_l2_other_5_5_s));
 wire booth_l2_other_5_6_s;
 wire booth_l2_other_5_6_c;
 CMPR42X1 Q42_FUSE_038 (.A(pp[39][3]), .B(pp[40][5]), .C(pp[41][3]), .D(booth_l1_other_5_8_s), .ICI(booth_l1_other_5_9_s), .ICO(booth_l1_other_5_7_c), .CO(booth_l2_other_5_6_c), .S(booth_l2_other_5_6_s));
 wire booth_l2_other_6_0_s=booth_l1_other_5_0_c^booth_l1_other_5_1_c^booth_l1_other_5_2_c;
 wire booth_l2_other_6_0_c=(booth_l1_other_5_0_c&booth_l1_other_5_1_c)|(booth_l1_other_5_0_c&booth_l1_other_5_2_c)|(booth_l1_other_5_1_c&booth_l1_other_5_2_c);
 wire booth_l2_other_6_1_s=booth_l1_other_5_3_c^booth_l1_other_5_4_c^booth_l1_other_5_5_c;
 wire booth_l2_other_6_1_c=(booth_l1_other_5_3_c&booth_l1_other_5_4_c)|(booth_l1_other_5_3_c&booth_l1_other_5_5_c)|(booth_l1_other_5_4_c&booth_l1_other_5_5_c);
 wire booth_l2_other_6_2_s=booth_l1_other_5_6_c^booth_l1_other_5_7_c^booth_l1_other_5_8_c;
 wire booth_l2_other_6_2_c=(booth_l1_other_5_6_c&booth_l1_other_5_7_c)|(booth_l1_other_5_6_c&booth_l1_other_5_8_c)|(booth_l1_other_5_7_c&booth_l1_other_5_8_c);
 wire booth_l2_other_6_3_s;
 wire booth_l2_other_6_3_c;
 CMPR42X1 Q42_FUSE_039 (.A(pp[0][6]), .B(pp[1][4]), .C(pp[4][6]), .D(booth_l1_other_5_9_c), .ICI(booth_l1_other_5_10_c), .ICO(booth_l1_other_6_0_c), .CO(booth_l2_other_6_3_c), .S(booth_l2_other_6_3_s));
 wire booth_l2_other_6_4_s;
 wire booth_l2_other_6_4_c;
 CMPR42X1 Q42_FUSE_040 (.A(pp[5][4]), .B(pp[8][6]), .C(pp[9][4]), .D(booth_l1_other_6_2_s), .ICI(booth_l1_other_6_3_s), .ICO(booth_l1_other_6_1_c), .CO(booth_l2_other_6_4_c), .S(booth_l2_other_6_4_s));
 wire booth_l2_other_6_5_s;
 wire booth_l2_other_6_5_c;
 CMPR42X1 Q42_FUSE_041 (.A(pp[24][6]), .B(pp[25][4]), .C(pp[28][6]), .D(booth_l1_other_6_5_s), .ICI(booth_l1_other_6_6_s), .ICO(booth_l1_other_6_4_c), .CO(booth_l2_other_6_5_c), .S(booth_l2_other_6_5_s));
 wire booth_l2_other_6_6_s;
 wire booth_l2_other_6_6_c;
 CMPR42X1 Q42_FUSE_042 (.A(pp[39][4]), .B(pp[40][6]), .C(pp[41][4]), .D(booth_l1_other_6_8_s), .ICI(booth_l1_other_6_9_s), .ICO(booth_l1_other_6_7_c), .CO(booth_l2_other_6_6_c), .S(booth_l2_other_6_6_s));
 wire booth_l2_other_7_0_s=booth_l1_other_6_0_c^booth_l1_other_6_1_c^booth_l1_other_6_2_c;
 wire booth_l2_other_7_0_c=(booth_l1_other_6_0_c&booth_l1_other_6_1_c)|(booth_l1_other_6_0_c&booth_l1_other_6_2_c)|(booth_l1_other_6_1_c&booth_l1_other_6_2_c);
 wire booth_l2_other_7_1_s=booth_l1_other_6_3_c^booth_l1_other_6_4_c^booth_l1_other_6_5_c;
 wire booth_l2_other_7_1_c=(booth_l1_other_6_3_c&booth_l1_other_6_4_c)|(booth_l1_other_6_3_c&booth_l1_other_6_5_c)|(booth_l1_other_6_4_c&booth_l1_other_6_5_c);
 wire booth_l2_other_7_2_s=booth_l1_other_6_6_c^booth_l1_other_6_7_c^booth_l1_other_6_8_c;
 wire booth_l2_other_7_2_c=(booth_l1_other_6_6_c&booth_l1_other_6_7_c)|(booth_l1_other_6_6_c&booth_l1_other_6_8_c)|(booth_l1_other_6_7_c&booth_l1_other_6_8_c);
 wire booth_l2_other_7_3_s;
 wire booth_l2_other_7_3_c;
 CMPR42X1 Q42_FUSE_043 (.A(pp[0][7]), .B(pp[1][5]), .C(pp[4][7]), .D(booth_l1_other_6_9_c), .ICI(booth_l1_other_6_10_c), .ICO(booth_l1_other_7_0_c), .CO(booth_l2_other_7_3_c), .S(booth_l2_other_7_3_s));
 wire booth_l2_other_7_4_s;
 wire booth_l2_other_7_4_c;
 CMPR42X1 Q42_FUSE_044 (.A(pp[5][5]), .B(pp[8][7]), .C(pp[9][5]), .D(booth_l1_other_7_2_s), .ICI(booth_l1_other_7_3_s), .ICO(booth_l1_other_7_1_c), .CO(booth_l2_other_7_4_c), .S(booth_l2_other_7_4_s));
 wire booth_l2_other_7_5_s;
 wire booth_l2_other_7_5_c;
 CMPR42X1 Q42_FUSE_045 (.A(pp[24][7]), .B(pp[25][5]), .C(pp[28][7]), .D(booth_l1_other_7_5_s), .ICI(booth_l1_other_7_6_s), .ICO(booth_l1_other_7_4_c), .CO(booth_l2_other_7_5_c), .S(booth_l2_other_7_5_s));
 wire booth_l2_other_7_6_s;
 wire booth_l2_other_7_6_c;
 CMPR42X1 Q42_FUSE_046 (.A(pp[39][5]), .B(pp[40][7]), .C(pp[41][5]), .D(booth_l1_other_7_8_s), .ICI(booth_l1_other_7_9_s), .ICO(booth_l1_other_7_7_c), .CO(booth_l2_other_7_6_c), .S(booth_l2_other_7_6_s));
 wire booth_l2_other_8_0_s=booth_l1_other_7_0_c^booth_l1_other_7_1_c^booth_l1_other_7_2_c;
 wire booth_l2_other_8_0_c=(booth_l1_other_7_0_c&booth_l1_other_7_1_c)|(booth_l1_other_7_0_c&booth_l1_other_7_2_c)|(booth_l1_other_7_1_c&booth_l1_other_7_2_c);
 wire booth_l2_other_8_1_s=booth_l1_other_7_3_c^booth_l1_other_7_4_c^booth_l1_other_7_5_c;
 wire booth_l2_other_8_1_c=(booth_l1_other_7_3_c&booth_l1_other_7_4_c)|(booth_l1_other_7_3_c&booth_l1_other_7_5_c)|(booth_l1_other_7_4_c&booth_l1_other_7_5_c);
 wire booth_l2_other_8_2_s=booth_l1_other_7_6_c^booth_l1_other_7_7_c^booth_l1_other_7_8_c;
 wire booth_l2_other_8_2_c=(booth_l1_other_7_6_c&booth_l1_other_7_7_c)|(booth_l1_other_7_6_c&booth_l1_other_7_8_c)|(booth_l1_other_7_7_c&booth_l1_other_7_8_c);
 wire booth_l2_other_8_3_s;
 wire booth_l2_other_8_3_c;
 CMPR42X1 Q42_FUSE_047 (.A(pp[0][8]), .B(pp[1][6]), .C(pp[4][8]), .D(booth_l1_other_7_9_c), .ICI(booth_l1_other_7_10_c), .ICO(booth_l1_other_8_0_c), .CO(booth_l2_other_8_3_c), .S(booth_l2_other_8_3_s));
 wire booth_l2_other_8_4_s;
 wire booth_l2_other_8_4_c;
 CMPR42X1 Q42_FUSE_048 (.A(pp[5][6]), .B(pp[8][8]), .C(pp[9][6]), .D(booth_l1_other_8_2_s), .ICI(booth_l1_other_8_3_s), .ICO(booth_l1_other_8_1_c), .CO(booth_l2_other_8_4_c), .S(booth_l2_other_8_4_s));
 wire booth_l2_other_8_5_s;
 wire booth_l2_other_8_5_c;
 CMPR42X1 Q42_FUSE_049 (.A(pp[24][8]), .B(pp[25][6]), .C(pp[28][8]), .D(booth_l1_other_8_5_s), .ICI(booth_l1_other_8_6_s), .ICO(booth_l1_other_8_4_c), .CO(booth_l2_other_8_5_c), .S(booth_l2_other_8_5_s));
 wire booth_l2_other_8_6_s;
 wire booth_l2_other_8_6_c;
 CMPR42X1 Q42_FUSE_050 (.A(pp[39][6]), .B(pp[40][8]), .C(pp[41][6]), .D(booth_l1_other_8_8_s), .ICI(booth_l1_other_8_9_s), .ICO(booth_l1_other_8_7_c), .CO(booth_l2_other_8_6_c), .S(booth_l2_other_8_6_s));
 wire booth_l2_other_9_0_s=booth_l1_other_8_0_c^booth_l1_other_8_1_c^booth_l1_other_8_2_c;
 wire booth_l2_other_9_0_c=(booth_l1_other_8_0_c&booth_l1_other_8_1_c)|(booth_l1_other_8_0_c&booth_l1_other_8_2_c)|(booth_l1_other_8_1_c&booth_l1_other_8_2_c);
 wire booth_l2_other_9_1_s=booth_l1_other_8_3_c^booth_l1_other_8_4_c^booth_l1_other_8_5_c;
 wire booth_l2_other_9_1_c=(booth_l1_other_8_3_c&booth_l1_other_8_4_c)|(booth_l1_other_8_3_c&booth_l1_other_8_5_c)|(booth_l1_other_8_4_c&booth_l1_other_8_5_c);
 wire booth_l2_other_9_2_s=booth_l1_other_8_6_c^booth_l1_other_8_7_c^booth_l1_other_8_8_c;
 wire booth_l2_other_9_2_c=(booth_l1_other_8_6_c&booth_l1_other_8_7_c)|(booth_l1_other_8_6_c&booth_l1_other_8_8_c)|(booth_l1_other_8_7_c&booth_l1_other_8_8_c);
 wire booth_l2_other_9_3_s;
 wire booth_l2_other_9_3_c;
 CMPR42X1 Q42_FUSE_051 (.A(pp[1][7]), .B(pp[5][7]), .C(pp[9][7]), .D(booth_l1_other_8_9_c), .ICI(booth_l1_other_8_10_c), .ICO(booth_l1_other_9_0_c), .CO(booth_l2_other_9_3_c), .S(booth_l2_other_9_3_s));
 wire booth_l2_other_9_4_s;
 wire booth_l2_other_9_4_c;
 CMPR42X1 Q42_FUSE_052 (.A(pp[13][7]), .B(pp[17][7]), .C(pp[21][7]), .D(booth_l1_other_9_2_s), .ICI(booth_l1_other_9_3_s), .ICO(booth_l1_other_9_1_c), .CO(booth_l2_other_9_4_c), .S(booth_l2_other_9_4_s));
 wire booth_l2_other_9_5_s;
 wire booth_l2_other_9_5_c;
 CMPR42X1 Q42_FUSE_053 (.A(pp[43][7]), .B(pp[45][7]), .C(pp[47][7]), .D(pp[49][7]), .ICI(i_selected_offset[9]), .ICO(booth_l1_other_9_4_c), .CO(booth_l2_other_9_5_c), .S(booth_l2_other_9_5_s));
 wire booth_l2_other_10_0_s=booth_l1_other_9_0_c^booth_l1_other_9_1_c^booth_l1_other_9_2_c;
 wire booth_l2_other_10_0_c=(booth_l1_other_9_0_c&booth_l1_other_9_1_c)|(booth_l1_other_9_0_c&booth_l1_other_9_2_c)|(booth_l1_other_9_1_c&booth_l1_other_9_2_c);
 wire booth_l2_other_10_1_s;
 wire booth_l2_other_10_1_c;
 CMPR42X1 Q42_FUSE_054 (.A(pp[1][8]), .B(pp[5][8]), .C(pp[9][8]), .D(booth_l1_other_9_3_c), .ICI(booth_l1_other_9_4_c), .ICO(booth_l1_other_10_0_c), .CO(booth_l2_other_10_1_c), .S(booth_l2_other_10_1_s));
 wire booth_l2_other_10_2_s;
 wire booth_l2_other_10_2_c;
 CMPR42X1 Q42_FUSE_055 (.A(pp[13][8]), .B(pp[17][8]), .C(pp[21][8]), .D(booth_l1_other_10_2_s), .ICI(booth_l1_other_10_3_s), .ICO(booth_l1_other_10_1_c), .CO(booth_l2_other_10_2_c), .S(booth_l2_other_10_2_s));
 wire booth_l2_other_10_3_s;
 wire booth_l2_other_10_3_c;
 CMPR42X1 Q42_FUSE_056 (.A(pp[43][8]), .B(pp[45][8]), .C(pp[47][8]), .D(pp[49][8]), .ICI(i_selected_offset[10]), .ICO(booth_l1_other_10_4_c), .CO(booth_l2_other_10_3_c), .S(booth_l2_other_10_3_s));
 wire booth_l2_other_11_0_s=booth_l1_other_10_0_c^booth_l1_other_10_1_c^booth_l1_other_10_2_c;
 wire booth_l2_other_11_0_c=(booth_l1_other_10_0_c&booth_l1_other_10_1_c)|(booth_l1_other_10_0_c&booth_l1_other_10_2_c)|(booth_l1_other_10_1_c&booth_l1_other_10_2_c);
 wire booth_l2_other_11_1_s=booth_l1_other_10_3_c^booth_l1_other_10_4_c^i_selected_offset[11];
 wire booth_l2_other_11_1_c=(booth_l1_other_10_3_c&booth_l1_other_10_4_c)|(booth_l1_other_10_3_c&i_selected_offset[11])|(booth_l1_other_10_4_c&i_selected_offset[11]);
 reg [2:0] booth_cut2_other_0;
 always @(posedge i_clk) booth_cut2_other_0<={i_selected_offset[0],booth_l2_other_0_1_s,booth_l2_other_0_0_s};
 reg [5:0] booth_cut2_other_1;
 always @(posedge i_clk) booth_cut2_other_1<={booth_l2_other_1_3_s,booth_l2_other_1_2_s,booth_l2_other_1_1_s,booth_l2_other_1_0_s,booth_l2_other_0_1_c,booth_l2_other_0_0_c};
 reg [9:0] booth_cut2_other_2;
 always @(posedge i_clk) booth_cut2_other_2<={booth_l1_other_2_10_s,booth_l2_other_2_4_s,booth_l2_other_2_3_s,booth_l2_other_2_2_s,booth_l2_other_2_1_s,booth_l2_other_2_0_s,booth_l2_other_1_3_c,booth_l2_other_1_2_c,booth_l2_other_1_1_c,booth_l2_other_1_0_c};
 reg [12:0] booth_cut2_other_3;
 always @(posedge i_clk) booth_cut2_other_3<={booth_l1_other_3_10_s,booth_l2_other_3_6_s,booth_l2_other_3_5_s,booth_l2_other_3_4_s,booth_l2_other_3_3_s,booth_l2_other_3_2_s,booth_l2_other_3_1_s,booth_l2_other_3_0_s,booth_l2_other_2_4_c,booth_l2_other_2_3_c,booth_l2_other_2_2_c,booth_l2_other_2_1_c,booth_l2_other_2_0_c};
 reg [14:0] booth_cut2_other_4;
 always @(posedge i_clk) booth_cut2_other_4<={booth_l1_other_4_10_s,booth_l2_other_4_6_s,booth_l2_other_4_5_s,booth_l2_other_4_4_s,booth_l2_other_4_3_s,booth_l2_other_4_2_s,booth_l2_other_4_1_s,booth_l2_other_4_0_s,booth_l2_other_3_6_c,booth_l2_other_3_5_c,booth_l2_other_3_4_c,booth_l2_other_3_3_c,booth_l2_other_3_2_c,booth_l2_other_3_1_c,booth_l2_other_3_0_c};
 reg [14:0] booth_cut2_other_5;
 always @(posedge i_clk) booth_cut2_other_5<={booth_l1_other_5_10_s,booth_l2_other_5_6_s,booth_l2_other_5_5_s,booth_l2_other_5_4_s,booth_l2_other_5_3_s,booth_l2_other_5_2_s,booth_l2_other_5_1_s,booth_l2_other_5_0_s,booth_l2_other_4_6_c,booth_l2_other_4_5_c,booth_l2_other_4_4_c,booth_l2_other_4_3_c,booth_l2_other_4_2_c,booth_l2_other_4_1_c,booth_l2_other_4_0_c};
 reg [14:0] booth_cut2_other_6;
 always @(posedge i_clk) booth_cut2_other_6<={booth_l1_other_6_10_s,booth_l2_other_6_6_s,booth_l2_other_6_5_s,booth_l2_other_6_4_s,booth_l2_other_6_3_s,booth_l2_other_6_2_s,booth_l2_other_6_1_s,booth_l2_other_6_0_s,booth_l2_other_5_6_c,booth_l2_other_5_5_c,booth_l2_other_5_4_c,booth_l2_other_5_3_c,booth_l2_other_5_2_c,booth_l2_other_5_1_c,booth_l2_other_5_0_c};
 reg [14:0] booth_cut2_other_7;
 always @(posedge i_clk) booth_cut2_other_7<={booth_l1_other_7_10_s,booth_l2_other_7_6_s,booth_l2_other_7_5_s,booth_l2_other_7_4_s,booth_l2_other_7_3_s,booth_l2_other_7_2_s,booth_l2_other_7_1_s,booth_l2_other_7_0_s,booth_l2_other_6_6_c,booth_l2_other_6_5_c,booth_l2_other_6_4_c,booth_l2_other_6_3_c,booth_l2_other_6_2_c,booth_l2_other_6_1_c,booth_l2_other_6_0_c};
 reg [14:0] booth_cut2_other_8;
 always @(posedge i_clk) booth_cut2_other_8<={booth_l1_other_8_10_s,booth_l2_other_8_6_s,booth_l2_other_8_5_s,booth_l2_other_8_4_s,booth_l2_other_8_3_s,booth_l2_other_8_2_s,booth_l2_other_8_1_s,booth_l2_other_8_0_s,booth_l2_other_7_6_c,booth_l2_other_7_5_c,booth_l2_other_7_4_c,booth_l2_other_7_3_c,booth_l2_other_7_2_c,booth_l2_other_7_1_c,booth_l2_other_7_0_c};
 reg [12:0] booth_cut2_other_9;
 always @(posedge i_clk) booth_cut2_other_9<={booth_l2_other_9_5_s,booth_l2_other_9_4_s,booth_l2_other_9_3_s,booth_l2_other_9_2_s,booth_l2_other_9_1_s,booth_l2_other_9_0_s,booth_l2_other_8_6_c,booth_l2_other_8_5_c,booth_l2_other_8_4_c,booth_l2_other_8_3_c,booth_l2_other_8_2_c,booth_l2_other_8_1_c,booth_l2_other_8_0_c};
 reg [9:0] booth_cut2_other_10;
 always @(posedge i_clk) booth_cut2_other_10<={booth_l2_other_10_3_s,booth_l2_other_10_2_s,booth_l2_other_10_1_s,booth_l2_other_10_0_s,booth_l2_other_9_5_c,booth_l2_other_9_4_c,booth_l2_other_9_3_c,booth_l2_other_9_2_c,booth_l2_other_9_1_c,booth_l2_other_9_0_c};
 reg [5:0] booth_cut2_other_11;
 always @(posedge i_clk) booth_cut2_other_11<={booth_l2_other_11_1_s,booth_l2_other_11_0_s,booth_l2_other_10_3_c,booth_l2_other_10_2_c,booth_l2_other_10_1_c,booth_l2_other_10_0_c};
 reg [2:0] booth_cut2_other_12;
 always @(posedge i_clk) booth_cut2_other_12<={i_selected_offset[12],booth_l2_other_11_1_c,booth_l2_other_11_0_c};
 reg [0:0] booth_cut2_other_13;
 always @(posedge i_clk) booth_cut2_other_13<={i_selected_offset[13]};
 reg [0:0] booth_cut2_other_14;
 always @(posedge i_clk) booth_cut2_other_14<={i_selected_offset[14]};
 reg [0:0] booth_cut2_other_15;
 always @(posedge i_clk) booth_cut2_other_15<={i_selected_offset[15]};
 reg [0:0] booth_cut2_other_16;
 always @(posedge i_clk) booth_cut2_other_16<={i_selected_offset[16]};
 reg [0:0] booth_cut2_other_17;
 always @(posedge i_clk) booth_cut2_other_17<={i_selected_offset[17]};
 reg [0:0] booth_cut2_other_18;
 always @(posedge i_clk) booth_cut2_other_18<={i_selected_offset[18]};
 reg [0:0] booth_cut2_other_19;
 always @(posedge i_clk) booth_cut2_other_19<={i_selected_offset[19]};
 wire booth_l3_odd_1_0_s=booth_cut2_odd_1[0]^booth_cut2_odd_1[1]^booth_cut2_odd_1[2];
 wire booth_l3_odd_1_0_c=(booth_cut2_odd_1[0]&booth_cut2_odd_1[1])|(booth_cut2_odd_1[0]&booth_cut2_odd_1[2])|(booth_cut2_odd_1[1]&booth_cut2_odd_1[2]);

 wire booth_l3_odd_2_0_c;

 wire booth_l3_odd_3_0_c;
 wire booth_l3_odd_3_1_s=booth_cut2_odd_3[3]^booth_cut2_odd_3[4]^booth_cut2_odd_3[5];
 wire booth_l3_odd_3_1_c=(booth_cut2_odd_3[3]&booth_cut2_odd_3[4])|(booth_cut2_odd_3[3]&booth_cut2_odd_3[5])|(booth_cut2_odd_3[4]&booth_cut2_odd_3[5]);

 wire booth_l3_odd_4_0_c;

 wire booth_l3_odd_4_1_c;

 wire booth_l3_odd_5_0_c;

 wire booth_l3_odd_5_1_c;

 wire booth_l3_odd_6_0_c;

 wire booth_l3_odd_6_1_c;

 wire booth_l3_odd_7_0_c;

 wire booth_l3_odd_7_1_c;

 wire booth_l3_odd_8_0_c;

 wire booth_l3_odd_8_1_c;

 wire booth_l3_odd_9_0_c;
 wire booth_l3_odd_9_1_s=booth_cut2_odd_9[3]^booth_cut2_odd_9[4]^booth_cut2_odd_9[5];
 wire booth_l3_odd_9_1_c=(booth_cut2_odd_9[3]&booth_cut2_odd_9[4])|(booth_cut2_odd_9[3]&booth_cut2_odd_9[5])|(booth_cut2_odd_9[4]&booth_cut2_odd_9[5]);

 wire booth_l3_odd_10_0_c;
 wire booth_l3_odd_11_0_s=booth_cut2_odd_11[0]^booth_cut2_odd_11[1]^booth_cut2_odd_11[2];
 wire booth_l3_odd_11_0_c=(booth_cut2_odd_11[0]&booth_cut2_odd_11[1])|(booth_cut2_odd_11[0]&booth_cut2_odd_11[2])|(booth_cut2_odd_11[1]&booth_cut2_odd_11[2]);
 wire booth_l3_other_0_0_s=booth_cut2_other_0[0]^booth_cut2_other_0[1]^booth_cut2_other_0[2];
 wire booth_l3_other_0_0_c=(booth_cut2_other_0[0]&booth_cut2_other_0[1])|(booth_cut2_other_0[0]&booth_cut2_other_0[2])|(booth_cut2_other_0[1]&booth_cut2_other_0[2]);

 wire booth_l3_other_1_0_c;
 wire booth_l3_other_1_1_s=booth_cut2_other_1[3]^booth_cut2_other_1[4]^booth_cut2_other_1[5];
 wire booth_l3_other_1_1_c=(booth_cut2_other_1[3]&booth_cut2_other_1[4])|(booth_cut2_other_1[3]&booth_cut2_other_1[5])|(booth_cut2_other_1[4]&booth_cut2_other_1[5]);

 wire booth_l3_other_2_0_c;

 wire booth_l3_other_2_1_c;
 wire booth_l3_other_2_2_s=booth_cut2_other_2[6]^booth_cut2_other_2[7]^booth_cut2_other_2[8];
 wire booth_l3_other_2_2_c=(booth_cut2_other_2[6]&booth_cut2_other_2[7])|(booth_cut2_other_2[6]&booth_cut2_other_2[8])|(booth_cut2_other_2[7]&booth_cut2_other_2[8]);

 wire booth_l3_other_3_0_c;
 wire booth_l3_other_3_1_s=booth_cut2_other_3[3]^booth_cut2_other_3[4]^booth_cut2_other_3[5];
 wire booth_l3_other_3_1_c=(booth_cut2_other_3[3]&booth_cut2_other_3[4])|(booth_cut2_other_3[3]&booth_cut2_other_3[5])|(booth_cut2_other_3[4]&booth_cut2_other_3[5]);
 wire booth_l3_other_3_2_s=booth_cut2_other_3[6]^booth_cut2_other_3[7]^booth_cut2_other_3[8];
 wire booth_l3_other_3_2_c=(booth_cut2_other_3[6]&booth_cut2_other_3[7])|(booth_cut2_other_3[6]&booth_cut2_other_3[8])|(booth_cut2_other_3[7]&booth_cut2_other_3[8]);
 wire booth_l3_other_3_3_s=booth_cut2_other_3[9]^booth_cut2_other_3[10]^booth_cut2_other_3[11];
 wire booth_l3_other_3_3_c=(booth_cut2_other_3[9]&booth_cut2_other_3[10])|(booth_cut2_other_3[9]&booth_cut2_other_3[11])|(booth_cut2_other_3[10]&booth_cut2_other_3[11]);

 wire booth_l3_other_4_0_c;
 wire booth_l3_other_4_1_s=booth_cut2_other_4[3]^booth_cut2_other_4[4]^booth_cut2_other_4[5];
 wire booth_l3_other_4_1_c=(booth_cut2_other_4[3]&booth_cut2_other_4[4])|(booth_cut2_other_4[3]&booth_cut2_other_4[5])|(booth_cut2_other_4[4]&booth_cut2_other_4[5]);

 wire booth_l3_other_4_2_c;
 wire booth_l3_other_4_3_s=booth_cut2_other_4[9]^booth_cut2_other_4[10]^booth_cut2_other_4[11];
 wire booth_l3_other_4_3_c=(booth_cut2_other_4[9]&booth_cut2_other_4[10])|(booth_cut2_other_4[9]&booth_cut2_other_4[11])|(booth_cut2_other_4[10]&booth_cut2_other_4[11]);
 wire booth_l3_other_4_4_s=booth_cut2_other_4[12]^booth_cut2_other_4[13]^booth_cut2_other_4[14];
 wire booth_l3_other_4_4_c=(booth_cut2_other_4[12]&booth_cut2_other_4[13])|(booth_cut2_other_4[12]&booth_cut2_other_4[14])|(booth_cut2_other_4[13]&booth_cut2_other_4[14]);

 wire booth_l3_other_5_0_c;

 wire booth_l3_other_5_1_c;
 wire booth_l3_other_5_2_s=booth_cut2_other_5[6]^booth_cut2_other_5[7]^booth_cut2_other_5[8];
 wire booth_l3_other_5_2_c=(booth_cut2_other_5[6]&booth_cut2_other_5[7])|(booth_cut2_other_5[6]&booth_cut2_other_5[8])|(booth_cut2_other_5[7]&booth_cut2_other_5[8]);
 wire booth_l3_other_5_3_s=booth_cut2_other_5[9]^booth_cut2_other_5[10]^booth_cut2_other_5[11];
 wire booth_l3_other_5_3_c=(booth_cut2_other_5[9]&booth_cut2_other_5[10])|(booth_cut2_other_5[9]&booth_cut2_other_5[11])|(booth_cut2_other_5[10]&booth_cut2_other_5[11]);
 wire booth_l3_other_5_4_s=booth_cut2_other_5[12]^booth_cut2_other_5[13]^booth_cut2_other_5[14];
 wire booth_l3_other_5_4_c=(booth_cut2_other_5[12]&booth_cut2_other_5[13])|(booth_cut2_other_5[12]&booth_cut2_other_5[14])|(booth_cut2_other_5[13]&booth_cut2_other_5[14]);

 wire booth_l3_other_6_0_c;

 wire booth_l3_other_6_1_c;
 wire booth_l3_other_6_2_s=booth_cut2_other_6[6]^booth_cut2_other_6[7]^booth_cut2_other_6[8];
 wire booth_l3_other_6_2_c=(booth_cut2_other_6[6]&booth_cut2_other_6[7])|(booth_cut2_other_6[6]&booth_cut2_other_6[8])|(booth_cut2_other_6[7]&booth_cut2_other_6[8]);
 wire booth_l3_other_6_3_s=booth_cut2_other_6[9]^booth_cut2_other_6[10]^booth_cut2_other_6[11];
 wire booth_l3_other_6_3_c=(booth_cut2_other_6[9]&booth_cut2_other_6[10])|(booth_cut2_other_6[9]&booth_cut2_other_6[11])|(booth_cut2_other_6[10]&booth_cut2_other_6[11]);
 wire booth_l3_other_6_4_s=booth_cut2_other_6[12]^booth_cut2_other_6[13]^booth_cut2_other_6[14];
 wire booth_l3_other_6_4_c=(booth_cut2_other_6[12]&booth_cut2_other_6[13])|(booth_cut2_other_6[12]&booth_cut2_other_6[14])|(booth_cut2_other_6[13]&booth_cut2_other_6[14]);

 wire booth_l3_other_7_0_c;

 wire booth_l3_other_7_1_c;
 wire booth_l3_other_7_2_s=booth_cut2_other_7[6]^booth_cut2_other_7[7]^booth_cut2_other_7[8];
 wire booth_l3_other_7_2_c=(booth_cut2_other_7[6]&booth_cut2_other_7[7])|(booth_cut2_other_7[6]&booth_cut2_other_7[8])|(booth_cut2_other_7[7]&booth_cut2_other_7[8]);
 wire booth_l3_other_7_3_s=booth_cut2_other_7[9]^booth_cut2_other_7[10]^booth_cut2_other_7[11];
 wire booth_l3_other_7_3_c=(booth_cut2_other_7[9]&booth_cut2_other_7[10])|(booth_cut2_other_7[9]&booth_cut2_other_7[11])|(booth_cut2_other_7[10]&booth_cut2_other_7[11]);
 wire booth_l3_other_7_4_s=booth_cut2_other_7[12]^booth_cut2_other_7[13]^booth_cut2_other_7[14];
 wire booth_l3_other_7_4_c=(booth_cut2_other_7[12]&booth_cut2_other_7[13])|(booth_cut2_other_7[12]&booth_cut2_other_7[14])|(booth_cut2_other_7[13]&booth_cut2_other_7[14]);

 wire booth_l3_other_8_0_c;

 wire booth_l3_other_8_1_c;
 wire booth_l3_other_8_2_s=booth_cut2_other_8[6]^booth_cut2_other_8[7]^booth_cut2_other_8[8];
 wire booth_l3_other_8_2_c=(booth_cut2_other_8[6]&booth_cut2_other_8[7])|(booth_cut2_other_8[6]&booth_cut2_other_8[8])|(booth_cut2_other_8[7]&booth_cut2_other_8[8]);
 wire booth_l3_other_8_3_s=booth_cut2_other_8[9]^booth_cut2_other_8[10]^booth_cut2_other_8[11];
 wire booth_l3_other_8_3_c=(booth_cut2_other_8[9]&booth_cut2_other_8[10])|(booth_cut2_other_8[9]&booth_cut2_other_8[11])|(booth_cut2_other_8[10]&booth_cut2_other_8[11]);
 wire booth_l3_other_8_4_s=booth_cut2_other_8[12]^booth_cut2_other_8[13]^booth_cut2_other_8[14];
 wire booth_l3_other_8_4_c=(booth_cut2_other_8[12]&booth_cut2_other_8[13])|(booth_cut2_other_8[12]&booth_cut2_other_8[14])|(booth_cut2_other_8[13]&booth_cut2_other_8[14]);

 wire booth_l3_other_9_0_c;

 wire booth_l3_other_9_1_c;
 wire booth_l3_other_9_2_s=booth_cut2_other_9[6]^booth_cut2_other_9[7]^booth_cut2_other_9[8];
 wire booth_l3_other_9_2_c=(booth_cut2_other_9[6]&booth_cut2_other_9[7])|(booth_cut2_other_9[6]&booth_cut2_other_9[8])|(booth_cut2_other_9[7]&booth_cut2_other_9[8]);
 wire booth_l3_other_9_3_s=booth_cut2_other_9[9]^booth_cut2_other_9[10]^booth_cut2_other_9[11];
 wire booth_l3_other_9_3_c=(booth_cut2_other_9[9]&booth_cut2_other_9[10])|(booth_cut2_other_9[9]&booth_cut2_other_9[11])|(booth_cut2_other_9[10]&booth_cut2_other_9[11]);

 wire booth_l3_other_10_0_c;
 wire booth_l3_other_10_1_s=booth_cut2_other_10[3]^booth_cut2_other_10[4]^booth_cut2_other_10[5];
 wire booth_l3_other_10_1_c=(booth_cut2_other_10[3]&booth_cut2_other_10[4])|(booth_cut2_other_10[3]&booth_cut2_other_10[5])|(booth_cut2_other_10[4]&booth_cut2_other_10[5]);
 wire booth_l3_other_10_2_s=booth_cut2_other_10[6]^booth_cut2_other_10[7]^booth_cut2_other_10[8];
 wire booth_l3_other_10_2_c=(booth_cut2_other_10[6]&booth_cut2_other_10[7])|(booth_cut2_other_10[6]&booth_cut2_other_10[8])|(booth_cut2_other_10[7]&booth_cut2_other_10[8]);
 wire booth_l3_other_11_0_s=booth_cut2_other_11[0]^booth_cut2_other_11[1]^booth_cut2_other_11[2];
 wire booth_l3_other_11_0_c=(booth_cut2_other_11[0]&booth_cut2_other_11[1])|(booth_cut2_other_11[0]&booth_cut2_other_11[2])|(booth_cut2_other_11[1]&booth_cut2_other_11[2]);
 wire booth_l3_other_11_1_s=booth_cut2_other_11[3]^booth_cut2_other_11[4]^booth_cut2_other_11[5];
 wire booth_l3_other_11_1_c=(booth_cut2_other_11[3]&booth_cut2_other_11[4])|(booth_cut2_other_11[3]&booth_cut2_other_11[5])|(booth_cut2_other_11[4]&booth_cut2_other_11[5]);

 wire booth_l3_other_12_0_c;
 wire booth_l4_odd_2_0_s;
 wire booth_l4_odd_2_0_c;
 CMPR42X1 Q42_FUSE_057 (.A(booth_cut2_odd_2[0]), .B(booth_cut2_odd_2[1]), .C(booth_cut2_odd_2[2]), .D(booth_l3_odd_1_0_c), .ICI(booth_cut2_odd_2[3]), .ICO(booth_l3_odd_2_0_c), .CO(booth_l4_odd_2_0_c), .S(booth_l4_odd_2_0_s));
 wire booth_l4_odd_3_0_s;
 wire booth_l4_odd_3_0_c;
 CMPR42X1 Q42_FUSE_058 (.A(booth_cut2_odd_3[0]), .B(booth_cut2_odd_3[1]), .C(booth_cut2_odd_3[2]), .D(booth_l3_odd_2_0_c), .ICI(booth_l3_odd_3_1_s), .ICO(booth_l3_odd_3_0_c), .CO(booth_l4_odd_3_0_c), .S(booth_l4_odd_3_0_s));
 wire booth_l4_odd_4_0_s;
 wire booth_l4_odd_4_0_c;
 CMPR42X1 Q42_FUSE_059 (.A(booth_cut2_odd_4[0]), .B(booth_cut2_odd_4[1]), .C(booth_cut2_odd_4[2]), .D(booth_l3_odd_3_0_c), .ICI(booth_l3_odd_3_1_c), .ICO(booth_l3_odd_4_0_c), .CO(booth_l4_odd_4_0_c), .S(booth_l4_odd_4_0_s));
 wire booth_l4_odd_4_1_s;
 wire booth_l4_odd_4_1_c;
 CMPR42X1 Q42_FUSE_060 (.A(booth_cut2_odd_4[3]), .B(booth_cut2_odd_4[4]), .C(booth_cut2_odd_4[5]), .D(booth_cut2_odd_4[6]), .ICI(booth_cut2_odd_4[7]), .ICO(booth_l3_odd_4_1_c), .CO(booth_l4_odd_4_1_c), .S(booth_l4_odd_4_1_s));
 wire booth_l4_odd_5_0_s;
 wire booth_l4_odd_5_0_c;
 CMPR42X1 Q42_FUSE_061 (.A(booth_cut2_odd_5[0]), .B(booth_cut2_odd_5[1]), .C(booth_cut2_odd_5[2]), .D(booth_l3_odd_4_0_c), .ICI(booth_l3_odd_4_1_c), .ICO(booth_l3_odd_5_0_c), .CO(booth_l4_odd_5_0_c), .S(booth_l4_odd_5_0_s));
 wire booth_l4_odd_5_1_s;
 wire booth_l4_odd_5_1_c;
 CMPR42X1 Q42_FUSE_062 (.A(booth_cut2_odd_5[3]), .B(booth_cut2_odd_5[4]), .C(booth_cut2_odd_5[5]), .D(booth_cut2_odd_5[6]), .ICI(booth_cut2_odd_5[7]), .ICO(booth_l3_odd_5_1_c), .CO(booth_l4_odd_5_1_c), .S(booth_l4_odd_5_1_s));
 wire booth_l4_odd_6_0_s;
 wire booth_l4_odd_6_0_c;
 CMPR42X1 Q42_FUSE_063 (.A(booth_cut2_odd_6[0]), .B(booth_cut2_odd_6[1]), .C(booth_cut2_odd_6[2]), .D(booth_l3_odd_5_0_c), .ICI(booth_l3_odd_5_1_c), .ICO(booth_l3_odd_6_0_c), .CO(booth_l4_odd_6_0_c), .S(booth_l4_odd_6_0_s));
 wire booth_l4_odd_6_1_s;
 wire booth_l4_odd_6_1_c;
 CMPR42X1 Q42_FUSE_064 (.A(booth_cut2_odd_6[3]), .B(booth_cut2_odd_6[4]), .C(booth_cut2_odd_6[5]), .D(booth_cut2_odd_6[6]), .ICI(booth_cut2_odd_6[7]), .ICO(booth_l3_odd_6_1_c), .CO(booth_l4_odd_6_1_c), .S(booth_l4_odd_6_1_s));
 wire booth_l4_odd_7_0_s;
 wire booth_l4_odd_7_0_c;
 CMPR42X1 Q42_FUSE_065 (.A(booth_cut2_odd_7[0]), .B(booth_cut2_odd_7[1]), .C(booth_cut2_odd_7[2]), .D(booth_l3_odd_6_0_c), .ICI(booth_l3_odd_6_1_c), .ICO(booth_l3_odd_7_0_c), .CO(booth_l4_odd_7_0_c), .S(booth_l4_odd_7_0_s));
 wire booth_l4_odd_7_1_s;
 wire booth_l4_odd_7_1_c;
 CMPR42X1 Q42_FUSE_066 (.A(booth_cut2_odd_7[3]), .B(booth_cut2_odd_7[4]), .C(booth_cut2_odd_7[5]), .D(booth_cut2_odd_7[6]), .ICI(booth_cut2_odd_7[7]), .ICO(booth_l3_odd_7_1_c), .CO(booth_l4_odd_7_1_c), .S(booth_l4_odd_7_1_s));
 wire booth_l4_odd_8_0_s;
 wire booth_l4_odd_8_0_c;
 CMPR42X1 Q42_FUSE_067 (.A(booth_cut2_odd_8[0]), .B(booth_cut2_odd_8[1]), .C(booth_cut2_odd_8[2]), .D(booth_l3_odd_7_0_c), .ICI(booth_l3_odd_7_1_c), .ICO(booth_l3_odd_8_0_c), .CO(booth_l4_odd_8_0_c), .S(booth_l4_odd_8_0_s));
 wire booth_l4_odd_8_1_s;
 wire booth_l4_odd_8_1_c;
 CMPR42X1 Q42_FUSE_068 (.A(booth_cut2_odd_8[3]), .B(booth_cut2_odd_8[4]), .C(booth_cut2_odd_8[5]), .D(booth_cut2_odd_8[6]), .ICI(booth_cut2_odd_8[7]), .ICO(booth_l3_odd_8_1_c), .CO(booth_l4_odd_8_1_c), .S(booth_l4_odd_8_1_s));
 wire booth_l4_odd_9_0_s;
 wire booth_l4_odd_9_0_c;
 CMPR42X1 Q42_FUSE_069 (.A(booth_cut2_odd_9[0]), .B(booth_cut2_odd_9[1]), .C(booth_cut2_odd_9[2]), .D(booth_l3_odd_8_0_c), .ICI(booth_l3_odd_8_1_c), .ICO(booth_l3_odd_9_0_c), .CO(booth_l4_odd_9_0_c), .S(booth_l4_odd_9_0_s));
 wire booth_l4_odd_9_h_s=booth_l3_odd_9_1_s^booth_cut2_odd_9[6];
 wire booth_l4_odd_9_h_c=booth_l3_odd_9_1_s&booth_cut2_odd_9[6];
 wire booth_l4_odd_10_0_s;
 wire booth_l4_odd_10_0_c;
 CMPR42X1 Q42_FUSE_070 (.A(booth_cut2_odd_10[0]), .B(booth_cut2_odd_10[1]), .C(booth_cut2_odd_10[2]), .D(booth_l3_odd_9_0_c), .ICI(booth_l3_odd_9_1_c), .ICO(booth_l3_odd_10_0_c), .CO(booth_l4_odd_10_0_c), .S(booth_l4_odd_10_0_s));
 wire booth_l4_odd_10_h_s=booth_cut2_odd_10[3]^booth_cut2_odd_10[4];
 wire booth_l4_odd_10_h_c=booth_cut2_odd_10[3]&booth_cut2_odd_10[4];
 reg [0:0] booth_cut4_odd_0;
 always @(posedge i_clk) booth_cut4_odd_0<={booth_cut2_odd_0[0]};
 reg [0:0] booth_cut4_odd_1;
 always @(posedge i_clk) booth_cut4_odd_1<={booth_l3_odd_1_0_s};
 reg [1:0] booth_cut4_odd_2;
 always @(posedge i_clk) booth_cut4_odd_2<={booth_cut2_odd_2[4],booth_l4_odd_2_0_s};
 reg [2:0] booth_cut4_odd_3;
 always @(posedge i_clk) booth_cut4_odd_3<={booth_cut2_odd_3[6],booth_l4_odd_3_0_s,booth_l4_odd_2_0_c};
 reg [2:0] booth_cut4_odd_4;
 always @(posedge i_clk) booth_cut4_odd_4<={booth_l4_odd_4_1_s,booth_l4_odd_4_0_s,booth_l4_odd_3_0_c};
 reg [3:0] booth_cut4_odd_5;
 always @(posedge i_clk) booth_cut4_odd_5<={booth_l4_odd_5_1_s,booth_l4_odd_5_0_s,booth_l4_odd_4_1_c,booth_l4_odd_4_0_c};
 reg [3:0] booth_cut4_odd_6;
 always @(posedge i_clk) booth_cut4_odd_6<={booth_l4_odd_6_1_s,booth_l4_odd_6_0_s,booth_l4_odd_5_1_c,booth_l4_odd_5_0_c};
 reg [3:0] booth_cut4_odd_7;
 always @(posedge i_clk) booth_cut4_odd_7<={booth_l4_odd_7_1_s,booth_l4_odd_7_0_s,booth_l4_odd_6_1_c,booth_l4_odd_6_0_c};
 reg [3:0] booth_cut4_odd_8;
 always @(posedge i_clk) booth_cut4_odd_8<={booth_l4_odd_8_1_s,booth_l4_odd_8_0_s,booth_l4_odd_7_1_c,booth_l4_odd_7_0_c};
 reg [3:0] booth_cut4_odd_9;
 always @(posedge i_clk) booth_cut4_odd_9<={booth_l4_odd_9_h_s,booth_l4_odd_9_0_s,booth_l4_odd_8_1_c,booth_l4_odd_8_0_c};
 reg [3:0] booth_cut4_odd_10;
 always @(posedge i_clk) booth_cut4_odd_10<={booth_l4_odd_10_h_s,booth_l4_odd_10_0_s,booth_l4_odd_9_h_c,booth_l4_odd_9_0_c};
 reg [3:0] booth_cut4_odd_11;
 always @(posedge i_clk) booth_cut4_odd_11<={booth_l3_odd_11_0_s,booth_l3_odd_10_0_c,booth_l4_odd_10_h_c,booth_l4_odd_10_0_c};
 reg [1:0] booth_cut4_odd_12;
 always @(posedge i_clk) booth_cut4_odd_12<={booth_cut2_odd_12[0],booth_l3_odd_11_0_c};
 wire booth_l4_other_1_0_s;
 wire booth_l4_other_1_0_c;
 CMPR42X1 Q42_FUSE_071 (.A(booth_cut2_other_1[0]), .B(booth_cut2_other_1[1]), .C(booth_cut2_other_1[2]), .D(booth_l3_other_0_0_c), .ICI(booth_l3_other_1_1_s), .ICO(booth_l3_other_1_0_c), .CO(booth_l4_other_1_0_c), .S(booth_l4_other_1_0_s));
 wire booth_l4_other_2_0_s;
 wire booth_l4_other_2_0_c;
 CMPR42X1 Q42_FUSE_072 (.A(booth_cut2_other_2[0]), .B(booth_cut2_other_2[1]), .C(booth_cut2_other_2[2]), .D(booth_l3_other_1_0_c), .ICI(booth_l3_other_1_1_c), .ICO(booth_l3_other_2_0_c), .CO(booth_l4_other_2_0_c), .S(booth_l4_other_2_0_s));
 wire booth_l4_other_2_1_s;
 wire booth_l4_other_2_1_c;
 CMPR42X1 Q42_FUSE_073 (.A(booth_cut2_other_2[3]), .B(booth_cut2_other_2[4]), .C(booth_cut2_other_2[5]), .D(booth_l3_other_2_2_s), .ICI(booth_cut2_other_2[9]), .ICO(booth_l3_other_2_1_c), .CO(booth_l4_other_2_1_c), .S(booth_l4_other_2_1_s));
 wire booth_l4_other_3_0_s=booth_l3_other_2_0_c^booth_l3_other_2_1_c^booth_l3_other_2_2_c;
 wire booth_l4_other_3_0_c=(booth_l3_other_2_0_c&booth_l3_other_2_1_c)|(booth_l3_other_2_0_c&booth_l3_other_2_2_c)|(booth_l3_other_2_1_c&booth_l3_other_2_2_c);
 wire booth_l4_other_3_1_s;
 wire booth_l4_other_3_1_c;
 CMPR42X1 Q42_FUSE_074 (.A(booth_cut2_other_3[0]), .B(booth_cut2_other_3[1]), .C(booth_cut2_other_3[2]), .D(booth_l3_other_3_1_s), .ICI(booth_l3_other_3_2_s), .ICO(booth_l3_other_3_0_c), .CO(booth_l4_other_3_1_c), .S(booth_l4_other_3_1_s));
 wire booth_l4_other_4_0_s=booth_l3_other_3_0_c^booth_l3_other_3_1_c^booth_l3_other_3_2_c;
 wire booth_l4_other_4_0_c=(booth_l3_other_3_0_c&booth_l3_other_3_1_c)|(booth_l3_other_3_0_c&booth_l3_other_3_2_c)|(booth_l3_other_3_1_c&booth_l3_other_3_2_c);
 wire booth_l4_other_4_1_s;
 wire booth_l4_other_4_1_c;
 CMPR42X1 Q42_FUSE_075 (.A(booth_cut2_other_4[0]), .B(booth_cut2_other_4[1]), .C(booth_cut2_other_4[2]), .D(booth_l3_other_3_3_c), .ICI(booth_l3_other_4_1_s), .ICO(booth_l3_other_4_0_c), .CO(booth_l4_other_4_1_c), .S(booth_l4_other_4_1_s));
 wire booth_l4_other_4_2_s;
 wire booth_l4_other_4_2_c;
 CMPR42X1 Q42_FUSE_076 (.A(booth_cut2_other_4[6]), .B(booth_cut2_other_4[7]), .C(booth_cut2_other_4[8]), .D(booth_l3_other_4_3_s), .ICI(booth_l3_other_4_4_s), .ICO(booth_l3_other_4_2_c), .CO(booth_l4_other_4_2_c), .S(booth_l4_other_4_2_s));
 wire booth_l4_other_5_0_s=booth_l3_other_4_0_c^booth_l3_other_4_1_c^booth_l3_other_4_2_c;
 wire booth_l4_other_5_0_c=(booth_l3_other_4_0_c&booth_l3_other_4_1_c)|(booth_l3_other_4_0_c&booth_l3_other_4_2_c)|(booth_l3_other_4_1_c&booth_l3_other_4_2_c);
 wire booth_l4_other_5_1_s;
 wire booth_l4_other_5_1_c;
 CMPR42X1 Q42_FUSE_077 (.A(booth_cut2_other_5[0]), .B(booth_cut2_other_5[1]), .C(booth_cut2_other_5[2]), .D(booth_l3_other_4_3_c), .ICI(booth_l3_other_4_4_c), .ICO(booth_l3_other_5_0_c), .CO(booth_l4_other_5_1_c), .S(booth_l4_other_5_1_s));
 wire booth_l4_other_5_2_s;
 wire booth_l4_other_5_2_c;
 CMPR42X1 Q42_FUSE_078 (.A(booth_cut2_other_5[3]), .B(booth_cut2_other_5[4]), .C(booth_cut2_other_5[5]), .D(booth_l3_other_5_2_s), .ICI(booth_l3_other_5_3_s), .ICO(booth_l3_other_5_1_c), .CO(booth_l4_other_5_2_c), .S(booth_l4_other_5_2_s));
 wire booth_l4_other_6_0_s=booth_l3_other_5_0_c^booth_l3_other_5_1_c^booth_l3_other_5_2_c;
 wire booth_l4_other_6_0_c=(booth_l3_other_5_0_c&booth_l3_other_5_1_c)|(booth_l3_other_5_0_c&booth_l3_other_5_2_c)|(booth_l3_other_5_1_c&booth_l3_other_5_2_c);
 wire booth_l4_other_6_1_s;
 wire booth_l4_other_6_1_c;
 CMPR42X1 Q42_FUSE_079 (.A(booth_cut2_other_6[0]), .B(booth_cut2_other_6[1]), .C(booth_cut2_other_6[2]), .D(booth_l3_other_5_3_c), .ICI(booth_l3_other_5_4_c), .ICO(booth_l3_other_6_0_c), .CO(booth_l4_other_6_1_c), .S(booth_l4_other_6_1_s));
 wire booth_l4_other_6_2_s;
 wire booth_l4_other_6_2_c;
 CMPR42X1 Q42_FUSE_080 (.A(booth_cut2_other_6[3]), .B(booth_cut2_other_6[4]), .C(booth_cut2_other_6[5]), .D(booth_l3_other_6_2_s), .ICI(booth_l3_other_6_3_s), .ICO(booth_l3_other_6_1_c), .CO(booth_l4_other_6_2_c), .S(booth_l4_other_6_2_s));
 wire booth_l4_other_7_0_s=booth_l3_other_6_0_c^booth_l3_other_6_1_c^booth_l3_other_6_2_c;
 wire booth_l4_other_7_0_c=(booth_l3_other_6_0_c&booth_l3_other_6_1_c)|(booth_l3_other_6_0_c&booth_l3_other_6_2_c)|(booth_l3_other_6_1_c&booth_l3_other_6_2_c);
 wire booth_l4_other_7_1_s;
 wire booth_l4_other_7_1_c;
 CMPR42X1 Q42_FUSE_081 (.A(booth_cut2_other_7[0]), .B(booth_cut2_other_7[1]), .C(booth_cut2_other_7[2]), .D(booth_l3_other_6_3_c), .ICI(booth_l3_other_6_4_c), .ICO(booth_l3_other_7_0_c), .CO(booth_l4_other_7_1_c), .S(booth_l4_other_7_1_s));
 wire booth_l4_other_7_2_s;
 wire booth_l4_other_7_2_c;
 CMPR42X1 Q42_FUSE_082 (.A(booth_cut2_other_7[3]), .B(booth_cut2_other_7[4]), .C(booth_cut2_other_7[5]), .D(booth_l3_other_7_2_s), .ICI(booth_l3_other_7_3_s), .ICO(booth_l3_other_7_1_c), .CO(booth_l4_other_7_2_c), .S(booth_l4_other_7_2_s));
 wire booth_l4_other_8_0_s=booth_l3_other_7_0_c^booth_l3_other_7_1_c^booth_l3_other_7_2_c;
 wire booth_l4_other_8_0_c=(booth_l3_other_7_0_c&booth_l3_other_7_1_c)|(booth_l3_other_7_0_c&booth_l3_other_7_2_c)|(booth_l3_other_7_1_c&booth_l3_other_7_2_c);
 wire booth_l4_other_8_1_s;
 wire booth_l4_other_8_1_c;
 CMPR42X1 Q42_FUSE_083 (.A(booth_cut2_other_8[0]), .B(booth_cut2_other_8[1]), .C(booth_cut2_other_8[2]), .D(booth_l3_other_7_3_c), .ICI(booth_l3_other_7_4_c), .ICO(booth_l3_other_8_0_c), .CO(booth_l4_other_8_1_c), .S(booth_l4_other_8_1_s));
 wire booth_l4_other_8_2_s;
 wire booth_l4_other_8_2_c;
 CMPR42X1 Q42_FUSE_084 (.A(booth_cut2_other_8[3]), .B(booth_cut2_other_8[4]), .C(booth_cut2_other_8[5]), .D(booth_l3_other_8_2_s), .ICI(booth_l3_other_8_3_s), .ICO(booth_l3_other_8_1_c), .CO(booth_l4_other_8_2_c), .S(booth_l4_other_8_2_s));
 wire booth_l4_other_9_0_s=booth_l3_other_8_0_c^booth_l3_other_8_1_c^booth_l3_other_8_2_c;
 wire booth_l4_other_9_0_c=(booth_l3_other_8_0_c&booth_l3_other_8_1_c)|(booth_l3_other_8_0_c&booth_l3_other_8_2_c)|(booth_l3_other_8_1_c&booth_l3_other_8_2_c);
 wire booth_l4_other_9_1_s;
 wire booth_l4_other_9_1_c;
 CMPR42X1 Q42_FUSE_085 (.A(booth_cut2_other_9[0]), .B(booth_cut2_other_9[1]), .C(booth_cut2_other_9[2]), .D(booth_l3_other_8_3_c), .ICI(booth_l3_other_8_4_c), .ICO(booth_l3_other_9_0_c), .CO(booth_l4_other_9_1_c), .S(booth_l4_other_9_1_s));
 wire booth_l4_other_9_2_s;
 wire booth_l4_other_9_2_c;
 CMPR42X1 Q42_FUSE_086 (.A(booth_cut2_other_9[3]), .B(booth_cut2_other_9[4]), .C(booth_cut2_other_9[5]), .D(booth_l3_other_9_2_s), .ICI(booth_l3_other_9_3_s), .ICO(booth_l3_other_9_1_c), .CO(booth_l4_other_9_2_c), .S(booth_l4_other_9_2_s));
 wire booth_l4_other_10_0_s=booth_l3_other_9_0_c^booth_l3_other_9_1_c^booth_l3_other_9_2_c;
 wire booth_l4_other_10_0_c=(booth_l3_other_9_0_c&booth_l3_other_9_1_c)|(booth_l3_other_9_0_c&booth_l3_other_9_2_c)|(booth_l3_other_9_1_c&booth_l3_other_9_2_c);
 wire booth_l4_other_10_1_s;
 wire booth_l4_other_10_1_c;
 CMPR42X1 Q42_FUSE_087 (.A(booth_cut2_other_10[0]), .B(booth_cut2_other_10[1]), .C(booth_cut2_other_10[2]), .D(booth_l3_other_9_3_c), .ICI(booth_l3_other_10_1_s), .ICO(booth_l3_other_10_0_c), .CO(booth_l4_other_10_1_c), .S(booth_l4_other_10_1_s));
 wire booth_l4_other_11_0_s=booth_l3_other_10_0_c^booth_l3_other_10_1_c^booth_l3_other_10_2_c;
 wire booth_l4_other_11_0_c=(booth_l3_other_10_0_c&booth_l3_other_10_1_c)|(booth_l3_other_10_0_c&booth_l3_other_10_2_c)|(booth_l3_other_10_1_c&booth_l3_other_10_2_c);
 wire booth_l4_other_12_0_s;
 wire booth_l4_other_12_0_c;
 CMPR42X1 Q42_FUSE_088 (.A(booth_cut2_other_12[0]), .B(booth_cut2_other_12[1]), .C(booth_cut2_other_12[2]), .D(booth_l3_other_11_0_c), .ICI(booth_l3_other_11_1_c), .ICO(booth_l3_other_12_0_c), .CO(booth_l4_other_12_0_c), .S(booth_l4_other_12_0_s));
 reg [0:0] booth_cut4_other_0;
 always @(posedge i_clk) booth_cut4_other_0<={booth_l3_other_0_0_s};
 reg [0:0] booth_cut4_other_1;
 always @(posedge i_clk) booth_cut4_other_1<={booth_l4_other_1_0_s};
 reg [2:0] booth_cut4_other_2;
 always @(posedge i_clk) booth_cut4_other_2<={booth_l4_other_2_1_s,booth_l4_other_2_0_s,booth_l4_other_1_0_c};
 reg [5:0] booth_cut4_other_3;
 always @(posedge i_clk) booth_cut4_other_3<={booth_cut2_other_3[12],booth_l3_other_3_3_s,booth_l4_other_3_1_s,booth_l4_other_3_0_s,booth_l4_other_2_1_c,booth_l4_other_2_0_c};
 reg [4:0] booth_cut4_other_4;
 always @(posedge i_clk) booth_cut4_other_4<={booth_l4_other_4_2_s,booth_l4_other_4_1_s,booth_l4_other_4_0_s,booth_l4_other_3_1_c,booth_l4_other_3_0_c};
 reg [6:0] booth_cut4_other_5;
 always @(posedge i_clk) booth_cut4_other_5<={booth_l3_other_5_4_s,booth_l4_other_5_2_s,booth_l4_other_5_1_s,booth_l4_other_5_0_s,booth_l4_other_4_2_c,booth_l4_other_4_1_c,booth_l4_other_4_0_c};
 reg [6:0] booth_cut4_other_6;
 always @(posedge i_clk) booth_cut4_other_6<={booth_l3_other_6_4_s,booth_l4_other_6_2_s,booth_l4_other_6_1_s,booth_l4_other_6_0_s,booth_l4_other_5_2_c,booth_l4_other_5_1_c,booth_l4_other_5_0_c};
 reg [6:0] booth_cut4_other_7;
 always @(posedge i_clk) booth_cut4_other_7<={booth_l3_other_7_4_s,booth_l4_other_7_2_s,booth_l4_other_7_1_s,booth_l4_other_7_0_s,booth_l4_other_6_2_c,booth_l4_other_6_1_c,booth_l4_other_6_0_c};
 reg [6:0] booth_cut4_other_8;
 always @(posedge i_clk) booth_cut4_other_8<={booth_l3_other_8_4_s,booth_l4_other_8_2_s,booth_l4_other_8_1_s,booth_l4_other_8_0_s,booth_l4_other_7_2_c,booth_l4_other_7_1_c,booth_l4_other_7_0_c};
 reg [6:0] booth_cut4_other_9;
 always @(posedge i_clk) booth_cut4_other_9<={booth_cut2_other_9[12],booth_l4_other_9_2_s,booth_l4_other_9_1_s,booth_l4_other_9_0_s,booth_l4_other_8_2_c,booth_l4_other_8_1_c,booth_l4_other_8_0_c};
 reg [6:0] booth_cut4_other_10;
 always @(posedge i_clk) booth_cut4_other_10<={booth_cut2_other_10[9],booth_l3_other_10_2_s,booth_l4_other_10_1_s,booth_l4_other_10_0_s,booth_l4_other_9_2_c,booth_l4_other_9_1_c,booth_l4_other_9_0_c};
 reg [4:0] booth_cut4_other_11;
 always @(posedge i_clk) booth_cut4_other_11<={booth_l3_other_11_1_s,booth_l3_other_11_0_s,booth_l4_other_11_0_s,booth_l4_other_10_1_c,booth_l4_other_10_0_c};
 reg [1:0] booth_cut4_other_12;
 always @(posedge i_clk) booth_cut4_other_12<={booth_l4_other_12_0_s,booth_l4_other_11_0_c};
 reg [2:0] booth_cut4_other_13;
 always @(posedge i_clk) booth_cut4_other_13<={booth_cut2_other_13[0],booth_l3_other_12_0_c,booth_l4_other_12_0_c};
 reg [0:0] booth_cut4_other_14;
 always @(posedge i_clk) booth_cut4_other_14<={booth_cut2_other_14[0]};
 reg [0:0] booth_cut4_other_15;
 always @(posedge i_clk) booth_cut4_other_15<={booth_cut2_other_15[0]};
 reg [0:0] booth_cut4_other_16;
 always @(posedge i_clk) booth_cut4_other_16<={booth_cut2_other_16[0]};
 reg [0:0] booth_cut4_other_17;
 always @(posedge i_clk) booth_cut4_other_17<={booth_cut2_other_17[0]};
 reg [0:0] booth_cut4_other_18;
 always @(posedge i_clk) booth_cut4_other_18<={booth_cut2_other_18[0]};
 reg [0:0] booth_cut4_other_19;
 always @(posedge i_clk) booth_cut4_other_19<={booth_cut2_other_19[0]};
 wire booth_align_0_0=i_packed ? 1'b0 : booth_cut4_odd_0[0];
 wire booth_align_1_0=i_packed ? 1'b0 : booth_cut4_odd_1[0];
 wire booth_align_2_0=i_packed ? 1'b0 : booth_cut4_odd_2[0];
 wire booth_align_2_1=i_packed ? 1'b0 : booth_cut4_odd_2[1];
 wire booth_align_3_0=i_packed ? 1'b0 : booth_cut4_odd_3[0];
 wire booth_align_3_1=i_packed ? 1'b0 : booth_cut4_odd_3[1];
 wire booth_align_3_2=i_packed ? 1'b0 : booth_cut4_odd_3[2];
 wire booth_align_4_0=i_packed ? booth_cut4_odd_0[0] : booth_cut4_odd_4[0];
 wire booth_align_4_1=i_packed ? 1'b0 : booth_cut4_odd_4[1];
 wire booth_align_4_2=i_packed ? 1'b0 : booth_cut4_odd_4[2];
 wire booth_align_5_0=i_packed ? booth_cut4_odd_1[0] : booth_cut4_odd_5[0];
 wire booth_align_5_1=i_packed ? 1'b0 : booth_cut4_odd_5[1];
 wire booth_align_5_2=i_packed ? 1'b0 : booth_cut4_odd_5[2];
 wire booth_align_5_3=i_packed ? 1'b0 : booth_cut4_odd_5[3];
 wire booth_align_6_0=i_packed ? booth_cut4_odd_2[0] : booth_cut4_odd_6[0];
 wire booth_align_6_1=i_packed ? booth_cut4_odd_2[1] : booth_cut4_odd_6[1];
 wire booth_align_6_2=i_packed ? 1'b0 : booth_cut4_odd_6[2];
 wire booth_align_6_3=i_packed ? 1'b0 : booth_cut4_odd_6[3];
 wire booth_align_7_0=i_packed ? booth_cut4_odd_3[0] : booth_cut4_odd_7[0];
 wire booth_align_7_1=i_packed ? booth_cut4_odd_3[1] : booth_cut4_odd_7[1];
 wire booth_align_7_2=i_packed ? booth_cut4_odd_3[2] : booth_cut4_odd_7[2];
 wire booth_align_7_3=i_packed ? 1'b0 : booth_cut4_odd_7[3];
 wire booth_align_8_0=i_packed ? booth_cut4_odd_4[0] : booth_cut4_odd_8[0];
 wire booth_align_8_1=i_packed ? booth_cut4_odd_4[1] : booth_cut4_odd_8[1];
 wire booth_align_8_2=i_packed ? booth_cut4_odd_4[2] : booth_cut4_odd_8[2];
 wire booth_align_8_3=i_packed ? 1'b0 : booth_cut4_odd_8[3];
 wire booth_align_9_0=i_packed ? booth_cut4_odd_5[0] : booth_cut4_odd_9[0];
 wire booth_align_9_1=i_packed ? booth_cut4_odd_5[1] : booth_cut4_odd_9[1];
 wire booth_align_9_2=i_packed ? booth_cut4_odd_5[2] : booth_cut4_odd_9[2];
 wire booth_align_9_3=i_packed ? booth_cut4_odd_5[3] : booth_cut4_odd_9[3];
 wire booth_align_10_0=i_packed ? booth_cut4_odd_6[0] : booth_cut4_odd_10[0];
 wire booth_align_10_1=i_packed ? booth_cut4_odd_6[1] : booth_cut4_odd_10[1];
 wire booth_align_10_2=i_packed ? booth_cut4_odd_6[2] : booth_cut4_odd_10[2];
 wire booth_align_10_3=i_packed ? booth_cut4_odd_6[3] : booth_cut4_odd_10[3];
 wire booth_align_11_0=i_packed ? booth_cut4_odd_7[0] : booth_cut4_odd_11[0];
 wire booth_align_11_1=i_packed ? booth_cut4_odd_7[1] : booth_cut4_odd_11[1];
 wire booth_align_11_2=i_packed ? booth_cut4_odd_7[2] : booth_cut4_odd_11[2];
 wire booth_align_11_3=i_packed ? booth_cut4_odd_7[3] : booth_cut4_odd_11[3];
 wire booth_align_12_0=i_packed ? booth_cut4_odd_8[0] : booth_cut4_odd_12[0];
 wire booth_align_12_1=i_packed ? booth_cut4_odd_8[1] : booth_cut4_odd_12[1];
 wire booth_align_12_2=i_packed ? booth_cut4_odd_8[2] : 1'b0;
 wire booth_align_12_3=i_packed ? booth_cut4_odd_8[3] : 1'b0;
 wire booth_align_13_0=i_packed ? booth_cut4_odd_9[0] : 1'b0;
 wire booth_align_13_1=i_packed ? booth_cut4_odd_9[1] : 1'b0;
 wire booth_align_13_2=i_packed ? booth_cut4_odd_9[2] : 1'b0;
 wire booth_align_13_3=i_packed ? booth_cut4_odd_9[3] : 1'b0;
 wire booth_align_14_0=i_packed ? booth_cut4_odd_10[0] : 1'b0;
 wire booth_align_14_1=i_packed ? booth_cut4_odd_10[1] : 1'b0;
 wire booth_align_14_2=i_packed ? booth_cut4_odd_10[2] : 1'b0;
 wire booth_align_14_3=i_packed ? booth_cut4_odd_10[3] : 1'b0;
 wire booth_align_15_0=i_packed ? booth_cut4_odd_11[0] : 1'b0;
 wire booth_align_15_1=i_packed ? booth_cut4_odd_11[1] : 1'b0;
 wire booth_align_15_2=i_packed ? booth_cut4_odd_11[2] : 1'b0;
 wire booth_align_15_3=i_packed ? booth_cut4_odd_11[3] : 1'b0;
 wire booth_align_16_0=i_packed ? booth_cut4_odd_12[0] : 1'b0;
 wire booth_align_16_1=i_packed ? booth_cut4_odd_12[1] : 1'b0;

 wire booth_l5_merged_2_0_c;

 wire booth_l5_merged_3_0_c;
 wire booth_l5_merged_3_1_s=booth_cut4_other_3[3]^booth_cut4_other_3[4]^booth_cut4_other_3[5];
 wire booth_l5_merged_3_1_c=(booth_cut4_other_3[3]&booth_cut4_other_3[4])|(booth_cut4_other_3[3]&booth_cut4_other_3[5])|(booth_cut4_other_3[4]&booth_cut4_other_3[5]);
 wire booth_l5_merged_3_2_s=booth_align_3_0^booth_align_3_1^booth_align_3_2;
 wire booth_l5_merged_3_2_c=(booth_align_3_0&booth_align_3_1)|(booth_align_3_0&booth_align_3_2)|(booth_align_3_1&booth_align_3_2);

 wire booth_l5_merged_4_0_c;
 wire booth_l5_merged_4_1_s=booth_cut4_other_4[3]^booth_cut4_other_4[4]^booth_align_4_0;
 wire booth_l5_merged_4_1_c=(booth_cut4_other_4[3]&booth_cut4_other_4[4])|(booth_cut4_other_4[3]&booth_align_4_0)|(booth_cut4_other_4[4]&booth_align_4_0);

 wire booth_l5_merged_5_0_c;

 wire booth_l5_merged_5_1_c;
 wire booth_l5_merged_5_2_s=booth_cut4_other_5[6]^booth_align_5_0^booth_align_5_1;
 wire booth_l5_merged_5_2_c=(booth_cut4_other_5[6]&booth_align_5_0)|(booth_cut4_other_5[6]&booth_align_5_1)|(booth_align_5_0&booth_align_5_1);

 wire booth_l5_merged_6_0_c;
 wire booth_l5_merged_6_1_s=booth_cut4_other_6[3]^booth_cut4_other_6[4]^booth_cut4_other_6[5];
 wire booth_l5_merged_6_1_c=(booth_cut4_other_6[3]&booth_cut4_other_6[4])|(booth_cut4_other_6[3]&booth_cut4_other_6[5])|(booth_cut4_other_6[4]&booth_cut4_other_6[5]);
 wire booth_l5_merged_6_2_s=booth_cut4_other_6[6]^booth_align_6_0^booth_align_6_1;
 wire booth_l5_merged_6_2_c=(booth_cut4_other_6[6]&booth_align_6_0)|(booth_cut4_other_6[6]&booth_align_6_1)|(booth_align_6_0&booth_align_6_1);

 wire booth_l5_merged_7_0_c;
 wire booth_l5_merged_7_1_s=booth_cut4_other_7[3]^booth_cut4_other_7[4]^booth_cut4_other_7[5];
 wire booth_l5_merged_7_1_c=(booth_cut4_other_7[3]&booth_cut4_other_7[4])|(booth_cut4_other_7[3]&booth_cut4_other_7[5])|(booth_cut4_other_7[4]&booth_cut4_other_7[5]);
 wire booth_l5_merged_7_2_s=booth_cut4_other_7[6]^booth_align_7_0^booth_align_7_1;
 wire booth_l5_merged_7_2_c=(booth_cut4_other_7[6]&booth_align_7_0)|(booth_cut4_other_7[6]&booth_align_7_1)|(booth_align_7_0&booth_align_7_1);

 wire booth_l5_merged_8_0_c;
 wire booth_l5_merged_8_1_s=booth_cut4_other_8[3]^booth_cut4_other_8[4]^booth_cut4_other_8[5];
 wire booth_l5_merged_8_1_c=(booth_cut4_other_8[3]&booth_cut4_other_8[4])|(booth_cut4_other_8[3]&booth_cut4_other_8[5])|(booth_cut4_other_8[4]&booth_cut4_other_8[5]);
 wire booth_l5_merged_8_2_s=booth_cut4_other_8[6]^booth_align_8_0^booth_align_8_1;
 wire booth_l5_merged_8_2_c=(booth_cut4_other_8[6]&booth_align_8_0)|(booth_cut4_other_8[6]&booth_align_8_1)|(booth_align_8_0&booth_align_8_1);

 wire booth_l5_merged_9_0_c;
 wire booth_l5_merged_9_1_s=booth_cut4_other_9[3]^booth_cut4_other_9[4]^booth_cut4_other_9[5];
 wire booth_l5_merged_9_1_c=(booth_cut4_other_9[3]&booth_cut4_other_9[4])|(booth_cut4_other_9[3]&booth_cut4_other_9[5])|(booth_cut4_other_9[4]&booth_cut4_other_9[5]);
 wire booth_l5_merged_9_2_s=booth_cut4_other_9[6]^booth_align_9_0^booth_align_9_1;
 wire booth_l5_merged_9_2_c=(booth_cut4_other_9[6]&booth_align_9_0)|(booth_cut4_other_9[6]&booth_align_9_1)|(booth_align_9_0&booth_align_9_1);

 wire booth_l5_merged_10_0_c;
 wire booth_l5_merged_10_1_s=booth_cut4_other_10[3]^booth_cut4_other_10[4]^booth_cut4_other_10[5];
 wire booth_l5_merged_10_1_c=(booth_cut4_other_10[3]&booth_cut4_other_10[4])|(booth_cut4_other_10[3]&booth_cut4_other_10[5])|(booth_cut4_other_10[4]&booth_cut4_other_10[5]);
 wire booth_l5_merged_10_2_s=booth_cut4_other_10[6]^booth_align_10_0^booth_align_10_1;
 wire booth_l5_merged_10_2_c=(booth_cut4_other_10[6]&booth_align_10_0)|(booth_cut4_other_10[6]&booth_align_10_1)|(booth_align_10_0&booth_align_10_1);

 wire booth_l5_merged_11_0_c;
 wire booth_l5_merged_11_1_s=booth_cut4_other_11[3]^booth_cut4_other_11[4]^booth_align_11_0;
 wire booth_l5_merged_11_1_c=(booth_cut4_other_11[3]&booth_cut4_other_11[4])|(booth_cut4_other_11[3]&booth_align_11_0)|(booth_cut4_other_11[4]&booth_align_11_0);
 wire booth_l5_merged_11_2_s=booth_align_11_1^booth_align_11_2^booth_align_11_3;
 wire booth_l5_merged_11_2_c=(booth_align_11_1&booth_align_11_2)|(booth_align_11_1&booth_align_11_3)|(booth_align_11_2&booth_align_11_3);
 wire booth_l5_merged_12_0_s=booth_cut4_other_12[0]^booth_cut4_other_12[1]^booth_align_12_0;
 wire booth_l5_merged_12_0_c=(booth_cut4_other_12[0]&booth_cut4_other_12[1])|(booth_cut4_other_12[0]&booth_align_12_0)|(booth_cut4_other_12[1]&booth_align_12_0);
 wire booth_l5_merged_12_1_s=booth_align_12_1^booth_align_12_2^booth_align_12_3;
 wire booth_l5_merged_12_1_c=(booth_align_12_1&booth_align_12_2)|(booth_align_12_1&booth_align_12_3)|(booth_align_12_2&booth_align_12_3);

 wire booth_l5_merged_13_0_c;
 wire booth_l5_merged_13_1_s=booth_align_13_0^booth_align_13_1^booth_align_13_2;
 wire booth_l5_merged_13_1_c=(booth_align_13_0&booth_align_13_1)|(booth_align_13_0&booth_align_13_2)|(booth_align_13_1&booth_align_13_2);

 wire booth_l5_merged_14_0_c;

 wire booth_l5_merged_15_0_c;
 wire booth_l5_merged_16_0_s=booth_cut4_other_16[0]^booth_align_16_0^booth_align_16_1;
 wire booth_l5_merged_16_0_c=(booth_cut4_other_16[0]&booth_align_16_0)|(booth_cut4_other_16[0]&booth_align_16_1)|(booth_align_16_0&booth_align_16_1);
 wire booth_l6_merged_2_0_s;
 wire booth_l6_merged_2_0_c;
 CMPR42X1 Q42_FUSE_089 (.A(booth_cut4_other_2[0]), .B(booth_cut4_other_2[1]), .C(booth_cut4_other_2[2]), .D(booth_align_2_0), .ICI(booth_align_2_1), .ICO(booth_l5_merged_2_0_c), .CO(booth_l6_merged_2_0_c), .S(booth_l6_merged_2_0_s));
 wire booth_l6_merged_3_0_s;
 wire booth_l6_merged_3_0_c;
 CMPR42X1 Q42_FUSE_090 (.A(booth_cut4_other_3[0]), .B(booth_cut4_other_3[1]), .C(booth_cut4_other_3[2]), .D(booth_l5_merged_2_0_c), .ICI(booth_l5_merged_3_1_s), .ICO(booth_l5_merged_3_0_c), .CO(booth_l6_merged_3_0_c), .S(booth_l6_merged_3_0_s));
 wire booth_l6_merged_4_0_s=booth_l5_merged_3_0_c^booth_l5_merged_3_1_c^booth_l5_merged_3_2_c;
 wire booth_l6_merged_4_0_c=(booth_l5_merged_3_0_c&booth_l5_merged_3_1_c)|(booth_l5_merged_3_0_c&booth_l5_merged_3_2_c)|(booth_l5_merged_3_1_c&booth_l5_merged_3_2_c);
 wire booth_l6_merged_4_1_s;
 wire booth_l6_merged_4_1_c;
 CMPR42X1 Q42_FUSE_091 (.A(booth_cut4_other_4[0]), .B(booth_cut4_other_4[1]), .C(booth_cut4_other_4[2]), .D(booth_l5_merged_4_1_s), .ICI(booth_align_4_1), .ICO(booth_l5_merged_4_0_c), .CO(booth_l6_merged_4_1_c), .S(booth_l6_merged_4_1_s));
 wire booth_l6_merged_5_0_s;
 wire booth_l6_merged_5_0_c;
 CMPR42X1 Q42_FUSE_092 (.A(booth_cut4_other_5[0]), .B(booth_cut4_other_5[1]), .C(booth_cut4_other_5[2]), .D(booth_l5_merged_4_0_c), .ICI(booth_l5_merged_4_1_c), .ICO(booth_l5_merged_5_0_c), .CO(booth_l6_merged_5_0_c), .S(booth_l6_merged_5_0_s));
 wire booth_l6_merged_5_1_s;
 wire booth_l6_merged_5_1_c;
 CMPR42X1 Q42_FUSE_093 (.A(booth_cut4_other_5[3]), .B(booth_cut4_other_5[4]), .C(booth_cut4_other_5[5]), .D(booth_l5_merged_5_2_s), .ICI(booth_align_5_2), .ICO(booth_l5_merged_5_1_c), .CO(booth_l6_merged_5_1_c), .S(booth_l6_merged_5_1_s));
 wire booth_l6_merged_6_0_s=booth_l5_merged_5_0_c^booth_l5_merged_5_1_c^booth_l5_merged_5_2_c;
 wire booth_l6_merged_6_0_c=(booth_l5_merged_5_0_c&booth_l5_merged_5_1_c)|(booth_l5_merged_5_0_c&booth_l5_merged_5_2_c)|(booth_l5_merged_5_1_c&booth_l5_merged_5_2_c);
 wire booth_l6_merged_6_1_s;
 wire booth_l6_merged_6_1_c;
 CMPR42X1 Q42_FUSE_094 (.A(booth_cut4_other_6[0]), .B(booth_cut4_other_6[1]), .C(booth_cut4_other_6[2]), .D(booth_l5_merged_6_1_s), .ICI(booth_l5_merged_6_2_s), .ICO(booth_l5_merged_6_0_c), .CO(booth_l6_merged_6_1_c), .S(booth_l6_merged_6_1_s));
 wire booth_l6_merged_7_0_s=booth_l5_merged_6_0_c^booth_l5_merged_6_1_c^booth_l5_merged_6_2_c;
 wire booth_l6_merged_7_0_c=(booth_l5_merged_6_0_c&booth_l5_merged_6_1_c)|(booth_l5_merged_6_0_c&booth_l5_merged_6_2_c)|(booth_l5_merged_6_1_c&booth_l5_merged_6_2_c);
 wire booth_l6_merged_7_1_s;
 wire booth_l6_merged_7_1_c;
 CMPR42X1 Q42_FUSE_095 (.A(booth_cut4_other_7[0]), .B(booth_cut4_other_7[1]), .C(booth_cut4_other_7[2]), .D(booth_l5_merged_7_1_s), .ICI(booth_l5_merged_7_2_s), .ICO(booth_l5_merged_7_0_c), .CO(booth_l6_merged_7_1_c), .S(booth_l6_merged_7_1_s));
 wire booth_l6_merged_8_0_s=booth_l5_merged_7_0_c^booth_l5_merged_7_1_c^booth_l5_merged_7_2_c;
 wire booth_l6_merged_8_0_c=(booth_l5_merged_7_0_c&booth_l5_merged_7_1_c)|(booth_l5_merged_7_0_c&booth_l5_merged_7_2_c)|(booth_l5_merged_7_1_c&booth_l5_merged_7_2_c);
 wire booth_l6_merged_8_1_s;
 wire booth_l6_merged_8_1_c;
 CMPR42X1 Q42_FUSE_096 (.A(booth_cut4_other_8[0]), .B(booth_cut4_other_8[1]), .C(booth_cut4_other_8[2]), .D(booth_l5_merged_8_1_s), .ICI(booth_l5_merged_8_2_s), .ICO(booth_l5_merged_8_0_c), .CO(booth_l6_merged_8_1_c), .S(booth_l6_merged_8_1_s));
 wire booth_l6_merged_9_0_s=booth_l5_merged_8_0_c^booth_l5_merged_8_1_c^booth_l5_merged_8_2_c;
 wire booth_l6_merged_9_0_c=(booth_l5_merged_8_0_c&booth_l5_merged_8_1_c)|(booth_l5_merged_8_0_c&booth_l5_merged_8_2_c)|(booth_l5_merged_8_1_c&booth_l5_merged_8_2_c);
 wire booth_l6_merged_9_1_s;
 wire booth_l6_merged_9_1_c;
 CMPR42X1 Q42_FUSE_097 (.A(booth_cut4_other_9[0]), .B(booth_cut4_other_9[1]), .C(booth_cut4_other_9[2]), .D(booth_l5_merged_9_1_s), .ICI(booth_l5_merged_9_2_s), .ICO(booth_l5_merged_9_0_c), .CO(booth_l6_merged_9_1_c), .S(booth_l6_merged_9_1_s));
 wire booth_l6_merged_10_0_s=booth_l5_merged_9_0_c^booth_l5_merged_9_1_c^booth_l5_merged_9_2_c;
 wire booth_l6_merged_10_0_c=(booth_l5_merged_9_0_c&booth_l5_merged_9_1_c)|(booth_l5_merged_9_0_c&booth_l5_merged_9_2_c)|(booth_l5_merged_9_1_c&booth_l5_merged_9_2_c);
 wire booth_l6_merged_10_1_s;
 wire booth_l6_merged_10_1_c;
 CMPR42X1 Q42_FUSE_098 (.A(booth_cut4_other_10[0]), .B(booth_cut4_other_10[1]), .C(booth_cut4_other_10[2]), .D(booth_l5_merged_10_1_s), .ICI(booth_l5_merged_10_2_s), .ICO(booth_l5_merged_10_0_c), .CO(booth_l6_merged_10_1_c), .S(booth_l6_merged_10_1_s));
 wire booth_l6_merged_11_0_s=booth_l5_merged_10_0_c^booth_l5_merged_10_1_c^booth_l5_merged_10_2_c;
 wire booth_l6_merged_11_0_c=(booth_l5_merged_10_0_c&booth_l5_merged_10_1_c)|(booth_l5_merged_10_0_c&booth_l5_merged_10_2_c)|(booth_l5_merged_10_1_c&booth_l5_merged_10_2_c);
 wire booth_l6_merged_11_1_s;
 wire booth_l6_merged_11_1_c;
 CMPR42X1 Q42_FUSE_099 (.A(booth_cut4_other_11[0]), .B(booth_cut4_other_11[1]), .C(booth_cut4_other_11[2]), .D(booth_l5_merged_11_1_s), .ICI(booth_l5_merged_11_2_s), .ICO(booth_l5_merged_11_0_c), .CO(booth_l6_merged_11_1_c), .S(booth_l6_merged_11_1_s));
 wire booth_l6_merged_12_0_s=booth_l5_merged_11_0_c^booth_l5_merged_11_1_c^booth_l5_merged_11_2_c;
 wire booth_l6_merged_12_0_c=(booth_l5_merged_11_0_c&booth_l5_merged_11_1_c)|(booth_l5_merged_11_0_c&booth_l5_merged_11_2_c)|(booth_l5_merged_11_1_c&booth_l5_merged_11_2_c);
 wire booth_l6_merged_13_0_s;
 wire booth_l6_merged_13_0_c;
 CMPR42X1 Q42_FUSE_100 (.A(booth_cut4_other_13[0]), .B(booth_cut4_other_13[1]), .C(booth_cut4_other_13[2]), .D(booth_l5_merged_12_0_c), .ICI(booth_l5_merged_12_1_c), .ICO(booth_l5_merged_13_0_c), .CO(booth_l6_merged_13_0_c), .S(booth_l6_merged_13_0_s));
 wire booth_l6_merged_14_0_s;
 wire booth_l6_merged_14_0_c;
 CMPR42X1 Q42_FUSE_101 (.A(booth_cut4_other_14[0]), .B(booth_align_14_0), .C(booth_align_14_1), .D(booth_l5_merged_13_0_c), .ICI(booth_l5_merged_13_1_c), .ICO(booth_l5_merged_14_0_c), .CO(booth_l6_merged_14_0_c), .S(booth_l6_merged_14_0_s));
 wire booth_l6_merged_15_0_s;
 wire booth_l6_merged_15_0_c;
 CMPR42X1 Q42_FUSE_102 (.A(booth_cut4_other_15[0]), .B(booth_align_15_0), .C(booth_align_15_1), .D(booth_l5_merged_14_0_c), .ICI(booth_align_15_2), .ICO(booth_l5_merged_15_0_c), .CO(booth_l6_merged_15_0_c), .S(booth_l6_merged_15_0_s));
 reg [1:0] booth_cut6_merged_0;
 always @(posedge i_clk) booth_cut6_merged_0<={booth_align_0_0,booth_cut4_other_0[0]};
 reg [1:0] booth_cut6_merged_1;
 always @(posedge i_clk) booth_cut6_merged_1<={booth_align_1_0,booth_cut4_other_1[0]};
 reg [0:0] booth_cut6_merged_2;
 always @(posedge i_clk) booth_cut6_merged_2<={booth_l6_merged_2_0_s};
 reg [2:0] booth_cut6_merged_3;
 always @(posedge i_clk) booth_cut6_merged_3<={booth_l5_merged_3_2_s,booth_l6_merged_3_0_s,booth_l6_merged_2_0_c};
 reg [3:0] booth_cut6_merged_4;
 always @(posedge i_clk) booth_cut6_merged_4<={booth_align_4_2,booth_l6_merged_4_1_s,booth_l6_merged_4_0_s,booth_l6_merged_3_0_c};
 reg [4:0] booth_cut6_merged_5;
 always @(posedge i_clk) booth_cut6_merged_5<={booth_align_5_3,booth_l6_merged_5_1_s,booth_l6_merged_5_0_s,booth_l6_merged_4_1_c,booth_l6_merged_4_0_c};
 reg [5:0] booth_cut6_merged_6;
 always @(posedge i_clk) booth_cut6_merged_6<={booth_align_6_3,booth_align_6_2,booth_l6_merged_6_1_s,booth_l6_merged_6_0_s,booth_l6_merged_5_1_c,booth_l6_merged_5_0_c};
 reg [5:0] booth_cut6_merged_7;
 always @(posedge i_clk) booth_cut6_merged_7<={booth_align_7_3,booth_align_7_2,booth_l6_merged_7_1_s,booth_l6_merged_7_0_s,booth_l6_merged_6_1_c,booth_l6_merged_6_0_c};
 reg [5:0] booth_cut6_merged_8;
 always @(posedge i_clk) booth_cut6_merged_8<={booth_align_8_3,booth_align_8_2,booth_l6_merged_8_1_s,booth_l6_merged_8_0_s,booth_l6_merged_7_1_c,booth_l6_merged_7_0_c};
 reg [5:0] booth_cut6_merged_9;
 always @(posedge i_clk) booth_cut6_merged_9<={booth_align_9_3,booth_align_9_2,booth_l6_merged_9_1_s,booth_l6_merged_9_0_s,booth_l6_merged_8_1_c,booth_l6_merged_8_0_c};
 reg [5:0] booth_cut6_merged_10;
 always @(posedge i_clk) booth_cut6_merged_10<={booth_align_10_3,booth_align_10_2,booth_l6_merged_10_1_s,booth_l6_merged_10_0_s,booth_l6_merged_9_1_c,booth_l6_merged_9_0_c};
 reg [3:0] booth_cut6_merged_11;
 always @(posedge i_clk) booth_cut6_merged_11<={booth_l6_merged_11_1_s,booth_l6_merged_11_0_s,booth_l6_merged_10_1_c,booth_l6_merged_10_0_c};
 reg [4:0] booth_cut6_merged_12;
 always @(posedge i_clk) booth_cut6_merged_12<={booth_l5_merged_12_1_s,booth_l5_merged_12_0_s,booth_l6_merged_12_0_s,booth_l6_merged_11_1_c,booth_l6_merged_11_0_c};
 reg [3:0] booth_cut6_merged_13;
 always @(posedge i_clk) booth_cut6_merged_13<={booth_align_13_3,booth_l5_merged_13_1_s,booth_l6_merged_13_0_s,booth_l6_merged_12_0_c};
 reg [3:0] booth_cut6_merged_14;
 always @(posedge i_clk) booth_cut6_merged_14<={booth_align_14_3,booth_align_14_2,booth_l6_merged_14_0_s,booth_l6_merged_13_0_c};
 reg [2:0] booth_cut6_merged_15;
 always @(posedge i_clk) booth_cut6_merged_15<={booth_align_15_3,booth_l6_merged_15_0_s,booth_l6_merged_14_0_c};
 reg [2:0] booth_cut6_merged_16;
 always @(posedge i_clk) booth_cut6_merged_16<={booth_l5_merged_16_0_s,booth_l5_merged_15_0_c,booth_l6_merged_15_0_c};
 reg [1:0] booth_cut6_merged_17;
 always @(posedge i_clk) booth_cut6_merged_17<={booth_cut4_other_17[0],booth_l5_merged_16_0_c};
 reg [0:0] booth_cut6_merged_18;
 always @(posedge i_clk) booth_cut6_merged_18<={booth_cut4_other_18[0]};
 reg [0:0] booth_cut6_merged_19;
 always @(posedge i_clk) booth_cut6_merged_19<={booth_cut4_other_19[0]};
 wire booth_l7_merged_3_0_s=booth_cut6_merged_3[0]^booth_cut6_merged_3[1]^booth_cut6_merged_3[2];
 wire booth_l7_merged_3_0_c=(booth_cut6_merged_3[0]&booth_cut6_merged_3[1])|(booth_cut6_merged_3[0]&booth_cut6_merged_3[2])|(booth_cut6_merged_3[1]&booth_cut6_merged_3[2]);

 wire booth_l7_merged_4_0_c;

 wire booth_l7_merged_5_0_c;

 wire booth_l7_merged_6_0_c;
 wire booth_l7_merged_6_1_s=booth_cut6_merged_6[3]^booth_cut6_merged_6[4]^booth_cut6_merged_6[5];
 wire booth_l7_merged_6_1_c=(booth_cut6_merged_6[3]&booth_cut6_merged_6[4])|(booth_cut6_merged_6[3]&booth_cut6_merged_6[5])|(booth_cut6_merged_6[4]&booth_cut6_merged_6[5]);

 wire booth_l7_merged_7_0_c;
 wire booth_l7_merged_7_1_s=booth_cut6_merged_7[3]^booth_cut6_merged_7[4]^booth_cut6_merged_7[5];
 wire booth_l7_merged_7_1_c=(booth_cut6_merged_7[3]&booth_cut6_merged_7[4])|(booth_cut6_merged_7[3]&booth_cut6_merged_7[5])|(booth_cut6_merged_7[4]&booth_cut6_merged_7[5]);

 wire booth_l7_merged_8_0_c;
 wire booth_l7_merged_8_1_s=booth_cut6_merged_8[3]^booth_cut6_merged_8[4]^booth_cut6_merged_8[5];
 wire booth_l7_merged_8_1_c=(booth_cut6_merged_8[3]&booth_cut6_merged_8[4])|(booth_cut6_merged_8[3]&booth_cut6_merged_8[5])|(booth_cut6_merged_8[4]&booth_cut6_merged_8[5]);

 wire booth_l7_merged_9_0_c;
 wire booth_l7_merged_9_1_s=booth_cut6_merged_9[3]^booth_cut6_merged_9[4]^booth_cut6_merged_9[5];
 wire booth_l7_merged_9_1_c=(booth_cut6_merged_9[3]&booth_cut6_merged_9[4])|(booth_cut6_merged_9[3]&booth_cut6_merged_9[5])|(booth_cut6_merged_9[4]&booth_cut6_merged_9[5]);

 wire booth_l7_merged_10_0_c;
 wire booth_l7_merged_10_1_s=booth_cut6_merged_10[3]^booth_cut6_merged_10[4]^booth_cut6_merged_10[5];
 wire booth_l7_merged_10_1_c=(booth_cut6_merged_10[3]&booth_cut6_merged_10[4])|(booth_cut6_merged_10[3]&booth_cut6_merged_10[5])|(booth_cut6_merged_10[4]&booth_cut6_merged_10[5]);

 wire booth_l7_merged_11_0_c;

 wire booth_l7_merged_12_0_c;

 wire booth_l7_merged_13_0_c;

 wire booth_l7_merged_14_0_c;
 wire booth_l7_merged_15_0_s=booth_cut6_merged_15[0]^booth_cut6_merged_15[1]^booth_cut6_merged_15[2];
 wire booth_l7_merged_15_0_c=(booth_cut6_merged_15[0]&booth_cut6_merged_15[1])|(booth_cut6_merged_15[0]&booth_cut6_merged_15[2])|(booth_cut6_merged_15[1]&booth_cut6_merged_15[2]);
 wire booth_l7_merged_16_0_s=booth_cut6_merged_16[0]^booth_cut6_merged_16[1]^booth_cut6_merged_16[2];
 wire booth_l7_merged_16_0_c=(booth_cut6_merged_16[0]&booth_cut6_merged_16[1])|(booth_cut6_merged_16[0]&booth_cut6_merged_16[2])|(booth_cut6_merged_16[1]&booth_cut6_merged_16[2]);
 wire booth_l8_merged_4_0_s;
 wire booth_l8_merged_4_0_c;
 CMPR42X1 Q42_FUSE_103 (.A(booth_cut6_merged_4[0]), .B(booth_cut6_merged_4[1]), .C(booth_cut6_merged_4[2]), .D(booth_l7_merged_3_0_c), .ICI(booth_cut6_merged_4[3]), .ICO(booth_l7_merged_4_0_c), .CO(booth_l8_merged_4_0_c), .S(booth_l8_merged_4_0_s));
 wire booth_l8_merged_5_0_s;
 wire booth_l8_merged_5_0_c;
 CMPR42X1 Q42_FUSE_104 (.A(booth_cut6_merged_5[0]), .B(booth_cut6_merged_5[1]), .C(booth_cut6_merged_5[2]), .D(booth_l7_merged_4_0_c), .ICI(booth_cut6_merged_5[3]), .ICO(booth_l7_merged_5_0_c), .CO(booth_l8_merged_5_0_c), .S(booth_l8_merged_5_0_s));
 wire booth_l8_merged_6_0_s;
 wire booth_l8_merged_6_0_c;
 CMPR42X1 Q42_FUSE_105 (.A(booth_cut6_merged_6[0]), .B(booth_cut6_merged_6[1]), .C(booth_cut6_merged_6[2]), .D(booth_l7_merged_5_0_c), .ICI(booth_l7_merged_6_1_s), .ICO(booth_l7_merged_6_0_c), .CO(booth_l8_merged_6_0_c), .S(booth_l8_merged_6_0_s));
 wire booth_l8_merged_7_0_s;
 wire booth_l8_merged_7_0_c;
 CMPR42X1 Q42_FUSE_106 (.A(booth_cut6_merged_7[0]), .B(booth_cut6_merged_7[1]), .C(booth_cut6_merged_7[2]), .D(booth_l7_merged_6_0_c), .ICI(booth_l7_merged_6_1_c), .ICO(booth_l7_merged_7_0_c), .CO(booth_l8_merged_7_0_c), .S(booth_l8_merged_7_0_s));
 wire booth_l8_merged_8_0_s;
 wire booth_l8_merged_8_0_c;
 CMPR42X1 Q42_FUSE_107 (.A(booth_cut6_merged_8[0]), .B(booth_cut6_merged_8[1]), .C(booth_cut6_merged_8[2]), .D(booth_l7_merged_7_0_c), .ICI(booth_l7_merged_7_1_c), .ICO(booth_l7_merged_8_0_c), .CO(booth_l8_merged_8_0_c), .S(booth_l8_merged_8_0_s));
 wire booth_l8_merged_9_0_s;
 wire booth_l8_merged_9_0_c;
 CMPR42X1 Q42_FUSE_108 (.A(booth_cut6_merged_9[0]), .B(booth_cut6_merged_9[1]), .C(booth_cut6_merged_9[2]), .D(booth_l7_merged_8_0_c), .ICI(booth_l7_merged_8_1_c), .ICO(booth_l7_merged_9_0_c), .CO(booth_l8_merged_9_0_c), .S(booth_l8_merged_9_0_s));
 wire booth_l8_merged_10_0_s;
 wire booth_l8_merged_10_0_c;
 CMPR42X1 Q42_FUSE_109 (.A(booth_cut6_merged_10[0]), .B(booth_cut6_merged_10[1]), .C(booth_cut6_merged_10[2]), .D(booth_l7_merged_9_0_c), .ICI(booth_l7_merged_9_1_c), .ICO(booth_l7_merged_10_0_c), .CO(booth_l8_merged_10_0_c), .S(booth_l8_merged_10_0_s));
 wire booth_l8_merged_11_0_s;
 wire booth_l8_merged_11_0_c;
 CMPR42X1 Q42_FUSE_110 (.A(booth_cut6_merged_11[0]), .B(booth_cut6_merged_11[1]), .C(booth_cut6_merged_11[2]), .D(booth_l7_merged_10_0_c), .ICI(booth_l7_merged_10_1_c), .ICO(booth_l7_merged_11_0_c), .CO(booth_l8_merged_11_0_c), .S(booth_l8_merged_11_0_s));
 wire booth_l8_merged_12_0_s;
 wire booth_l8_merged_12_0_c;
 CMPR42X1 Q42_FUSE_111 (.A(booth_cut6_merged_12[0]), .B(booth_cut6_merged_12[1]), .C(booth_cut6_merged_12[2]), .D(booth_l7_merged_11_0_c), .ICI(booth_cut6_merged_12[3]), .ICO(booth_l7_merged_12_0_c), .CO(booth_l8_merged_12_0_c), .S(booth_l8_merged_12_0_s));
 wire booth_l8_merged_13_0_s;
 wire booth_l8_merged_13_0_c;
 CMPR42X1 Q42_FUSE_112 (.A(booth_cut6_merged_13[0]), .B(booth_cut6_merged_13[1]), .C(booth_cut6_merged_13[2]), .D(booth_l7_merged_12_0_c), .ICI(booth_cut6_merged_13[3]), .ICO(booth_l7_merged_13_0_c), .CO(booth_l8_merged_13_0_c), .S(booth_l8_merged_13_0_s));
 wire booth_l8_merged_14_0_s;
 wire booth_l8_merged_14_0_c;
 CMPR42X1 Q42_FUSE_113 (.A(booth_cut6_merged_14[0]), .B(booth_cut6_merged_14[1]), .C(booth_cut6_merged_14[2]), .D(booth_l7_merged_13_0_c), .ICI(booth_cut6_merged_14[3]), .ICO(booth_l7_merged_14_0_c), .CO(booth_l8_merged_14_0_c), .S(booth_l8_merged_14_0_s));
 wire booth_l8_merged_17_0_s=booth_l7_merged_16_0_c^booth_cut6_merged_17[0]^booth_cut6_merged_17[1];
 wire booth_l8_merged_17_0_c=(booth_l7_merged_16_0_c&booth_cut6_merged_17[0])|(booth_l7_merged_16_0_c&booth_cut6_merged_17[1])|(booth_cut6_merged_17[0]&booth_cut6_merged_17[1]);
 reg [1:0] booth_cut8_merged_0;
 always @(posedge i_clk) booth_cut8_merged_0<={booth_cut6_merged_0[1],booth_cut6_merged_0[0]};
 reg [1:0] booth_cut8_merged_1;
 always @(posedge i_clk) booth_cut8_merged_1<={booth_cut6_merged_1[1],booth_cut6_merged_1[0]};
 reg [0:0] booth_cut8_merged_2;
 always @(posedge i_clk) booth_cut8_merged_2<={booth_cut6_merged_2[0]};
 reg [0:0] booth_cut8_merged_3;
 always @(posedge i_clk) booth_cut8_merged_3<={booth_l7_merged_3_0_s};
 reg [0:0] booth_cut8_merged_4;
 always @(posedge i_clk) booth_cut8_merged_4<={booth_l8_merged_4_0_s};
 reg [2:0] booth_cut8_merged_5;
 always @(posedge i_clk) booth_cut8_merged_5<={booth_cut6_merged_5[4],booth_l8_merged_5_0_s,booth_l8_merged_4_0_c};
 reg [1:0] booth_cut8_merged_6;
 always @(posedge i_clk) booth_cut8_merged_6<={booth_l8_merged_6_0_s,booth_l8_merged_5_0_c};
 reg [2:0] booth_cut8_merged_7;
 always @(posedge i_clk) booth_cut8_merged_7<={booth_l7_merged_7_1_s,booth_l8_merged_7_0_s,booth_l8_merged_6_0_c};
 reg [2:0] booth_cut8_merged_8;
 always @(posedge i_clk) booth_cut8_merged_8<={booth_l7_merged_8_1_s,booth_l8_merged_8_0_s,booth_l8_merged_7_0_c};
 reg [2:0] booth_cut8_merged_9;
 always @(posedge i_clk) booth_cut8_merged_9<={booth_l7_merged_9_1_s,booth_l8_merged_9_0_s,booth_l8_merged_8_0_c};
 reg [2:0] booth_cut8_merged_10;
 always @(posedge i_clk) booth_cut8_merged_10<={booth_l7_merged_10_1_s,booth_l8_merged_10_0_s,booth_l8_merged_9_0_c};
 reg [2:0] booth_cut8_merged_11;
 always @(posedge i_clk) booth_cut8_merged_11<={booth_cut6_merged_11[3],booth_l8_merged_11_0_s,booth_l8_merged_10_0_c};
 reg [2:0] booth_cut8_merged_12;
 always @(posedge i_clk) booth_cut8_merged_12<={booth_cut6_merged_12[4],booth_l8_merged_12_0_s,booth_l8_merged_11_0_c};
 reg [1:0] booth_cut8_merged_13;
 always @(posedge i_clk) booth_cut8_merged_13<={booth_l8_merged_13_0_s,booth_l8_merged_12_0_c};
 reg [1:0] booth_cut8_merged_14;
 always @(posedge i_clk) booth_cut8_merged_14<={booth_l8_merged_14_0_s,booth_l8_merged_13_0_c};
 reg [2:0] booth_cut8_merged_15;
 always @(posedge i_clk) booth_cut8_merged_15<={booth_l7_merged_15_0_s,booth_l7_merged_14_0_c,booth_l8_merged_14_0_c};
 reg [1:0] booth_cut8_merged_16;
 always @(posedge i_clk) booth_cut8_merged_16<={booth_l7_merged_16_0_s,booth_l7_merged_15_0_c};
 reg [0:0] booth_cut8_merged_17;
 always @(posedge i_clk) booth_cut8_merged_17<={booth_l8_merged_17_0_s};
 reg [1:0] booth_cut8_merged_18;
 always @(posedge i_clk) booth_cut8_merged_18<={booth_cut6_merged_18[0],booth_l8_merged_17_0_c};
 reg [0:0] booth_cut8_merged_19;
 always @(posedge i_clk) booth_cut8_merged_19<={booth_cut6_merged_19[0]};
 wire booth_l9_merged_5_0_s=booth_cut8_merged_5[0]^booth_cut8_merged_5[1]^booth_cut8_merged_5[2];
 wire booth_l9_merged_5_0_c=(booth_cut8_merged_5[0]&booth_cut8_merged_5[1])|(booth_cut8_merged_5[0]&booth_cut8_merged_5[2])|(booth_cut8_merged_5[1]&booth_cut8_merged_5[2]);
 wire booth_l9_merged_6_h_s=booth_cut8_merged_6[0]^booth_cut8_merged_6[1];
 wire booth_l9_merged_6_h_c=booth_cut8_merged_6[0]&booth_cut8_merged_6[1];
 wire booth_l9_merged_7_0_s=booth_cut8_merged_7[0]^booth_cut8_merged_7[1]^booth_cut8_merged_7[2];
 wire booth_l9_merged_7_0_c=(booth_cut8_merged_7[0]&booth_cut8_merged_7[1])|(booth_cut8_merged_7[0]&booth_cut8_merged_7[2])|(booth_cut8_merged_7[1]&booth_cut8_merged_7[2]);
 wire booth_l9_merged_8_0_s=booth_cut8_merged_8[0]^booth_cut8_merged_8[1]^booth_cut8_merged_8[2];
 wire booth_l9_merged_8_0_c=(booth_cut8_merged_8[0]&booth_cut8_merged_8[1])|(booth_cut8_merged_8[0]&booth_cut8_merged_8[2])|(booth_cut8_merged_8[1]&booth_cut8_merged_8[2]);
 wire booth_l9_merged_9_0_s=booth_cut8_merged_9[0]^booth_cut8_merged_9[1]^booth_cut8_merged_9[2];
 wire booth_l9_merged_9_0_c=(booth_cut8_merged_9[0]&booth_cut8_merged_9[1])|(booth_cut8_merged_9[0]&booth_cut8_merged_9[2])|(booth_cut8_merged_9[1]&booth_cut8_merged_9[2]);
 wire booth_l9_merged_10_0_s=booth_cut8_merged_10[0]^booth_cut8_merged_10[1]^booth_cut8_merged_10[2];
 wire booth_l9_merged_10_0_c=(booth_cut8_merged_10[0]&booth_cut8_merged_10[1])|(booth_cut8_merged_10[0]&booth_cut8_merged_10[2])|(booth_cut8_merged_10[1]&booth_cut8_merged_10[2]);
 wire booth_l9_merged_11_0_s=booth_cut8_merged_11[0]^booth_cut8_merged_11[1]^booth_cut8_merged_11[2];
 wire booth_l9_merged_11_0_c=(booth_cut8_merged_11[0]&booth_cut8_merged_11[1])|(booth_cut8_merged_11[0]&booth_cut8_merged_11[2])|(booth_cut8_merged_11[1]&booth_cut8_merged_11[2]);
 wire booth_l9_merged_12_0_s=booth_cut8_merged_12[0]^booth_cut8_merged_12[1]^booth_cut8_merged_12[2];
 wire booth_l9_merged_12_0_c=(booth_cut8_merged_12[0]&booth_cut8_merged_12[1])|(booth_cut8_merged_12[0]&booth_cut8_merged_12[2])|(booth_cut8_merged_12[1]&booth_cut8_merged_12[2]);
 wire booth_l9_merged_13_h_s=booth_cut8_merged_13[0]^booth_cut8_merged_13[1];
 wire booth_l9_merged_13_h_c=booth_cut8_merged_13[0]&booth_cut8_merged_13[1];
 wire booth_l9_merged_14_h_s=booth_cut8_merged_14[0]^booth_cut8_merged_14[1];
 wire booth_l9_merged_14_h_c=booth_cut8_merged_14[0]&booth_cut8_merged_14[1];
 wire booth_l9_merged_15_0_s=booth_cut8_merged_15[0]^booth_cut8_merged_15[1]^booth_cut8_merged_15[2];
 wire booth_l9_merged_15_0_c=(booth_cut8_merged_15[0]&booth_cut8_merged_15[1])|(booth_cut8_merged_15[0]&booth_cut8_merged_15[2])|(booth_cut8_merged_15[1]&booth_cut8_merged_15[2]);
 wire booth_l9_merged_16_h_s=booth_cut8_merged_16[0]^booth_cut8_merged_16[1];
 wire booth_l9_merged_16_h_c=booth_cut8_merged_16[0]&booth_cut8_merged_16[1];
 reg [1:0] booth_cut9_merged_0;
 always @(posedge i_clk) booth_cut9_merged_0<={booth_cut8_merged_0[1],booth_cut8_merged_0[0]};
 reg [1:0] booth_cut9_merged_1;
 always @(posedge i_clk) booth_cut9_merged_1<={booth_cut8_merged_1[1],booth_cut8_merged_1[0]};
 reg [0:0] booth_cut9_merged_2;
 always @(posedge i_clk) booth_cut9_merged_2<={booth_cut8_merged_2[0]};
 reg [0:0] booth_cut9_merged_3;
 always @(posedge i_clk) booth_cut9_merged_3<={booth_cut8_merged_3[0]};
 reg [0:0] booth_cut9_merged_4;
 always @(posedge i_clk) booth_cut9_merged_4<={booth_cut8_merged_4[0]};
 reg [0:0] booth_cut9_merged_5;
 always @(posedge i_clk) booth_cut9_merged_5<={booth_l9_merged_5_0_s};
 reg [1:0] booth_cut9_merged_6;
 always @(posedge i_clk) booth_cut9_merged_6<={booth_l9_merged_6_h_s,booth_l9_merged_5_0_c};
 reg [1:0] booth_cut9_merged_7;
 always @(posedge i_clk) booth_cut9_merged_7<={booth_l9_merged_7_0_s,booth_l9_merged_6_h_c};
 reg [1:0] booth_cut9_merged_8;
 always @(posedge i_clk) booth_cut9_merged_8<={booth_l9_merged_8_0_s,booth_l9_merged_7_0_c};
 reg [1:0] booth_cut9_merged_9;
 always @(posedge i_clk) booth_cut9_merged_9<={booth_l9_merged_9_0_s,booth_l9_merged_8_0_c};
 reg [1:0] booth_cut9_merged_10;
 always @(posedge i_clk) booth_cut9_merged_10<={booth_l9_merged_10_0_s,booth_l9_merged_9_0_c};
 reg [1:0] booth_cut9_merged_11;
 always @(posedge i_clk) booth_cut9_merged_11<={booth_l9_merged_11_0_s,booth_l9_merged_10_0_c};
 reg [1:0] booth_cut9_merged_12;
 always @(posedge i_clk) booth_cut9_merged_12<={booth_l9_merged_12_0_s,booth_l9_merged_11_0_c};
 reg [1:0] booth_cut9_merged_13;
 always @(posedge i_clk) booth_cut9_merged_13<={booth_l9_merged_13_h_s,booth_l9_merged_12_0_c};
 reg [1:0] booth_cut9_merged_14;
 always @(posedge i_clk) booth_cut9_merged_14<={booth_l9_merged_14_h_s,booth_l9_merged_13_h_c};
 reg [1:0] booth_cut9_merged_15;
 always @(posedge i_clk) booth_cut9_merged_15<={booth_l9_merged_15_0_s,booth_l9_merged_14_h_c};
 reg [1:0] booth_cut9_merged_16;
 always @(posedge i_clk) booth_cut9_merged_16<={booth_l9_merged_16_h_s,booth_l9_merged_15_0_c};
 reg [1:0] booth_cut9_merged_17;
 always @(posedge i_clk) booth_cut9_merged_17<={booth_cut8_merged_17[0],booth_l9_merged_16_h_c};
 reg [1:0] booth_cut9_merged_18;
 always @(posedge i_clk) booth_cut9_merged_18<={booth_cut8_merged_18[1],booth_cut8_merged_18[0]};
 reg [0:0] booth_cut9_merged_19;
 always @(posedge i_clk) booth_cut9_merged_19<={booth_cut8_merged_19[0]};
 wire [19:0] heap11[0:1];
 assign heap11[0][0]=booth_cut9_merged_0[0];
 assign heap11[1][0]=booth_cut9_merged_0[1];
 assign heap11[0][1]=booth_cut9_merged_1[0];
 assign heap11[1][1]=booth_cut9_merged_1[1];
 assign heap11[0][2]=booth_cut9_merged_2[0];
 assign heap11[1][2]=1'b0;
 assign heap11[0][3]=booth_cut9_merged_3[0];
 assign heap11[1][3]=1'b0;
 assign heap11[0][4]=booth_cut9_merged_4[0];
 assign heap11[1][4]=1'b0;
 assign heap11[0][5]=booth_cut9_merged_5[0];
 assign heap11[1][5]=1'b0;
 assign heap11[0][6]=booth_cut9_merged_6[0];
 assign heap11[1][6]=booth_cut9_merged_6[1];
 assign heap11[0][7]=booth_cut9_merged_7[0];
 assign heap11[1][7]=booth_cut9_merged_7[1];
 assign heap11[0][8]=booth_cut9_merged_8[0];
 assign heap11[1][8]=booth_cut9_merged_8[1];
 assign heap11[0][9]=booth_cut9_merged_9[0];
 assign heap11[1][9]=booth_cut9_merged_9[1];
 assign heap11[0][10]=booth_cut9_merged_10[0];
 assign heap11[1][10]=booth_cut9_merged_10[1];
 assign heap11[0][11]=booth_cut9_merged_11[0];
 assign heap11[1][11]=booth_cut9_merged_11[1];
 assign heap11[0][12]=booth_cut9_merged_12[0];
 assign heap11[1][12]=booth_cut9_merged_12[1];
 assign heap11[0][13]=booth_cut9_merged_13[0];
 assign heap11[1][13]=booth_cut9_merged_13[1];
 assign heap11[0][14]=booth_cut9_merged_14[0];
 assign heap11[1][14]=booth_cut9_merged_14[1];
 assign heap11[0][15]=booth_cut9_merged_15[0];
 assign heap11[1][15]=booth_cut9_merged_15[1];
 assign heap11[0][16]=booth_cut9_merged_16[0];
 assign heap11[1][16]=booth_cut9_merged_16[1];
 assign heap11[0][17]=booth_cut9_merged_17[0];
 assign heap11[1][17]=booth_cut9_merged_17[1];
 assign heap11[0][18]=booth_cut9_merged_18[0];
 assign heap11[1][18]=booth_cut9_merged_18[1];
 assign heap11[0][19]=booth_cut9_merged_19[0];
 assign heap11[1][19]=1'b0;
 // Independent 5-bit sums followed by parallel block carries, modulo 2^20.
 reg [5:0] cpa_block_sum[0:3];
 wire [3:0] cpa_g,cpa_p;
 wire [3:1] cpa_carry;
 wire [19:0] cpa_result;
 genvar cp;
 generate for(cp=0;cp<4;cp=cp+1)begin: CPA_BLOCK
  always @(posedge i_clk)
   cpa_block_sum[cp]<={1'b0,heap11[0][5*cp +:5]}+{1'b0,heap11[1][5*cp +:5]};
  assign cpa_g[cp]=cpa_block_sum[cp][5];
  assign cpa_p[cp]=&cpa_block_sum[cp][4:0];
  if(cp==0)assign cpa_result[0 +:5]=cpa_block_sum[cp][4:0];
  else assign cpa_result[5*cp +:5]=cpa_block_sum[cp][4:0]+cpa_carry[cp];
 end endgenerate
 assign cpa_carry[1]=cpa_g[0];
 assign cpa_carry[2]=cpa_g[1]|(cpa_p[1]&cpa_g[0]);
 assign cpa_carry[3]=cpa_g[2]|(cpa_p[2]&cpa_g[1])|(cpa_p[2]&cpa_p[1]&cpa_g[0]);
 // W8 normalization discards four bits before the phase merge. For A=16q+r,
 // 0<=r<16, floor((A+16B+64)/128)=floor((q+B+4)/8).
 // W4's legal signed dot product fits 17 bits (25*255*[-8,7]).
 wire [16:0] normalized_level=i_w8 ? {level5[19],level5[19:4]} : level5[16:0];
 wire [7:0] slow_low_sum={1'b0,low_saved[6:0]}+{1'b0,level5[6:0]};
 reg [7:0] final_low;
 reg [9:0] final_upper_a,final_upper_b;
 wire [9:0] final_upper=final_upper_a+final_upper_b+final_low[7];
 always @(posedge i_clk)begin
  level5<=cpa_result;
  if(valid_pipe[8]&&i_slow&&!phase_pipe[8])low_saved<=level5[16:4];
  final_low<=i_slow ? slow_low_sum : {1'b0,normalized_level[6:0]};
  final_upper_a<=i_slow ? {{4{low_saved[12]}},low_saved[12:7]} : 10'd0;
  final_upper_b<=i_slow ? level5[16:7] : normalized_level[16:7];
  full_sum<={final_upper,final_low[6:0]};
 end
 function [7:0] quantize;
  input signed [16:0] value;
  reg [7:0] quotient;
  begin
   quotient=value[10:3];
   if(value[16])quantize=0;
   else if((|value[15:11])||(&quotient))quantize=8'd255;
   else quantize=quotient+{7'b0,value[2]};
  end
 endfunction
 always @(posedge i_clk or negedge i_rst_n)begin
  if(!i_rst_n)begin
   valid_pipe<=0;phase_pipe<=0;o_valid<=0;o_data<=0;
  end else begin
   valid_pipe<={valid_pipe[9:0],i_valid};phase_pipe<={phase_pipe[9:0],i_phase_high};
   o_valid<=retire;
   if(retire)begin
    o_data<=quantize(full_sum);
   end
  end
 end
endmodule
