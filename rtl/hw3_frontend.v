module hw3_frontend (
    input wire i_clk, i_rst_n, i_in_valid,
    input wire [31:0] i_in_data,
    output reg o_ready,
    output wire o_image_we,
    output wire [11:0] o_image_addr,
    output wire [7:0] o_image_data,
    output reg o_config_valid, o_invalid_finish,
    output wire o_start,
    output reg [2:0] o_kernel,
    output reg o_w8,
    output wire o_weight_clear,
    output reg o_weight_write,
    output reg [3:0] o_weight_word,
    output reg [31:0] o_weight_data
);
    localparam INIT=0, LOAD=1, WRITE=2, DRAIN=3, CONFIG=4,
               CONFIG_OFF=5, WEIGHTS=6, WEIGHT_GAP=7, RUN=8, INVALID=9;
    reg [3:0] state;
    reg [31:0] word_buffer;
    reg [1:0] lane;
    reg [12:0] image_count;
    reg [5:0] weight_count;
    wire found, ambiguous, decoded_w8;
    wire [2:0] decoded_kernel;
    wire [5:0] weight_total = o_kernel == 3 ? 9 : o_kernel == 4 ? 16 : 25;
    assign o_start = (state == WEIGHT_GAP) && !i_in_valid;
    assign o_image_we = state == WRITE;
    assign o_image_addr = image_count[11:0];
    assign o_image_data = word_buffer[31:24];
    hw3_barcode #(.TRACK_INVALID_PAYLOAD(1'b0)) u_barcode(i_clk,i_rst_n,o_image_we,o_image_data,
                         image_count[5:0],found,ambiguous,decoded_kernel,decoded_w8);
    wire accept_weight = state==WEIGHTS && i_in_valid && o_ready;
    assign o_weight_clear = state==CONFIG_OFF && o_kernel!=0;
    always @(posedge i_clk) begin
        o_weight_word<=weight_count[5:2];
        o_weight_data<=i_in_data;
    end
    always @(posedge i_clk or negedge i_rst_n) begin
        if(!i_rst_n) o_weight_write<=0;
        else o_weight_write<=accept_weight;
    end
    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            state<=INIT; o_ready<=0; word_buffer<=0; lane<=0; image_count<=0;
            weight_count<=0; o_config_valid<=0; o_invalid_finish<=0;
            o_kernel<=0; o_w8<=0;
        end else begin
            o_config_valid<=0;
            case (state)
                INIT: begin state<=LOAD; o_ready<=1; end
                LOAD: if (i_in_valid && (o_ready || image_count==13'd4092)) begin
                    word_buffer<=i_in_data; lane<=0; o_ready<=0; state<=WRITE;
                end
                WRITE: begin
                    image_count<=image_count+1'b1;
                    word_buffer<={word_buffer[23:0],8'b0};
                    lane<=lane+1'b1;
                    if (image_count==4095) begin
                        state<=DRAIN; o_ready<=1;
                    end else if (lane==3) begin
                        // The final word is held valid while its bytes are written.
                        state<=LOAD; o_ready<=(image_count!=13'd4091);
                    end
                end
                DRAIN: if (i_in_valid && o_ready) begin
                    o_ready<=0;
                    o_kernel <= found && !ambiguous ? decoded_kernel : 0;
                    o_w8 <= found && !ambiguous && decoded_kernel!=0 ? decoded_w8 : 0;
                    state<=CONFIG;
                end
                CONFIG: if (!i_in_valid) begin o_config_valid<=1; state<=CONFIG_OFF; end
                CONFIG_OFF: begin
                    if (o_kernel==0) state<=INVALID;
                    else begin state<=WEIGHTS; o_ready<=1; end
                end
                WEIGHTS: if (accept_weight) begin
                    weight_count<=weight_count+4;
                    if (weight_count+4 >= weight_total) begin o_ready<=0; state<=WEIGHT_GAP; end
                end
                WEIGHT_GAP: if (!i_in_valid) state<=RUN;
                INVALID: begin o_invalid_finish<=1; state<=RUN; end
                default: begin end
            endcase
        end
    end
endmodule
