module hw3_c4_engine (
 input wire i_clk,i_rst_n,i_start,
 input wire [2:0] i_kernel,input wire i_w8,
 input wire i_weight_clear,i_weight_write,input wire [3:0] i_weight_word,
 input wire [31:0] i_weight_data,
 output wire [7:0] o_read_en,output wire [71:0] o_read_addr,
 input wire [63:0] i_read_data,
 output wire [3:0] o_valid,output wire [47:0] o_addr,output wire [31:0] o_data,
 output wire o_finish
);
 // Four vertical outputs per request. Eight physical row banks supply one column.
 wire pad_two=i_kernel==3'd5;
 wire [2:0] pad=pad_two?3'd2:3'd1;
 wire [2:0] right=i_kernel-1'b1-pad;
 wire two_pass=i_w8&&i_kernel!=3;
 reg active,scan_pass,read_pending,pending,read_pass,pending_pass;
 reg [4:0] stripe,read_stripe,pending_stripe;
 reg [5:0] col,read_col,pending_col;
 wire [7:0] request_mask;
 wire [3:0] request_bank_route={stripe[0]&&pad_two, stripe[0]&&!pad_two,
                                 !stripe[0]&&pad_two, !stripe[0]&&!pad_two};
 wire [16:0] request_return_select;
 reg [16:0] read_return_select,pending_return_select;
 // Each ID represents one distinct (bank route, logical row validity) condition.
 // The packed tables are ordered from logical row 7 to logical row 0.
 localparam [39:0] RETURN_SELECT_0={5'd6,5'd5,5'd4,5'd3,5'd2,5'd1,5'd1,5'd0};
 localparam [39:0] RETURN_SELECT_1={5'd8,5'd8,5'd8,5'd8,5'd8,5'd8,5'd7,5'd7};
 localparam [39:0] RETURN_SELECT_2={5'd14,5'd13,5'd12,5'd11,5'd10,5'd9,5'd9,5'd9};
 localparam [39:0] RETURN_SELECT_3={5'd16,5'd16,5'd15,5'd15,5'd15,5'd15,5'd15,5'd15};
 // The physical row of each bank is 8*row_group + bank.
 wire [2:0] stripe_group=stripe[3:1];
 wire [2:0] previous_group=stripe_group-3'd1;
 wire [2:0] next_group=stripe_group+3'd1;
 wire [3:0] window_rows={1'b0,i_kernel}+4'd3;
 wire stripe_in_image=!stripe[4];
 genvar bank,r,c;
 generate for(bank=0;bank<8;bank=bank+1)begin: READ_BANK
  localparam [2:0] BANK_INDEX=bank;
  // The unwrapped logical row is bank+pad-4*stripe[0].
  // A wrap below zero selects the next group; a wrap above seven selects the previous group.
  wire use_next=stripe[0]&&(pad_two?(bank<2):(bank<3));
  wire use_previous=!stripe[0]&&(pad_two?(bank>=6):(bank>=7));
  wire [2:0] logical_row=BANK_INDEX+pad-{stripe[0],2'b00};
  wire [2:0] row_group=use_next?next_group:(use_previous?previous_group:stripe_group);
  wire row_in_image=!(use_next&&(&stripe_group))&&!(use_previous&&!(|stripe_group));
  assign o_read_en[bank]=active&&stripe_in_image&&row_in_image&&({1'b0,logical_row}<window_rows);
  assign o_read_addr[bank*9 +:9]={row_group,col};
 end
 for(r=0;r<8;r=r+1)begin: REQUEST_MASK
  wire top_padding=(stripe==0)&&(r<pad);
  wire bottom_padding=(stripe==15)&&(pad_two?(r>=6):(r>=5));
  assign request_mask[r]=stripe_in_image&&r<window_rows&&!top_padding&&!bottom_padding;
 end endgenerate
 assign request_return_select[0]=request_mask[0]&&request_bank_route[0];
 assign request_return_select[1]=request_mask[1]&&request_bank_route[0];
 assign request_return_select[2]=request_mask[3]&&request_bank_route[0];
 assign request_return_select[3]=request_mask[4]&&request_bank_route[0];
 assign request_return_select[4]=request_mask[5]&&request_bank_route[0];
 assign request_return_select[5]=request_mask[6]&&request_bank_route[0];
 assign request_return_select[6]=request_mask[7]&&request_bank_route[0];
 assign request_return_select[7]=request_mask[0]&&request_bank_route[1];
 assign request_return_select[8]=request_mask[2]&&request_bank_route[1];
 assign request_return_select[9]=request_mask[0]&&request_bank_route[2];
 assign request_return_select[10]=request_mask[3]&&request_bank_route[2];
 assign request_return_select[11]=request_mask[4]&&request_bank_route[2];
 assign request_return_select[12]=request_mask[5]&&request_bank_route[2];
 assign request_return_select[13]=request_mask[6]&&request_bank_route[2];
 assign request_return_select[14]=request_mask[7]&&request_bank_route[2];
 assign request_return_select[15]=request_mask[0]&&request_bank_route[3];
 assign request_return_select[16]=request_mask[6]&&request_bank_route[3];
 wire [63:0] incoming_column;
 generate for(r=0;r<8;r=r+1)begin: CACHE_ROW
  localparam integer BANK_0=(r+7)%8;
  localparam integer BANK_1=(r+6)%8;
  localparam integer BANK_2=(r+3)%8;
  localparam integer BANK_3=(r+2)%8;
  wire [7:0] bank_byte=
   ({8{pending_return_select[RETURN_SELECT_0[5*r +:5]]}} & i_read_data[BANK_0*8 +:8]) |
   ({8{pending_return_select[RETURN_SELECT_1[5*r +:5]]}} & i_read_data[BANK_1*8 +:8]) |
   ({8{pending_return_select[RETURN_SELECT_2[5*r +:5]]}} & i_read_data[BANK_2*8 +:8]) |
   ({8{pending_return_select[RETURN_SELECT_3[5*r +:5]]}} & i_read_data[BANK_3*8 +:8]);
  assign incoming_column[r*8 +:8]=bank_byte;
 end endgenerate
 wire tail=pending_col<right;
 wire [4:0] emit_stripe=tail?(pending_stripe==0?5'd15:pending_stripe-1'b1):pending_stripe;
 wire [5:0] emit_col=pending_col-right;
 wire emit_pass=tail&&pending_stripe==0?1'b0:pending_pass;
 wire eligible=pending&&(pending_col>=right||pending_stripe!=0||pending_pass)&&emit_stripe<16&&(!two_pass||emit_col[0]==emit_pass);
 reg [3:0] window_valid;
 wire packed_window=i_w8&&i_kernel==3;
 wire hold_window=two_pass&&(|window_valid);
 reg shift_two;
 reg [63:0] shadow_column;
 reg [367:0] live_pixels;
 wire take_one=!hold_window&&!shift_two;
 wire take_two=!hold_window&&shift_two;
 wire take_one_direct=take_one&&!packed_window;
 wire take_one_packed=take_one&&packed_window;
 wire [4:0] request_column_mask;
 reg [4:0] held_column_mask;
 wire [4:0] issue_column_mask=hold_window?held_column_mask:request_column_mask;
 // At this edge, metadata leads the live-cache PP capture by one clock.
 wire [3:0] dot_valid={4{eligible||hold_window}};
 wire phase_high_next=two_pass&&eligible;
 always @(posedge i_clk) shadow_column<=incoming_column;
 always @(posedge i_clk or negedge i_rst_n)begin
  if(!i_rst_n)begin shift_two<=0;held_column_mask<=0;end
  else begin
   shift_two<=hold_window;
   if(eligible)held_column_mask<=request_column_mask;
  end
 end
 // Fixed source choices feed the live register D pins.
 always @(posedge i_clk) live_pixels[0 +:8] <= ({8{hold_window}} & live_pixels[0 +:8])
     | ({8{take_two}} & live_pixels[16 +:8])
     | ({8{take_one}} & live_pixels[8 +:8]);
 always @(posedge i_clk) live_pixels[8 +:8] <= ({8{hold_window}} & live_pixels[8 +:8])
     | ({8{take_two}} & live_pixels[24 +:8])
     | ({8{take_one_direct}} & live_pixels[16 +:8])
     | ({8{take_one_packed}} & live_pixels[32 +:8]);
 always @(posedge i_clk) live_pixels[16 +:8] <= ({8{hold_window}} & live_pixels[16 +:8])
     | ({8{take_two}} & live_pixels[32 +:8])
     | ({8{take_one}} & live_pixels[24 +:8]);
 always @(posedge i_clk) live_pixels[24 +:8] <= ({8{hold_window}} & live_pixels[24 +:8])
     | ({8{take_two}} & shadow_column[0 +:8])
     | ({8{take_one}} & live_pixels[32 +:8]);
 always @(posedge i_clk) live_pixels[32 +:8] <= ({8{hold_window}} & live_pixels[32 +:8])
     | ({8{take_two}} & incoming_column[0 +:8])
     | ({8{take_one}} & incoming_column[0 +:8]);
 always @(posedge i_clk) live_pixels[40 +:8] <= ({8{hold_window}} & live_pixels[40 +:8])
     | ({8{take_two}} & live_pixels[56 +:8])
     | ({8{take_one}} & live_pixels[48 +:8]);
 always @(posedge i_clk) live_pixels[48 +:8] <= ({8{hold_window}} & live_pixels[48 +:8])
     | ({8{take_two}} & live_pixels[64 +:8])
     | ({8{take_one_direct}} & live_pixels[56 +:8])
     | ({8{take_one_packed}} & live_pixels[72 +:8]);
 always @(posedge i_clk) live_pixels[56 +:8] <= ({8{hold_window}} & live_pixels[56 +:8])
     | ({8{take_two}} & live_pixels[72 +:8])
     | ({8{take_one}} & live_pixels[64 +:8]);
 always @(posedge i_clk) live_pixels[64 +:8] <= ({8{hold_window}} & live_pixels[64 +:8])
     | ({8{take_two}} & shadow_column[8 +:8])
     | ({8{take_one}} & live_pixels[72 +:8]);
 always @(posedge i_clk) live_pixels[72 +:8] <= ({8{hold_window}} & live_pixels[72 +:8])
     | ({8{take_two}} & incoming_column[8 +:8])
     | ({8{take_one}} & incoming_column[8 +:8]);
 always @(posedge i_clk) live_pixels[80 +:8] <= ({8{hold_window}} & live_pixels[80 +:8])
     | ({8{take_two}} & live_pixels[96 +:8])
     | ({8{take_one}} & live_pixels[88 +:8]);
 always @(posedge i_clk) live_pixels[88 +:8] <= ({8{hold_window}} & live_pixels[88 +:8])
     | ({8{take_two}} & live_pixels[104 +:8])
     | ({8{take_one_direct}} & live_pixels[96 +:8])
     | ({8{take_one_packed}} & live_pixels[112 +:8]);
 always @(posedge i_clk) live_pixels[96 +:8] <= ({8{hold_window}} & live_pixels[96 +:8])
     | ({8{take_two}} & live_pixels[112 +:8])
     | ({8{take_one}} & live_pixels[104 +:8]);
 always @(posedge i_clk) live_pixels[104 +:8] <= ({8{hold_window}} & live_pixels[104 +:8])
     | ({8{take_two}} & shadow_column[16 +:8])
     | ({8{take_one}} & live_pixels[112 +:8]);
 always @(posedge i_clk) live_pixels[112 +:8] <= ({8{hold_window}} & live_pixels[112 +:8])
     | ({8{take_two}} & incoming_column[16 +:8])
     | ({8{take_one}} & incoming_column[16 +:8]);
 always @(posedge i_clk) live_pixels[120 +:8] <= ({8{hold_window}} & live_pixels[120 +:8])
     | ({8{take_two}} & live_pixels[136 +:8])
     | ({8{take_one}} & live_pixels[128 +:8]);
 always @(posedge i_clk) live_pixels[128 +:8] <= ({8{hold_window}} & live_pixels[128 +:8])
     | ({8{take_two}} & live_pixels[152 +:8])
     | ({8{take_one_direct}} & live_pixels[136 +:8])
     | ({8{take_one_packed}} & live_pixels[168 +:8]);
 always @(posedge i_clk) live_pixels[136 +:8] <= ({8{hold_window}} & live_pixels[136 +:8])
     | ({8{take_two}} & live_pixels[160 +:8])
     | ({8{take_one_direct}} & live_pixels[152 +:8])
     | ({8{take_one_packed}} & incoming_column[16 +:8]);
 always @(posedge i_clk) live_pixels[144 +:8] <= ({8{hold_window}} & live_pixels[144 +:8])
     | ({8{take_two}} & live_pixels[160 +:8])
     | ({8{take_one}} & live_pixels[152 +:8]);
 always @(posedge i_clk) live_pixels[152 +:8] <= ({8{hold_window}} & live_pixels[152 +:8])
     | ({8{take_two}} & shadow_column[24 +:8])
     | ({8{take_one}} & live_pixels[168 +:8]);
 always @(posedge i_clk) live_pixels[160 +:8] <= ({8{hold_window}} & live_pixels[160 +:8])
     | ({8{take_two}} & incoming_column[24 +:8])
     | ({8{take_one_direct}} & incoming_column[24 +:8])
     | ({8{take_one_packed}} & incoming_column[0 +:8]);
 always @(posedge i_clk) live_pixels[168 +:8] <= ({8{hold_window}} & live_pixels[168 +:8])
     | ({8{take_two}} & incoming_column[24 +:8])
     | ({8{take_one}} & incoming_column[24 +:8]);
 always @(posedge i_clk) live_pixels[176 +:8] <= ({8{hold_window}} & live_pixels[176 +:8])
     | ({8{take_two}} & live_pixels[192 +:8])
     | ({8{take_one}} & live_pixels[184 +:8]);
 always @(posedge i_clk) live_pixels[184 +:8] <= ({8{hold_window}} & live_pixels[184 +:8])
     | ({8{take_two}} & live_pixels[208 +:8])
     | ({8{take_one_direct}} & live_pixels[192 +:8])
     | ({8{take_one_packed}} & live_pixels[224 +:8]);
 always @(posedge i_clk) live_pixels[192 +:8] <= ({8{hold_window}} & live_pixels[192 +:8])
     | ({8{take_two}} & live_pixels[216 +:8])
     | ({8{take_one_direct}} & live_pixels[208 +:8])
     | ({8{take_one_packed}} & incoming_column[24 +:8]);
 always @(posedge i_clk) live_pixels[200 +:8] <= ({8{hold_window}} & live_pixels[200 +:8])
     | ({8{take_two}} & live_pixels[216 +:8])
     | ({8{take_one}} & live_pixels[208 +:8]);
 always @(posedge i_clk) live_pixels[208 +:8] <= ({8{hold_window}} & live_pixels[208 +:8])
     | ({8{take_two}} & shadow_column[32 +:8])
     | ({8{take_one}} & live_pixels[224 +:8]);
 always @(posedge i_clk) live_pixels[216 +:8] <= ({8{hold_window}} & live_pixels[216 +:8])
     | ({8{take_two}} & incoming_column[32 +:8])
     | ({8{take_one_direct}} & incoming_column[32 +:8])
     | ({8{take_one_packed}} & incoming_column[8 +:8]);
 always @(posedge i_clk) live_pixels[224 +:8] <= ({8{hold_window}} & live_pixels[224 +:8])
     | ({8{take_two}} & incoming_column[32 +:8])
     | ({8{take_one}} & incoming_column[32 +:8]);
 always @(posedge i_clk) live_pixels[232 +:8] <= ({8{hold_window}} & live_pixels[232 +:8])
     | ({8{take_two}} & live_pixels[248 +:8])
     | ({8{take_one}} & live_pixels[240 +:8]);
 always @(posedge i_clk) live_pixels[240 +:8] <= ({8{hold_window}} & live_pixels[240 +:8])
     | ({8{take_two}} & live_pixels[264 +:8])
     | ({8{take_one_direct}} & live_pixels[248 +:8])
     | ({8{take_one_packed}} & live_pixels[280 +:8]);
 always @(posedge i_clk) live_pixels[248 +:8] <= ({8{hold_window}} & live_pixels[248 +:8])
     | ({8{take_two}} & live_pixels[272 +:8])
     | ({8{take_one_direct}} & live_pixels[264 +:8])
     | ({8{take_one_packed}} & incoming_column[32 +:8]);
 always @(posedge i_clk) live_pixels[256 +:8] <= ({8{hold_window}} & live_pixels[256 +:8])
     | ({8{take_two}} & live_pixels[272 +:8])
     | ({8{take_one}} & live_pixels[264 +:8]);
 always @(posedge i_clk) live_pixels[264 +:8] <= ({8{hold_window}} & live_pixels[264 +:8])
     | ({8{take_two}} & shadow_column[40 +:8])
     | ({8{take_one}} & live_pixels[280 +:8]);
 always @(posedge i_clk) live_pixels[272 +:8] <= ({8{hold_window}} & live_pixels[272 +:8])
     | ({8{take_two}} & incoming_column[40 +:8])
     | ({8{take_one_direct}} & incoming_column[40 +:8])
     | ({8{take_one_packed}} & incoming_column[16 +:8]);
 always @(posedge i_clk) live_pixels[280 +:8] <= ({8{hold_window}} & live_pixels[280 +:8])
     | ({8{take_two}} & incoming_column[40 +:8])
     | ({8{take_one}} & incoming_column[40 +:8]);
 always @(posedge i_clk) live_pixels[288 +:8] <= ({8{hold_window}} & live_pixels[288 +:8])
     | ({8{take_two}} & live_pixels[304 +:8])
     | ({8{take_one}} & live_pixels[296 +:8]);
 always @(posedge i_clk) live_pixels[296 +:8] <= ({8{hold_window}} & live_pixels[296 +:8])
     | ({8{take_two}} & live_pixels[312 +:8])
     | ({8{take_one}} & live_pixels[304 +:8]);
 always @(posedge i_clk) live_pixels[304 +:8] <= ({8{hold_window}} & live_pixels[304 +:8])
     | ({8{take_two}} & live_pixels[320 +:8])
     | ({8{take_one_direct}} & live_pixels[312 +:8])
     | ({8{take_one_packed}} & incoming_column[40 +:8]);
 always @(posedge i_clk) live_pixels[312 +:8] <= ({8{hold_window}} & live_pixels[312 +:8])
     | ({8{take_two}} & shadow_column[48 +:8])
     | ({8{take_one}} & live_pixels[320 +:8]);
 always @(posedge i_clk) live_pixels[320 +:8] <= ({8{hold_window}} & live_pixels[320 +:8])
     | ({8{take_two}} & incoming_column[48 +:8])
     | ({8{take_one_direct}} & incoming_column[48 +:8])
     | ({8{take_one_packed}} & incoming_column[24 +:8]);
 always @(posedge i_clk) live_pixels[328 +:8] <= ({8{hold_window}} & live_pixels[328 +:8])
     | ({8{take_two}} & live_pixels[344 +:8])
     | ({8{take_one}} & live_pixels[336 +:8]);
 always @(posedge i_clk) live_pixels[336 +:8] <= ({8{hold_window}} & live_pixels[336 +:8])
     | ({8{take_two}} & live_pixels[352 +:8])
     | ({8{take_one}} & live_pixels[344 +:8]);
 always @(posedge i_clk) live_pixels[344 +:8] <= ({8{hold_window}} & live_pixels[344 +:8])
     | ({8{take_two}} & live_pixels[360 +:8])
     | ({8{take_one}} & live_pixels[352 +:8]);
 always @(posedge i_clk) live_pixels[352 +:8] <= ({8{hold_window}} & live_pixels[352 +:8])
     | ({8{take_two}} & shadow_column[56 +:8])
     | ({8{take_one}} & live_pixels[360 +:8]);
 always @(posedge i_clk) live_pixels[360 +:8] <= ({8{hold_window}} & live_pixels[360 +:8])
     | ({8{take_two}} & incoming_column[56 +:8])
     | ({8{take_one_direct}} & incoming_column[56 +:8])
     | ({8{take_one_packed}} & incoming_column[32 +:8]);
 generate
 for(c=0;c<5;c=c+1)begin: COMMON_COL
  // Match the original tail/prefill column mask at the live-cache commit.
  assign request_column_mask[c]=c>=5-i_kernel&&((pending_col<4-c)==tail);
 end
endgenerate
 hw3_precision4 u_precision(i_clk,i_rst_n,i_start,i_kernel,i_w8,hold_window,
  dot_valid,live_pixels,i_weight_clear,i_weight_write,i_weight_word,i_weight_data,
  o_valid,o_addr,o_data,phase_high_next,issue_column_mask,o_finish);
 always @(posedge i_clk or negedge i_rst_n)begin
  if(!i_rst_n)begin
   active<=0;scan_pass<=0;stripe<=0;col<=0;
   read_pending<=0;read_stripe<=0;read_col<=0;read_pass<=0;read_return_select<=0;
   pending<=0;pending_stripe<=0;pending_col<=0;pending_pass<=0;pending_return_select<=0;
   window_valid<=0;
  end else begin
   if(i_start)begin active<=1;scan_pass<=0;stripe<=0;col<=0;end
   // Tag the request and delay the bank select with its SRAM return metadata.
   read_pending<=active;read_stripe<=stripe;read_col<=col;read_pass<=scan_pass;read_return_select<=request_return_select;
   pending<=read_pending;pending_stripe<=read_stripe;pending_col<=read_col;pending_pass<=read_pass;pending_return_select<=read_return_select;
   if(active)begin
    if(stripe==16)begin
     if(col==right-1'b1)active<=0;else col<=col+1'b1;
    end else if(col==63)begin
     col<=0;
     if(stripe==15&&two_pass&&!scan_pass)begin stripe<=0;scan_pass<=1;end
     else stripe<=stripe+1'b1;
    end else col<=col+1'b1;
   end
   window_valid<={4{eligible}};
  end
 end
endmodule
