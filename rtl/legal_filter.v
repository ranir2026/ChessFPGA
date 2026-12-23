module legal_filter #(
    parameter WHITE = 1 // 1 = filtering white's moves, 0 = black's
) (
    // our pieces
    input wire [63:0] own_knights,
    input wire [63:0] own_bishops,
    input wire [63:0] own_rooks,
    input wire [63:0] own_queens,
    input wire [63:0] own_king,
    input wire [63:0] own_pawns,
    
    // enemy pieces
    input wire [63:0] enemy_knights,
    input wire [63:0] enemy_bishops,
    input wire [63:0] enemy_rooks,
    input wire [63:0] enemy_queens,
    input wire [63:0] enemy_king,
    input wire [63:0] enemy_pawns,

    // incoming moves from move_gen (valid/ready handshake)
    input wire in_valid, // high when move_gen has a move on its output
    input wire [15:0] in_data, // {kind, to, from}
    output wire in_ready, // filter has taken the move

    // outgoing legal moves to the consumer (valid/ready handshake)
    output wire out_valid, // high when filter has a move ready for consumer
    output wire [15:0] out_data, // the actual move
    input wire out_ready // consumer ready to take a move
);

    /*
    conditions for legal moves:
      1. Checks - which enemy pieces attack our king and which squares block a slider check
      2. Pins - which pieces are pinned and what ray can they move along
      3. King moves - king desitnation squares cannot be attacked by enemy
    
    special cases:
      1. Per move, the filter then only tests the destination square against those masks
      2. En passant removes two pawns from one rank, which can change more than pins and checks so it gets one exact check on the position after the move.
      3. Castling also needs the king to be out of check
    */

    localparam [63:0] ALL = 64'hFFFF_FFFF_FFFF_FFFF;
    localparam [63:0] E1 = 64'b11111110_11111110_11111110_11111110_11111110_11111110_11111110_11111110;
    localparam [63:0] E2 = 64'b11111100_11111100_11111100_11111100_11111100_11111100_11111100_11111100;
    localparam [63:0] E4 = 64'b11110000_11110000_11110000_11110000_11110000_11110000_11110000_11110000;
    localparam [63:0] W1 = 64'b01111111_01111111_01111111_01111111_01111111_01111111_01111111_01111111;
    localparam [63:0] W2 = 64'b00111111_00111111_00111111_00111111_00111111_00111111_00111111_00111111;
    localparam [63:0] W4 = 64'b00001111_00001111_00001111_00001111_00001111_00001111_00001111_00001111;

    // move decode
    wire [5:0] from = in_data[5:0];
    wire [5:0] to = in_data[11:6];
    wire [3:0] kind = in_data[15:12];
    wire [63:0] fromB = 64'd1 << from;
    wire [63:0] toB = 64'd1 << to;
    wire is_ep = (kind == 4'd3);
    wire is_castle = (kind == 4'd12) || (kind == 4'd13);

    // piece sets
    wire [63:0] own_all = own_knights | own_bishops | own_rooks | own_queens | own_king | own_pawns;
    wire [63:0] enemy_all = enemy_knights | enemy_bishops | enemy_rooks | enemy_queens | enemy_king | enemy_pawns;
    wire [63:0] occ = own_all | enemy_all;
    wire [63:0] K = own_king;

    wire [63:0] en_orth = enemy_rooks | enemy_queens; // orthogonal attacks = rooks + queens
    wire [63:0] en_diag = enemy_bishops | enemy_queens; // diagonal attacks = bishops + queens

    // checks and pins - walk in each of the 8 directions from the king
    wire [63:0] reach_n, chk_n, pin_n, pr_n;
    wire [63:0] reach_s, chk_s, pin_s, pr_s;
    wire [63:0] reach_e, chk_e, pin_e, pr_e;
    wire [63:0] reach_w, chk_w, pin_w, pr_w;
    wire [63:0] reach_ne, chk_ne, pin_ne, pr_ne;
    wire [63:0] reach_nw, chk_nw, pin_nw, pr_nw;
    wire [63:0] reach_se, chk_se, pin_se, pr_se;
    wire [63:0] reach_sw, chk_sw, pin_sw, pr_sw;

    pin_ray #(.STEP(8), .LEFT(1), .M1(ALL), .M2(ALL), .M4(ALL)) ray_n (
        .king(K), .occ(occ), .own_all(own_all), .enemy_slider(en_orth),
        .reach(reach_n), .check_line(chk_n), .pinned(pin_n), .pin_reach(pr_n));
    pin_ray #(.STEP(8), .LEFT(0), .M1(ALL), .M2(ALL), .M4(ALL)) ray_s (
        .king(K), .occ(occ), .own_all(own_all), .enemy_slider(en_orth),
        .reach(reach_s), .check_line(chk_s), .pinned(pin_s), .pin_reach(pr_s));
    pin_ray #(.STEP(1), .LEFT(1), .M1(E1), .M2(E2), .M4(E4)) ray_e (
        .king(K), .occ(occ), .own_all(own_all), .enemy_slider(en_orth),
        .reach(reach_e), .check_line(chk_e), .pinned(pin_e), .pin_reach(pr_e));
    pin_ray #(.STEP(1), .LEFT(0), .M1(W1), .M2(W2), .M4(W4)) ray_w (
        .king(K), .occ(occ), .own_all(own_all), .enemy_slider(en_orth),
        .reach(reach_w), .check_line(chk_w), .pinned(pin_w), .pin_reach(pr_w));
    pin_ray #(.STEP(9), .LEFT(1), .M1(E1), .M2(E2), .M4(E4)) ray_ne (
        .king(K), .occ(occ), .own_all(own_all), .enemy_slider(en_diag),
        .reach(reach_ne), .check_line(chk_ne), .pinned(pin_ne), .pin_reach(pr_ne));
    pin_ray #(.STEP(7), .LEFT(1), .M1(W1), .M2(W2), .M4(W4)) ray_nw (
        .king(K), .occ(occ), .own_all(own_all), .enemy_slider(en_diag),
        .reach(reach_nw), .check_line(chk_nw), .pinned(pin_nw), .pin_reach(pr_nw));
    pin_ray #(.STEP(7), .LEFT(0), .M1(E1), .M2(E2), .M4(E4)) ray_se (
        .king(K), .occ(occ), .own_all(own_all), .enemy_slider(en_diag),
        .reach(reach_se), .check_line(chk_se), .pinned(pin_se), .pin_reach(pr_se));
    pin_ray #(.STEP(9), .LEFT(0), .M1(W1), .M2(W2), .M4(W4)) ray_sw (
        .king(K), .occ(occ), .own_all(own_all), .enemy_slider(en_diag),
        .reach(reach_sw), .check_line(chk_sw), .pinned(pin_sw), .pin_reach(pr_sw));

    wire [63:0] slider_checks = chk_n | chk_s | chk_e | chk_w | chk_ne | chk_nw | chk_se | chk_sw;

    // the squares a single slider check can be blocked on: the checking line up to the checker
    wire [63:0] block_squares =
        (chk_n != 0 ? reach_n : 64'd0) | (chk_s != 0 ? reach_s : 64'd0) |
        (chk_e != 0 ? reach_e : 64'd0) | (chk_w != 0 ? reach_w : 64'd0) |
        (chk_ne != 0 ? reach_ne : 64'd0) | (chk_nw != 0 ? reach_nw : 64'd0) |
        (chk_se != 0 ? reach_se : 64'd0) | (chk_sw != 0 ? reach_sw : 64'd0);

    // knight, king, and pawn checks: found by looking from the king's square
    wire [63:0] knight_from_king, king_from_king, pawn_from_king;
    knight_attacks knight_probe (
        .knights(K), .enemy_occ(64'd0), .attacks(knight_from_king), .captures());
    king_attacks king_probe (
        .kings(K), .enemy_occ(64'd0), .attacks(king_from_king), .captures());
    pawn_attacks #(.WHITE(WHITE)) pawn_probe (
        .pawns(K), .enemy_pawns(64'd0), .enemy_occ(64'd0), .occ(occ), .ep_target(64'd0),
        .attacks(pawn_from_king), .captures(), .ep_captures(), .ep_removed(),
        .single_pushes(), .double_pushes());

    wire [63:0] checkers = slider_checks
                         | (knight_from_king & enemy_knights)
                         | (king_from_king   & enemy_king)
                         | (pawn_from_king   & enemy_pawns);
    wire double_check = (checkers & (checkers - 64'd1)) != 64'd0;

    // pinned pieces and the squares each may still reach
    wire [63:0] pinned_all = pin_n | pin_s | pin_e | pin_w | pin_ne | pin_nw | pin_se | pin_sw;
    wire [63:0] pin_allowed = ((pin_n  & fromB) != 0 ? pr_n  : 64'd0)
                            | ((pin_s  & fromB) != 0 ? pr_s  : 64'd0)
                            | ((pin_e  & fromB) != 0 ? pr_e  : 64'd0)
                            | ((pin_w  & fromB) != 0 ? pr_w  : 64'd0)
                            | ((pin_ne & fromB) != 0 ? pr_ne : 64'd0)
                            | ((pin_nw & fromB) != 0 ? pr_nw : 64'd0)
                            | ((pin_se & fromB) != 0 ? pr_se : 64'd0)
                            | ((pin_sw & fromB) != 0 ? pr_sw : 64'd0);

    // king moves - destination square not attacked
    wire [63:0] occ_without_king = occ & ~K;
    wire [63:0] attacks_without_king;
    attack_map #(.WHITE(WHITE ? 0 : 1)) enemy_map_kingless (
        .knights(enemy_knights), .bishops(enemy_bishops), .rooks(enemy_rooks),
        .queens(enemy_queens), .king(enemy_king), .pawns(enemy_pawns),
        .occ(occ_without_king), .attacks(attacks_without_king)
    );

    // en passant - remove both pawns, then check the king exactly
    wire [63:0] ep_removed_pawn = is_ep ? (WHITE ? (toB >> 8) : (toB << 8)) : 64'd0;
    wire [63:0] occ_after_ep = ((own_all & ~fromB) | toB) | (enemy_all & ~ep_removed_pawn);
    wire [63:0] attacks_after_ep;
    attack_map #(.WHITE(WHITE ? 0 : 1)) enemy_map_ep (
        .knights(enemy_knights), .bishops(enemy_bishops), .rooks(enemy_rooks),
        .queens(enemy_queens), .king(enemy_king), .pawns(enemy_pawns & ~ep_removed_pawn),
        .occ(occ_after_ep & ~K), .attacks(attacks_after_ep)
    );

    // decide if legal
    wire mv_king = (own_king & fromB) != 64'd0;

    wire legal_king = ((toB & attacks_without_king) == 64'd0) && (!is_castle || checkers == 64'd0);
    wire legal_ep = ((K & attacks_after_ep) == 64'd0);
    wire legal_other = !double_check
                    && (checkers == 64'd0 || (toB & (block_squares | checkers)) != 64'd0)
                    && ((fromB & pinned_all) == 64'd0 || (toB & pin_allowed) != 64'd0);

    wire legal = is_ep ? legal_ep : (mv_king ? legal_king : legal_other);

    assign out_valid = in_valid & legal;
    assign out_data = in_data;
    assign in_ready = legal ? out_ready : 1'b1; // illegal moves are consumed and dropped

endmodule
