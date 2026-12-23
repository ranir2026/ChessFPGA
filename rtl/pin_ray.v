module pin_ray #(
    parameter integer STEP = 1, // bit distance of one square along this line
    parameter         LEFT = 1, // 1 = toward higher bits, 0 = toward lower bits
    parameter [63:0] M1 = 64'hFFFF_FFFF_FFFF_FFFF,
    parameter [63:0] M2 = 64'hFFFF_FFFF_FFFF_FFFF,
    parameter [63:0] M4 = 64'hFFFF_FFFF_FFFF_FFFF
) (
    input wire [63:0] king,
    input wire [63:0] occ,
    input wire [63:0] own_all, // all of our pieces
    input wire [63:0] enemy_slider, // enemy pieces that attack along this kind of line (rooks+queens or bishops+queens)
    
    output wire [63:0] reach, // squares from the king along this line, up to and including the first blocker
    output wire [63:0] check_line, // the first blocker, if it is an enemy slider (a check along this line)
    output wire [63:0] pinned, // our piece on this line that is pinned to the king (0 if none)
    output wire [63:0] pin_reach // squares that pinned piece may move to: along the line, up to the pinner
);

    /*
    Walk one line out from the king and look at the first two pieces on it
      - first blocker is an enemy slider -> enemy gives check
      - first blocker is ours, second is an enemy -> blocker is pinned to the king
    The second walk runs with the first blocker treated as empty, so it sees past it
    */

    ray_fill #(.STEP(STEP), .LEFT(LEFT), .M1(M1), .M2(M2), .M4(M4)) first_walk (
        .start(king), .empty(~occ), .attacks(reach)
    );

    wire [63:0] first = reach & occ; // the first piece on this line (at most one bit)
    wire [63:0] occ_past_first = occ & ~first; // occupancy with that piece removed

    wire [63:0] behind;
    ray_fill #(.STEP(STEP), .LEFT(LEFT), .M1(M1), .M2(M2), .M4(M4)) second_walk (
        .start(king), .empty(~occ_past_first), .attacks(behind)
    );

    wire [63:0] second = behind & occ_past_first; // the next piece on this line, past the first

    wire pin_hit = ((first & own_all) != 64'd0) && ((second & enemy_slider) != 64'd0);

    assign check_line = first & enemy_slider;
    assign pinned = pin_hit ? first : 64'd0;
    assign pin_reach = pin_hit ? behind : 64'd0;

endmodule
