function signed [7:0] cos_tab (input [2:0] p);
    begin
        case (p)
            3'd0:    cos_tab =  64;
            3'd1:    cos_tab =  45;
            3'd2:    cos_tab =   0;
            3'd3:    cos_tab = -45;
            3'd4:    cos_tab = -64;
            3'd5:    cos_tab = -45;
            3'd6:    cos_tab =   0;
            default: cos_tab =  45;   // 3'd7
        endcase
    end
endfunction

function signed [7:0] sin_tab (input [2:0] p);
    begin
        case (p)
            3'd0:    sin_tab =   0;
            3'd1:    sin_tab =  45;
            3'd2:    sin_tab =  64;
            3'd3:    sin_tab =  45;
            3'd4:    sin_tab =   0;
            3'd5:    sin_tab = -45;
            3'd6:    sin_tab = -64;
            default: sin_tab = -45;   // 3'd7
        endcase
    end
endfunction
