`timescale 1ns/1ps

module tb_pawn;

    reg  [63:0] pawns;
    reg  [63:0] enemy_pawns;
    reg  [63:0] occ;
    reg  [63:0] ep_target;
    reg  [63:0] enemy;
    wire [63:0] white_captures;
    wire [63:0] black_captures;
    wire [63:0] white_attacks;
    wire [63:0] black_attacks;
    wire [63:0] white_ep_captures;
    wire [63:0] black_ep_captures;
    wire [63:0] white_ep_removed;
    wire [63:0] black_ep_removed;
    wire [63:0] white_single;
    wire [63:0] black_single;
    wire [63:0] white_double;
    wire [63:0] black_double;

    pawn_attacks #(.WHITE(1)) white_dut (
        .enemy_occ(enemy),
        .captures(white_captures),
        .pawns(pawns),
        .enemy_pawns(enemy_pawns),
        .occ(occ),
        .ep_target(ep_target),
        .attacks(white_attacks),
        .ep_captures(white_ep_captures),
        .ep_removed(white_ep_removed),
        .single_pushes(white_single),
        .double_pushes(white_double)
    );

    pawn_attacks #(.WHITE(0)) black_dut (
        .enemy_occ(enemy),
        .captures(black_captures),
        .pawns(pawns),
        .enemy_pawns(enemy_pawns),
        .occ(occ),
        .ep_target(ep_target),
        .attacks(black_attacks),
        .ep_captures(black_ep_captures),
        .ep_removed(black_ep_removed),
        .single_pushes(black_single),
        .double_pushes(black_double)
    );

    reg  [63:0] expected;
    reg  [63:0] expected_single;
    reg  [63:0] expected_double;
    integer dr [0:1]; // rank offsets for the 2 capture directions
    integer df [0:1]; // file offsets for the 2 capture directions
    integer sq, t, d, nr, nf, rk, fl;
    integer errors;

    // reference model - every pawn attacks the 2 squares diagonally in front of it
    // white moves up the board (rank +1), black moves down (rank -1)
    task ref_model_white;
        begin
            expected = 64'b0;
            for (rk = 0; rk < 8; rk = rk + 1)
                for (fl = 0; fl < 8; fl = fl + 1)
                    if (pawns[rk*8 + fl])
                        for (d = 0; d < 2; d = d + 1) begin
                            nr = rk + dr[d];
                            nf = fl + df[d];
                            if (nr >= 0 && nr < 8 && nf >= 0 && nf < 8)
                                expected[nr*8 + nf] = 1'b1;
                        end
        end
    endtask

    // reference model - forward pushes: one step if the square is empty, two steps only from the starting rank
    // white starts on rank index 1 and moves up (+8), black starts on rank index 6 and moves down (-8)
    task ref_push_white;
        integer s1, s2;
        begin
            expected_single = 64'b0;
            expected_double = 64'b0;
            for (sq = 0; sq < 64; sq = sq + 1)
                if (pawns[sq]) begin
                    s1 = sq + 8;
                    if (s1 < 64 && !occ[s1]) begin
                        expected_single[s1] = 1'b1;
                        s2 = sq + 16;
                        if (sq / 8 == 1 && !occ[s2])
                            expected_double[s2] = 1'b1;
                    end
                end
        end
    endtask

    task ref_push_black;
        integer s1, s2;
        begin
            expected_single = 64'b0;
            expected_double = 64'b0;
            for (sq = 0; sq < 64; sq = sq + 1)
                if (pawns[sq]) begin
                    s1 = sq - 8;
                    if (s1 >= 0 && !occ[s1]) begin
                        expected_single[s1] = 1'b1;
                        s2 = sq - 16;
                        if (sq / 8 == 6 && !occ[s2])
                            expected_double[s2] = 1'b1;
                    end
                end
        end
    endtask

    task ref_model_black;
        begin
            expected = 64'b0;
            for (rk = 0; rk < 8; rk = rk + 1)
                for (fl = 0; fl < 8; fl = fl + 1)
                    if (pawns[rk*8 + fl])
                        for (d = 0; d < 2; d = d + 1) begin
                            nr = rk - dr[d];
                            nf = fl + df[d];
                            if (nr >= 0 && nr < 8 && nf >= 0 && nf < 8)
                                expected[nr*8 + nf] = 1'b1;
                        end
        end
    endtask

    initial begin
        $dumpfile("pawn.vcd");
        $dumpvars(0, tb_pawn);

        errors = 0;

        // the 2 capture directions as rank&file offsets: right, left
        dr[0] = 1; df[0] =  1;
        dr[1] = 1; df[1] = -1;

        // test 1 - manually check endpoints
        // white a2 attacks b3, white h2 attacks g3, black a7 attacks b6, black h7 attacks g6
        occ = 64'b0;
        enemy = 64'b0;
        ep_target = 64'b0;
        enemy_pawns = 64'b0;
        pawns = 64'b1 << 8; // a2
        #1;
        if (white_attacks !== (64'b1 << 17)) begin
            errors = errors + 1;
            $display("ENDPOINT FAIL white a2: got %h", white_attacks);
        end
        pawns = 64'b1 << 15; // h2
        #1;
        if (white_attacks !== (64'b1 << 22)) begin
            errors = errors + 1;
            $display("ENDPOINT FAIL white h2: got %h", white_attacks);
        end
        pawns = 64'b1 << 48; // a7
        #1;
        if (black_attacks !== (64'b1 << 41)) begin
            errors = errors + 1;
            $display("ENDPOINT FAIL black a7: got %h", black_attacks);
        end
        pawns = 64'b1 << 55; // h7
        #1;
        if (black_attacks !== (64'b1 << 46)) begin
            errors = errors + 1;
            $display("ENDPOINT FAIL black h7: got %h", black_attacks);
        end

        // test 2 - pieces in front do not stop diagonal attacks; a pawn attacks d3 and f3 even with e3 occupied
        // an enemy on d3 is a capture, the piece on e3 is not attacked at all
        pawns = 64'b1 << 12;                 // e2
        occ   = (64'b1 << 19) | (64'b1 << 20) | (64'b1 << 21); // d3, e3, f3 occupied
        enemy = 64'b1 << 19;                 // only d3 is an enemy piece
        #1;
        if (white_attacks !== ((64'b1 << 19) | (64'b1 << 21))) begin
            errors = errors + 1;
            $display("BLOCKER FAIL e2: attacks got %h", white_attacks);
        end
        if (white_captures !== (64'b1 << 19)) begin
            errors = errors + 1;
            $display("BLOCKER FAIL e2: captures got %h", white_captures);
        end
        occ   = 64'b0;
        enemy = 64'b0;

        // test 3 - reference model - one white pawn on every square, no blockers
        occ = 64'b0;
        enemy_pawns = 64'b0;
        ep_target = 64'b0;
        for (sq = 0; sq < 64; sq = sq + 1) begin
            pawns = 64'b1 << sq;
            #1;
            ref_model_white;
            if (white_attacks !== expected) begin
                errors = errors + 1;
                $display("WHITE MISMATCH sq=%0d got=%h exp=%h", sq, white_attacks, expected);
            end
        end

        // test 4 - reference model - one black pawn on every square, no blockers
        for (sq = 0; sq < 64; sq = sq + 1) begin
            pawns = 64'b1 << sq;
            #1;
            ref_model_black;
            if (black_attacks !== expected) begin
                errors = errors + 1;
                $display("BLACK MISMATCH sq=%0d got=%h exp=%h", sq, black_attacks, expected);
            end
        end

        // test 5 - en passant, white: white pawn on e5, black just played d7-d5 (ep square d6, captured pawn on d5)
        pawns       = 64'b1 << 36; // e5
        enemy_pawns = 64'b1 << 35; // d5
        ep_target   = 64'b1 << 43; // d6
        #1;
        if (white_ep_captures !== (64'b1 << 43) || white_ep_removed !== (64'b1 << 35)) begin
            errors = errors + 1;
            $display("EP FAIL white e5xd6: captures=%h removed=%h", white_ep_captures, white_ep_removed);
        end

        // test 6 - en passant, black: black pawn on d4, white just played e2-e4 (ep square e3, captured pawn on e4)
        pawns       = 64'b1 << 27; // d4
        enemy_pawns = 64'b1 << 28; // e4
        ep_target   = 64'b1 << 20; // e3
        #1;
        if (black_ep_captures !== (64'b1 << 20) || black_ep_removed !== (64'b1 << 28)) begin
            errors = errors + 1;
            $display("EP FAIL black d4xe3: captures=%h removed=%h", black_ep_captures, black_ep_removed);
        end

        // test 7 - stale en passant square with no pawn to capture: nothing should be removed
        pawns       = 64'b1 << 36; // e5
        enemy_pawns = 64'b0;
        ep_target   = 64'b1 << 43; // d6
        #1;
        if (white_ep_captures !== (64'b1 << 43) || white_ep_removed !== 64'b0) begin
            errors = errors + 1;
            $display("EP FAIL stale: captures=%h removed=%h", white_ep_captures, white_ep_removed);
        end

        // test 8 - empty board
        pawns       = 64'b0;
        enemy_pawns = 64'b0;
        ep_target   = 64'b0;
        #1;
        if (white_attacks !== 64'b0 || black_attacks !== 64'b0 ||
            white_ep_captures !== 64'b0 || black_ep_captures !== 64'b0) begin
            errors = errors + 1;
            $display("EMPTY FAIL");
        end

        // test 9 - random bitboards, many pawns at once (no en passant square)
        ep_target = 64'b0;
        for (t = 0; t < 1000; t = t + 1) begin
            pawns       = {$random, $random};
            enemy_pawns = {$random, $random};
            occ         = {$random, $random};
            #1;
            ref_model_white;
            if (white_attacks !== expected) begin
                errors = errors + 1;
                $display("WHITE RANDOM FAIL pawns=%h got=%h exp=%h", pawns, white_attacks, expected);
            end
            ref_model_black;
            if (black_attacks !== expected) begin
                errors = errors + 1;
                $display("BLACK RANDOM FAIL pawns=%h got=%h exp=%h", pawns, black_attacks, expected);
            end
        end

        // test 10 - white pawn on e2: single push e3, double push e4 (empty board)
        pawns       = 64'b1 << 12; // e2
        enemy_pawns = 64'b0;
        occ         = 64'b0;
        ep_target   = 64'b0;
        #1;
        if (white_single !== (64'b1 << 20) || white_double !== (64'b1 << 28)) begin
            errors = errors + 1;
            $display("PUSH FAIL white e2: single=%h double=%h", white_single, white_double);
        end

        // test 11 - black pawn on d7: single push d6, double push d5 (empty board)
        pawns = 64'b1 << 51; // d7
        #1;
        if (black_single !== (64'b1 << 43) || black_double !== (64'b1 << 35)) begin
            errors = errors + 1;
            $display("PUSH FAIL black d7: single=%h double=%h", black_single, black_double);
        end

        // test 12 - blocker on e3 stops both pushes for the white pawn on e2
        occ   = 64'b1 << 20; // e3
        pawns = 64'b1 << 12; // e2
        #1;
        if (white_single !== 64'b0 || white_double !== 64'b0) begin
            errors = errors + 1;
            $display("PUSH FAIL blocked e3: single=%h double=%h", white_single, white_double);
        end

        // test 13 - blocker on e4 allows the single push but not the double push
        occ = 64'b1 << 28; // e4
        pawns = 64'b1 << 12; // e2
        #1;
        if (white_single !== (64'b1 << 20) || white_double !== 64'b0) begin
            errors = errors + 1;
            $display("PUSH FAIL blocked e4: single=%h double=%h", white_single, white_double);
        end

        // test 14 - reference model - random pawns and blockers, white and black
        for (t = 0; t < 1000; t = t + 1) begin
            pawns       = {$random, $random};
            occ         = {$random, $random} | pawns;
            enemy_pawns = {$random, $random};
            ep_target   = 64'b0;
            #1;
            ref_push_white;
            if (white_single !== expected_single || white_double !== expected_double) begin
                errors = errors + 1;
                $display("WHITE PUSH RANDOM FAIL pawns=%h occ=%h single=%h exp=%h double=%h exp=%h",
                         pawns, occ, white_single, expected_single, white_double, expected_double);
            end
            ref_push_black;
            if (black_single !== expected_single || black_double !== expected_double) begin
                errors = errors + 1;
                $display("BLACK PUSH RANDOM FAIL pawns=%h occ=%h single=%h exp=%h double=%h exp=%h",
                         pawns, occ, black_single, expected_single, black_double, expected_double);
            end
        end

        // test 15 - captures are the attacks that land on enemy pieces
        for (t = 0; t < 1000; t = t + 1) begin
            pawns       = {$random, $random};
            enemy       = {$random, $random};
            enemy_pawns = 64'b0;
            ep_target   = 64'b0;
            #1;
            if (white_captures !== (white_attacks & enemy)) begin
                errors = errors + 1;
                $display("WHITE CAPTURE FAIL pawns=%h enemy=%h got=%h exp=%h", pawns, enemy, white_captures, white_attacks & enemy);
            end
            if (black_captures !== (black_attacks & enemy)) begin
                errors = errors + 1;
                $display("BLACK CAPTURE FAIL pawns=%h enemy=%h got=%h exp=%h", pawns, enemy, black_captures, black_attacks & enemy);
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
