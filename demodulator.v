module demodulator (
    input  clk,
    input  rst,
    input  signed [15:0] sample_i,
    input  signed [15:0] sample_q,
    input  sample_valid,
    input  [1:0] mod_sel,
    output reg [3:0] rx_data,
    output reg rx_valid                     // 1 clock pulse when rx_data is new
);
    `include "phase_table.vh"

    reg [2:0] k;                            // sample index inside the symbol
    reg [1:0] mod_lat;                      // modulation of the symbol being received
    reg       done;                         // 1 clock after the last sample
    reg signed [23:0] acc_re [0:7];         // correlator outputs
    reg signed [23:0] acc_im [0:7];

    integer ti, tj;
    reg [2:0] p;
    integer d_re, d_im;
    integer best, e, e_best, xi, xq;

    always @(posedge clk) begin
        if (rst) begin
            k <= 3'd0;
            done <= 1'b0;
            mod_lat <= 2'd0;
            for (ti = 0; ti < 8; ti = ti + 1) begin
                acc_re[ti] <= 0;
                acc_im[ti] <= 0;
            end
        end else begin
            done <= sample_valid && (k == 3'd7);
            if (sample_valid) begin
                k <= k + 1'b1;
                if (k == 3'd0) mod_lat <= mod_sel;
                for (ti = 0; ti < 8; ti = ti + 1) begin
                    p    = ti * k;                              // phase = tone * sample index (mod 8)
                    d_re = (sample_i * cos_tab(p) + sample_q * sin_tab(p)) >>> 6;
                    d_im = (sample_q * cos_tab(p) - sample_i * sin_tab(p)) >>> 6;
                    acc_re[ti] <= (k == 3'd0) ? d_re : acc_re[ti] + d_re;
                    acc_im[ti] <= (k == 3'd0) ? d_im : acc_im[ti] + d_im;
                end
            end
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            rx_data  <= 4'd0;
            rx_valid <= 1'b0;
        end else begin
            rx_valid <= done;
            if (done) begin
                case (mod_lat)
                    2'd0: begin                                 // 8-FSK: largest energy
                        best   = 0;
                        e_best = acc_re[0] * acc_re[0] + acc_im[0] * acc_im[0];
                        for (tj = 1; tj < 8; tj = tj + 1) begin
                            e = acc_re[tj] * acc_re[tj] + acc_im[tj] * acc_im[tj];
                            if (e > e_best) begin
                                e_best = e;
                                best   = tj;
                            end
                        end
                        rx_data <= best;
                    end
                    2'd1: begin                                 // BPSK: sign of I
                        rx_data <= {3'b000, (acc_re[0] < 0)};
                    end
                    2'd2: begin                                 // QPSK: sign of I and Q
                        rx_data <= {2'b00, (acc_re[0] < 0), (acc_im[0] < 0)};
                    end
                    default: begin                              // 16-QAM
                        xi = acc_re[0];                         // 320 = 8 samples * 40 (boundary between 20 and 60)
                        xq = acc_im[0];
                        rx_data <= { (xi >= 0), (((xi < 0) ? -xi : xi) < 320),
                                     (xq >= 0), (((xq < 0) ? -xq : xq) < 320) };
                    end
                endcase
            end
        end
    end
endmodule
