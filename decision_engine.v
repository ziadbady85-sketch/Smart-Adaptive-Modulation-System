module decision_engine (
    input      [4:0] snr_db,       // SNR in dB (0..31)
    input      [7:0] speed_kmh,    // user speed
    input      [3:0] n_users,      // number of active users (1..8)
    output reg [1:0] mod_sel,
    output reg [1:0] mux_sel
);
    // thresholds (dB)
    localparam T1 = 5;
    localparam T2 = 12;
    localparam T3 = 20;

    integer snr_eff;

    always @(*) begin

        snr_eff = snr_db;
        if (speed_kmh >= 60)
            snr_eff = snr_eff - 3;

        // modulation depends on the SNR
        if      (snr_eff < T1) mod_sel = 2'd0;   // 8-FSK
        else if (snr_eff < T2) mod_sel = 2'd1;   // BPSK
        else if (snr_eff < T3) mod_sel = 2'd2;   // QPSK
        else                   mod_sel = 2'd3;   // 16-QAM


        if      (snr_eff < T1)  mux_sel = 2'd2;  // low SNR -> CDM (processing gain)
        else if (n_users <= 2)  mux_sel = 2'd0;  // 1-2 users -> FDM
        else if (n_users <= 4)  mux_sel = 2'd1;  // 3-4 users -> TDM
        else                    mux_sel = 2'd2;  // 5+ users  -> CDM
    end
endmodule
