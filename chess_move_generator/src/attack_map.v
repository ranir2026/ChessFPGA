module attack_map #(
    parameter WHITE = 1 // 1 = these pieces are white (pawns move up), 0 = black
) (
    input wire [63:0] knights,
    input wire [63:0] bishops,
    input wire [63:0] rooks,
    input wire [63:0] queens,
    input wire [63:0] king,
    input wire [63:0] pawns,
    input wire [63:0] occ, 
    
    output wire [63:0] attacks // every square these pieces attack, in one bitboard
);

    /*
    Every square this side attacks - The king's castling check and the legality filter both need this map for the enemy side
    */

    wire [63:0] kn_att, bi_att, ro_att, qu_att, ki_att, pw_att;
    wire [63:0] unused_kn_cap, unused_bi_cap, unused_ro_cap, unused_qu_cap, unused_ki_cap, unused_pw_cap;
    wire [63:0] unused_ep, unused_ep_rem, unused_single, unused_double;

    knight_attacks knight_map (
        .knights(knights), .enemy_occ(64'd0), .attacks(kn_att), .captures(unused_kn_cap)
    );

    bishop_attacks bishop_map (
        .bishops(bishops), .occ(occ), .enemy_occ(64'd0), .attacks(bi_att), .captures(unused_bi_cap)
    );

    rook_attacks rook_map (
        .rooks(rooks), .occ(occ), .enemy_occ(64'd0), .attacks(ro_att), .captures(unused_ro_cap)
    );

    queen_attacks queen_map (
        .queens(queens), .occ(occ), .enemy_occ(64'd0), .attacks(qu_att), .captures(unused_qu_cap)
    );

    king_attacks king_map (
        .kings(king), .enemy_occ(64'd0), .attacks(ki_att), .captures(unused_ki_cap)
    );

    pawn_attacks #(.WHITE(WHITE)) pawn_map (
        .pawns(pawns), .enemy_pawns(64'd0), .enemy_occ(64'd0), .occ(occ), .ep_target(64'd0),
        .attacks(pw_att), .captures(unused_pw_cap), .ep_captures(unused_ep),
        .ep_removed(unused_ep_rem), .single_pushes(unused_single), .double_pushes(unused_double)
    );

    assign attacks = kn_att | bi_att | ro_att | qu_att | ki_att | pw_att;

endmodule
