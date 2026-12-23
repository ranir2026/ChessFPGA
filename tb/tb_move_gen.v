`timescale 1ns/1ps

module tb_move_gen;

    reg clk = 0;
    always #5 clk = ~clk;

    reg rst = 1;
    reg start_w = 0;
    reg start_b = 0;
    reg ready = 0;

    // inputs shared by both generators; set_side() chooses which side they describe
    reg [63:0] own_kn, own_bi, own_ro, own_qu, own_ki, own_pw;
    reg [63:0] occ, enemy_occ, enemy_pawns, ep;

    // the two sides' pieces
    reg [63:0] w_kn, w_bi, w_ro, w_qu, w_ki, w_pw;
    reg [63:0] b_kn, b_bi, b_ro, b_qu, b_ki, b_pw;

    wire        w_valid, b_valid, w_done, b_done;
    wire [15:0] w_data, b_data;

    // castling rights {black queenside, black kingside, white queenside, white kingside}
    reg  [3:0]  castle;
    reg         side_white;     // which side is being generated right now
    wire [63:0] am_w_att, am_b_att;
    wire [63:0] enemy_att = side_white ? am_b_att : am_w_att; // enemy attacks for the side being run
    reg  [63:0] refatt;         // software reference for the enemy attack set

    move_gen #(.WHITE(1)) gen_w (
        .clk(clk), .rst(rst), .start(start_w),
        .own_knights(own_kn), .own_bishops(own_bi), .own_rooks(own_ro),
        .own_queens(own_qu), .own_king(own_ki), .own_pawns(own_pw),
        .occ(occ), .enemy_occ(enemy_occ), .enemy_pawns(enemy_pawns), .ep_target(ep),
        .castle_rights(castle), .enemy_attacks(enemy_att),
        .move_ready(ready), .move_valid(w_valid), .move_data(w_data), .done(w_done)
    );

    move_gen #(.WHITE(0)) gen_b (
        .clk(clk), .rst(rst), .start(start_b),
        .own_knights(own_kn), .own_bishops(own_bi), .own_rooks(own_ro),
        .own_queens(own_qu), .own_king(own_ki), .own_pawns(own_pw),
        .occ(occ), .enemy_occ(enemy_occ), .enemy_pawns(enemy_pawns), .ep_target(ep),
        .castle_rights(castle), .enemy_attacks(enemy_att),
        .move_ready(ready), .move_valid(b_valid), .move_data(b_data), .done(b_done)
    );

    // the two sides' attack maps, built by the hardware under test
    attack_map #(.WHITE(1)) am_w (
        .knights(w_kn), .bishops(w_bi), .rooks(w_ro), .queens(w_qu), .king(w_ki), .pawns(w_pw),
        .occ(occ), .attacks(am_w_att)
    );

    attack_map #(.WHITE(0)) am_b (
        .knights(b_kn), .bishops(b_bi), .rooks(b_ro), .queens(b_qu), .king(b_ki), .pawns(b_pw),
        .occ(occ), .attacks(am_b_att)
    );

    parameter NRAND = 200;
    integer errors;
    integer nhw, nref, cyc, i, j, found, finished;
    integer rep; // random-position loop counter (kept separate from i and j used by check_side)
    reg [15:0] hw_key  [0:1023]; // moves produced by the hardware
    reg [15:0] ref_key [0:1023]; // moves produced by the software reference

    // direction tables: 0-3 orthogonal, 4-7 diagonal (king and queen use all 8)
    integer ddr [0:7];
    integer ddf [0:7];
    integer kdr [0:7]; // knight jumps
    integer kdf [0:7];

    reg [63:0] att;  // scratch: attack set of one piece
    reg [63:0] occ_all;

    function integer kind_of(input integer p);
        begin
            case (p)
                1, 3, 5, 7, 9, 12: kind_of = 2;   // capture
                11: kind_of = 1;                  // double push
                13: kind_of = 3;                  // en passant
                14: kind_of = 4;  15: kind_of = 5;  16: kind_of = 6;  17: kind_of = 7;
                18: kind_of = 8;  19: kind_of = 9;  20: kind_of = 10; 21: kind_of = 11;
                22: kind_of = 12; 23: kind_of = 13;                 // castling
                default: kind_of = 0;             // quiet
            endcase
        end
    endfunction

    // reference attack set for one non-pawn piece on square s
    // typ: 0 knight, 1 bishop, 2 rook, 3 queen, 4 king
    task compute_att(input integer s, input integer typ);
        integer r0, f0, d, rr, ff;
        reg blocked;
        begin
            att = 64'd0;
            r0 = s / 8;
            f0 = s % 8;
            if (typ == 0 || typ == 4) begin
                for (d = 0; d < 8; d = d + 1) begin
                    rr = r0 + ((typ == 0) ? kdr[d] : ddr[d]);
                    ff = f0 + ((typ == 0) ? kdf[d] : ddf[d]);
                    if (rr >= 0 && rr < 8 && ff >= 0 && ff < 8)
                        att[rr*8 + ff] = 1'b1;
                end
            end else begin
                for (d = 0; d < 8; d = d + 1) begin
                    if (!((typ == 1 && d < 4) || (typ == 2 && d >= 4))) begin
                        rr = r0 + ddr[d];
                        ff = f0 + ddf[d];
                        blocked = 1'b0;
                        while (rr >= 0 && rr < 8 && ff >= 0 && ff < 8 && !blocked) begin
                            att[rr*8 + ff] = 1'b1;
                            if (occ_all[rr*8 + ff]) blocked = 1'b1; // the first blocker is attacked, then the ray stops
                            rr = rr + ddr[d];
                            ff = ff + ddf[d];
                        end
                    end
                end
            end
        end
    endtask

    // software reference: every square the pieces of one side attack (pieces_white selects the side)
    task ref_side_attacks(input integer pieces_white);
        integer s, row, col, dr, df, rr, ff;
        reg [63:0] kn, bi, ro, qu, ki, pw;
        begin
            refatt = 64'd0;
            occ_all = occ;
            kn = pieces_white ? w_kn : b_kn;
            bi = pieces_white ? w_bi : b_bi;
            ro = pieces_white ? w_ro : b_ro;
            qu = pieces_white ? w_qu : b_qu;
            ki = pieces_white ? w_ki : b_ki;
            pw = pieces_white ? w_pw : b_pw;
            for (s = 0; s < 64; s = s + 1) begin
                if (kn[s]) begin compute_att(s, 0); refatt = refatt | att; end
                if (bi[s]) begin compute_att(s, 1); refatt = refatt | att; end
                if (ro[s]) begin compute_att(s, 2); refatt = refatt | att; end
                if (qu[s]) begin compute_att(s, 3); refatt = refatt | att; end
                if (ki[s]) begin compute_att(s, 4); refatt = refatt | att; end
                if (pw[s]) begin
                    row = s / 8;
                    col = s % 8;
                    dr = pieces_white ? 1 : -1;
                    for (df = -1; df <= 1; df = df + 2) begin
                        rr = row + dr;
                        ff = col + df;
                        if (rr >= 0 && rr < 8 && ff >= 0 && ff < 8)
                            refatt[rr*8 + ff] = 1'b1;
                    end
                end
            end
        end
    endtask

    // software reference: every move for the side whose pieces are currently on the shared inputs
    task ref_moves(input integer white);
        integer p, s, t, typ, row, col, dr, df, rr, ff, k;
        reg [63:0] grp, T, LAST, pdiag, psingle, pdouble, capt, qt;
        begin
            nref = 0;
            occ_all = occ;
            LAST = white ? 64'hFF00_0000_0000_0000 : 64'h0000_0000_0000_00FF;
            dr = white ? 1 : -1;
            ref_side_attacks(white ? 0 : 1); // the enemy's attacks, needed for castling
            for (p = 0; p < 24; p = p + 1) begin
                case (p)
                    0, 1: grp = own_kn;
                    2, 3: grp = own_bi;
                    4, 5: grp = own_ro;
                    6, 7: grp = own_qu;
                    8, 9, 22, 23: grp = own_ki;
                    default: grp = own_pw;
                endcase
                for (s = 0; s < 64; s = s + 1)
                    if (grp[s]) begin
                        row = s / 8;
                        col = s % 8;
                        if (p < 10) begin
                            typ = (p < 2) ? 0 : (p < 4) ? 1 : (p < 6) ? 2 : (p < 8) ? 3 : 4;
                            compute_att(s, typ);
                            qt   = att & ~occ;
                            capt = att & enemy_occ;
                            T = (p % 2 == 0) ? qt : capt;
                        end else if (p >= 22) begin
                            // castling: only from the king's home square, with the right, rook, empty path and safe squares
                            T = 64'd0;
                            if (s == (white ? 4 : 60)) begin
                                if (p == 22 && castle[white ? 0 : 2] && own_ro[white ? 7 : 63]
                                    && !occ[white ? 5 : 61] && !occ[white ? 6 : 62]
                                    && !refatt[s] && !refatt[white ? 5 : 61] && !refatt[white ? 6 : 62])
                                    T = 64'd1 << (white ? 6 : 62);
                                if (p == 23 && castle[white ? 1 : 3] && own_ro[white ? 0 : 56]
                                    && !occ[white ? 1 : 57] && !occ[white ? 2 : 58] && !occ[white ? 3 : 59]
                                    && !refatt[s] && !refatt[white ? 3 : 59] && !refatt[white ? 2 : 58])
                                    T = 64'd1 << (white ? 2 : 58);
                            end
                        end else begin
                            pdiag = 64'd0; psingle = 64'd0; pdouble = 64'd0;
                            for (df = -1; df <= 1; df = df + 2) begin
                                rr = row + dr;
                                ff = col + df;
                                if (rr >= 0 && rr < 8 && ff >= 0 && ff < 8)
                                    pdiag[rr*8 + ff] = 1'b1;
                            end
                            rr = row + dr;
                            if (rr >= 0 && rr < 8 && !occ[rr*8 + col]) begin
                                psingle[rr*8 + col] = 1'b1;
                                if ((white && row == 1) || (!white && row == 6)) begin
                                    rr = row + 2*dr;
                                    if (!occ[rr*8 + col])
                                        pdouble[rr*8 + col] = 1'b1;
                                end
                            end
                            capt = pdiag & enemy_occ;
                            case (p)
                                10: T = psingle & ~LAST;
                                11: T = pdouble;
                                12: T = capt & ~LAST;
                                13: T = pdiag & ep;
                                default: T = (p < 18) ? (psingle & LAST) : (capt & LAST);
                            endcase
                        end
                        k = kind_of(p);
                        for (t = 0; t < 64; t = t + 1)
                            if (T[t]) begin
                                ref_key[nref] = ((k & 15) << 12) | (t << 6) | s;
                                nref = nref + 1;
                            end
                    end
            end
        end
    endtask

    // put one side's pieces on the shared inputs
    task set_side(input integer white);
        reg [63:0] wa, ba;
        begin
            wa = w_kn | w_bi | w_ro | w_qu | w_ki | w_pw;
            ba = b_kn | b_bi | b_ro | b_qu | b_ki | b_pw;
            occ = wa | ba;
            side_white = white;
            if (white) begin
                own_kn = w_kn; own_bi = w_bi; own_ro = w_ro; own_qu = w_qu; own_ki = w_ki; own_pw = w_pw;
                enemy_occ = ba; enemy_pawns = b_pw;
            end else begin
                own_kn = b_kn; own_bi = b_bi; own_ro = b_ro; own_qu = b_qu; own_ki = b_ki; own_pw = b_pw;
                enemy_occ = wa; enemy_pawns = w_pw;
            end
        end
    endtask

    // run the chosen generator and record every move it emits
    task run_side(input integer white);
        begin
            nhw = 0;
            finished = 0;
            cyc = 0;
            @(negedge clk);
            if (white) start_w = 1; else start_b = 1;
            @(negedge clk);
            start_w = 0;
            start_b = 0;
            while (!finished && cyc < 50000) begin
                ready = {$random} % 2; // the consumer stalls at random
                if (white) begin
                    if (w_valid && ready && nhw < 1024) begin
                        hw_key[nhw] = w_data;
                        nhw = nhw + 1;
                    end
                    if (w_done) finished = 1;
                end else begin
                    if (b_valid && ready && nhw < 1024) begin
                        hw_key[nhw] = b_data;
                        nhw = nhw + 1;
                    end
                    if (b_done) finished = 1;
                end
                @(negedge clk);
                cyc = cyc + 1;
            end
            ready = 0;
            if (!finished) begin
                errors = errors + 1;
                $display("TIMEOUT side=%0d", white);
            end
        end
    endtask

    // compare the hardware moves with the reference, ignoring order
    task check_side(input integer white, input [8*16-1:0] label);
        begin
            // the attack map built by the hardware must match the software reference
            ref_side_attacks(white ? 0 : 1);
            if (enemy_att !== refatt) begin
                errors = errors + 1;
                $display("ATTACK MAP MISMATCH %0s: got %h expected %h", label, enemy_att, refatt);
            end
            ref_moves(white);
            if (nhw != nref) begin
                errors = errors + 1;
                $display("COUNT MISMATCH %0s: hardware %0d, reference %0d", label, nhw, nref);
            end
            for (i = 0; i < nref; i = i + 1) begin
                found = 0;
                for (j = 0; j < nhw; j = j + 1)
                    if (hw_key[j] == ref_key[i]) found = 1;
                if (!found) begin
                    errors = errors + 1;
                    if (errors < 20)
                        $display("MISSING %0s move kind=%0d to=%0d from=%0d", label,
                                 ref_key[i][15:12], ref_key[i][11:6], ref_key[i][5:0]);
                end
            end
            for (j = 0; j < nhw; j = j + 1) begin
                found = 0;
                for (i = 0; i < nref; i = i + 1)
                    if (hw_key[j] == ref_key[i]) found = 1;
                if (!found) begin
                    errors = errors + 1;
                    if (errors < 20)
                        $display("EXTRA %0s move kind=%0d to=%0d from=%0d", label,
                                 hw_key[j][15:12], hw_key[j][11:6], hw_key[j][5:0]);
                end
            end
        end
    endtask

    // random position: each square gets a random piece for a random side, or stays empty
    task gen_random;
        integer q, p, sd, row;
        begin
            w_kn = 0; w_bi = 0; w_ro = 0; w_qu = 0; w_ki = 0; w_pw = 0;
            b_kn = 0; b_bi = 0; b_ro = 0; b_qu = 0; b_ki = 0; b_pw = 0;
            for (q = 0; q < 64; q = q + 1) begin
                p   = {$random} % 12;
                row = q / 8;
                if (p < 6) begin
                    sd = {$random} % 2;
                    if (!(p == 5 && (row == 0 || row == 7))) begin
                        case (p)
                            0: if (sd == 0) w_kn[q] = 1'b1; else b_kn[q] = 1'b1;
                            1: if (sd == 0) w_bi[q] = 1'b1; else b_bi[q] = 1'b1;
                            2: if (sd == 0) w_ro[q] = 1'b1; else b_ro[q] = 1'b1;
                            3: if (sd == 0) w_qu[q] = 1'b1; else b_qu[q] = 1'b1;
                            4: if (sd == 0) w_ki[q] = 1'b1; else b_ki[q] = 1'b1;
                            default: if (sd == 0) w_pw[q] = 1'b1; else b_pw[q] = 1'b1;
                        endcase
                    end
                end
            end
            // random castling rights on every position
            castle = {$random} % 16;

            // an en passant square on one third of the positions
            ep = ({$random} % 3 == 0) ? (64'd1 << ({$random} % 64)) : 64'd0;
        end
    endtask

    initial begin
        errors = 0;

        // knight, bishop, rook, queen, king, and pawn offset tables
        ddr[0] =  1; ddf[0] =  0;
        ddr[1] = -1; ddf[1] =  0;
        ddr[2] =  0; ddf[2] =  1;
        ddr[3] =  0; ddf[3] = -1;
        ddr[4] =  1; ddf[4] =  1;
        ddr[5] =  1; ddf[5] = -1;
        ddr[6] = -1; ddf[6] =  1;
        ddr[7] = -1; ddf[7] = -1;
        kdr[0] =  2; kdf[0] =  1;
        kdr[1] =  2; kdf[1] = -1;
        kdr[2] = -2; kdf[2] =  1;
        kdr[3] = -2; kdf[3] = -1;
        kdr[4] =  1; kdf[4] =  2;
        kdr[5] =  1; kdf[5] = -2;
        kdr[6] = -1; kdf[6] =  2;
        kdr[7] = -1; kdf[7] = -2;

        rst = 1;
        repeat (2) @(negedge clk);
        rst = 0;

        // test 1 - starting position, white to move: 16 pawn moves + 4 knight moves = 20
        w_kn = 64'h0000_0000_0000_0042; // b1, g1
        w_bi = 64'h0000_0000_0000_0024; // c1, f1
        w_ro = 64'h0000_0000_0000_0081; // a1, h1
        w_qu = 64'h0000_0000_0000_0008; // d1
        w_ki = 64'h0000_0000_0000_0010; // e1
        w_pw = 64'h0000_0000_0000_FF00; // rank 2
        b_kn = 64'h4200_0000_0000_0000;
        b_bi = 64'h2400_0000_0000_0000;
        b_ro = 64'h8100_0000_0000_0000;
        b_qu = 64'h0800_0000_0000_0000;
        b_ki = 64'h1000_0000_0000_0000;
        b_pw = 64'h00FF_0000_0000_0000; // rank 7
        ep = 64'd0;
        set_side(1);
        run_side(1);
        check_side(1, "start-white");
        if (nhw != 20) begin
            errors = errors + 1;
            $display("START COUNT: expected 20 white moves, got %0d", nhw);
        end

        // test 2 - the same starting position, black to move: also 20
        set_side(0);
        run_side(0);
        check_side(0, "start-black");
        if (nhw != 20) begin
            errors = errors + 1;
            $display("START COUNT: expected 20 black moves, got %0d", nhw);
        end

        // test 3 - castling: white king e1 with both rooks home and a clear path; black king d8 out of the way
        w_kn = 0; w_bi = 0; w_qu = 0; w_pw = 0; b_kn = 0; b_bi = 0; b_ro = 0; b_qu = 0; b_pw = 0;
        w_ki = 64'h0000_0000_0000_0010; // e1
        w_ro = 64'h0000_0000_0000_0081; // a1, h1
        b_ki = 64'h0800_0000_0000_0000; // d8
        ep = 64'd0;
        castle = 4'b0011; // white may castle both ways
        set_side(1);
        run_side(1);
        check_side(1, "castle-white");
        // the moves must include both castles: kind 12 to g1 and kind 13 to c1
        begin : castle_check
            integer hit_k, hit_q;
            hit_k = 0; hit_q = 0;
            for (i = 0; i < nhw; i = i + 1) begin
                if (hw_key[i] == ((12 << 12) | (6 << 6) | 4)) hit_k = 1;
                if (hw_key[i] == ((13 << 12) | (2 << 6) | 4)) hit_q = 1;
            end
            if (!hit_k || !hit_q) begin
                errors = errors + 1;
                $display("CASTLE MOVES MISSING: kingside=%0d queenside=%0d", hit_k, hit_q);
            end
        end

        // test 4 - random positions, both sides
        for (rep = 0; rep < NRAND; rep = rep + 1) begin
            gen_random;
            set_side(1);
            run_side(1);
            check_side(1, "random-white");
            set_side(0);
            run_side(0);
            check_side(0, "random-black");
        end

        if (errors == 0) begin
            $display("PASS: all tests");
        end else begin
            $display("FAIL: %0d errors", errors);
        end

        $finish;
    end

endmodule
