module game_state (
    input wire clk,
    input wire rst, // syncronous reset - load the starting position

    input wire load,
    // the side to move (own) and the other side (enemy) - packed the same way for both
    input wire [63:0] load_own_knights, load_own_bishops, load_own_rooks, load_own_queens, load_own_king, load_own_pawns,
    input wire [63:0] load_enemy_knights, load_enemy_bishops, load_enemy_rooks, load_enemy_queens, load_enemy_king, load_enemy_pawns,
    input wire [3:0] load_castle, // {black queenside, black kingside, white queenside, white kingside}
    input wire [63:0] load_ep, // en passant square, 0 if none
    input wire load_white_to_move,
    // apply one move for the side to move (one tick)
    input wire apply,
    input wire [15:0] move, // {kind, to, from}

    // the position from the side to move's point of view
    output wire [63:0] own_knights, own_bishops, own_rooks, own_queens, own_king, own_pawns,
    output wire [63:0] enemy_knights, enemy_bishops, enemy_rooks, enemy_queens, enemy_king, enemy_pawns,
    output wire [3:0] castle,
    output wire [63:0] ep_target,
    output wire white_to_move
);

    /*
    position is stored as 12 bitboards (6 piece types for the side to move and the other side), castling rights, en passant square, and turn
    apply plays a legal move and updates all of them (move must already be legal)
    after a move the two sides swap places, so no side select is needed
    */

    // starting position (white to move)
    localparam [63:0] START_W_KN = 64'h0000_0000_0000_0042;
    localparam [63:0] START_W_BI = 64'h0000_0000_0000_0024;
    localparam [63:0] START_W_RO = 64'h0000_0000_0000_0081;
    localparam [63:0] START_W_QU = 64'h0000_0000_0000_0008;
    localparam [63:0] START_W_KI = 64'h0000_0000_0000_0010;
    localparam [63:0] START_W_PW = 64'h0000_0000_0000_FF00;
    localparam [63:0] START_B_KN = 64'h4200_0000_0000_0000;
    localparam [63:0] START_B_BI = 64'h2400_0000_0000_0000;
    localparam [63:0] START_B_RO = 64'h8100_0000_0000_0000;
    localparam [63:0] START_B_QU = 64'h0800_0000_0000_0000;
    localparam [63:0] START_B_KI = 64'h1000_0000_0000_0000;
    localparam [63:0] START_B_PW = 64'h00FF_0000_0000_0000;

    reg [63:0] r_o_kn, r_o_bi, r_o_ro, r_o_qu, r_o_ki, r_o_pw;
    reg [63:0] r_e_kn, r_e_bi, r_e_ro, r_e_qu, r_e_ki, r_e_pw;
    reg [3:0] r_castle;
    reg [63:0] r_ep;
    reg r_white;

    assign own_knights = r_o_kn; assign own_bishops = r_o_bi; assign own_rooks = r_o_ro;
    assign own_queens = r_o_qu; assign own_king = r_o_ki; assign own_pawns = r_o_pw;
    assign enemy_knights = r_e_kn; assign enemy_bishops = r_e_bi; assign enemy_rooks = r_e_ro;
    assign enemy_queens = r_e_qu; assign enemy_king = r_e_ki; assign enemy_pawns = r_e_pw;
    assign castle = r_castle;
    assign ep_target = r_ep;
    assign white_to_move = r_white;

    // the side to move and the other side (short names for the logic below)
    wire white = r_white;
    wire [63:0] o_kn = r_o_kn; wire [63:0] o_bi = r_o_bi; wire [63:0] o_ro = r_o_ro;
    wire [63:0] o_qu = r_o_qu; wire [63:0] o_ki = r_o_ki; wire [63:0] o_pw = r_o_pw;
    wire [63:0] e_kn = r_e_kn; wire [63:0] e_bi = r_e_bi; wire [63:0] e_ro = r_e_ro;
    wire [63:0] e_qu = r_e_qu; wire [63:0] e_ki = r_e_ki; wire [63:0] e_pw = r_e_pw;

    // decode move
    wire [5:0] from = move[5:0];
    wire [5:0] to = move[11:6];
    wire [3:0] kind = move[15:12];
    wire [63:0] fromB = 64'd1 << from;
    wire [63:0] toB = 64'd1 << to;

    wire is_double = (kind == 4'd1);
    wire is_ep = (kind == 4'd3);
    wire is_ks = (kind == 4'd12);
    wire is_qs = (kind == 4'd13);
    wire is_promo = (kind >= 4'd4) && (kind <= 4'd11);
    wire promo_n = (kind == 4'd4) || (kind == 4'd8);
    wire promo_b = (kind == 4'd5) || (kind == 4'd9);
    wire promo_r = (kind == 4'd6) || (kind == 4'd10);
    wire promo_q = (kind == 4'd7) || (kind == 4'd11);

    wire mv_kn = (o_kn & fromB) != 64'd0;
    wire mv_bi = (o_bi & fromB) != 64'd0;
    wire mv_ro = (o_ro & fromB) != 64'd0;
    wire mv_qu = (o_qu & fromB) != 64'd0;
    wire mv_ki = (o_ki & fromB) != 64'd0;
    wire mv_pw = (o_pw & fromB) != 64'd0;

    // castling rook squares for the side to move
    wire [63:0] ks_rook_from = white ? (64'd1 << 7) : (64'd1 << 63);
    wire [63:0] ks_rook_to = white ? (64'd1 << 5) : (64'd1 << 61);
    wire [63:0] qs_rook_from = white ? (64'd1 << 0) : (64'd1 << 56);
    wire [63:0] qs_rook_to = white ? (64'd1 << 3) : (64'd1 << 59);

    // the pawn removed by en passant sits one rank behind the target square
    wire [63:0] ep_removed = is_ep ? (white ? (toB >> 8) : (toB << 8)) : 64'd0;

    // compute the mover's bitboards after the move is played
    wire [63:0] o_kn_n = (o_kn & ~fromB) | (toB & {64{ mv_kn || (mv_pw & is_promo & promo_n) }});
    wire [63:0] o_bi_n = (o_bi & ~fromB) | (toB & {64{ mv_bi || (mv_pw & is_promo & promo_b) }});
    wire [63:0] o_ro_n = ((o_ro & ~fromB & ~(is_ks ? ks_rook_from : is_qs ? qs_rook_from : 64'd0))
                        | (toB & {64{ mv_ro || (mv_pw & is_promo & promo_r) }})
                        | (is_ks ? ks_rook_to : 64'd0) | (is_qs ? qs_rook_to : 64'd0));
    wire [63:0] o_qu_n = (o_qu & ~fromB) | (toB & {64{ mv_qu || (mv_pw & is_promo & promo_q) }});
    wire [63:0] o_ki_n = (o_ki & ~fromB) | (toB & {64{ mv_ki }});
    wire [63:0] o_pw_n = (o_pw & ~fromB) | (toB & {64{ mv_pw & ~is_promo }});

    // the other side after the move is played
    wire [63:0] gone = toB | ep_removed;
    wire [63:0] e_kn_n = e_kn & ~gone;
    wire [63:0] e_bi_n = e_bi & ~gone;
    wire [63:0] e_ro_n = e_ro & ~gone;
    wire [63:0] e_qu_n = e_qu & ~gone;
    wire [63:0] e_ki_n = e_ki & ~gone;
    wire [63:0] e_pw_n = e_pw & ~gone;

    // castling rights - king move clears rights, or a capture on a corner clears that side
    reg [3:0] clear_rights;
    always @* begin
        clear_rights = 4'd0;
        if (from == 6'd4) clear_rights = clear_rights | 4'b0011; // white king
        if (from == 6'd60) clear_rights = clear_rights | 4'b1100; // black king
        if (from == 6'd7 || to == 6'd7) clear_rights = clear_rights | 4'b0001; // h1 corner white kingside
        if (from == 6'd0 || to == 6'd0) clear_rights = clear_rights | 4'b0010; // a1 corner white queenside
        if (from == 6'd63 || to == 6'd63) clear_rights = clear_rights | 4'b0100; // h8 corner black kingside
        if (from == 6'd56 || to == 6'd56) clear_rights = clear_rights | 4'b1000; // a8 corner black queenside
    end

    // a double pawn push creates an en passant square one behind the landing square
    wire [63:0] ep_new = is_double ? (white ? (toB >> 8) : (toB << 8)) : 64'd0;

    // the start position is white to move, so the white pieces are the own side
    always @(posedge clk) begin
        if (rst) begin
            r_o_kn <= START_W_KN; r_o_bi <= START_W_BI; r_o_ro <= START_W_RO;
            r_o_qu <= START_W_QU; r_o_ki <= START_W_KI; r_o_pw <= START_W_PW;
            r_e_kn <= START_B_KN; r_e_bi <= START_B_BI; r_e_ro <= START_B_RO;
            r_e_qu <= START_B_QU; r_e_ki <= START_B_KI; r_e_pw <= START_B_PW;
            r_castle <= 4'b1111;
            r_ep <= 64'd0;
            r_white <= 1'b1;
        end else if (load) begin
            r_o_kn <= load_own_knights; r_o_bi <= load_own_bishops; r_o_ro <= load_own_rooks;
            r_o_qu <= load_own_queens; r_o_ki <= load_own_king; r_o_pw <= load_own_pawns;
            r_e_kn <= load_enemy_knights; r_e_bi <= load_enemy_bishops; r_e_ro <= load_enemy_rooks;
            r_e_qu <= load_enemy_queens; r_e_ki <= load_enemy_king; r_e_pw <= load_enemy_pawns;
            r_castle <= load_castle;
            r_ep <= load_ep;
            r_white <= load_white_to_move;
        end else if (apply) begin
            // the other side becomes the side to move, and the mover becomes the other side
            r_o_kn <= e_kn_n; r_o_bi <= e_bi_n; r_o_ro <= e_ro_n;
            r_o_qu <= e_qu_n; r_o_ki <= e_ki_n; r_o_pw <= e_pw_n;
            r_e_kn <= o_kn_n; r_e_bi <= o_bi_n; r_e_ro <= o_ro_n;
            r_e_qu <= o_qu_n; r_e_ki <= o_ki_n; r_e_pw <= o_pw_n;
            r_castle <= r_castle & ~clear_rights;
            r_ep <= ep_new;
            r_white <= ~white;
        end
    end

endmodule
