module perft (
    input wire clk,
    input wire rst, // game state goes back to starting position
    input wire start, // count the legal moves of the current position to depth 3
    input wire load_start, // with start: load load_pos first instead of the current position
    input wire [836:0] load_pos, // position to load, packed as described below

    output wire done, // one-cycle pulse when the count is ready
    output wire [31:0] count // number of leaves at depth 3
);

    /*
    looks at the move tree to depth 3 (player A moves, then B, then A) - and counts all leaf nodes

    Positions are saved as one vector:
      {white_to_move, ep, castle, b_pawns, b_king, b_queens, b_rooks, b_bishops, b_knights,
       w_pawns, w_king, w_queens, w_rooks, w_bishops, w_knights}
    */

    localparam [2:0] S_IDLE = 3'd0;
    localparam [2:0] S_START = 3'd1; // start the generator for this node
    localparam [2:0] S_SCAN = 3'd2; // take legal moves from the generator
    localparam [2:0] S_APPLY = 3'd3; // save the position and play the chosen move
    localparam [2:0] S_RETURN = 3'd4; // go up one level, restoring that level's position
    localparam [2:0] S_FINISH = 3'd5;
    localparam [2:0] S_NEXT = 3'd6; // take the next recorded move of this node (or leave it)

    reg [2:0] st;
    reg [1:0] lvl; // 0, 1, 2
    reg [7:0] idx [0:2]; // index of the next legal move to try at each level
    reg [7:0] seen; // legal moves seen so far at this node
    reg [15:0] legal_buf [0:511]; // legal moves recorded at levels 0 and 1 (256 slots each)
    reg [7:0] nmoves [0:1]; // how many legal moves levels 0 and 1 have
    reg [15:0] chosen; // that move
    reg [31:0] total;
    reg [836:0] saved [0:1]; // saved positions for levels 0 and 1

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
    wire [63:0] w_all = w_kn | w_bi | w_ro | w_qu | w_ki | w_pw;
    wire [63:0] b_all = b_kn | b_bi | b_ro | b_qu | b_ki | b_pw;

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

    // the legal moves for the side to move - one generator and filter per color
    wire start_w = (st == S_START) && white;
    wire start_b = (st == S_START) && !white;
    wire take = (st == S_SCAN); // accept legal moves only while scanning

    wire [63:0] att_b, att_w;
    attack_map #(.WHITE(0)) map_b (
        .knights(b_kn), .bishops(b_bi), .rooks(b_ro), .queens(b_qu), .king(b_ki), .pawns(b_pw),
        .occ(occ_all), .attacks(att_b));
    attack_map #(.WHITE(1)) map_w (
        .knights(w_kn), .bishops(w_bi), .rooks(w_ro), .queens(w_qu), .king(w_ki), .pawns(w_pw),
        .occ(occ_all), .attacks(att_w));

    wire gw_valid, gw_done, fw_in_ready, fw_valid;
    wire [15:0] gw_data, fw_data;
    move_gen #(.WHITE(1)) gen_w (
        .clk(clk), .rst(rst), .start(start_w),
        .own_knights(w_kn), .own_bishops(w_bi), .own_rooks(w_ro), .own_queens(w_qu),
        .own_king(w_ki), .own_pawns(w_pw), .occ(occ_all), .enemy_occ(b_all), .enemy_pawns(b_pw),
        .ep_target(ep), .castle_rights(castle), .enemy_attacks(att_b),
        .move_ready(fw_in_ready), .move_valid(gw_valid), .move_data(gw_data), .done(gw_done));
    legal_filter #(.WHITE(1)) filt_w (
        .own_knights(w_kn), .own_bishops(w_bi), .own_rooks(w_ro), .own_queens(w_qu),
        .own_king(w_ki), .own_pawns(w_pw),
        .enemy_knights(b_kn), .enemy_bishops(b_bi), .enemy_rooks(b_ro), .enemy_queens(b_qu),
        .enemy_king(b_ki), .enemy_pawns(b_pw),
        .in_valid(gw_valid), .in_data(gw_data), .in_ready(fw_in_ready),
        .out_valid(fw_valid), .out_data(fw_data), .out_ready(take));

    wire gb_valid, gb_done, fb_in_ready, fb_valid;
    wire [15:0] gb_data, fb_data;
    move_gen #(.WHITE(0)) gen_b (
        .clk(clk), .rst(rst), .start(start_b),
        .own_knights(b_kn), .own_bishops(b_bi), .own_rooks(b_ro), .own_queens(b_qu),
        .own_king(b_ki), .own_pawns(b_pw), .occ(occ_all), .enemy_occ(w_all), .enemy_pawns(w_pw),
        .ep_target(ep), .castle_rights(castle), .enemy_attacks(att_w),
        .move_ready(fb_in_ready), .move_valid(gb_valid), .move_data(gb_data), .done(gb_done));
    legal_filter #(.WHITE(0)) filt_b (
        .own_knights(b_kn), .own_bishops(b_bi), .own_rooks(b_ro), .own_queens(b_qu),
        .own_king(b_ki), .own_pawns(b_pw),
        .enemy_knights(w_kn), .enemy_bishops(w_bi), .enemy_rooks(w_ro), .enemy_queens(w_qu),
        .enemy_king(w_ki), .enemy_pawns(w_pw),
        .in_valid(gb_valid), .in_data(gb_data), .in_ready(fb_in_ready),
        .out_valid(fb_valid), .out_data(fb_data), .out_ready(take));

    // the generator and filter for the side to move
    wire legal_valid = white ? fw_valid : fb_valid;
    wire [15:0] legal_data = white ? fw_data : fb_data;
    wire gen_done = white ? gw_done : gb_done;

    // control
    assign apply_now = (st == S_APPLY);
    assign apply_move = chosen;
    assign load_now = load_start || ((st == S_RETURN) && (lvl != 2'd0));
    assign load_value = load_start ? load_pos : saved[lvl - 2'd1];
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
                        total <= total + 32'd1; // depth 3: count, do not play
                    if (legal_valid && lvl != 2'd2) begin
                        legal_buf[{lvl[0], seen}] <= legal_data; // record the move for this node
                        seen <= seen + 8'd1;
                    end
                    if (gen_done) begin
                        if (lvl == 2'd2) begin
                            st <= S_RETURN;
                        end else begin
                            nmoves[lvl[0]] <= seen;
                            st <= S_NEXT;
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
                    // the position is restored by load_now; the parent tries its next move
                    lvl <= lvl - 2'd1;
                    idx[lvl - 2'd1] <= idx[lvl - 2'd1] + 8'd1;
                    st <= S_NEXT;
                end

                S_NEXT: begin
                    if (idx[lvl] < nmoves[lvl[0]]) begin
                        chosen <= legal_buf[{lvl[0], idx[lvl]}];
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
