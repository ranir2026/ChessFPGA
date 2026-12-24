module knight_attacks (
    input wire [63:0] knights,
    input wire [63:0] enemy_occ, // every enemy piece
    output wire [63:0] attacks,
    output wire [63:0] captures // attacks that land on an enemy piece
);

    /* 
    binary represents the columns/files almost "reversed" so, for example, no_h_file looks like:
    0 1 1 1 1 1 1 1
    0 1 1 1 1 1 1 1
    0 1 1 1 1 1 1 1
    0 1 1 1 1 1 1 1
    0 1 1 1 1 1 1 1
    0 1 1 1 1 1 1 1
    0 1 1 1 1 1 1 1
    0 1 1 1 1 1 1 1
    even though the h file is technically on the right
    */

    localparam [63:0] NO_H_FILE = 64'b01111111_01111111_01111111_01111111_01111111_01111111_01111111_01111111;
    localparam [63:0] NO_GH_FILES = 64'b00111111_00111111_00111111_00111111_00111111_00111111_00111111_00111111;
    localparam [63:0] NO_A_FILE = 64'b11111110_11111110_11111110_11111110_11111110_11111110_11111110_11111110;
    localparam [63:0] NO_AB_FILES = 64'b11111100_11111100_11111100_11111100_11111100_11111100_11111100_11111100;

    assign attacks = 
        ((knights << 17) & NO_A_FILE) |
        ((knights << 15) & NO_H_FILE) |
        ((knights >> 17) & NO_H_FILE) |
        ((knights >> 15) & NO_A_FILE) |
        ((knights << 10) & NO_AB_FILES) |
        ((knights << 6) & NO_GH_FILES) |
        ((knights >> 10) & NO_GH_FILES) |
        ((knights >> 6) & NO_AB_FILES);

    assign captures = attacks & enemy_occ;

endmodule