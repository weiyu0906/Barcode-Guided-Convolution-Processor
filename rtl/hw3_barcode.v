// 完整框架、十列連續相同payload；不同payload的完整候選標記ambiguous。
module hw3_barcode #(parameter TRACK_INVALID_PAYLOAD=1'b1) (
    input wire i_clk, i_rst_n, i_valid,
    input wire [7:0] i_pixel,
    input wire [5:0] i_col,
    output reg o_found, o_ambiguous,
    output reg [2:0] o_kernel,
    output reg o_w8
);
    reg [45:0] shift_bits;
    wire [45:0] next_bits = {shift_bits[44:0], i_pixel[0]};
    wire frame_match = next_bits[45:35] == 11'b11010011100 &&
                       next_bits[12:0] == 13'b1100011101011;
    // The frontend visits columns 45..63 in order on each image row.
    // The head is the history of the current column; append its replacement.
    // Advance only for an accepted pixel in those nineteen columns.
    function [2:0] decode_kernel;
        input [10:0] symbol;
        begin
            case (symbol)
                11'b10010011000: decode_kernel = 3;
                11'b10010001100: decode_kernel = 4;
                11'b10001001100: decode_kernel = 5;
                default: decode_kernel = 0;
            endcase
        end
    endfunction
    wire precision_ok = next_bits[23:13] == 11'b10010001100 ||
                        next_bits[23:13] == 11'b10001100100;
    // The Start C word has no proper prefix equal to a suffix.
    // Each zone can therefore contain at most one candidate per row.
    wire [1:0] completes;
    wire [2:0] candidate_kernel = precision_ok ? decode_kernel(next_bits[34:24]) : 0;
    wire candidate_w8 = next_bits[23:13] == 11'b10001100100;
    wire invalid_payload_differs;
    generate if (TRACK_INVALID_PAYLOAD) begin: INVALID_PAYLOAD
        reg [21:0] chosen_invalid;
        always @(posedge i_clk or negedge i_rst_n)
            if (!i_rst_n) chosen_invalid <= 0;
            else if (i_valid && (|completes) && !o_found && candidate_kernel==0)
                chosen_invalid <= next_bits[34:13];
        assign invalid_payload_differs = chosen_invalid != next_bits[34:13];
    end else begin: CONFIGURATION_ONLY
        // The frontend already rejects an invalid first completed barcode.
        assign invalid_payload_differs = 1'b0;
    end endgenerate
    genvar z;
    generate for(z=0;z<2;z=z+1)begin: ZONE
        localparam [5:0] FIRST = z==0 ? 6'd45 : 6'd55;
        localparam [5:0] LAST = z==0 ? 6'd54 : 6'd63;
        wire in_zone = i_col>=FIRST && i_col<=LAST;
        wire hit = in_zone && frame_match;
        wire [3:0] offset = i_col[3:0]-FIRST[3:0];
        reg [3:0] previous_offset;
        reg [21:0] previous_payload;
        reg [3:0] repeats;
        reg seen;
        wire same = repeats!=0 && previous_offset==offset && previous_payload==next_bits[34:13];
        assign completes[z] = hit && same && repeats==9;

        always @(posedge i_clk or negedge i_rst_n) begin
            if(!i_rst_n) begin
                previous_offset<=0;
                previous_payload<=0;
            end else if(i_valid && hit) begin
                previous_offset<=offset;
                previous_payload<=next_bits[34:13];
            end
        end
        always @(posedge i_clk or negedge i_rst_n) begin
            if(!i_rst_n)begin repeats<=0;seen<=0;end
            else if(i_valid && in_zone)begin
                if(hit)begin
                    seen<=1;
                    if(!same)repeats<=1;
                    else if(repeats<10)repeats<=repeats+1'b1;
                end else begin
                    if(i_col==FIRST)seen<=0;
                    if(i_col==LAST && !seen)repeats<=0;
                end
            end
        end
    end endgenerate

    always @(posedge i_clk)
        if(i_valid)shift_bits<=i_col==0 ? {45'b0,i_pixel[0]} : next_bits;

    always @(posedge i_clk or negedge i_rst_n) begin
        if(!i_rst_n)begin
            o_found<=0; o_ambiguous<=0; o_kernel<=0; o_w8<=0;
        end else if(i_valid && (|completes))begin
            if(!o_found)begin
                o_found<=1;
                o_kernel<=candidate_kernel;
                o_w8<=candidate_w8;
            end else if(o_kernel==0 ? invalid_payload_differs :
                        (candidate_kernel!=o_kernel || candidate_w8!=o_w8))o_ambiguous<=1;
        end
    end
endmodule
