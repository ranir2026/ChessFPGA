module chess_top (
    input wire clk, // 27 MHz board oscillator
    input wire btn_reset_n, // S1 on the board, active low
    input wire btn_start_n, // S2 on the board, active low
    output wire [5:0] led_n // six LEDs on the board, active low
);

    /*
    Counts the depth-3 perft of the starting position (8902)
    -- Press S2 to start a count and S1 to reset
    the count is read out one bit at a time, least significant bit first, on LED 0
    LED 1 is lit while the readout is running, one bit about every 39 ms
    8902 shows as 4 flashes on LED 0, since neighbouring 1s blend together (off, 11, 000, 11, 0, 1, 000, 1, then off)
    */

    wire rst = ~btn_reset_n;

    // debounce the start button - the level must hold for about 40 ms before it counts
    reg [19:0] debounce_cnt;
    reg button_stable;
    reg button_stable_d;
    wire button_pressed = ~btn_start_n;

    always @(posedge clk) begin
        if (rst) begin
            debounce_cnt <= 20'd0;
            button_stable <= 1'b0;
        end else if (button_pressed != button_stable) begin
            debounce_cnt <= debounce_cnt + 20'd1;
            if (debounce_cnt == 20'hFFFFF) begin
                button_stable <= button_pressed;
                debounce_cnt <= 20'd0;
            end
        end else begin
            debounce_cnt <= 20'd0;
        end
        button_stable_d <= button_stable;
    end

    // one-cycle pulse when the button is pressed
    wire start_pulse = button_stable & ~button_stable_d;

    wire done;
    wire [31:0] count;

    perft engine (
        .clk(clk),
        .rst(rst),
        .start(start_pulse),
        .load_start(1'b0),
        .load_pos({837{1'b0}}),
        .done(done),
        .count(count)
    );

    // readout - latch the count when it is ready, then shift it out one bit per tick
    reg [31:0] shreg;
    reg [4:0] bits_left;
    reg sending;
    reg [19:0] tick;

    always @(posedge clk) begin
        if (rst) begin
            sending <= 1'b0;
            bits_left <= 5'd0;
            tick <= 20'd0;
            shreg <= 32'd0;
        end else if (done) begin
            shreg <= count;
            bits_left <= 5'd31;
            tick <= 20'd0;
            sending <= 1'b1;
        end else if (sending) begin
            tick <= tick + 20'd1;
            if (tick == 20'hFFFFF) begin
                shreg <= {1'b0, shreg[31:1]};
                if (bits_left == 5'd0) begin
                    sending <= 1'b0;
                end else begin
                    bits_left <= bits_left - 5'd1;
                end
            end
        end
    end

    // LEDs are active low: a lit LED is a 0
    wire serial_bit = shreg[0];
    assign led_n = ~{4'b0000, sending, serial_bit};

endmodule
