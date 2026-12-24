module rook_attacks (
    input  wire [63:0] rooks,
    input  wire [63:0] occ, // blockers (occupied squares)
    input  wire [63:0] enemy_occ, // enemy pieces
    output wire [63:0] attacks, // squares attacked by any rook (the first blocker is included)
    output wire [63:0] captures
);

    /*
    Each direction is one ray_fill instance. The file masks are applied to the destination of each east/west shift so that a shift that runs off one rank does not wrap onto the next.
      east  (<< 1, 2, 4)
      west  (>> 1, 2, 4)
    North and south need no file masks: bits simply fall off the 64-bit vector

    Bit layout: bit = rank*8 + file, file 0 (a) is bit 0 of each byte.
    */

    wire [63:0] empty = ~occ;

    localparam [63:0] E1 = 64'b11111110_11111110_11111110_11111110_11111110_11111110_11111110_11111110;
    localparam [63:0] E2 = 64'b11111100_11111100_11111100_11111100_11111100_11111100_11111100_11111100;
    localparam [63:0] E4 = 64'b11110000_11110000_11110000_11110000_11110000_11110000_11110000_11110000;

    localparam [63:0] W1 = 64'b01111111_01111111_01111111_01111111_01111111_01111111_01111111_01111111;
    localparam [63:0] W2 = 64'b00111111_00111111_00111111_00111111_00111111_00111111_00111111_00111111;
    localparam [63:0] W4 = 64'b00001111_00001111_00001111_00001111_00001111_00001111_00001111_00001111;

    wire [63:0] east_attacks;
    wire [63:0] west_attacks;
    wire [63:0] north_attacks;
    wire [63:0] south_attacks;

    ray_fill #(.STEP(1), .LEFT(1), .M1(E1), .M2(E2), .M4(E4)) east (
        .start(rooks), .empty(empty), .attacks(east_attacks)
    );

    ray_fill #(.STEP(1), .LEFT(0), .M1(W1), .M2(W2), .M4(W4)) west (
        .start(rooks), .empty(empty), .attacks(west_attacks)
    );

    ray_fill #(.STEP(8), .LEFT(1)) north (
        .start(rooks), .empty(empty), .attacks(north_attacks)
    );

    ray_fill #(.STEP(8), .LEFT(0)) south (
        .start(rooks), .empty(empty), .attacks(south_attacks)
    );

    assign attacks = east_attacks | west_attacks | north_attacks | south_attacks;

    assign captures = attacks & enemy_occ;

endmodule
