module reset_sync (
    input  clk,                     
    input  rst_async,                
    output rst_out                   
);
    reg ff1, ff2;

    always @(posedge clk or posedge rst_async) begin
        if (rst_async) begin
            ff1 <= 1'b1;             // assert at once
            ff2 <= 1'b1;
        end else begin
            ff1 <= 1'b0;             // release after two clock edges
            ff2 <= ff1;
        end
    end

    assign rst_out = ff2;
endmodule
