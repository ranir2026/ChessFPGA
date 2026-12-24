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

    // the live position
    wire [63:0] w_kn, w_bi, w_ro, w_qu, w_ki, w_pw;
    wire [63:0] b_kn, b_bi, b_ro, b_qu, b_ki, b_pw;
    wire [3:0] castle;
    wire [63:0] ep;
    wire white;

    wire [836:0] live = {white, ep, castle, b_pw, b_ki, b_qu, b_ro, b_bi, b_kn, w_pw, w_ki, w_qu, w_ro, w_bi, w_kn};

    wire apply_now;
    wire [15:0] apply_move;
    wire load_now;
    wire [836:0] load_value;
    wire load_white = load_value[836];

    wire [63:0] occ_all = w_kn | w_bi | w_ro | w_qu | w_ki | w_pw | b_kn | b_bi | b_ro | b_qu | b_ki | b_pw;

    game_state position (
        .clk(clk), .rst(rst),
        .load(load_now),
        .load_w_knights(load_value[63:0]), .load_w_bishops(load_value[127:64]),
        .load_w_rooks(load_value[191:128]), .load_w_queens(load_value[255:192]),
        .load_w_king(load_value[319:256]), .load_w_pawns(load_value[383:320]),
        .load_b_knights(load_value[447:384]), .load_b_bishops(load_value[511:448]),
        .load_b_rooks(load_value[575:512]), .load_b_queens(load_value[639:576]),
        .load_b_king(load_value[703:640]), .load_b_pawns(load_value[767:704]),
        .load_castle(load_value[771:768]), .load_ep(load_value[835:772]),
        .load_white_to_move(load_white),
        .apply(apply_now), .move(apply_move),
        .w_knights(w_kn), .w_bishops(w_bi), .w_rooks(w_ro), .w_queens(w_qu), .w_king(w_ki), .w_pawns(w_pw),
        .b_knights(b_kn), .b_bishops(b_bi), .b_rooks(b_ro), .b_queens(b_qu), .b_king(b_ki), .b_pawns(b_pw),
        .castle(castle), .ep_target(ep), .white_to_move(white)
    );

    // flip a bitboard rank by rank (square n goes to n xor 56)
    function [63:0] flip;
        input [63:0] b;
        flip = {b[7:0], b[15:8], b[23:16], b[31:24], b[39:32], b[47:40], b[55:48], b[63:56]};
    endfunction

    // the side to move is "own" and is always seen as white - black is flipped and swapped
    wire [63:0] own_kn = white ? w_kn : flip(b_kn);
    wire [63:0] own_bi = white ? w_bi : flip(b_bi);
    wire [63:0] own_ro = white ? w_ro : flip(b_ro);
    wire [63:0] own_qu = white ? w_qu : flip(b_qu);
    wire [63:0] own_ki = white ? w_ki : flip(b_ki);
    wire [63:0] own_pw = white ? w_pw : flip(b_pw);

    wire [63:0] en_kn = white ? b_kn : flip(w_kn);
    wire [63:0] en_bi = white ? b_bi : flip(w_bi);
    wire [63:0] en_ro = white ? b_ro : flip(w_ro);
    wire [63:0] en_qu = white ? b_qu : flip(w_qu);
    wire [63:0] en_ki = white ? b_ki : flip(w_ki);
    wire [63:0] en_pw = white ? b_pw : flip(w_pw);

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
    legal_filter #(.WHITE(1)) filt (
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
    assign load_value = load_start ? load_pos : saved_q;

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
                    if (gen_done) begin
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
