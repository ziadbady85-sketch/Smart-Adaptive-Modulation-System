module async_fifo #(
    parameter DW = 42,               
    parameter AW = 3                 
) (
    // write side
    input               wclk,
    input               wrst,        
    input               winc,        
    input      [DW-1:0] wdata,
    output reg          wfull,
    // read side
    input               rclk,
    input               rrst,        
    input               rinc,        
    output     [DW-1:0] rdata,
    output reg          rempty
);
    reg [DW-1:0] mem [0:(1 << AW) - 1];

    reg  [AW:0] wbin, wgray;         
    reg  [AW:0] rbin, rgray;        
    wire [AW:0] rgray_w;             
    wire [AW:0] wgray_r;             


    wire [AW:0] wbin_next  = wbin + {{AW{1'b0}}, (winc & ~wfull)};
    wire [AW:0] wgray_next = (wbin_next >> 1) ^ wbin_next;

    wire        wfull_next = (wgray_next == {~rgray_w[AW:AW-1], rgray_w[AW-2:0]});

    always @(posedge wclk or posedge wrst) begin
        if (wrst) begin
            wbin  <= 0;
            wgray <= 0;
            wfull <= 1'b0;
        end else begin
            wbin  <= wbin_next;
            wgray <= wgray_next;
            wfull <= wfull_next;
        end
    end

    always @(posedge wclk) begin
        if (winc & ~wfull)
            mem[wbin[AW-1:0]] <= wdata;
    end

    sync_2ff #(.W(AW + 1)) u_sync_r2w (
        .clk(wclk), .rst(wrst), .d(rgray), .q(rgray_w)
    );


    wire [AW:0] rbin_next  = rbin + {{AW{1'b0}}, (rinc & ~rempty)};
    wire [AW:0] rgray_next = (rbin_next >> 1) ^ rbin_next;

    wire        rempty_next = (rgray_next == wgray_r);

    always @(posedge rclk or posedge rrst) begin
        if (rrst) begin
            rbin   <= 0;
            rgray  <= 0;
            rempty <= 1'b1;
        end else begin
            rbin   <= rbin_next;
            rgray  <= rgray_next;
            rempty <= rempty_next;
        end
    end

    assign rdata = mem[rbin[AW-1:0]];

    sync_2ff #(.W(AW + 1)) u_sync_w2r (
        .clk(rclk), .rst(rrst), .d(wgray), .q(wgray_r)
    );
endmodule
