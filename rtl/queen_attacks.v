module queen_attacks (
    input  wire [63:0] queens,
    input  wire [63:0] occ,
    input  wire [63:0] enemy_occ, // every enemy piece
    output wire [63:0] attacks,
    output wire [63:0] captures // attacks that land on an enemy piece
);

    // a queen moves like a rook or a bishop, so its attacks are the union of both
    wire [63:0] rook_moves;
    wire [63:0] bishop_moves;

    rook_attacks rook_part (
        .rooks(queens), .occ(occ), .attacks(rook_moves)
    );

    bishop_attacks bishop_part (
        .bishops(queens), .occ(occ), .attacks(bishop_moves)
    );

    assign attacks = rook_moves | bishop_moves;

    // the queen's captures are the rook and bishop captures combined
    assign captures = attacks & enemy_occ;

endmodule
