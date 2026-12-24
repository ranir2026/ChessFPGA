module pin_ray #(
    parameter integer STEP = 1, // bit distance of one square along this line
    parameter         LEFT = 1, // 1 = toward higher bits, 0 = toward lower bits
    parameter [63:0] M1 = 64'hFFFF_FFFF_FFFF_FFFF,
    parameter [63:0] M2 = 64'hFFFF_FFFF_FFFF_FFFF,
    parameter [63:0] M4 = 64'hFFFF_FFFF_FFFF_FFFF
) (
    input wire [63:0] king,
    input wire [63:0] enemy_all, // all enemy pieces
    input wire [63:0] own_all, // all of our pieces
    input wire [63:0] enemy_slider, // enemy pieces that attack along this kind of line (rooks+queens or bishops+queens)

    output wire [63:0] reach, // squares from the king along this line, up to and including the first enemy piece
    output wire [63:0] check_line, // that enemy piece, if it is a slider with nothing of ours in between (a check)
    output wire [63:0] pinned, // our single piece between the king and that slider (0 if none)
    output wire [63:0] pin_reach // squares that piece may move to: along the line, up to the slider
);

    /*
    one walk out from the king that passes over empty squares and our own pieces, and stops at the first enemy piece
      - nothing of ours in between, enemy slider at the end -> check
      - exactly one of ours in between, enemy slider at the end -> that piece is pinned
    our pieces are passable here, so the walk only needs one pass
    */

    ray_fill #(.STEP(STEP), .LEFT(LEFT), .M1(M1), .M2(M2), .M4(M4)) walk (
        .start(king), .empty(~enemy_all), .attacks(reach)
    );

    wire [63:0] hit = reach & enemy_all; // the enemy piece that ends the walk (at most one bit)
    wire [63:0] between = reach & own_all; // our pieces between the king and that enemy piece
    wire one_between = (between != 64'd0) && ((between & (between - 64'd1)) == 64'd0);
    wire slider_hit = (hit & enemy_slider) != 64'd0;

    assign check_line = (between == 64'd0) ? (hit & enemy_slider) : 64'd0;
    assign pinned = (one_between && slider_hit) ? between : 64'd0;
    assign pin_reach = (one_between && slider_hit) ? reach : 64'd0;

endmodule
