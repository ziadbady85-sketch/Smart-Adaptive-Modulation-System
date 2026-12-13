module modulator (
    input  [1:0] mod_sel,
    input  [3:0] data,
    input  [2:0] n,                       // sample index inside the symbol
    output reg signed [7:0] i_out,
    output reg signed [7:0] q_out
);
    `include "phase_table.vh"

    // Gray code: 00 -> -60, 01 -> -20, 11 -> +20, 10 -> +60
    function signed [7:0] qam_level (input [1:0] b);
        begin
            case (b)
                2'b00:   qam_level = -60;
                2'b01:   qam_level = -20;
                2'b11:   qam_level =  20;
                default: qam_level =  60;   // 2'b10
            endcase
        end
    endfunction

    wire [2:0] phase = data[2:0] * n;       // tone k = data[2:0], phase = k*n (mod 8)

    always @(*) begin
        case (mod_sel)
            2'd0: begin                                   // 8-FSK
                i_out = cos_tab(phase);
                q_out = sin_tab(phase);
            end
            2'd1: begin                                   // BPSK
                i_out = data[0] ? -64 : 64;
                q_out = 0;
            end
            2'd2: begin                                   // QPSK
                i_out = data[1] ? -45 : 45;
                q_out = data[0] ? -45 : 45;
            end
            default: begin                                // 16-QAM
                i_out = qam_level(data[3:2]);
                q_out = qam_level(data[1:0]);
            end
        endcase
    end
endmodule
