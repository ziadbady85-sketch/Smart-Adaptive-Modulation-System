module sync_2ff #(
    parameter W = 1                
) (
    input              clk,        
    input              rst,  
    input      [W-1:0] d,       
    output     [W-1:0] q            
);
    reg [W-1:0] ff1, ff2;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            ff1 <= {W{1'b0}};
            ff2 <= {W{1'b0}};
        end else begin
            ff1 <= d;                
            ff2 <= ff1;            
        end
    end

    assign q = ff2;
endmodule
