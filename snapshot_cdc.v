module snapshot_cdc (
    // clk_a domain (reader)
    input             clk_a,
    input             rst_a,         
    input             req_a,        
    output reg [31:0] bits_a,
    output reg [31:0] errs_a,
    output reg        valid_a,     
    // clk_b domain (counters)
    input             clk_b,
    input             rst_b,        
    input      [31:0] bits_b,
    input      [31:0] errs_b
);
    reg         busy;
    wire        req_b;           
    wire        done_a;             
    reg         ack_b;
    reg  [31:0] hold_bits, hold_errs;

    pulse_sync u_req (
        .clk_src(clk_a), .rst_src(rst_a), .pulse_in(req_a & ~busy),
        .clk_dst(clk_b), .rst_dst(rst_b), .pulse_out(req_b)
    );

    always @(posedge clk_b or posedge rst_b) begin
        if (rst_b) begin
            hold_bits <= 32'd0;
            hold_errs <= 32'd0;
            ack_b     <= 1'b0;
        end else begin
            ack_b <= req_b;
            if (req_b) begin
                hold_bits <= bits_b;
                hold_errs <= errs_b;
            end
        end
    end

    pulse_sync u_ack (
        .clk_src(clk_b), .rst_src(rst_b), .pulse_in(ack_b),
        .clk_dst(clk_a), .rst_dst(rst_a), .pulse_out(done_a)
    );

    always @(posedge clk_a or posedge rst_a) begin
        if (rst_a) begin
            busy    <= 1'b0;
            valid_a <= 1'b0;
            bits_a  <= 32'd0;
            errs_a  <= 32'd0;
        end else begin
            if (req_a & ~busy) begin
                busy    <= 1'b1;
                valid_a <= 1'b0;
            end
            if (done_a) begin
                busy    <= 1'b0;
                valid_a <= 1'b1;
                bits_a  <= hold_bits;
                errs_a  <= hold_errs;
            end
        end
    end
endmodule
