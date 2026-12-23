`timescale 1ns/1ps

module tb_move_serializer;

    reg clk = 0;
    reg rst = 1;
    reg start = 0;
    reg [63:0] targets = 64'd0;
    reg [5:0] from = 6'd0;
    reg [3:0] kind = 4'd0;
    reg move_ready = 0;
    
    wire move_valid;
    wire [15:0] move_data;
    wire done;

    move_serializer dut (
        .clk(clk),
        .rst(rst),
        .start(start),
        .targets(targets),
        .from(from),
        .kind(kind),
        .move_ready(move_ready),
        .move_valid(move_valid),
        .move_data(move_data),
        .done(done)
    );

    always #5 clk = ~clk; // invert clock every 5 ns

    reg [15:0] expected [0:63]; // the moves a software scan produces, in order
    integer n; // num moves expected
    integer got; // how many moves were accepted
    integer cyc; // cycles spent on this case
    integer errors;
    integer t;
    reg seen_done;

    // run one source square through the serializer with a random consumer
    // the consumer raises move_ready at random, so the serializer is also tested under stalls
    task run_case(input [63:0] t_in, input [5:0] f_in, input [3:0] k_in);
        integer j;
        begin
            n = 0;
            for (j = 0; j < 64; j = j + 1)
                if (t_in[j]) begin
                    expected[n] = {k_in, j[5:0], f_in};
                    n = n + 1;
                end

            got       = 0;
            seen_done = 0;
            cyc       = 0;

            @(negedge clk);
            start   = 1;
            targets = t_in;
            from    = f_in;
            kind    = k_in;
            @(negedge clk);
            start = 0;

            while (!seen_done && cyc < 300) begin
                move_ready = $random;
                // valid is stable between clock edges, so a transfer happens at the next edge
                // whenever valid and ready are both high at this negedge
                if (move_valid && move_ready) begin
                    if (got >= n) begin
                        errors = errors + 1;
                        $display("EXTRA MOVE targets=%h data=%h", t_in, move_data);
                    end else if (move_data !== expected[got]) begin
                        errors = errors + 1;
                        $display("MISMATCH targets=%h move=%0d got=%h exp=%h", t_in, got, move_data, expected[got]);
                    end
                    got = got + 1;
                end
                if (done) seen_done = 1;
                @(negedge clk);
                cyc = cyc + 1;
            end

            if (!seen_done || got != n || move_valid) begin
                errors = errors + 1;
                $display("LIST FAIL targets=%h expected %0d moves, got %0d done=%b valid=%b",
                         t_in, n, got, seen_done, move_valid);
            end
            move_ready = 0;
        end
    endtask

    initial begin
        $dumpfile("move_serializer.vcd");
        $dumpvars(0, tb_move_serializer);

        errors = 0;

        // reset
        rst = 1;
        repeat (2) @(negedge clk);
        rst = 0;

        // test 1 - empty target set: no moves, done pulses immediately
        run_case(64'd0, 6'd0, 4'd0);

        // test 2 - a single target: one move
        run_case(64'b1 << 37, 6'd5, 4'd3);

        // test 3 - the knight example from the explainer: targets d2, f2, c3, c5, g5, d6, f6
        run_case((64'b1 << 11) | (64'b1 << 13) | (64'b1 << 18) | (64'b1 << 34) |
                 (64'b1 << 38) | (64'b1 << 43) | (64'b1 << 45), 6'd28, 4'd2);

        // test 4 - the lowest and highest squares
        run_case(64'h8000_0000_0000_0001, 6'd63, 4'd15);

        // test 5 - full board: 64 moves, in order from square 0 to 63
        run_case(~64'd0, 6'd0, 4'd0);

        // test 6 - random target sets with random sources and kinds
        for (t = 0; t < 300; t = t + 1)
            run_case({$random, $random}, $random, $random);

        if (errors == 0) begin
            $display("PASS: all tests");
        end else begin
            $display("FAIL: %0d errors", errors);
        end

        $finish;
    end

endmodule
