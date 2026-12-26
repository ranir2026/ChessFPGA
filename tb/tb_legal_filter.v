`timescale 1ns/1ps

module tb_legal_filter;

    reg  [63:0] own_kn, own_bi, own_ro, own_qu, own_ki, own_pw;
    reg  [63:0] en_kn, en_bi, en_ro, en_qu, en_ki, en_pw;
    reg         in_valid;
    reg  [15:0] in_data;
    wire        in_ready;
    wire        out_valid;
    wire [15:0] out_data;
    reg         out_ready;

    reg clk = 0;
    always #5 clk = ~clk;
    reg rst = 0;
    wire busy;

    legal_filter #(.WHITE(1)) dut (
        .clk(clk), .rst(rst), .busy(busy),
        .own_knights(own_kn), .own_bishops(own_bi), .own_rooks(own_ro),
        .own_queens(own_qu), .own_king(own_ki), .own_pawns(own_pw),
        .enemy_knights(en_kn), .enemy_bishops(en_bi), .enemy_rooks(en_ro),
        .enemy_queens(en_qu), .enemy_king(en_ki), .enemy_pawns(en_pw),
        .in_valid(in_valid), .in_data(in_data), .in_ready(in_ready),
        .out_valid(out_valid), .out_data(out_data), .out_ready(out_ready)
    );

    integer errors;

    // square s as a one-hot bitboard (s = rank*8 + file, a1 = 0)
    function [63:0] sq(input integer s);
        sq = 64'd1 << s;
    endfunction

    // move encoding: {kind, to, from}
    function [15:0] mv(input integer from, input integer to, input integer kind);
        mv = (kind << 12) | (to << 6) | from;
    endfunction

    task clear_all;
        begin
            own_kn = 0; own_bi = 0; own_ro = 0; own_qu = 0; own_ki = 0; own_pw = 0;
            en_kn = 0;  en_bi = 0;  en_ro = 0;  en_qu = 0;  en_ki = 0;  en_pw = 0;
        end
    endtask

    // play one move through the filter; expect it to be passed (legal) or dropped (illegal)
    // the filter has two pipeline stages, so the answer appears two clock ticks after the move goes in
    task expect_move(input [8*40-1:0] name, input [15:0] m, input expect_legal);
        begin
            in_data = m;
            in_valid = 1;
            out_ready = 1;
            @(negedge clk); // move enters stage 1 on this tick
            in_valid = 0;
            @(negedge clk); // move is in stage 2 now
            #1;
            if (out_valid !== expect_legal) begin
                errors = errors + 1;
                $display("LEGAL FAIL %0s: move %h got legal=%b expected %b", name, m, out_valid, expect_legal);
            end
            @(negedge clk); // consumed (or dropped) on this tick
            #1;
            if (busy !== 1'b0) begin
                errors = errors + 1;
                $display("BUSY FAIL %0s: filter still busy", name);
            end
        end
    endtask

    initial begin
        errors = 0;

        // test 1 - pinned rook: e2 rook pinned to the e1 king by the e8 rook
        clear_all;
        own_ki = sq(4);   // e1
        own_ro = sq(12);  // e2
        en_ro  = sq(60);  // e8
        expect_move("pinned rook sideways", mv(12, 11, 0), 1'b0); // e2 -> d2 leaves the file
        expect_move("pinned rook along pin", mv(12, 52, 0), 1'b1); // e2 -> e7 stays on the file

        // test 2 - king cannot step into an attacked square
        clear_all;
        own_ki = sq(4);   // e1
        en_ro  = sq(61);  // f8 rook attacks the whole f-file
        expect_move("king into f-file", mv(4, 5, 0), 1'b0); // e1 -> f1 is attacked
        expect_move("king to safe square", mv(4, 3, 0), 1'b1); // e1 -> d1 is not

        // test 3 - king steps back along the line of a slider: the square it leaves is empty after the move
        clear_all;
        own_ki = sq(4);   // e1
        en_ro  = sq(60);  // e8 rook gives check along the e-file
        expect_move("king along check line", mv(4, 12, 0), 1'b0); // e1 -> e2 is still on the e-file

        // test 4 - in check: a move that does not block or capture is illegal
        clear_all;
        own_ki = sq(4);   // e1
        own_ro = sq(8);   // a2
        en_ro  = sq(60);  // e8 checks the king
        expect_move("ignore check", mv(8, 9, 0), 1'b0);    // a2 -> b2 does nothing about the check
        expect_move("block the check", mv(8, 12, 0), 1'b1); // a2 -> e2 blocks on the e-file

        // test 5 - capturing the checking piece is legal
        clear_all;
        own_ki = sq(4);   // e1
        en_ro  = sq(60);  // e8 rook checks along the e-file
        own_qu = sq(56);  // a8 queen takes the rook on e8 along the 8th rank
        expect_move("capture the checker", mv(56, 60, 2), 1'b1);

        // test 6 - en passant that exposes the king along the rank (both pawns leave rank 5)
        clear_all;
        own_ki = sq(32);  // a5
        own_pw = sq(36);  // e5 white pawn
        en_pw  = sq(35);  // d5 black pawn, just double-pushed
        en_ro  = sq(39);  // h5 rook behind the pawns
        expect_move("ep exposes king on rank", mv(36, 43, 3), 1'b0); // e5 x d6 e.p.

        // the same en passant without the rook is legal
        clear_all;
        own_ki = sq(32);  // a5
        own_pw = sq(36);  // e5
        en_pw  = sq(35);  // d5
        expect_move("ep with no pin", mv(36, 43, 3), 1'b1);

        // test 7 - castling through an attacked square is not allowed (the king lands on an attacked g1)
        clear_all;
        own_ki = sq(4);   // e1
        own_ro = sq(0) | sq(7);
        en_ro  = sq(54);  // g7 rook attacks the g-file down to g1
        expect_move("castle into attacked g1", mv(4, 6, 12), 1'b0);

        // test 8 - castling is legal when nothing attacks the king's landing square
        clear_all;
        own_ki = sq(4);   // e1
        own_ro = sq(0) | sq(7);
        en_ro  = sq(58);  // c8 rook does not reach e1 or g1
        expect_move("castle kingside clear", mv(4, 6, 12), 1'b1);

        // test 9 - a promotion that does not answer a check is illegal
        clear_all;
        own_ki = sq(4);   // e1
        own_pw = sq(48);  // a7 pawn (white promotes on rank 8)
        en_ro  = sq(60);  // e8 rook gives check along the e-file; the pawn does not block it
        expect_move("promote, still in check", mv(48, 56, 4), 1'b0);

        // test 10 - out_valid waits for out_ready (a legal move is held until the consumer accepts it)
        clear_all;
        own_ki = sq(4);
        in_data = mv(4, 3, 0);
        in_valid = 1;
        out_ready = 0;
        @(negedge clk);
        in_valid = 0;
        @(negedge clk);
        #1;
        // held: the legal move stays on out_valid while the consumer is not ready
        if (out_valid !== 1'b1) begin
            errors = errors + 1;
            $display("HANDSHAKE FAIL: legal move not held while consumer not ready");
        end
        @(negedge clk);
        #1;
        if (out_valid !== 1'b1) begin
            errors = errors + 1;
            $display("HANDSHAKE FAIL: move dropped while consumer not ready");
        end
        out_ready = 1;
        @(negedge clk);
        #1;
        if (out_valid !== 1'b0 || busy !== 1'b0) begin
            errors = errors + 1;
            $display("HANDSHAKE FAIL: move not taken once consumer is ready");
        end

        if (errors == 0) begin
            $display("PASS: all tests");
        end else begin
            $display("FAIL: %0d errors", errors);
        end

        $finish;
    end

endmodule
