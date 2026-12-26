module perft (
    input wire clk,
    input wire rst, // game state goes back to starting position
    input wire start, // count the legal moves of the current position to depth 3
    input wire load_start, // with start, load load_pos first instead of the current position
    input wire [836:0] load_pos, // position to load, packed as described below

    output wire done, // one-cycle pulse when the count is ready
    output wire [31:0] count // number of leaves at depth 3
);

    /*
    looks at the move tree to depth 3 (side to move plays, the other side replies, then the first side again) and counts all leaf nodes

    positions are saved as one vector
      {white_to_move, ep, castle, b_pawns, b_king, b_queens, b_rooks, b_bishops, b_knights,
       w_pawns, w_king, w_queens, w_rooks, w_bishops, w_knights}

    one generator and one legal filter are shared by both colors - when black is to move
    the board is flipped rank by rank with the colors swapped, so the generator always
    sees the side to move as white, and the moves are flipped back before they are used
    */

    localparam [2:0] S_IDLE = 3'd0;
    localparam [2:0] S_START = 3'd1; // start the generator for this node
    localparam [2:0] S_SCAN = 3'd2; // take legal moves from the generator
    localparam [2:0] S_APPLY = 3'd3; // save the position and play the chosen move
    localparam [2:0] S_RETURN = 3'd4; // go up one level, restoring that level's position
    localparam [2:0] S_FINISH = 3'd5;
    localparam [2:0] S_NEXT = 3'd6; // take the next recorded move of this node (or leave it)
    localparam [2:0] S_WAIT = 3'd7; // let the registered reads settle

    reg [2:0] st;
    reg [1:0] lvl; // 0, 1, 2
    reg [7:0] idx [0:2]; // index of the next legal move to try at each level
    reg [7:0] seen; // legal moves seen so far at this node
    reg [15:0] legal_buf [0:511]; // legal moves recorded at levels 0 and 1 (256 slots each)
    reg [15:0] rd_q; // registered read of legal_buf (block ram style)
    reg [7:0] nmoves [0:1]; // how many legal moves levels 0 and 1 have
    reg [15:0] chosen; // that move
    reg [31:0] total;
    reg [836:0] saved [0:1]; // saved positions for levels 0 and 1
    reg [836:0] saved_q; // registered read of saved (block ram style)

    // the live position - the side to move (own) and the other side (en)
    wire [63:0] s_kn, s_bi, s_ro, s_qu, s_ki, s_pw;
    wire [63:0] t_kn, t_bi, t_ro, t_qu, t_ki, t_pw;
    wire [3:0] castle;
    wire [63:0] ep;
    wire white;

    // saved positions use the side to move as the own group, so no conversion is needed on save
    wire [836:0] live = {white, ep, castle, t_pw, t_ki, t_qu, t_ro, t_bi, t_kn, s_pw, s_ki, s_qu, s_ro, s_bi, s_kn};

    wire apply_now;
    wire [15:0] apply_move;
    wire load_now;
    wire [836:0] load_value;
    wire load_white = load_value[836];

    wire [63:0] occ_all = s_kn | s_bi | s_ro | s_qu | s_ki | s_pw | t_kn | t_bi | t_ro | t_qu | t_ki | t_pw;

    game_state position (
        .clk(clk), .rst(rst),
        .load(load_now),
        .load_own_knights(load_value[63:0]), .load_own_bishops(load_value[127:64]),
        .load_own_rooks(load_value[191:128]), .load_own_queens(load_value[255:192]),
        .load_own_king(load_value[319:256]), .load_own_pawns(load_value[383:320]),
        .load_enemy_knights(load_value[447:384]), .load_enemy_bishops(load_value[511:448]),
        .load_enemy_rooks(load_value[575:512]), .load_enemy_queens(load_value[639:576]),
        .load_enemy_king(load_value[703:640]), .load_enemy_pawns(load_value[767:704]),
        .load_castle(load_value[771:768]), .load_ep(load_value[835:772]),
        .load_white_to_move(load_white),
        .apply(apply_now), .move(apply_move),
        .own_knights(s_kn), .own_bishops(s_bi), .own_rooks(s_ro), .own_queens(s_qu), .own_king(s_ki), .own_pawns(s_pw),
        .enemy_knights(t_kn), .enemy_bishops(t_bi), .enemy_rooks(t_ro), .enemy_queens(t_qu), .enemy_king(t_ki), .enemy_pawns(t_pw),
        .castle(castle), .ep_target(ep), .white_to_move(white)
    );

    // flip a bitboard rank by rank (square n goes to n xor 56)
    function [63:0] flip;
        input [63:0] b;
        flip = {b[7:0], b[15:8], b[23:16], b[31:24], b[39:32], b[47:40], b[55:48], b[63:56]};
    endfunction

    // the side to move is "own" and is always seen as white - black is flipped
    wire [63:0] own_kn = white ? s_kn : flip(s_kn);
    wire [63:0] own_bi = white ? s_bi : flip(s_bi);
    wire [63:0] own_ro = white ? s_ro : flip(s_ro);
    wire [63:0] own_qu = white ? s_qu : flip(s_qu);
    wire [63:0] own_ki = white ? s_ki : flip(s_ki);
    wire [63:0] own_pw = white ? s_pw : flip(s_pw);

    wire [63:0] en_kn = white ? t_kn : flip(t_kn);
    wire [63:0] en_bi = white ? t_bi : flip(t_bi);
    wire [63:0] en_ro = white ? t_ro : flip(t_ro);
    wire [63:0] en_qu = white ? t_qu : flip(t_qu);
    wire [63:0] en_ki = white ? t_ki : flip(t_ki);
    wire [63:0] en_pw = white ? t_pw : flip(t_pw);

    wire [63:0] own_all = own_kn | own_bi | own_ro | own_qu | own_ki | own_pw;
    wire [63:0] en_all = en_kn | en_bi | en_ro | en_qu | en_ki | en_pw;
    wire [63:0] occ_view = own_all | en_all;
    wire [63:0] ep_view = white ? ep : flip(ep);
    // castle order is {black queenside, black kingside, white queenside, white kingside}
    wire [3:0] castle_view = white ? castle : {castle[1:0], castle[3:2]};

    wire [63:0] att_en;
    attack_map #(.WHITE(0)) map_en (
        .knights(en_kn), .bishops(en_bi), .rooks(en_ro), .queens(en_qu), .king(en_ki), .pawns(en_pw),
        .occ(occ_view), .attacks(att_en));

    wire gen_valid, gen_done, filt_in_ready, filt_valid;
    wire [15:0] gen_data, filt_data;
    move_gen #(.WHITE(1)) gen (
        .clk(clk), .rst(rst), .start(st == S_START),
        .own_knights(own_kn), .own_bishops(own_bi), .own_rooks(own_ro), .own_queens(own_qu),
        .own_king(own_ki), .own_pawns(own_pw), .occ(occ_view), .enemy_occ(en_all), .enemy_pawns(en_pw),
        .ep_target(ep_view), .castle_rights(castle_view), .enemy_attacks(att_en),
        .move_ready(filt_in_ready), .move_valid(gen_valid), .move_data(gen_data), .done(gen_done));
    wire filt_busy;
    legal_filter #(.WHITE(1)) filt (
        .clk(clk), .rst(rst), .busy(filt_busy),
        .own_knights(own_kn), .own_bishops(own_bi), .own_rooks(own_ro), .own_queens(own_qu),
        .own_king(own_ki), .own_pawns(own_pw),
        .enemy_knights(en_kn), .enemy_bishops(en_bi), .enemy_rooks(en_ro), .enemy_queens(en_qu),
        .enemy_king(en_ki), .enemy_pawns(en_pw),
        .in_valid(gen_valid), .in_data(gen_data), .in_ready(filt_in_ready),
        .out_valid(filt_valid), .out_data(filt_data), .out_ready(st == S_SCAN));

    // moves come out in the flipped view when black is to move - from and to both xor 56
    wire flipped = !white;
    wire [15:0] legal_data = filt_data ^ (flipped ? 16'h0E38 : 16'h0000);
    wire legal_valid = filt_valid;

    // control
    assign apply_now = (st == S_APPLY);
    assign apply_move = chosen;
    assign load_now = load_start || ((st == S_RETURN) && (lvl != 2'd0));
    // a position given with white and black groups is turned into own and enemy groups (only when black is to move)
    wire [836:0] start_own = load_pos[836] ? load_pos : {load_pos[836:768], load_pos[383:0], load_pos[767:384]};
    assign load_value = load_start ? start_own : saved_q;

    // both memories read on every clock, so the data arrives one cycle after the address
    always @(posedge clk) begin
        rd_q <= legal_buf[{lvl[0], idx[lvl]}];
        saved_q <= saved[lvl - 2'd1];
    end
    assign done = (st == S_FINISH);
    assign count = total;

    always @(posedge clk) begin
        if (rst) begin
            st <= S_IDLE;
            lvl <= 2'd0;
            total <= 32'd0;
        end else begin
            case (st)
                S_IDLE: begin
                    if (start) begin
                        total <= 32'd0;
                        lvl <= 2'd0;
                        idx[0] <= 8'd0;
                        st <= S_START;
                    end
                end

                S_START: begin
                    seen <= 8'd0;
                    st <= S_SCAN;
                end

                S_SCAN: begin
                    if (legal_valid && lvl == 2'd2)
                        total <= total + 32'd1; // depth 3, count and do not play
                    if (legal_valid && lvl != 2'd2) begin
                        legal_buf[{lvl[0], seen}] <= legal_data; // record the move for this node
                        seen <= seen + 8'd1;
                    end
                    if (gen_done && !filt_busy) begin
                        if (lvl == 2'd2) begin
                            st <= S_RETURN;
                        end else begin
                            nmoves[lvl[0]] <= seen;
                            st <= S_WAIT;
                        end
                    end
                end

                S_APPLY: begin
                    saved[lvl] <= live; // save this level's position before the move
                    lvl <= lvl + 2'd1;
                    idx[lvl + 2'd1] <= 8'd0;
                    st <= S_START;
                end

                S_RETURN: begin
                    // the position is restored by load_now, the parent tries its next move
                    lvl <= lvl - 2'd1;
                    idx[lvl - 2'd1] <= idx[lvl - 2'd1] + 8'd1;
                    st <= S_WAIT;
                end

                S_WAIT: begin
                    st <= S_NEXT;
                end

                S_NEXT: begin
                    if (idx[lvl] < nmoves[lvl[0]]) begin
                        chosen <= rd_q;
                        st <= S_APPLY;
                    end else if (lvl == 2'd0) begin
                        st <= S_FINISH;
                    end else begin
                        st <= S_RETURN;
                    end
                end

                S_FINISH: begin
                    st <= S_IDLE;
                end

                default: st <= S_IDLE;
            endcase
        end
    end

endmodule
