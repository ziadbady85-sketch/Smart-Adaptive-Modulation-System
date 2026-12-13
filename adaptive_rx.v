module adaptive_rx (
    input  clk,
    input  rst,
    input  en,                      // 1 = chip_i / chip_q / cnt / mod_sel / mux_sel are valid
    input  signed [13:0] chip_i,
    input  signed [13:0] chip_q,
    input  [5:0] cnt,
    input  [1:0] mod_sel,
    input  [1:0] mux_sel,
    input  [2:0] user_id,
    output [3:0] rx_data,
    output       rx_valid
);
    wire signed [15:0] s_i, s_q;
    wire s_valid;

    demux_rx u_demux (
        .clk(clk), .rst(rst), .en(en),
        .chip_i(chip_i), .chip_q(chip_q),
        .mux_sel(mux_sel), .user_id(user_id), .m(cnt[2:0]),
        .sample_i(s_i), .sample_q(s_q), .sample_valid(s_valid)
    );

    demodulator u_demod (
        .clk(clk), .rst(rst),
        .sample_i(s_i), .sample_q(s_q), .sample_valid(s_valid),
        .mod_sel(mod_sel),
        .rx_data(rx_data), .rx_valid(rx_valid)
    );
endmodule
