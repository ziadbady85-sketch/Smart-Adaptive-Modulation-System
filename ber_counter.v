module ber_counter (
    input  clk,
    input  rst,
    input  sym_end,                 
    input  [3:0] tx_data,           
    input  [1:0] tx_mod,            
    input  [3:0] rx_data,
    input  rx_valid,
    output reg [31:0] total_bits,
    output reg [31:0] total_errors
);
    reg [3:0] ref_data;
    reg [1:0] ref_mod;

    always @(posedge clk) begin
        if (rst) begin
            ref_data <= 4'd0;
            ref_mod  <= 2'd0;
        end else if (sym_end) begin
            ref_data <= tx_data;
            ref_mod  <= tx_mod;
        end
    end

    reg [2:0] nbits;
    reg [3:0] mask;
    wire [3:0] diff = (ref_data ^ rx_data) & mask;

    always @(*) begin
        case (ref_mod)
            2'd0:    begin nbits = 3'd3; mask = 4'b0111; end   // 8-FSK
            2'd1:    begin nbits = 3'd1; mask = 4'b0001; end   // BPSK
            2'd2:    begin nbits = 3'd2; mask = 4'b0011; end   // QPSK
            default: begin nbits = 3'd4; mask = 4'b1111; end   // 16-QAM
        endcase
    end

    always @(posedge clk) begin
        if (rst) begin
            total_bits   <= 32'd0;
            total_errors <= 32'd0;
        end else if (rx_valid) begin
            total_bits   <= total_bits + nbits;
            total_errors <= total_errors + diff[0] + diff[1] + diff[2] + diff[3];
        end
    end
endmodule
