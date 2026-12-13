
module adaptive_system_top (
    input  clk_a,                       
    input  clk_b,                       
    input  rst,                         

    input  [4:0] snr_db,
    input  [7:0] speed_kmh,
    input  [3:0] n_users,

    input  force_en,
    input  [1:0] force_mod,

    output signed [9:0]  tx_chip_i,
    output signed [9:0]  tx_chip_q,
    input  signed [13:0] rx_chip_i,
    input  signed [13:0] rx_chip_q,

    output tx_en,
    output [5:0] tx_cnt,
    output [1:0] tx_mod_sel,
    output [1:0] tx_mux_sel,

    input  snap_req,
    output [31:0] stat_bits,
    output [31:0] stat_errors,
    output stat_valid,

    output [31:0] rx_total_bits,
    output [31:0] rx_total_errors
);
    localparam [2:0] MY_USER = 3'd1;         

    wire rst_a, rst_b;
    reset_sync u_rst_a (.clk(clk_a), .rst_async(rst), .rst_out(rst_a));
    reset_sync u_rst_b (.clk(clk_b), .rst_async(rst), .rst_out(rst_b));

    wire [1:0] dec_mod, dec_mux;
    wire [3:0] tx_data;
    wire       fifo_full;

    decision_engine u_dec (
        .snr_db(snr_db), .speed_kmh(speed_kmh), .n_users(n_users),
        .mod_sel(dec_mod), .mux_sel(dec_mux)
    );

    assign tx_en = ~fifo_full;               

    adaptive_tx u_tx (
        .clk(clk_a), .rst(rst_a), .en(tx_en),
        .mod_sel_in(force_en ? force_mod : dec_mod),
        .mux_sel_in(dec_mux),
        .user_id(MY_USER),
        .cnt(tx_cnt), .mod_sel(tx_mod_sel), .mux_sel(tx_mux_sel), .data(tx_data),
        .chip_i(tx_chip_i), .chip_q(tx_chip_q)
    );

    wire [41:0] fifo_wdata = {tx_cnt, tx_mod_sel, tx_mux_sel, tx_data, rx_chip_q, rx_chip_i};
    wire [41:0] fifo_rdata;
    wire        fifo_empty;

    async_fifo #(.DW(42), .AW(3)) u_fifo (
        .wclk(clk_a), .wrst(rst_a), .winc(tx_en), .wdata(fifo_wdata), .wfull(fifo_full),
        .rclk(clk_b), .rrst(rst_b), .rinc(~fifo_empty), .rdata(fifo_rdata), .rempty(fifo_empty)
    );

    reg         valid_b;                      
    reg  [41:0] word_b;

    always @(posedge clk_b) begin
        if (rst_b) begin
            valid_b <= 1'b0;
            word_b  <= 42'd0;
        end else begin
            valid_b <= ~fifo_empty;
            if (~fifo_empty)
                word_b <= fifo_rdata;
        end
    end

    wire signed [13:0] chip_i_b = word_b[13:0];
    wire signed [13:0] chip_q_b = word_b[27:14];
    wire        [3:0]  data_b   = word_b[31:28];
    wire        [1:0]  mux_b    = word_b[33:32];
    wire        [1:0]  mod_b    = word_b[35:34];
    wire        [5:0]  cnt_b    = word_b[41:36];

    wire [3:0] rx_data;
    wire       rx_valid;

    adaptive_rx u_rx (
        .clk(clk_b), .rst(rst_b), .en(valid_b),
        .chip_i(chip_i_b), .chip_q(chip_q_b),
        .cnt(cnt_b), .mod_sel(mod_b), .mux_sel(mux_b),
        .user_id(MY_USER),
        .rx_data(rx_data), .rx_valid(rx_valid)
    );

    ber_counter u_ber (
        .clk(clk_b), .rst(rst_b),
        .sym_end(valid_b && (cnt_b == 6'd63)),
        .tx_data(data_b), .tx_mod(mod_b),
        .rx_data(rx_data), .rx_valid(rx_valid),
        .total_bits(rx_total_bits), .total_errors(rx_total_errors)
    );

    snapshot_cdc u_snap (
        .clk_a(clk_a), .rst_a(rst_a), .req_a(snap_req),
        .bits_a(stat_bits), .errs_a(stat_errors), .valid_a(stat_valid),
        .clk_b(clk_b), .rst_b(rst_b),
        .bits_b(rx_total_bits), .errs_b(rx_total_errors)
    );
endmodule
