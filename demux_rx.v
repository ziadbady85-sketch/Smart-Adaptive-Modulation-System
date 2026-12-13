module demux_rx (
    input  clk,
    input  rst,
    input  en,                              
    input  signed [13:0] chip_i,
    input  signed [13:0] chip_q,
    input  [1:0] mux_sel,
    input  [2:0] user_id,
    input  [2:0] m,                         
    output reg signed [15:0] sample_i,
    output reg signed [15:0] sample_q,
    output reg sample_valid                 
);
    `include "phase_table.vh"

    wire        [2:0] phase = user_id * m;
    wire signed [7:0] c     = cos_tab(phase);
    wire signed [7:0] s     = sin_tab(phase);

    // contribution of the current chip
    reg signed [23:0] con_i, con_q;

    always @(*) begin
        case (mux_sel)
            2'd0: begin                                   // FDM: chip * conj(carrier)
                con_i = (chip_i * c + chip_q * s) >>> 6;
                con_q = (chip_q * c - chip_i * s) >>> 6;
            end
            2'd1: begin                                   // TDM
                if (m == user_id) begin
                    con_i = (chip_i * 21) >>> 6;          // 21/64 is about 1/3
                    con_q = (chip_q * 21) >>> 6;
                end else begin
                    con_i = 0;
                    con_q = 0;
                end
            end
            default: begin                                // CDM
                if (^(user_id & m)) begin
                    con_i = -chip_i;
                    con_q = -chip_q;
                end else begin
                    con_i = chip_i;
                    con_q = chip_q;
                end
            end
        endcase
    end


    reg signed [23:0] acc_i, acc_q;
    wire signed [23:0] total_i = ((m == 3'd0) ? 24'sd0 : acc_i) + con_i;
    wire signed [23:0] total_q = ((m == 3'd0) ? 24'sd0 : acc_q) + con_q;

    always @(posedge clk) begin
        if (rst) begin
            acc_i <= 0;  acc_q <= 0;
            sample_i <= 0;  sample_q <= 0;
            sample_valid <= 1'b0;
        end else begin
            sample_valid <= en && (m == 3'd7);
            if (en) begin
                acc_i <= total_i;
                acc_q <= total_q;
            end
            if (en && (m == 3'd7)) begin
                if (mux_sel == 2'd1) begin                // TDM: only one chip was used
                    sample_i <= total_i;
                    sample_q <= total_q;
                end else begin                            // FDM / CDM: average of 8 chips
                    sample_i <= total_i >>> 3;
                    sample_q <= total_q >>> 3;
                end
            end
        end
    end
endmodule
