`timescale 1ns/1ps

module tb_perft;

    reg clk = 0;
    always #5 clk = ~clk;

    reg rst = 1;
    reg start = 0;
    reg load_start = 0;
    reg [836:0] load_pos = 0;
    wire done;
    wire [31:0] count;

    perft dut (
        .clk(clk), .rst(rst), .start(start), .load_start(load_start), .load_pos(load_pos),
        .done(done), .count(count)
    );

    integer errors;
    integer cyc;

    // Kiwipete: r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1
    localparam [63:0] KW_KN = 64'h0000_0010_0004_0000; // c3, e5
    localparam [63:0] KW_BI = 64'h0000_0000_0000_1800; // d2, e2
    localparam [63:0] KW_RO = 64'h0000_0000_0000_0081; // a1, h1
    localparam [63:0] KW_QU = 64'h0000_0000_0020_0000; // f3
    localparam [63:0] KW_KI = 64'h0000_0000_0000_0010; // e1
    localparam [63:0] KW_PW = 64'h0000_0008_1000_E700; // a2 b2 c2 f2 g2 h2 e4 d5
    localparam [63:0] KB_KN = 64'h0000_2200_0000_0000; // b6, f6
    localparam [63:0] KB_BI = 64'h0040_0100_0000_0000; // a6, h7
    localparam [63:0] KB_RO = 64'h8100_0000_0000_0000; // a8, h8
    localparam [63:0] KB_QU = 64'h0010_0000_0000_0000; // e7
    localparam [63:0] KB_KI = 64'h1000_0000_0000_0000; // e8
    localparam [63:0] KB_PW = 64'h002D_5000_0280_0000; // a7 c7 d7 f7 e6 g6 b4 h3

    // run one count and wait for done; expected is the published depth-3 count
    task run_count(input [8*16-1:0] name, input [31:0] expected);
        begin
            @(negedge clk);
            start = 1;
            @(negedge clk);
            start = 0;
            load_start = 0;

            cyc = 0;
            while (!done && cyc < 200000000) begin
                @(negedge clk);
                cyc = cyc + 1;
            end

            if (!done) begin
                errors = errors + 1;
                $display("TIMEOUT %0s after %0d cycles", name, cyc);
            end else if (count !== expected) begin
                errors = errors + 1;
                $display("PERFT FAIL %0s depth 3: got %0d, expected %0d", name, count, expected);
            end else begin
                $display("perft %0s depth 3 = %0d (%0d cycles)", name, count, cyc);
            end
        end
    endtask

    initial begin
        errors = 0;

        rst = 1;
        repeat (2) @(negedge clk);
        rst = 0;

        // starting position, depth 3: 8902
        run_count("start", 32'd8902);

        // Kiwipete, white to move, all castling rights, no en passant square: 97862
        load_pos = { 1'b1, 64'd0, 4'b1111,
                     KB_PW, KB_KI, KB_QU, KB_RO, KB_BI, KB_KN,
                     KW_PW, KW_KI, KW_QU, KW_RO, KW_BI, KW_KN };
        @(negedge clk);
        load_start = 1;
        run_count("kiwipete", 32'd97862);

        if (errors == 0) begin
            $display("PASS: all tests");
        end else begin
            $display("FAIL: %0d errors", errors);
        end

        $finish;
    end

endmodule
