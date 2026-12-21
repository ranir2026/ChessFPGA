module rook_attacks (
    input  wire [63:0] rooks,
    input  wire [63:0] occ,
    output wire [63:0] attacks // squares attacked by any rook (the first blocker is included)
);

    /*
    Occluded fill, one stage per doubling -- jump by 1, then 2, then 4.
    Each direction has:
      gen - squares the ray has reached so far (starts as the rooks)
      prop - squares a jump of the current size can cross (only empty squares)
    The final shift adds the first blocker, which is attacked but not propagated through

    Bit layout: bit = rank*8 + file, file 0 (a) is bit 0 of each byte

    Masks are applied to the destination of each east/west shift so that a shift that runs off one rank does not wrap onto the next
    */

    wire [63:0] empty = ~occ;

    // east shifts - <<1, <<2, <<4
    localparam [63:0] E1 = 64'b11111110_11111110_11111110_11111110_11111110_11111110_11111110_11111110;
    localparam [63:0] E2 = 64'b11111100_11111100_11111100_11111100_11111100_11111100_11111100_11111100;
    localparam [63:0] E4 = 64'b11110000_11110000_11110000_11110000_11110000_11110000_11110000_11110000;

    wire [63:0] e_gen1  = rooks | (empty & ((rooks << 1) & E1)); // move each rook one file east if the square is empty, account for wrapping
    wire [63:0] e_prop1 = empty & ((empty << 1) & E1); // shift empty squares one file east, account for wrap, and keep squares that have their left-adjacent square empty
    wire [63:0] e_gen2  = e_gen1 | (e_prop1 & ((e_gen1 << 2) & E2)); // repeat above process but moving two squares east
    wire [63:0] e_prop2 = e_prop1 & ((e_prop1 << 2) & E2);
    wire [63:0] e_gen3  = e_gen2 | (e_prop2 & ((e_gen2 << 4) & E4));
    wire [63:0] east_attacks = (e_gen3 << 1) & E1;

    // west shifts - >>1, >>2, >>4
    localparam [63:0] W1 = 64'b01111111_01111111_01111111_01111111_01111111_01111111_01111111_01111111;
    localparam [63:0] W2 = 64'b00111111_00111111_00111111_00111111_00111111_00111111_00111111_00111111;
    localparam [63:0] W4 = 64'b00001111_00001111_00001111_00001111_00001111_00001111_00001111_00001111;

    wire [63:0] w_gen1  = rooks | (empty & ((rooks >> 1) & W1));
    wire [63:0] w_prop1 = empty & ((empty >> 1) & W1);
    wire [63:0] w_gen2  = w_gen1 | (w_prop1 & ((w_gen1 >> 2) & W2));
    wire [63:0] w_prop2 = w_prop1 & ((w_prop1 >> 2) & W2);
    wire [63:0] w_gen3  = w_gen2 | (w_prop2 & ((w_gen2 >> 4) & W4));
    wire [63:0] west_attacks = (w_gen3 >> 1) & W1;

    // north shifts - <<8, <<16, <<32
    wire [63:0] n_gen1  = rooks | (empty & (rooks << 8));
    wire [63:0] n_prop1 = empty & (empty << 8);
    wire [63:0] n_gen2  = n_gen1 | (n_prop1 & (n_gen1 << 16));
    wire [63:0] n_prop2 = n_prop1 & (n_prop1 << 16);
    wire [63:0] n_gen3  = n_gen2 | (n_prop2 & (n_gen2 << 32));
    wire [63:0] north_attacks = n_gen3 << 8;

    // south shifts - >>8, >>16, >>32
    wire [63:0] s_gen1  = rooks | (empty & (rooks >> 8));
    wire [63:0] s_prop1 = empty & (empty >> 8);
    wire [63:0] s_gen2  = s_gen1 | (s_prop1 & (s_gen1 >> 16));
    wire [63:0] s_prop2 = s_prop1 & (s_prop1 >> 16);
    wire [63:0] s_gen3  = s_gen2 | (s_prop2 & (s_gen2 >> 32));
    wire [63:0] south_attacks = s_gen3 >> 8;

    assign attacks = east_attacks | west_attacks | north_attacks | south_attacks;

endmodule
