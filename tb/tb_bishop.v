`timescale 1ns/1ps

module tb_bishop;

    reg  [63:0] bishops;
    reg  [63:0] occ;
    reg  [63:0] enemy;
    wire [63:0] attacks;
    wire [63:0] captures;

    bishop_attacks dut (
        .bishops(bishops),
        .occ(occ),
        .enemy_occ(enemy),
        .attacks(attacks),
        .captures(captures)
    );

    reg  [63:0] expected;
    reg  [63:0] single [0:63]; // reference result for a lone bishop on each square, no blockers
    integer dr [0:3]; // rank offsets for the 4 diagonal directions
    integer df [0:3]; // file offsets for the 4 diagonal directions
    integer sq, r, f, i, k, t, d, nr, nf, rk, fl, stop;
    integer errors;

    // reference model - for every bishop, walk each of the 4 diagonals square by square.
    // a square is attacked if it is reached before the ray leaves the board
    // The first occupied square is attacked, but the ray does not continue past it
    task ref_model;
        begin
            expected = 64'b0;
            for (rk = 0; rk < 8; rk = rk + 1)
                for (fl = 0; fl < 8; fl = fl + 1)
                    if (bishops[rk*8 + fl]) begin
                        for (d = 0; d < 4; d = d + 1) begin
                            nr = rk + dr[d];
                            nf = fl + df[d];
                            stop = 0;
                            while (!stop && nr >= 0 && nr < 8 && nf >= 0 && nf < 8) begin
                                expected[nr*8 + nf] = 1'b1;
                                if (occ[nr*8 + nf]) stop = 1;
                                nr = nr + dr[d];
                                nf = nf + df[d];
                            end
                        end
                    end
        end
    endtask

    initial begin
        $dumpfile("bishop.vcd");
        $dumpvars(0, tb_bishop);

        errors = 0;

        // the 4 diagonal directions as rank&file offsets: up-right, up-left, down-right, down-left
        dr[0] =  1; df[0] =  1;
        dr[1] =  1; df[1] = -1;
        dr[2] = -1; df[2] =  1;
        dr[3] = -1; df[3] = -1;

        // test 1 - manually check endpoints, empty board (no blockers)
        occ = 64'b0;

        bishops = 64'b1; // a1 - the long diagonal up to h8
        #1;
        if (attacks !== 64'h80402010_08040200) begin
            errors = errors + 1;
            $display("ENDPOINT FAIL a1: got %h", attacks);
        end

        bishops = 64'b1 << 63; // h8 - the long diagonal down to a1
        #1;
        if (attacks !== 64'h00402010_08040201) begin
            errors = errors + 1;
            $display("ENDPOINT FAIL h8: got %h", attacks);
        end

        // test 2 - blockers stop the rays; bishop on a1, blocker on c3: the ray reaches b2 and c3 (the blocker), and nothing past c3
        bishops = 64'b1;
        occ     = 64'b1 << 18;
        #1;
        if (attacks !== (64'h00000000_00040200)) begin
            errors = errors + 1;
            $display("BLOCKER FAIL a1/c3: got %h", attacks);
        end

        // bishop on d4, blocker on f6 (up-right) and b2 (down-left): both rays stop on the blocker
        bishops = 64'b1 << (3*8 + 3);
        occ     = (64'b1 << (5*8 + 5)) | (64'b1 << (1*8 + 1));
        #1;
        ref_model;
        if (attacks !== expected) begin
            errors = errors + 1;
            $display("BLOCKER FAIL d4: got %h exp=%h", attacks, expected);
        end

        // test 3 - reference model - one bishop on every square, no blockers
        occ = 64'b0;
        for (sq = 0; sq < 64; sq = sq + 1) begin
            bishops = 64'b1 << sq;
            #1;
            ref_model;
            single[sq] = expected;
            if (attacks !== expected) begin
                errors = errors + 1;
                $display("MISMATCH sq=%0d got=%h exp=%h", sq, attacks, expected);
            end
        end

        // test 4 - reference model - one bishop on every square, random blockers
        for (sq = 0; sq < 64; sq = sq + 1) begin
            for (t = 0; t < 20; t = t + 1) begin
                bishops = 64'b1 << sq;
                occ     = {$random, $random};
                occ[sq] = 1'b0; // a bishop does not block itself
                #1;
                ref_model;
                if (attacks !== expected) begin
                    errors = errors + 1;
                    $display("BLOCKED MISMATCH sq=%0d occ=%h got=%h exp=%h", sq, occ, attacks, expected);
                end
            end
        end

        // test 5 - empty board
        bishops = 64'b0;
        occ     = 64'b0;
        #1;
        if (attacks !== 64'b0) begin
            errors = errors + 1;
            $display("EMPTY FAIL: got %h", attacks);
        end

        // test 6 - random bitboards, many bishops and blockers at once
        for (t = 0; t < 1000; t = t + 1) begin
            bishops = {$random, $random};
            occ     = {$random, $random} | bishops;
            #1;
            ref_model;
            if (attacks !== expected) begin
                errors = errors + 1;
                $display("RANDOM FAIL bishops=%h occ=%h got=%h exp=%h", bishops, occ, attacks, expected);
            end
        end

        // test 7 - captures are the attacks that land on enemy pieces
        for (t = 0; t < 1000; t = t + 1) begin
            bishops = {$random, $random};
            occ     = {$random, $random};
            enemy   = {$random, $random};
            #1;
            if (captures !== (attacks & enemy)) begin
                errors = errors + 1;
                $display("CAPTURE FAIL bishops=%h enemy=%h got=%h exp=%h", bishops, enemy, captures, attacks & enemy);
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
