`timescale 1ns/1ps

module tb_game_state;

    reg clk = 0;
    always #5 clk = ~clk;

    reg rst = 1;
    reg load = 0;
    reg [63:0] l_w_kn = 0, l_w_bi = 0, l_w_ro = 0, l_w_qu = 0, l_w_ki = 0, l_w_pw = 0;
    reg [63:0] l_b_kn = 0, l_b_bi = 0, l_b_ro = 0, l_b_qu = 0, l_b_ki = 0, l_b_pw = 0;
    reg [3:0] l_castle = 4'b1111;
    reg [63:0] l_ep = 0;
    reg l_white = 1;
    reg apply = 0;
    reg [15:0] move = 0;

    wire [63:0] w_kn, w_bi, w_ro, w_qu, w_ki, w_pw;
    wire [63:0] b_kn, b_bi, b_ro, b_qu, b_ki, b_pw;
    wire [3:0] castle;
    wire [63:0] ep;
    wire white_to_move;

    game_state dut (
        .clk(clk), .rst(rst),
        .load(load),
        .load_w_knights(l_w_kn), .load_w_bishops(l_w_bi), .load_w_rooks(l_w_ro),
        .load_w_queens(l_w_qu), .load_w_king(l_w_ki), .load_w_pawns(l_w_pw),
        .load_b_knights(l_b_kn), .load_b_bishops(l_b_bi), .load_b_rooks(l_b_ro),
        .load_b_queens(l_b_qu), .load_b_king(l_b_ki), .load_b_pawns(l_b_pw),
        .load_castle(l_castle), .load_ep(l_ep), .load_white_to_move(l_white),
        .apply(apply), .move(move),
        .w_knights(w_kn), .w_bishops(w_bi), .w_rooks(w_ro), .w_queens(w_qu), .w_king(w_ki), .w_pawns(w_pw),
        .b_knights(b_kn), .b_bishops(b_bi), .b_rooks(b_ro), .b_queens(b_qu), .b_king(b_ki), .b_pawns(b_pw),
        .castle(castle), .ep_target(ep), .white_to_move(white_to_move)
    );

    integer errors;

    function [63:0] sq(input integer s);
        sq = 64'd1 << s;
    endfunction

    // one move, applied on one clock tick
    task play(input integer from, input integer to, input integer kind);
        begin
            @(negedge clk);
            move = (kind << 12) | (to << 6) | from;
            apply = 1;
            @(negedge clk);
            apply = 0;
        end
    endtask

    task load_clear;
        begin
            l_w_kn = 0; l_w_bi = 0; l_w_ro = 0; l_w_qu = 0; l_w_ki = 0; l_w_pw = 0;
            l_b_kn = 0; l_b_bi = 0; l_b_ro = 0; l_b_qu = 0; l_b_ki = 0; l_b_pw = 0;
            l_castle = 4'b1111; l_ep = 0; l_white = 1;
        end
    endtask

    // load the prepared values on one tick
    task do_load;
        begin
            @(negedge clk);
            load = 1;
            @(negedge clk);
            load = 0;
        end
    endtask

    task check(input [8*32-1:0] name, input cond);
        begin
            if (!cond) begin
                errors = errors + 1;
                $display("STATE FAIL %0s", name);
            end
        end
    endtask

    initial begin
        errors = 0;

        // reset loads the starting position
        rst = 1;
        repeat (2) @(negedge clk);
        rst = 0;
        check("start white pawns", w_pw == 64'h0000_0000_0000_FF00);
        check("start black pawns", b_pw == 64'h00FF_0000_0000_0000);
        check("start castle", castle == 4'b1111);
        check("start ep", ep == 0);
        check("start white to move", white_to_move == 1);

        // 1. e2-e4: double push, en passant square e3, black to move
        play(12, 28, 1);
        check("e4 pawn moved", (w_pw & sq(28)) != 0 && (w_pw & sq(12)) == 0);
        check("e4 ep square e3", ep == sq(20));
        check("e4 black to move", white_to_move == 0);

        // 1... d7-d5: double push, en passant square d6, white to move
        play(51, 35, 1);
        check("d5 pawn moved", (b_pw & sq(35)) != 0 && (b_pw & sq(51)) == 0);
        check("d5 ep square d6", ep == sq(43));
        check("d5 white to move", white_to_move == 1);

        // 2. exd5: capture clears the captured pawn, the en passant square, and flips the side
        play(28, 35, 2);
        check("exd5 white pawn on d5", (w_pw & sq(35)) != 0 && (w_pw & sq(28)) == 0);
        check("exd5 black pawn removed", (b_pw & sq(35)) == 0);
        check("exd5 ep cleared", ep == 0);

        // castling rights: a king move clears both of its side's rights
        load_clear;
        l_w_ki = sq(4); l_w_ro = sq(0) | sq(7); l_b_ki = sq(60);
        do_load;
        play(4, 12, 0);
        check("king move clears white rights", castle == 4'b1100);

        // a rook leaving its corner clears only that side's right
        load_clear;
        l_w_ki = sq(4); l_w_ro = sq(0) | sq(7); l_b_ki = sq(60);
        do_load;
        play(0, 8, 0);
        check("a1 rook moves clears queenside", castle == 4'b1101);

        // a rook captured on its corner clears that side's right
        load_clear;
        l_w_ki = sq(4); l_w_ro = sq(7); l_b_ki = sq(60); l_b_qu = sq(35);
        l_white = 0;
        do_load;
        play(35, 7, 2); // black queen on d5 takes the h1 rook
        check("h1 captured clears white kingside", castle == 4'b1110);

        // castling kingside: king e1 to g1, rook h1 to f1
        load_clear;
        l_w_ki = sq(4); l_w_ro = sq(0) | sq(7); l_b_ki = sq(60);
        do_load;
        play(4, 6, 12);
        check("castle king on g1", w_ki == sq(6));
        check("castle rook on f1", (w_ro & sq(5)) != 0 && (w_ro & sq(7)) == 0);
        check("castle rights cleared", castle == 4'b1100);

        // promotion to a knight on a8: the pawn disappears and a white knight appears
        load_clear;
        l_w_ki = sq(4); l_w_pw = sq(48); l_b_ki = sq(60);
        do_load;
        play(48, 56, 4);
        check("promotion pawn gone", (w_pw & (sq(48) | sq(56))) == 0);
        check("promotion knight on a8", (w_kn & sq(56)) != 0);

        // en passant: the white pawn takes d6 and the black pawn on d5 is removed
        load_clear;
        l_w_ki = sq(4); l_w_pw = sq(36); l_b_ki = sq(60); l_b_pw = sq(35);
        l_ep = sq(43);
        do_load;
        play(36, 43, 3);
        check("ep pawn lands on d6", (w_pw & sq(43)) != 0 && (w_pw & sq(36)) == 0);
        check("ep removes black pawn", (b_pw & sq(35)) == 0);
        check("ep clears en passant square", ep == 0);

        if (errors == 0) begin
            $display("PASS: all tests");
        end else begin
            $display("FAIL: %0d errors", errors);
        end

        $finish;
    end

endmodule
