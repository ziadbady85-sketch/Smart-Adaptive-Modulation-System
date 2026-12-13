`timescale 1ns/1ps
module tb_adaptive_system;
    reg  clk_a = 1'b0;
    reg  clk_b = 1'b0;
    reg  rst   = 1'b1;
    real half_b = 3.5;                                      // half period of clk_b in ns
    always #5 clk_a = ~clk_a;                               // 100 MHz (period 10 ns)
    always #(half_b) clk_b = ~clk_b;                        // 143 MHz (period 7 ns), asynchronous to clk_a

    // ---- scenario controls
    reg [4:0] snr_db    = 5'd0;
    reg [7:0] speed_kmh = 8'd30;
    reg [3:0] n_users   = 4'd1;
    reg       force_en  = 1'b0;
    reg [1:0] force_mod = 2'd0;

    // ---- wires
    wire signed [9:0]  tx_chip_i, tx_chip_q;
    wire signed [13:0] rx_chip_i, rx_chip_q;
    wire signed [13:0] oth_i, oth_q;
    wire        tx_en;
    wire [5:0]  tx_cnt;
    wire [1:0]  tx_mod_sel, tx_mux_sel;
    reg         snap_req = 1'b0;                            // request to read the BER counters
    wire [31:0] stat_bits, stat_errors;
    wire        stat_valid;
    wire [31:0] rx_total_bits, rx_total_errors;             // clk_b domain (used only for the CSV log)

    adaptive_system_top dut (
        .clk_a(clk_a), .clk_b(clk_b), .rst(rst),
        .snr_db(snr_db), .speed_kmh(speed_kmh), .n_users(n_users),
        .force_en(force_en), .force_mod(force_mod),
        .tx_chip_i(tx_chip_i), .tx_chip_q(tx_chip_q),
        .rx_chip_i(rx_chip_i), .rx_chip_q(rx_chip_q),
        .tx_en(tx_en), .tx_cnt(tx_cnt), .tx_mod_sel(tx_mod_sel), .tx_mux_sel(tx_mux_sel),
        .snap_req(snap_req), .stat_bits(stat_bits), .stat_errors(stat_errors), .stat_valid(stat_valid),
        .rx_total_bits(rx_total_bits), .rx_total_errors(rx_total_errors)
    );

    other_users others (
        .clk(clk_a), .en(tx_en), .cnt(tx_cnt), .mux_sel(tx_mux_sel), .n_users(n_users),
        .sum_i(oth_i), .sum_q(oth_q)
    );

    reg signed [13:0] noise_i = 14'sd0;
    reg signed [13:0] noise_q = 14'sd0;
    assign rx_chip_i = tx_chip_i + oth_i + noise_i;
    assign rx_chip_q = tx_chip_q + oth_q + noise_q;

    real sigma = 0.0;
    real u1, u2, r;
    always @(negedge clk_a) begin                            // Gaussian noise (Box-Muller)
        u1 = (({$random} % 1000000) + 1) / 1000001.0;
        u2 = (({$random} % 1000000) + 1) / 1000001.0;
        r  = sigma * $sqrt(-2.0 * $ln(u1));
        noise_i <= $rtoi(r * $cos(6.283185307 * u2));
        noise_q <= $rtoi(r * $sin(6.283185307 * u2));
    end

    integer fd_seg, fd_frm;                         // file handles
    reg        part_b     = 1'b0;                   // 0 = part A, 1 = part B
    reg        log_en     = 1'b0;                   // log every symbol (part A only)
    reg        prev_valid = 1'b0;
    reg [31:0] last_bits  = 32'd0;
    reg [31:0] last_errs  = 32'd0;
    integer    frame_no   = 0;
    reg [1:0]  mux_ref    = 2'd0;                   // multiplexing of the symbol that was just decoded

    always @(posedge clk_b) begin                   // clk_b domain: it watches the receiver
        if (dut.valid_b && dut.cnt_b == 6'd63) mux_ref <= dut.mux_b;
        prev_valid <= dut.rx_valid;
        if (log_en && prev_valid) begin
            $fdisplay(fd_frm, "%0d,%0d,%0d,%0d,%0d,%0d,%0d,%e", frame_no, snr_db, n_users,
                      dut.u_ber.ref_mod, mux_ref, rx_total_bits - last_bits, rx_total_errors - last_errs,
                      (rx_total_errors * 1.0) / rx_total_bits);
            frame_no = frame_no + 1;
        end
        if (prev_valid) begin
            last_bits <= rx_total_bits;
            last_errs <= rx_total_errors;
        end
    end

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

    task read_counters;
        output [31:0] b;
        output [31:0] e;
        begin
            @(posedge clk_a);
            snap_req <= 1'b1;                                // 1-clock request pulse
            @(posedge clk_a);
            snap_req <= 1'b0;
            @(posedge clk_a);
            while (!stat_valid) @(posedge clk_a);            // wait for the acknowledge
            b = stat_bits;
            e = stat_errors;
        end
    endtask

    task run_segment;
        input integer snr;
        input integer users;
        input integer nsym;
        reg [31:0] b0, e0, b1, e1, bits, errs;
        begin
            snr_db  = snr;
            n_users = users;
            sigma   = 362.04 * $pow(10.0, -snr / 20.0);
            repeat (3 * 64) @(posedge clk_a);                // let the new settings reach the receiver
            read_counters(b0, e0);
            repeat (nsym * 64) @(posedge clk_a);
            read_counters(b1, e1);
            bits = b1 - b0;
            errs = e1 - e0;

            if (bits == 0 || (^errs === 1'bx)) begin
                $display("ERROR: no valid bits received (bits=%0d). Check the design / connections.", bits);
                $fclose(fd_seg);
                $fclose(fd_frm);
                $finish;
            end
            $display(" %3d dB  %0d users   %s   %s   bits=%7d  errors=%6d   BER=%e",
                     snr, users, mod_name(tx_mod_sel), mux_name(tx_mux_sel), bits, errs, (errs * 1.0) / bits);
            $fdisplay(fd_seg, "%0d,%0d,%0d,%0d,%0d,%0d,%0d,%e", part_b, snr, users, tx_mod_sel, tx_mux_sel,
                      bits, errs, (errs * 1.0) / bits);
        end
    endtask

    integer nsym_a, nsym_b;
    integer us, sn, md;

    initial begin
        if ($test$plusargs("dump")) begin
            $dumpfile("adaptive.vcd");
            $dumpvars(0, tb_adaptive_system);
        end
        nsym_a = 2000;
        nsym_b = 4000;
        if ($test$plusargs("quick")) begin
            nsym_a = 300;
            nsym_b = 500;
        end

        fd_seg = $fopen("results_segments.csv", "w");
        fd_frm = $fopen("results_frames.csv", "w");
        $fdisplay(fd_seg, "part,snr_db,users,mod_sel,mux_sel,bits,errors,ber");
        $fdisplay(fd_frm, "frame,snr_db,users,mod_sel,mux_sel,bits,errors,cum_ber");

        if ($value$plusargs("half_b=%f", half_b)) ;           // optional: change the clk_b speed
        $display("clk_a period = 10.0 ns , clk_b period = %0.1f ns", 2.0 * half_b);

        repeat (5) @(posedge clk_a);
        #2 rst = 1'b0;                                        // reset released at a random moment (not on an edge)

        $display("");
        $display("=== Part A : adaptive scenario (decision engine active) ===");
        force_en = 1'b0;
        log_en   = 1'b1;
        for (us = 0; us < 4; us = us + 1)
            for (sn = 0; sn <= 30; sn = sn + 5)
                run_segment(sn, (us == 0) ? 1 : (us == 1) ? 3 : (us == 2) ? 5 : 8, nsym_a);

        $display("");
        $display("=== Part B : each modulation alone (forced), 1 user ===");
        log_en   = 1'b0;
        part_b   = 1'b1;
        force_en = 1'b1;
        for (md = 0; md < 4; md = md + 1) begin
            force_mod = md;
            if (md == 0) begin run_segment(0, 1, nsym_b); run_segment(3, 1, nsym_b); run_segment(6, 1, nsym_b); run_segment(9, 1, nsym_b); end
            if (md == 1) begin run_segment(0, 1, nsym_b); run_segment(3, 1, nsym_b); run_segment(6, 1, nsym_b); run_segment(9, 1, nsym_b); end
            if (md == 2) begin run_segment(0, 1, nsym_b); run_segment(3, 1, nsym_b); run_segment(6, 1, nsym_b); run_segment(9, 1, nsym_b); end
            if (md == 3) begin run_segment(6, 1, nsym_b); run_segment(10, 1, nsym_b); run_segment(14, 1, nsym_b); run_segment(18, 1, nsym_b); end
            $display("");
        end
        $fclose(fd_seg);
        $fclose(fd_frm);
        $display("CSV files written: results_segments.csv , results_frames.csv");
        $finish;
    end

    
    initial begin
        #1;                                              // wait until nsym_a / nsym_b are set
        #( 2 * ((28 * (3 + nsym_a) + 16 * (3 + nsym_b)) * 64 * 10) );
        $display("TIMEOUT: the simulation did not finish in time. Something is wrong.");
        $fclose(fd_seg);
        $fclose(fd_frm);
        $finish;
    end
endmodule
