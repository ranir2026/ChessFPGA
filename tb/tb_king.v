`timescale 1ns/1ps

module tb_king;

    reg  [63:0] kings;
    reg  [63:0] enemy;
    wire [63:0] attacks;
    wire [63:0] captures;

    king_attacks dut (
        .kings(kings),
        .enemy_occ(enemy),
        .attacks(attacks),
        .captures(captures)
    );

     reg  [63:0] expected;
    reg  [63:0] single [0:63]; // reference result for a lone king on each square
    integer dr [0:7]; // rank offsets
    integer df [0:7]; // file offsets
    integer sq, r, f, i, nr, nf, k, t; // loop counters
    integer errors, total_attacks; // total attacks should be 420

    initial begin
        $dumpfile("king.vcd");
        $dumpvars(0, tb_king);

        errors = 0;
        total_attacks = 0;

        // the 8 ways a king can move as rank&file offsets
        dr[0] =  1; df[0] =  1; // up right
        dr[1] =  0; df[1] = 1; // right
        dr[2] = -1; df[2] =  1; // down right
        dr[3] = -1; df[3] = 0; // down
        dr[4] = -1; df[4] =  -1; // down left
        dr[5] = 0; df[5] = -1; // left
        dr[6] = 1; df[6] = -1; // up left
        dr[7] = 1; df[7] = 0; // up

        // test 1 - manually check endpoints (a1, h8)
        kings = 64'b1; // a1
        #1;
        if (attacks !== ((64'b1 << 1) | (64'b1 << 8) | (64'b1 << 9))) begin // b1, b2, a2
            errors = errors + 1;
            $display("ENDPOINT FAIL a1: got %h", attacks);
        end

        kings = 64'b1 << 63; // h8
        #1;
        if (attacks !== ((64'b1 << 62) | (64'b1 << 54) | (64'b1 << 55))) begin // g8, g7, h7
            errors = errors + 1;
            $display("ENDPOINT FAIL h8: got %h", attacks);
        end

        // test 2 - reference model - compare every square
        for (sq = 0; sq < 64; sq = sq + 1) begin
            kings = 64'b1 << sq;
            expected = 64'b0;
            r = sq / 8;
            f = sq % 8;

            for (i = 0; i < 8; i = i + 1) begin
                nr = r + dr[i];
                nf = f + df[i];
                if (nr >= 0 && nr < 8 && nf >= 0 && nf < 8)
                    expected[nr*8 + nf] = 1'b1;
            end

            single[sq] = expected; // remember for the combination tests
            #1;

            if (attacks !== expected) begin
                errors = errors + 1;
                $display("MISMATCH sq=%0d got=%h exp=%h", sq, attacks, expected);
            end

            for (k = 0; k < 64; k = k + 1)
                if (attacks[k]) total_attacks = total_attacks + 1;
        end

        // total across all 64 squares must be 420
        if (total_attacks !== 420) begin
            errors = errors + 1;
            $display("COUNT FAIL: total attacks = %0d, expected 420", total_attacks);
        end

        // test 3 - empty board
        kings = 64'b0;
        #1;
        if (attacks !== 64'b0) begin
            errors = errors + 1;
            $display("EMPTY FAIL: got %h", attacks);
        end

        // test 4 - captures are the attacks that land on enemy pieces
        for (t = 0; t < 1000; t = t + 1) begin
            kings = {$random, $random};
            enemy = {$random, $random};
            #1;
            if (captures !== (attacks & enemy)) begin
                errors = errors + 1;
                $display("CAPTURE FAIL kings=%h enemy=%h got=%h exp=%h", kings, enemy, captures, attacks & enemy);
            end
        end

        // display results
        if (errors == 0) begin 
            $display("PASS: all tests");
        end else begin
            $display("FAIL: %0d errors", errors);
        end

        $finish;
    end
endmodule