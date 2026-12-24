module bishop_attacks (
    input  wire [63:0] bishops,
    input  wire [63:0] occ, // blockers
    input  wire [63:0] enemy_occ, // enemy pieces
    output wire [63:0] attacks, // squares attacked by any bishop, first blocker included
    output wire [63:0] captures
);

    /*
    Each diagonal is one ray_fill instance. A diagonal step moves one rank and one file, so the bit distance is 9 (up-right, down-left) or 7 (up-left, down-right)
    The file masks are applied to the destination, the same way as the rook's east/west masks:
      up-right/down-right (file goes up): E1, E2, E4
      up-left/down-left (file goes down): W1, W2, W4 

    Bit layout: bit = rank*8 + file, file 0 (a) is bit 0 of each byte.
    */

    wire [63:0] empty = ~occ;

    localparam [63:0] E1 = 64'b11111110_11111110_11111110_11111110_11111110_11111110_11111110_11111110;
    localparam [63:0] E2 = 64'b11111100_11111100_11111100_11111100_11111100_11111100_11111100_11111100;
    localparam [63:0] E4 = 64'b11110000_11110000_11110000_11110000_11110000_11110000_11110000_11110000;

    localparam [63:0] W1 = 64'b01111111_01111111_01111111_01111111_01111111_01111111_01111111_01111111;
    localparam [63:0] W2 = 64'b00111111_00111111_00111111_00111111_00111111_00111111_00111111_00111111;
    localparam [63:0] W4 = 64'b00001111_00001111_00001111_00001111_00001111_00001111_00001111_00001111;

    wire [63:0] ne_attacks;
    wire [63:0] nw_attacks;
    wire [63:0] se_attacks;
    wire [63:0] sw_attacks;

    ray_fill #(.STEP(9), .LEFT(1), .M1(E1), .M2(E2), .M4(E4)) up_right (
        .start(bishops), .empty(empty), .attacks(ne_attacks)
    );

    ray_fill #(.STEP(7), .LEFT(1), .M1(W1), .M2(W2), .M4(W4)) up_left (
        .start(bishops), .empty(empty), .attacks(nw_attacks)
    );

    ray_fill #(.STEP(7), .LEFT(0), .M1(E1), .M2(E2), .M4(E4)) down_right (
        .start(bishops), .empty(empty), .attacks(se_attacks)
    );

    ray_fill #(.STEP(9), .LEFT(0), .M1(W1), .M2(W2), .M4(W4)) down_left (
        .start(bishops), .empty(empty), .attacks(sw_attacks)
    );

    assign attacks = ne_attacks | nw_attacks | se_attacks | sw_attacks;

    assign captures = attacks & enemy_occ;

endmodule
