module queen_attacks (
    input  wire [63:0] queens,
    input  wire [63:0] occ,
    output wire [63:0] attacks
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

endmodule
