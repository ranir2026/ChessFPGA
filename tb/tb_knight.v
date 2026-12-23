`timescale 1ns/1ps

module tb_knight;

    reg  [63:0] knights;
    reg  [63:0] enemy;
    wire [63:0] attacks;
    wire [63:0] captures;

    knight_attacks dut (
        .knights(knights),
        .enemy_occ(enemy),
        .attacks(attacks),
        .captures(captures)
    );

    reg  [63:0] expected;
    reg  [63:0] single [0:63]; // reference result for a lone knight on each square
    integer dr [0:7]; // rank offsets
    integer df [0:7]; // file offsets
    integer sq, r, f, i, nr, nf, k, t; // loop counters
    integer errors, total_attacks; // total attacks should be 336 (for single-knight tests)

    initial begin
        $dumpfile("knight.vcd");
        $dumpvars(0, tb_knight);

        errors = 0;
        total_attacks = 0;

        // the 8 ways a knight can move as rank&file offsets
        dr[0] =  2; df[0] =  1;
        dr[1] =  2; df[1] = -1;
        dr[2] = -2; df[2] =  1;
        dr[3] = -2; df[3] = -1;
        dr[4] =  1; df[4] =  2;
        dr[5] =  1; df[5] = -2;
        dr[6] = -1; df[6] =  2;
        dr[7] = -1; df[7] = -2;

        // test 1 - manually check endpoints
        knights = 64'b1; // a1
        #1;
        if (attacks !== ((64'b1 << 17) | (64'b1 << 10))) begin // b3, c2
            errors = errors + 1;
            $display("ENDPOINT FAIL a1: got %h", attacks);
        end

        knights = 64'b1 << 63; // h8
        #1;
        if (attacks !== ((64'b1 << 53) | (64'b1 << 46))) begin // f7, g6
            errors = errors + 1;
            $display("ENDPOINT FAIL h8: got %h", attacks);
        end

        // test 2 - reference model - compare every square (single-knight)
        for (sq = 0; sq < 64; sq = sq + 1) begin
            knights  = 64'b1 << sq;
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

        // total across all 64 squares must be 336
        if (total_attacks !== 336) begin
            errors = errors + 1;
            $display("COUNT FAIL: total attacks = %0d, expected 336", total_attacks);
        end

        // test 3 - empty board
        knights = 64'b0;
        #1;
        if (attacks !== 64'b0) begin
            errors = errors + 1;
            $display("EMPTY FAIL: got %h", attacks);
        end

        // test 4 - random bitboards (many knights at once)
        // expected is the bitwise OR of the single-knight results for each set bit
        for (t = 0; t < 1000; t = t + 1) begin
            knights  = {$random, $random};
            expected = 64'b0;
            for (k = 0; k < 64; k = k + 1)
                if (knights[k]) expected = expected | single[k];
            #1;
            if (attacks !== expected) begin
                errors = errors + 1;
                $display("RANDOM FAIL knights=%h got=%h exp=%h", knights, attacks, expected);
            end
        end

        // test 5 - captures are the attacks that land on enemy pieces
        for (t = 0; t < 1000; t = t + 1) begin
            knights = {$random, $random};
            enemy   = {$random, $random};
            #1;
            if (captures !== (attacks & enemy)) begin
                errors = errors + 1;
                $display("CAPTURE FAIL knights=%h enemy=%h got=%h exp=%h", knights, enemy, captures, attacks & enemy);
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