`timescale 1ns/1ps
module tb_decision_engine;
    reg  [4:0] snr_db;
    reg  [7:0] speed_kmh;
    reg  [3:0] n_users;
    wire [1:0] mod_sel, mux_sel;

    decision_engine dut (.snr_db(snr_db), .speed_kmh(speed_kmh), .n_users(n_users),
                         .mod_sel(mod_sel), .mux_sel(mux_sel));

    function [47:0] mod_name (input [1:0] m);
        case (m)
            2'd0:    mod_name = "8-FSK ";
            2'd1:    mod_name = "BPSK  ";
            2'd2:    mod_name = "QPSK  ";
            default: mod_name = "16-QAM";
        endcase
    endfunction

    function [23:0] mux_name (input [1:0] m);
        case (m)
            2'd0:    mux_name = "FDM";
            2'd1:    mux_name = "TDM";
            default: mux_name = "CDM";
        endcase
    endfunction

    integer s, u;
    initial begin
        speed_kmh = 30;
        $display("speed = 30 km/h");
        $display(" SNR  users  modulation  mux");
        for (u = 1; u <= 8; u = u + 1) begin
            if (u == 1 || u == 3 || u == 5 || u == 8) begin
                for (s = 0; s <= 30; s = s + 5) begin
                    snr_db = s;  n_users = u;
                    #1;
                    $display(" %2d    %0d     %s      %s", s, u, mod_name(mod_sel), mux_name(mux_sel));
                end
                $display("");
            end
        end
        // fast user: 3 dB margin
        speed_kmh = 80;  n_users = 1;
        $display("speed = 80 km/h  (3 dB margin), 1 user");
        for (s = 0; s <= 30; s = s + 5) begin
            snr_db = s;
            #1;
            $display(" %2d    1     %s      %s", s, mod_name(mod_sel), mux_name(mux_sel));
        end
        $finish;
    end

    initial begin
        #1000000;
        $display("TIMEOUT: the simulation did not finish in time.");
        $finish;
    end
endmodule
