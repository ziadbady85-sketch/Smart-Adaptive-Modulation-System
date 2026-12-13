module adaptive_tx (
    input        clk,
    input        rst,
    input        en,                
    input  [1:0] mod_sel_in,       
    input  [1:0] mux_sel_in,
    input  [2:0] user_id,
    output reg [5:0] cnt,           
    output reg [1:0] mod_sel,       
    output reg [1:0] mux_sel,
    output reg [3:0] data,          
    output signed [9:0] chip_i,
    output signed [9:0] chip_q
);
    reg [15:0] lfsr;                
    wire signed [7:0] s_i, s_q;     

    always @(posedge clk) begin
        if (rst) begin
            cnt     <= 6'd0;
            lfsr    <= 16'hACE1;
            data    <= 4'd0;
            mod_sel <= 2'd0;
            mux_sel <= 2'd0;
        end else if (en) begin
            cnt  <= cnt + 1'b1;                                             
            lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]}; // x^16+x^14+x^13+x^11+1
            if (cnt == 6'd63) begin                  
                data    <= lfsr[3:0];
                mod_sel <= mod_sel_in;
                mux_sel <= mux_sel_in;
            end
        end
    end

    modulator u_mod (
        .mod_sel(mod_sel), .data(data), .n(cnt[5:3]),
        .i_out(s_i), .q_out(s_q)
    );

    mux_tx u_mux (
        .i_in(s_i), .q_in(s_q), .mux_sel(mux_sel),
        .user_id(user_id), .m(cnt[2:0]),
        .i_out(chip_i), .q_out(chip_q)
    );
endmodule
