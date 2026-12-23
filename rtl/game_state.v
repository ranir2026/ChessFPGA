module game_state (
    input wire clk,
    input wire rst, // syncronous reset - load the starting position
    
    input wire load,
    input wire [63:0] load_w_knights, load_w_bishops, load_w_rooks, load_w_queens, load_w_king, load_w_pawns,
    input wire [63:0] load_b_knights, load_b_bishops, load_b_rooks, load_b_queens, load_b_king, load_b_pawns,
    input wire [3:0] load_castle, // {black queenside, black kingside, white queenside, white kingside}
    input wire [63:0] load_ep, // en passant square, 0 if none
    input wire load_white_to_move,
    // apply one move for the side to move (one tick)
    input wire apply,
    input wire [15:0] move, // {kind, to, from}

    // the position
    output wire [63:0] w_knights, w_bishops, w_rooks, w_queens, w_king, w_pawns,
    output wire [63:0] b_knights, b_bishops, b_rooks, b_queens, b_king, b_pawns,
    output wire [3:0] castle,
    output wire [63:0] ep_target,
    output wire white_to_move
);

    /*
    position is stored as 12 bitboards (6 piece types per side), castling rights, en passant square, and turn
    apply plays a legal move and updates all of them (move must already be legal)
    */

    // starting position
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

    reg [63:0] r_w_kn, r_w_bi, r_w_ro, r_w_qu, r_w_ki, r_w_pw;
    reg [63:0] r_b_kn, r_b_bi, r_b_ro, r_b_qu, r_b_ki, r_b_pw;
    reg [3:0] r_castle;
    reg [63:0] r_ep;
    reg r_white;

    assign w_knights = r_w_kn; assign w_bishops = r_w_bi; assign w_rooks = r_w_ro;
    assign w_queens = r_w_qu; assign w_king = r_w_ki; assign w_pawns = r_w_pw;
    assign b_knights = r_b_kn; assign b_bishops = r_b_bi; assign b_rooks = r_b_ro;
    assign b_queens = r_b_qu; assign b_king = r_b_ki; assign b_pawns = r_b_pw;
    assign castle = r_castle;
    assign ep_target = r_ep;
    assign white_to_move = r_white;

    // the side to move, and the other side
    wire white = r_white;
    wire [63:0] o_kn = white ? r_w_kn : r_b_kn;
    wire [63:0] o_bi = white ? r_w_bi : r_b_bi;
    wire [63:0] o_ro = white ? r_w_ro : r_b_ro;
    wire [63:0] o_qu = white ? r_w_qu : r_b_qu;
    wire [63:0] o_ki = white ? r_w_ki : r_b_ki;
    wire [63:0] o_pw = white ? r_w_pw : r_b_pw;
    wire [63:0] e_kn = white ? r_b_kn : r_w_kn;
    wire [63:0] e_bi = white ? r_b_bi : r_w_bi;
    wire [63:0] e_ro = white ? r_b_ro : r_w_ro;
    wire [63:0] e_qu = white ? r_b_qu : r_w_qu;
    wire [63:0] e_ki = white ? r_b_ki : r_w_ki;
    wire [63:0] e_pw = white ? r_b_pw : r_w_pw;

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

    // compute current side bitboards after move is played
    wire [63:0] o_kn_n = (o_kn & ~fromB) | (toB & {64{ mv_kn || (mv_pw & is_promo & promo_n) }});
    wire [63:0] o_bi_n = (o_bi & ~fromB) | (toB & {64{ mv_bi || (mv_pw & is_promo & promo_b) }});
    wire [63:0] o_ro_n = ((o_ro & ~fromB & ~(is_ks ? ks_rook_from : is_qs ? qs_rook_from : 64'd0))
                        | (toB & {64{ mv_ro || (mv_pw & is_promo & promo_r) }})
                        | (is_ks ? ks_rook_to : 64'd0) | (is_qs ? qs_rook_to : 64'd0));
    wire [63:0] o_qu_n = (o_qu & ~fromB) | (toB & {64{ mv_qu || (mv_pw & is_promo & promo_q) }});
    wire [63:0] o_ki_n = (o_ki & ~fromB) | (toB & {64{ mv_ki }});
    wire [63:0] o_pw_n = (o_pw & ~fromB) | (toB & {64{ mv_pw & ~is_promo }});

    // compute other side bitboards after move is played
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

    // write back in white/black terms
    wire [63:0] n_w_kn = white ? o_kn_n : e_kn_n;
    wire [63:0] n_w_bi = white ? o_bi_n : e_bi_n;
    wire [63:0] n_w_ro = white ? o_ro_n : e_ro_n;
    wire [63:0] n_w_qu = white ? o_qu_n : e_qu_n;
    wire [63:0] n_w_ki = white ? o_ki_n : e_ki_n;
    wire [63:0] n_w_pw = white ? o_pw_n : e_pw_n;
    wire [63:0] n_b_kn = white ? e_kn_n : o_kn_n;
    wire [63:0] n_b_bi = white ? e_bi_n : o_bi_n;
    wire [63:0] n_b_ro = white ? e_ro_n : o_ro_n;
    wire [63:0] n_b_qu = white ? e_qu_n : o_qu_n;
    wire [63:0] n_b_ki = white ? e_ki_n : o_ki_n;
    wire [63:0] n_b_pw = white ? e_pw_n : o_pw_n;

    always @(posedge clk) begin
        if (rst) begin
            r_w_kn <= START_W_KN; r_w_bi <= START_W_BI; r_w_ro <= START_W_RO;
            r_w_qu <= START_W_QU; r_w_ki <= START_W_KI; r_w_pw <= START_W_PW;
            r_b_kn <= START_B_KN; r_b_bi <= START_B_BI; r_b_ro <= START_B_RO;
            r_b_qu <= START_B_QU; r_b_ki <= START_B_KI; r_b_pw <= START_B_PW;
            r_castle <= 4'b1111;
            r_ep <= 64'd0;
            r_white <= 1'b1;
        end else if (load) begin
            r_w_kn <= load_w_knights; r_w_bi <= load_w_bishops; r_w_ro <= load_w_rooks;
            r_w_qu <= load_w_queens; r_w_ki <= load_w_king; r_w_pw <= load_w_pawns;
            r_b_kn <= load_b_knights; r_b_bi <= load_b_bishops; r_b_ro <= load_b_rooks;
            r_b_qu <= load_b_queens; r_b_ki <= load_b_king; r_b_pw <= load_b_pawns;
            r_castle <= load_castle;
            r_ep <= load_ep;
            r_white <= load_white_to_move;
        end else if (apply) begin
            r_w_kn <= n_w_kn; r_w_bi <= n_w_bi; r_w_ro <= n_w_ro;
            r_w_qu <= n_w_qu; r_w_ki <= n_w_ki; r_w_pw <= n_w_pw;
            r_b_kn <= n_b_kn; r_b_bi <= n_b_bi; r_b_ro <= n_b_ro;
            r_b_qu <= n_b_qu; r_b_ki <= n_b_ki; r_b_pw <= n_b_pw;
            r_castle <= r_castle & ~clear_rights;
            r_ep <= ep_new;
            r_white <= ~white;
        end
    end

endmodule
