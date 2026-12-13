module pulse_sync (
    input  clk_src,
    input  rst_src,                  
    input  pulse_in,                
    input  clk_dst,
    input  rst_dst,                  
    output pulse_out                 
);
    reg toggle_src;                  
    reg toggle_dst_d;
    wire toggle_dst;

    always @(posedge clk_src or posedge rst_src) begin
        if (rst_src)
            toggle_src <= 1'b0;
        else if (pulse_in)
            toggle_src <= ~toggle_src;
    end

    sync_2ff #(.W(1)) u_sync (
        .clk(clk_dst), .rst(rst_dst), .d(toggle_src), .q(toggle_dst)
    );

    always @(posedge clk_dst or posedge rst_dst) begin
        if (rst_dst)
            toggle_dst_d <= 1'b0;
        else
            toggle_dst_d <= toggle_dst;
    end

    assign pulse_out = toggle_dst ^ toggle_dst_d;   // edge detector
endmodule
