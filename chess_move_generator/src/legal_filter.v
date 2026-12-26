module legal_filter #(
    parameter WHITE = 1 // 1 = filtering white's moves, 0 = black's
) (
    input wire clk,
    input wire rst,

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
    input wire out_ready, // consumer ready to take a move

    output wire busy // a move is still inside the filter pipeline
);

    /*
    a move is legal if our king is not attacked after it is played
      stage 1 - play the move on a copy of the piece sets (our piece moves, a captured piece or en passant pawn is removed, a castling rook moves)
      stage 2 - one attack map of the enemy pieces on that copy, then the king square is checked
    castling through attacked squares is already rejected by move_gen (castle_gen), so only the landing square is checked here
    each move takes two clock ticks through the filter, one move per tick once the pipeline is full
    */

    // move decode
    wire [5:0] from = in_data[5:0];
    wire [5:0] to = in_data[11:6];
    wire [3:0] kind = in_data[15:12];
    wire [63:0] fromB = 64'd1 << from;
    wire [63:0] toB = 64'd1 << to;
    wire is_ep = (kind == 4'd3);
    wire is_ks = (kind == 4'd12);
    wire is_qs = (kind == 4'd13);
    wire is_promo = (kind >= 4'd4) && (kind <= 4'd11);
    wire promo_n = (kind == 4'd4) || (kind == 4'd8);
    wire promo_b = (kind == 4'd5) || (kind == 4'd9);
    wire promo_r = (kind == 4'd6) || (kind == 4'd10);
    wire promo_q = (kind == 4'd7) || (kind == 4'd11);

    // which piece is moving
    wire mv_kn = (own_knights & fromB) != 64'd0;
    wire mv_bi = (own_bishops & fromB) != 64'd0;
    wire mv_ro = (own_rooks & fromB) != 64'd0;
    wire mv_qu = (own_queens & fromB) != 64'd0;
    wire mv_ki = (own_king & fromB) != 64'd0;
    wire mv_pw = (own_pawns & fromB) != 64'd0;

    // castling rook squares (our side)
    wire [63:0] ks_rook_from = WHITE ? (64'd1 << 7) : (64'd1 << 63);
    wire [63:0] ks_rook_to = WHITE ? (64'd1 << 5) : (64'd1 << 61);
    wire [63:0] qs_rook_from = WHITE ? (64'd1 << 0) : (64'd1 << 56);
    wire [63:0] qs_rook_to = WHITE ? (64'd1 << 3) : (64'd1 << 59);

    // the pawn removed by en passant sits one rank behind the target square
    wire [63:0] ep_removed_pawn = is_ep ? (WHITE ? (toB >> 8) : (toB << 8)) : 64'd0;

    // our king after the move
    wire [63:0] own_ki_p = (own_king & ~fromB) | (toB & {64{mv_ki}});

    // enemy pieces after the move - a piece on the target square or the en passant pawn is gone
    wire [63:0] gone = toB | ep_removed_pawn;
    wire [63:0] en_kn_p = enemy_knights & ~gone;
    wire [63:0] en_bi_p = enemy_bishops & ~gone;
    wire [63:0] en_ro_p = enemy_rooks & ~gone;
    wire [63:0] en_qu_p = enemy_queens & ~gone;
    wire [63:0] en_ki_p = enemy_king & ~gone;
    wire [63:0] en_pw_p = enemy_pawns & ~gone;

    // occupancy after the move - the mover leaves, the captured or en passant piece is gone, the rook moves when castling
    wire [63:0] occ_now = own_knights | own_bishops | own_rooks | own_queens | own_king | own_pawns
                        | enemy_knights | enemy_bishops | enemy_rooks | enemy_queens | enemy_king | enemy_pawns;
    wire [63:0] castle_from = (is_ks ? ks_rook_from : 64'd0) | (is_qs ? qs_rook_from : 64'd0);
    wire [63:0] castle_to = (is_ks ? ks_rook_to : 64'd0) | (is_qs ? qs_rook_to : 64'd0);
    wire [63:0] occ_p = (occ_now & ~fromB & ~gone & ~castle_from) | toB | castle_to;

    // ---- stage 1 register ----
    // the input moves in when stage 1 can accept it
    wire s2_go; // stage 2 takes what is in stage 1 this tick
    wire s1_free = !s1_valid || s2_go;
    reg s1_valid;
    reg [15:0] s1_data;
    reg [63:0] s1_ki, s1_ek, s1_kn, s1_bi, s1_ro, s1_qu, s1_pw, s1_occ;

    always @(posedge clk) begin
        if (rst) begin
            s1_valid <= 1'b0;
        end else if (s1_free) begin
            s1_valid <= in_valid;
            s1_data <= in_data;
            s1_ki <= own_ki_p;
            s1_ek <= en_ki_p;
            s1_kn <= en_kn_p;
            s1_bi <= en_bi_p;
            s1_ro <= en_ro_p;
            s1_qu <= en_qu_p;
            s1_pw <= en_pw_p;
            s1_occ <= occ_p;
        end
    end

    assign in_ready = s1_free;

    // ---- stage 2 - attack map on the position after the move, then the king check ----
    wire [63:0] attacked_p;
    attack_map #(.WHITE(WHITE ? 0 : 1)) enemy_map (
        .knights(s1_kn), .bishops(s1_bi), .rooks(s1_ro),
        .queens(s1_qu), .king(s1_ek), .pawns(s1_pw),
        .occ(s1_occ), .attacks(attacked_p)
    );

    wire legal_now = (attacked_p & s1_ki) == 64'd0;

    reg s2_valid;
    reg s2_legal;
    reg [15:0] s2_data;

    // stage 2 is free when it holds nothing, holds an illegal move, or the consumer takes its legal move
    assign s2_go = !s2_valid || !s2_legal || out_ready;

    always @(posedge clk) begin
        if (rst) begin
            s2_valid <= 1'b0;
            s2_legal <= 1'b0;
        end else if (s2_go) begin
            s2_valid <= s1_valid;
            s2_legal <= legal_now;
            s2_data <= s1_data;
        end
    end

    assign out_valid = s2_valid & s2_legal;
    assign out_data = s2_data;
    assign busy = s1_valid | s2_valid;

endmodule
