`timescale 1ns/1ps

module tb_queen;

    reg  [63:0] queens;
    reg  [63:0] occ;
    reg  [63:0] enemy;
    wire [63:0] attacks;
    wire [63:0] captures;

    queen_attacks dut (
        .queens(queens),
        .occ(occ),
        .enemy_occ(enemy),
        .attacks(attacks),
        .captures(captures)
    );

    reg  [63:0] expected;
    integer dr [0:7]; // rank offsets for the 8 directions
    integer df [0:7]; // file offsets for the 8 directions
    integer sq, t, d, nr, nf, rk, fl, stop;
    integer errors;

    // reference model - for every queen, walk each of the 8 directions square by square.
    // a square is attacked if it is reached before the ray leaves the board
    // The first occupied square is attacked, but the ray does not continue past it
    task ref_model;
        begin
            expected = 64'b0;
            for (rk = 0; rk < 8; rk = rk + 1)
                for (fl = 0; fl < 8; fl = fl + 1)
                    if (queens[rk*8 + fl]) begin
                        for (d = 0; d < 8; d = d + 1) begin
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
        $dumpfile("queen.vcd");
        $dumpvars(0, tb_queen);

        errors = 0;

        // the 8 directions as rank&file offsets 
        dr[0] = 1; df[0] = 0;
        dr[1] = -1; df[1] = 0;
        dr[2] = 0; df[2] = 1;
        dr[3] = 0; df[3] = -1;
        dr[4] = 1; df[4] = 1;
        dr[5] = 1; df[5] = -1;
        dr[6] = -1; df[6] = 1;
        dr[7] = -1; df[7] = -1;

        // test 1 - manually check endpoints, empty board
        occ = 64'b0;

        queens = 64'b1; // a1 - the a-file, rank 1, and the long diagonal (rook and bishop lines combined)
        #1;
        if (attacks !== 64'h81412111_090503FE) begin
            errors = errors + 1;
            $display("ENDPOINT FAIL a1: got %h", attacks);
        end

        queens = 64'b1 << 63; // h8 - checked against the reference model
        #1;
        ref_model;
        if (attacks !== expected) begin
            errors = errors + 1;
            $display("ENDPOINT FAIL h8: got %h exp=%h", attacks, expected);
        end

        // test 2 - blockers stop the rays; queen on a1, blockers on c1 and c3
        // the rank ray reaches b1 and c1, the file ray covers the a-file, the diagonal reaches b2 and c3
        queens = 64'b1;
        occ = (64'b1 << 2) | (64'b1 << 18);
        #1;
        if (attacks !== 64'h01010101_01050306) begin
            errors = errors + 1;
            $display("BLOCKER FAIL a1/c1/c3: got %h", attacks);
        end

        // test 3 - reference model - one queen on every square, no blockers
        occ = 64'b0;
        for (sq = 0; sq < 64; sq = sq + 1) begin
            queens = 64'b1 << sq;
            #1;
            ref_model;
            if (attacks !== expected) begin
                errors = errors + 1;
                $display("MISMATCH sq=%0d got=%h exp=%h", sq, attacks, expected);
            end
        end

        // test 4 - reference model - one queen on every square, random blockers
        for (sq = 0; sq < 64; sq = sq + 1) begin
            for (t = 0; t < 20; t = t + 1) begin
                queens = 64'b1 << sq;
                occ = {$random, $random};
                occ[sq] = 1'b0; // a queen does not block itself
                #1;
                ref_model;
                if (attacks !== expected) begin
                    errors = errors + 1;
                    $display("BLOCKED MISMATCH sq=%0d occ=%h got=%h exp=%h", sq, occ, attacks, expected);
                end
            end
        end

        // test 5 - empty board
        queens = 64'b0;
        occ = 64'b0;
        #1;
        if (attacks !== 64'b0) begin
            errors = errors + 1;
            $display("EMPTY FAIL: got %h", attacks);
        end

        // test 6 - random bitboards, many queens and blockers at once
        for (t = 0; t < 1000; t = t + 1) begin
            queens = {$random, $random};
            occ = {$random, $random} | queens;
            #1;
            ref_model;
            if (attacks !== expected) begin
                errors = errors + 1;
                $display("RANDOM FAIL queens=%h occ=%h got=%h exp=%h", queens, occ, attacks, expected);
            end
        end

        // test 7 - captures are the attacks that land on enemy pieces
        for (t = 0; t < 1000; t = t + 1) begin
            queens = {$random, $random};
            occ    = {$random, $random};
            enemy  = {$random, $random};
            #1;
            if (captures !== (attacks & enemy)) begin
                errors = errors + 1;
                $display("CAPTURE FAIL queens=%h enemy=%h got=%h exp=%h", queens, enemy, captures, attacks & enemy);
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
