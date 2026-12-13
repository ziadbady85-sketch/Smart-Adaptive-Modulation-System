module mux_tx (
    input  signed [7:0] i_in,
    input  signed [7:0] q_in,
    input         [1:0] mux_sel,
    input         [2:0] user_id,
    input         [2:0] m,                // chip index inside the sample
    output reg signed [9:0] i_out,
    output reg signed [9:0] q_out
);
    `include "phase_table.vh"

    wire        [2:0] phase = user_id * m;
    wire signed [7:0] c     = cos_tab(phase);
    wire signed [7:0] s     = sin_tab(phase);

    // complex multiplication (I + jQ) * (c + js)
    wire signed [16:0] fdm_i = i_in * c - q_in * s;
    wire signed [16:0] fdm_q = i_in * s + q_in * c;

    always @(*) begin
        case (mux_sel)
            2'd0: begin                                   // FDM
                i_out = fdm_i >>> 6;                      // divide by 64
                q_out = fdm_q >>> 6;
            end
            2'd1: begin                                   // TDM
                if (m == user_id) begin
                    i_out = i_in * 3;
                    q_out = q_in * 3;
                end else begin
                    i_out = 0;
                    q_out = 0;
                end
            end
            default: begin                                // CDM
                if (^(user_id & m)) begin                 // code chip = -1
                    i_out = -i_in;
                    q_out = -q_in;
                end else begin                            // code chip = +1
                    i_out = i_in;
                    q_out = q_in;
                end
            end
        endcase
    end
endmodule
