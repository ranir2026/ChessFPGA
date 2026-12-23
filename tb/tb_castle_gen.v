`timescale 1ns/1ps

module tb_castle_gen;

    reg  [63:0] king;
    reg  [63:0] rooks;
    reg  [63:0] occ;
    reg  [63:0] enemy_attacks;
    reg         can_ks;
    reg         can_qs;

    wire [63:0] w_ks, w_qs, b_ks, b_qs;

    castle_gen #(.WHITE(1)) white_dut (
        .king(king), .rooks(rooks), .occ(occ), .enemy_attacks(enemy_attacks),
        .can_kingside(can_ks), .can_queenside(can_qs),
        .kingside_target(w_ks), .queenside_target(w_qs)
    );

    castle_gen #(.WHITE(0)) black_dut (
        .king(king), .rooks(rooks), .occ(occ), .enemy_attacks(enemy_attacks),
        .can_kingside(can_ks), .can_queenside(can_qs),
        .kingside_target(b_ks), .queenside_target(b_qs)
    );

    integer errors;

    // squares, written as rank*8 + file
    localparam [63:0] A1 = 64'd1 << 0,  B1 = 64'd1 << 1,  C1 = 64'd1 << 2,  D1 = 64'd1 << 3;
    localparam [63:0] E1 = 64'd1 << 4,  F1 = 64'd1 << 5,  G1 = 64'd1 << 6,  H1 = 64'd1 << 7;
    localparam [63:0] A8 = 64'd1 << 56, C8 = 64'd1 << 58, D8 = 64'd1 << 59, E8 = 64'd1 << 60;
    localparam [63:0] F8 = 64'd1 << 61, G8 = 64'd1 << 62, H8 = 64'd1 << 63;

    task check(input [8*24-1:0] name, input [63:0] got, input [63:0] expected);
        begin

            if (got !== expected) begin
                errors = errors + 1;
                $display("CASTLE FAIL %0s: got %h expected %h", name, got, expected);
            end
        end
    endtask

    initial begin
        errors = 0;

        // test 1 - clean white position with both rights: both castles allowed
        king = E1; rooks = A1 | H1; occ = E1 | A1 | H1; enemy_attacks = 64'd0;
        can_ks = 1; can_qs = 1;
        #1; check("white both", w_ks, G1);
        #1; check("white both qs", w_qs, C1);

        // test 2 - the rights flags turn castling off
        can_ks = 0;
        #1; check("white no kingside right", w_ks, 64'd0);
        #1; check("white queenside still ok", w_qs, C1);
        can_ks = 1; can_qs = 0;
        #1; check("white no queenside right", w_qs, 64'd0);
        can_qs = 1;

        // test 3 - the rook must be on its corner
        rooks = A1; occ = E1 | A1;
        #1; check("white h1 rook missing", w_ks, 64'd0);
        #1; check("white a1 rook only", w_qs, C1);
        rooks = H1; occ = E1 | H1;
        #1; check("white a1 rook missing", w_qs, 64'd0);

        // test 4 - squares between king and rook must be empty
        rooks = A1 | H1; occ = E1 | A1 | H1 | F1;
        #1; check("white f1 blocked", w_ks, 64'd0);
        occ = E1 | A1 | H1 | B1;
        #1; check("white b1 blocked", w_qs, 64'd0);
        #1; check("white b1 does not block kingside", w_ks, G1);
        occ = E1 | A1 | H1 | D1;
        #1; check("white d1 blocked", w_qs, 64'd0);

        // test 5 - the king must not be in check
        occ = E1 | A1 | H1; enemy_attacks = E1;
        #1; check("white in check", w_ks, 64'd0);
        #1; check("white in check qs", w_qs, 64'd0);

        // test 6 - the king must not pass through or land on an attacked square
        enemy_attacks = F1;
        #1; check("white f1 attacked", w_ks, 64'd0);
        #1; check("white f1 does not block queenside", w_qs, C1);
        enemy_attacks = D1;
        #1; check("white d1 attacked", w_qs, 64'd0);
        #1; check("white d1 does not block kingside", w_ks, G1);
        enemy_attacks = G1;
        #1; check("white g1 attacked", w_ks, 64'd0);
        enemy_attacks = B1; // b1 may be attacked: the king does not cross it
        #1; check("white b1 attacked is fine", w_qs, C1);

        // test 7 - the king must be on its home square
        king = D1; occ = D1 | A1 | H1; enemy_attacks = 64'd0;
        #1; check("white king off e1", w_ks, 64'd0);
        #1; check("white king off e1 qs", w_qs, 64'd0);

        // test 8 - black, on the 8th rank
        king = E8; rooks = A8 | H8; occ = E8 | A8 | H8; enemy_attacks = 64'd0;
        can_ks = 1; can_qs = 1;
        #1; check("black both", b_ks, G8);
        #1; check("black both qs", b_qs, C8);
        occ = E8 | A8 | H8 | F8;
        #1; check("black f8 blocked", b_ks, 64'd0);
        occ = E8 | A8 | H8; enemy_attacks = E8;
        #1; check("black in check", b_ks, 64'd0);
        enemy_attacks = D8;
        #1; check("black d8 attacked", b_qs, 64'd0);
        // the white castling logic ignores black's home rank
        #1; check("white ignores black home rank", w_ks, 64'd0);

        if (errors == 0) begin
            $display("PASS: all tests");
        end else begin
            $display("FAIL: %0d errors", errors);
        end

        $finish;
    end

endmodule
