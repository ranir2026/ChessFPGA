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

    // the module stores the side to move as own, so map the white and black loads onto own and enemy
    wire [63:0] lo_kn = l_white ? l_w_kn : l_b_kn;
    wire [63:0] lo_bi = l_white ? l_w_bi : l_b_bi;
    wire [63:0] lo_ro = l_white ? l_w_ro : l_b_ro;
    wire [63:0] lo_qu = l_white ? l_w_qu : l_b_qu;
    wire [63:0] lo_ki = l_white ? l_w_ki : l_b_ki;
    wire [63:0] lo_pw = l_white ? l_w_pw : l_b_pw;
    wire [63:0] le_kn = l_white ? l_b_kn : l_w_kn;
    wire [63:0] le_bi = l_white ? l_b_bi : l_w_bi;
    wire [63:0] le_ro = l_white ? l_b_ro : l_w_ro;
    wire [63:0] le_qu = l_white ? l_b_qu : l_w_qu;
    wire [63:0] le_ki = l_white ? l_b_ki : l_w_ki;
    wire [63:0] le_pw = l_white ? l_b_pw : l_w_pw;

    wire [63:0] o_kn, o_bi, o_ro, o_qu, o_ki, o_pw;
    wire [63:0] e_kn, e_bi, e_ro, e_qu, e_ki, e_pw;
    wire [3:0] castle;
    wire [63:0] ep;
    wire white_to_move;

    game_state dut (
        .clk(clk), .rst(rst),
        .load(load),
        .load_own_knights(lo_kn), .load_own_bishops(lo_bi), .load_own_rooks(lo_ro),
        .load_own_queens(lo_qu), .load_own_king(lo_ki), .load_own_pawns(lo_pw),
        .load_enemy_knights(le_kn), .load_enemy_bishops(le_bi), .load_enemy_rooks(le_ro),
        .load_enemy_queens(le_qu), .load_enemy_king(le_ki), .load_enemy_pawns(le_pw),
        .load_castle(l_castle), .load_ep(l_ep), .load_white_to_move(l_white),
        .apply(apply), .move(move),
        .own_knights(o_kn), .own_bishops(o_bi), .own_rooks(o_ro), .own_queens(o_qu), .own_king(o_ki), .own_pawns(o_pw),
        .enemy_knights(e_kn), .enemy_bishops(e_bi), .enemy_rooks(e_ro), .enemy_queens(e_qu), .enemy_king(e_ki), .enemy_pawns(e_pw),
        .castle(castle), .ep_target(ep), .white_to_move(white_to_move)
    );

    // the checks below use white and black names
    wire [63:0] w_kn = white_to_move ? o_kn : e_kn;
    wire [63:0] w_bi = white_to_move ? o_bi : e_bi;
    wire [63:0] w_ro = white_to_move ? o_ro : e_ro;
    wire [63:0] w_qu = white_to_move ? o_qu : e_qu;
    wire [63:0] w_ki = white_to_move ? o_ki : e_ki;
    wire [63:0] w_pw = white_to_move ? o_pw : e_pw;
    wire [63:0] b_kn = white_to_move ? e_kn : o_kn;
    wire [63:0] b_bi = white_to_move ? e_bi : o_bi;
    wire [63:0] b_ro = white_to_move ? e_ro : o_ro;
    wire [63:0] b_qu = white_to_move ? e_qu : o_qu;
    wire [63:0] b_ki = white_to_move ? e_ki : o_ki;
    wire [63:0] b_pw = white_to_move ? e_pw : o_pw;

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
