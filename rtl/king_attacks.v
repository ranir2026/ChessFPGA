module king_attacks (
    input wire [63:0] kings,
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
    localparam [63:0] NO_A_FILE = 64'b11111110_11111110_11111110_11111110_11111110_11111110_11111110_11111110;

    assign attacks = 
        ((kings << 1) & NO_A_FILE) | // right
        ((kings << 9) & NO_A_FILE) | // up right
        (kings << 8) | // up
        ((kings << 7) & NO_H_FILE) | // up left
        ((kings >> 1) & NO_H_FILE) | // left
        ((kings >> 9) & NO_H_FILE) | // bottom left
        ((kings >> 8)) | // bottom
        ((kings >> 7) & NO_A_FILE); // bottom right

    assign captures = attacks & enemy_occ;

endmodule