module core (
    input wire i_clk,i_rst_n,i_in_valid,
    input wire [31:0] i_in_data,
    output wire o_in_ready,
    output wire [7:0] o_out_data1,o_out_data2,o_out_data3,o_out_data4,
    output wire [11:0] o_out_addr1,o_out_addr2,o_out_addr3,o_out_addr4,
    output wire o_out_valid1,o_out_valid2,o_out_valid3,o_out_valid4,
    output wire o_exe_finish
);
    // Asynchronous assertion, two-clock synchronous release of the internal reset.
    reg [1:0] reset_release;
    always @(posedge i_clk or negedge i_rst_n)
        if(!i_rst_n) reset_release<=0;
        else reset_release<={reset_release[0],1'b1};
    wire core_rst_n=reset_release[1];
    wire image_we,config_valid,invalid_finish,start,w8,finish;
    wire [11:0] image_addr;
    wire [7:0] image_data;
    wire [2:0] kernel;
    wire weight_clear,weight_write;
    wire [3:0] weight_word;
    wire [31:0] weight_data;
    wire [7:0] read_en;
    wire [3:0] result_valid;
    wire [71:0] read_addr;
    wire [63:0] read_data;
    wire [31:0] result;
    wire [47:0] result_addr;
    hw3_frontend u_frontend(i_clk,core_rst_n,i_in_valid,i_in_data,o_in_ready,
        image_we,image_addr,image_data,config_valid,invalid_finish,start,kernel,w8,weight_clear,weight_write,weight_word,weight_data);
    genvar bank;
    generate for(bank=0;bank<4;bank=bank+1) begin: BANK
        // Physical bank = image row modulo8; each 512byte SRAM is one row bank.
        wire write_low=image_we&&image_addr[8:6]==2*bank;
        wire write_high=image_we&&image_addr[8:6]==2*bank+1;
        wire [8:0] image_local={image_addr[11:9],image_addr[5:0]};
        wire [8:0] address_low=write_low?image_local:read_addr[(2*bank)*9 +:9];
        wire [8:0] address_high=write_high?image_local:read_addr[(2*bank+1)*9 +:9];
        wire [7:0] q_low,q_high;
        sram_512x8 u_low(.Q(q_low),.CLK(i_clk),
            .CEN(!(write_low||read_en[2*bank])),.WEN(!write_low),.A(address_low),.D(image_data));
        sram_512x8 u_high(.Q(q_high),.CLK(i_clk),
            .CEN(!(write_high||read_en[2*bank+1])),.WEN(!write_high),.A(address_high),.D(image_data));
        // Preserve direct SRAM-Q capture; all selection follows these registers.
        reg [7:0] q_low_capture,q_high_capture;
        always @(posedge i_clk)begin q_low_capture<=q_low;q_high_capture<=q_high;end
        assign read_data[(2*bank)*8 +:8]=q_low_capture;
        assign read_data[(2*bank+1)*8 +:8]=q_high_capture;
    end endgenerate
    hw3_c4_engine u_engine(i_clk,core_rst_n,start,kernel,w8,weight_clear,weight_write,weight_word,weight_data,
        read_en,read_addr,read_data,result_valid,result_addr,result,finish);
    assign o_out_valid1=config_valid || result_valid[0];
    assign o_out_valid2=config_valid || result_valid[1];
    assign o_out_valid3=result_valid[2];
    assign o_out_valid4=result_valid[3];
    assign o_out_data1=config_valid ? {5'b0,kernel} : result[7:0];
    assign o_out_data2=config_valid ? (kernel==0 ? 8'd0 : w8 ? 8'd8 : 8'd4) : result[15:8];
    assign o_out_data3=result[23:16];
    assign o_out_data4=result[31:24];
    assign o_out_addr1=config_valid ? 12'd0 : result_addr[11:0];
    assign o_out_addr2=config_valid ? 12'd0 : result_addr[23:12];
    assign o_out_addr3=result_addr[35:24];
    assign o_out_addr4=result_addr[47:36];
    assign o_exe_finish=invalid_finish || finish;
endmodule
