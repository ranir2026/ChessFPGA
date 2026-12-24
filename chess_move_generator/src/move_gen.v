module move_gen #(
    parameter WHITE = 1 // 1 = generate white moves, 0 = black moves
) (
    input wire clk,
    input wire rst, // synchronous reset, active high
    input wire start, // begin generating moves for this position (ignored while busy)
    input wire [63:0] own_knights,
    input wire [63:0] own_bishops,
    input wire [63:0] own_rooks,
    input wire [63:0] own_queens,
    input wire [63:0] own_king,
    input wire [63:0] own_pawns,
    input wire [63:0] occ, // occupied squares
    input wire [63:0] enemy_occ, // enemy pieces
    input wire [63:0] enemy_pawns, // enemy pawns
    input wire [63:0] ep_target, // en passant square from the last move, 0 if none
    input wire [3:0] castle_rights, // {black queenside, black kingside, white queenside, white kingside}
    input wire [63:0] enemy_attacks, // every square the enemy attacks (from attack_map)
    input wire move_ready, // consumer accepts the current move
    
    output wire move_valid, // a move is on move_data
    output wire [15:0] move_data, // {kind, to, from}
    output wire done // one-cycle pulse when every move has been emitted
);

    /*
    generator functions in "passes" - each pass is one kind of move for one piece type, i.e. knight quiet, knight capture, bishop quiet, bishop capture... etc... then pawn pushes, double push, etc
    within each pass, the source's targets are given to the serializer which emits one move per handshake before moving on
    */

    localparam [63:0] RANK1 = 64'h0000_0000_0000_00FF;
    localparam [63:0] RANK8 = 64'hFF00_0000_0000_0000;
    localparam [63:0] LAST_RANK = WHITE ? RANK8 : RANK1; // promotion rank for this side

    // passes: 0 knights, 1 bishops, 2 rooks, 3 queens, 4 king, 5 pawns, 6-7 castling
    // every piece is visited once per pass; its kinds (quiet and capture, or the 12 pawn kinds) are handled inside the visit
    localparam [4:0] LAST_PASS = 5'd7;

    // state numbers
    localparam [2:0] S_IDLE = 3'd0;
    localparam [2:0] S_LOAD = 3'd1; // load the source set for this pass
    localparam [2:0] S_PICK = 3'd2; // choose the next source, or move to the next pass
    localparam [2:0] S_START = 3'd3; // start the serializer on this source
    localparam [2:0] S_WAIT = 3'd4; // wait until the serializer has emitted all targets
    localparam [2:0] S_FINISH = 3'd5;
    localparam [2:0] S_KIND = 3'd6; // pawn pass only: choose the next kind of move for the current pawn

    reg [2:0] state;
    reg [4:0] pass;
    reg [63:0] src_left; // on this pass, the sources that havent been handled yet
    reg [63:0] cur; // current source being handled
    reg [3:0] kidx; // which kind of move is next for the current source

    // the move kind number used by the case statements below (same numbering as before the pawn change)
    wire [4:0] sel = (pass <= 5'd5) ? ({pass[3:0], 1'b0} + {1'b0, kidx}) : (pass == 5'd6) ? 5'd22 : 5'd23;

    // how many kinds this pass has for one source: 2 for a piece (quiet, capture), 12 for a pawn, 1 for castling
    wire [3:0] kmax = (pass == 5'd5) ? 4'd12 : (pass >= 5'd6) ? 4'd1 : 4'd2;

    // the source set of the next pass, loaded when this pass runs out (saves a load cycle per pass)
    wire [4:0] pass_plus = pass + 5'd1;
    reg [63:0] group_next;
    always @* begin
        case (pass_plus)
            5'd0: group_next = own_knights;
            5'd1: group_next = own_bishops;
            5'd2: group_next = own_rooks;
            5'd3: group_next = own_queens;
            5'd4, 5'd6, 5'd7: group_next = own_king;
            default: group_next = own_pawns;
        endcase
    end

    // pawn kinds that have any target for any of our pawns in this position (only used in the pawn pass)
    wire [63:0] pa_att, pa_cap, pa_ep, pa_rem, pa_single, pa_double;
    pawn_attacks #(.WHITE(WHITE)) pawn_any (
        .pawns(own_pawns), .enemy_pawns(enemy_pawns), .enemy_occ(enemy_occ), .occ(occ),
        .ep_target(ep_target), .attacks(pa_att), .captures(pa_cap), .ep_captures(pa_ep),
        .ep_removed(pa_rem), .single_pushes(pa_single), .double_pushes(pa_double)
    );

    wire [11:0] kind_any;
    assign kind_any[0]   = |(pa_single & ~LAST_RANK);
    assign kind_any[1]   = |pa_double;
    assign kind_any[2]   = |(pa_cap & ~LAST_RANK);
    assign kind_any[3]   = |pa_ep;
    assign kind_any[7:4] = {4{|(pa_single & LAST_RANK)}};
    assign kind_any[11:8] = {4{|(pa_cap & LAST_RANK)}};

    // in the pawn pass, kinds that have no target for any pawn are skipped; other passes skip nothing
    wire [11:0] kind_eff = (pass == 5'd5) ? kind_any : 12'hFFF;

    // the first kind at or after kidx that might have targets (12 if none)
    reg [3:0] next_kidx;
    integer j;
    always @* begin
        next_kidx = 4'd12;
        for (j = 11; j >= 0; j = j - 1)
            if ((j >= kidx) && kind_eff[j]) next_kidx = j;
    end

    // which pieces are the sources for each pass
    reg [63:0] group_now;
    always @* begin
        case (pass)
            5'd0: group_now = own_knights;
            5'd1: group_now = own_bishops;
            5'd2: group_now = own_rooks;
            5'd3: group_now = own_queens;
            5'd4, 5'd6, 5'd7: group_now = own_king; // castling starts from the king
            default: group_now = own_pawns;
        endcase
    end

    // piece attack maps for the single source in cur
    wire [63:0] kn_att, kn_cap;
    wire [63:0] bi_att, bi_cap;
    wire [63:0] ro_att, ro_cap;
    wire [63:0] qu_att, qu_cap;
    wire [63:0] ki_att, ki_cap;
    wire [63:0] pw_att, pw_cap, pw_ep, pw_single, pw_double, pw_removed;

    knight_attacks knight (
        .knights(cur), .enemy_occ(enemy_occ), .attacks(kn_att), .captures(kn_cap)
    );

    bishop_attacks bishop (
        .bishops(cur), .occ(occ), .enemy_occ(enemy_occ), .attacks(bi_att), .captures(bi_cap)
    );

    rook_attacks rook (
        .rooks(cur), .occ(occ), .enemy_occ(enemy_occ), .attacks(ro_att), .captures(ro_cap)
    );

    queen_attacks queen (
        .queens(cur), .occ(occ), .enemy_occ(enemy_occ), .attacks(qu_att), .captures(qu_cap)
    );

    king_attacks king (
        .kings(cur), .enemy_occ(enemy_occ), .attacks(ki_att), .captures(ki_cap)
    );

    pawn_attacks #(.WHITE(WHITE)) pawn (
        .pawns(cur), .enemy_pawns(enemy_pawns), .enemy_occ(enemy_occ), .occ(occ),
        .ep_target(ep_target), .attacks(pw_att), .captures(pw_cap), .ep_captures(pw_ep),
        .ep_removed(pw_removed), .single_pushes(pw_single), .double_pushes(pw_double)
    );

    // castling: the king's target squares, given the castling rights and the current king square
    wire [63:0] ks_target, qs_target;
    castle_gen #(.WHITE(WHITE)) castling (
        .king(cur), .rooks(own_rooks), .occ(occ), .enemy_attacks(enemy_attacks),
        .can_kingside(WHITE ? castle_rights[0] : castle_rights[2]),
        .can_queenside(WHITE ? castle_rights[1] : castle_rights[3]),
        .kingside_target(ks_target), .queenside_target(qs_target)
    );

    // targets for the current pass and source, plus the kind of move for that pass
    reg [63:0] targets;
    reg [3:0]  kind;

    always @* begin
        case (sel)
            5'd0:  targets = kn_att & ~occ;     // knight quiet
            5'd1:  targets = kn_cap;            // knight capture
            5'd2:  targets = bi_att & ~occ;     // bishop quiet
            5'd3:  targets = bi_cap;            // bishop capture
            5'd4:  targets = ro_att & ~occ;     // rook quiet
            5'd5:  targets = ro_cap;            // rook capture
            5'd6:  targets = qu_att & ~occ;     // queen quiet
            5'd7:  targets = qu_cap;            // queen capture
            5'd8:  targets = ki_att & ~occ;     // king quiet
            5'd9:  targets = ki_cap;            // king capture
            5'd10: targets = pw_single & ~LAST_RANK; // pawn push
            5'd11: targets = pw_double;              // pawn double push
            5'd12: targets = pw_cap & ~LAST_RANK;    // pawn capture
            5'd13: targets = pw_ep;                  // en passant
            5'd14, 5'd15, 5'd16, 5'd17: targets = pw_single & LAST_RANK;  // promotion push (N, B, R, Q)
            5'd18, 5'd19, 5'd20, 5'd21: targets = pw_cap & LAST_RANK;     // promotion capture (N, B, R, Q)
            5'd22: targets = ks_target;              // kingside castle
            default: targets = qs_target;            // queenside castle
        endcase
    end

    always @* begin
        case (sel)
            5'd0:  kind = 4'd0;   // quiet
            5'd1:  kind = 4'd2;   // capture
            5'd2:  kind = 4'd0;
            5'd3:  kind = 4'd2;
            5'd4:  kind = 4'd0;
            5'd5:  kind = 4'd2;
            5'd6:  kind = 4'd0;
            5'd7:  kind = 4'd2;
            5'd8:  kind = 4'd0;
            5'd9:  kind = 4'd2;

            // pawns start here
            5'd10: kind = 4'd0;
            5'd11: kind = 4'd1;   // double push
            5'd12: kind = 4'd2;
            5'd13: kind = 4'd3;   // en passant
            5'd14: kind = 4'd4;   // promote to knight
            5'd15: kind = 4'd5;   // promote to bishop
            5'd16: kind = 4'd6;   // promote to rook
            5'd17: kind = 4'd7;   // promote to queen
            5'd18: kind = 4'd8;   // promote to knight with capture
            5'd19: kind = 4'd9;
            5'd20: kind = 4'd10;
            5'd21: kind = 4'd11;

            // castling starts here
            5'd22: kind = 4'd12;  // kingside castle
            default: kind = 4'd13; // queenside castle
        endcase
    end

    // index of the source square in cur - cur is a number with only one bit set to 1
    reg [5:0] from_idx;
    integer i;
    always @* begin
        from_idx = 6'd0;
        for (i = 63; i >= 0; i = i - 1)
            if (cur[i]) from_idx = i[5:0];
    end

    // serializer turns this source's targets into moves
    wire ser_done;
    move_serializer ser (
        .clk(clk),
        .rst(rst),
        .start(state == S_START),
        .targets(targets),
        .from(from_idx),
        .kind(kind),
        .move_ready(move_ready),
        .move_valid(move_valid),
        .move_data(move_data),
        .done(ser_done)
    );

    assign done = (state == S_FINISH);

    // runs on every clock tick; each tick moves the state machine at most one step
    always @(posedge clk) begin
        if (rst) begin
            state    <= S_IDLE;  // reset: go idle and clear the counters
            pass     <= 5'd0;    // start from the first pass next time
            src_left <= 64'd0;   // no sources left to handle
            cur      <= 64'd0;   // no source selected
            kidx     <= 4'd0;
        end else begin
            case (state)
                S_IDLE: begin
                    // wait for a request; ignore everything else until then
                    if (start) begin
                        pass  <= 5'd0;   // begin at pass 0
                        state <= S_LOAD;
                    end
                end

                S_LOAD: begin
                    // load every piece of this pass's type into src_left (group_now depends on pass)
                    src_left <= group_now;
                    kidx     <= 4'd0;
                    state    <= S_PICK;
                end

                S_PICK: begin
                    if (src_left == 64'd0) begin
                        // no pieces left in this pass
                        if (pass == LAST_PASS)
                            state <= S_FINISH;      // that was the last pass
                        else begin
                            pass     <= pass + 5'd1; // move on to the next pass
                            src_left <= group_next;  // and load its pieces right away
                            kidx     <= 4'd0;
                            state    <= S_PICK;
                        end
                    end else begin
                        // at least one piece left: select the lowest one as the current source
                        cur   <= src_left & (~src_left + 64'd1); // lowest set bit of src_left
                        state <= S_KIND;
                    end
                end

                S_KIND: begin
                    // all kinds for this source, skipping kinds with no targets
                    if (kidx == kmax) begin
                        src_left <= src_left & (src_left - 64'd1); // this piece is finished
                        kidx     <= 4'd0;
                        state    <= S_PICK;
                    end else if (next_kidx != kidx) begin
                        kidx <= next_kidx;       // skip kinds that have no target anywhere
                    end else if (targets != 64'd0) begin
                        state <= S_START;
                    end else begin
                        kidx <= kidx + 4'd1;
                    end
                end

                S_START: begin
                    // one tick: this is when start is high for the serializer (see state == S_START above)
                    state <= S_WAIT;
                end

                S_WAIT: begin
                    // stay here until the serializer has emitted every target of cur
                    if (ser_done) begin
                        // go on to the next kind for the same source
                        kidx  <= kidx + 4'd1;
                        state <= S_KIND;
                    end
                end

                S_FINISH: begin
                    state <= S_IDLE;
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
