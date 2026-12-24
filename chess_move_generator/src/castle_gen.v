module castle_gen #(
    parameter WHITE = 1 // 1 = white (king on e1, rooks on a1 and h1), 0 = black (e8, a8, h8)
) (
    input wire [63:0] king, 
    input wire [63:0] rooks,
    input wire [63:0] occ,
    input wire [63:0] enemy_attacks,
    input wire can_kingside, 
    input wire can_queenside,
    
    output wire [63:0] kingside_target,  // g1 or g8 if kingside castling is allowed, else 0
    output wire [63:0] queenside_target  // c1 or c8 if queenside castling is allowed, else 0
);

    /*
    Squares are numbered rank*8 + file, so white's home rank is 0-7 and black's is 56-63
    */

    localparam integer BASE = WHITE ? 0 : 56;

    localparam [63:0] KING_HOME = 64'd1 << (BASE + 4); // e1 / e8
    localparam [63:0] KS_ROOK = 64'd1 << (BASE + 7); // h1 / h8
    localparam [63:0] QS_ROOK = 64'd1 << (BASE + 0); // a1 / a8
    localparam [63:0] KS_EMPTY = (64'd1 << (BASE + 5)) | (64'd1 << (BASE + 6)); // f1, g1
    localparam [63:0] QS_EMPTY = (64'd1 << (BASE + 1)) | (64'd1 << (BASE + 2)) | (64'd1 << (BASE + 3)); // b1, c1, d1
    localparam [63:0] KS_SAFE = (64'd1 << (BASE + 4)) | (64'd1 << (BASE + 5)) | (64'd1 << (BASE + 6)); // e1, f1, g1
    localparam [63:0] QS_SAFE = (64'd1 << (BASE + 2)) | (64'd1 << (BASE + 3)) | (64'd1 << (BASE + 4)); // c1, d1, e1

    wire on_home = (king & KING_HOME) != 64'd0;

    /* Castling is allowed only when:
      - the right is still set
      - the king is on its home square (e1 for white, e8 for black)
      - the rook is on its corner
      - every square between the king and the rook is empty
      - the king is not in check, and does not pass through or land on an attacked square 
    */

    wire ks_ok = can_kingside
              && on_home
              && (rooks & KS_ROOK) != 64'd0
              && (occ & KS_EMPTY) == 64'd0
              && (enemy_attacks & KS_SAFE) == 64'd0;

    wire qs_ok = can_queenside
              && on_home
              && (rooks & QS_ROOK) != 64'd0
              && (occ & QS_EMPTY) == 64'd0
              && (enemy_attacks & QS_SAFE) == 64'd0;

    assign kingside_target  = ks_ok ? (64'd1 << (BASE + 6)) : 64'd0; // king lands on g1 / g8
    assign queenside_target = qs_ok ? (64'd1 << (BASE + 2)) : 64'd0; // king lands on c1 / c8

endmodule
