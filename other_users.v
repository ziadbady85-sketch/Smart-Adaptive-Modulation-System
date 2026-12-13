module other_users (
    input  clk,                            // clk_a (transmitter clock)
    input  en,                             // 1 = the transmitter is running (it stops when the FIFO is full)
    input  [5:0] cnt,
    input  [1:0] mux_sel,
    input  [3:0] n_users,
    output reg signed [13:0] sum_i,
    output reg signed [13:0] sum_q
);
    wire signed [69:0] ci_flat;            // 7 users x 10 bits
    wire signed [69:0] cq_flat;

    genvar j;
    generate
        for (j = 0; j < 7; j = j + 1) begin : gen_user
            localparam [2:0] UID = (j == 0) ? 3'd0 : (j + 1);   // 0,2,3,4,5,6,7

            reg [1:0] rnd = 2'b00;                              // random symbol, new every 64 clocks
            always @(posedge clk)
                if (en && cnt == 6'd63) rnd <= $random;

            wire signed [7:0] si = rnd[1] ? -45 : 45;
            wire signed [7:0] sq = rnd[0] ? -45 : 45;
            wire signed [9:0] oi, oq;

            mux_tx u_mux (
                .i_in(si), .q_in(sq), .mux_sel(mux_sel),
                .user_id(UID), .m(cnt[2:0]),
                .i_out(oi), .q_out(oq)
            );

            wire active = ((j + 1) < n_users);
            assign ci_flat[10*j +: 10] = active ? oi : 10'sd0;
            assign cq_flat[10*j +: 10] = active ? oq : 10'sd0;
        end
    endgenerate

    integer k;
    integer acc_i, acc_q;
    always @(*) begin
        acc_i = 0;
        acc_q = 0;
        for (k = 0; k < 7; k = k + 1) begin
            acc_i = acc_i + $signed(ci_flat[10*k +: 10]);
            acc_q = acc_q + $signed(cq_flat[10*k +: 10]);
        end
        sum_i = acc_i;
        sum_q = acc_q;
    end
endmodule
