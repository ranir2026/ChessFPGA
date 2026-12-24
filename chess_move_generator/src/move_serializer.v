module move_serializer (
    input wire clk, // clock
    input wire rst, // synchronous reset, active high
    input wire start, // load a new source square and target set (ignored while busy)
    input wire [63:0] targets, // destination squares
    input wire [5:0] from, 
    input wire [3:0] kind, // move kind - quiet, capture, etc
    input wire move_ready, // consumer accepts the current move
    
    output wire move_valid,   // a move is on move_data
    output wire [15:0] move_data, // {kind, to, from}
    output wire done // one-cycle pulse after the last move is accepted (or on an empty set)
);

    /*
    Each accepted move clears the lowest set bit of remaining (remaining & (remaining - 1))
    The lowest set bit is found by a priority scan, which synthesizes to a priority encoder
    */

    reg [63:0] remaining; // set of target squares not yet sent
    reg [5:0] src; // source square for the whole list
    reg [3:0] kmove; // move kind
    reg busy; // a move is currently on move_data
    reg done_r; // one-cycle pulse when the list finishes

    reg [5:0] to_sq; // index of the lowest set bit of remaining
    integer i;

    // scan from high to low so the lowest set bit is written last and wins
    always @* begin
        to_sq = 6'd0;
        for (i = 63; i >= 0; i = i - 1)
            if (remaining[i]) to_sq = i[5:0];
    end

    assign move_valid = busy;
    assign move_data = {kmove, to_sq, src};
    assign done = done_r;

    always @(posedge clk) begin // run every clock tick
        done_r <= 1'b0;
        if (rst) begin
            // run at same time
            busy <= 1'b0;
            remaining <= 64'd0;
        end else if (!busy) begin
            // parallelism
            if (start) begin
                remaining <= targets;
                src <= from;
                kmove <= kind;
                busy <= (targets != 64'd0);
                done_r <= (targets == 64'd0); // an empty target set finishes immediately
            end
        end else if (move_ready) begin
            remaining <= remaining & (remaining - 64'd1); // clear the lowest set bit
            if ((remaining & (remaining - 64'd1)) == 64'd0) begin
                busy <= 1'b0;
                done_r <= 1'b1;
            end
        end
    end

endmodule
