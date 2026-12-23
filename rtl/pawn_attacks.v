module pawn_attacks #(
    parameter WHITE = 1 // 1 = white pawns (move up the board), 0 = black pawns (move down)
) (
    input  wire [63:0] pawns, 
    input  wire [63:0] enemy_pawns,
    input  wire [63:0] enemy_occ, // every enemy piece (normal captures)
    input  wire [63:0] occ, // every occupied square 
    input  wire [63:0] ep_target, // en passant square from the last move, 0 if none
    
    output wire [63:0] attacks,
    output wire [63:0] captures, // attacks that land on an enemy piece
    output wire [63:0] ep_captures,
    output wire [63:0] ep_removed, // enemy pawn removed by that en passant capture
    output wire [63:0] single_pushes, // empty square one step straight ahead
    output wire [63:0] double_pushes // empty square two steps straight ahead (from the starting rank)
);

    /*
    Pawns attack one square diagonally forward
      white: up-right (<< 9) and up-left (<< 7)
      black: down-right (>> 7) and down-left (>> 9)
    The file masks are applied to the destination, same as bishop masks
      right-going shifts: E1 (clears file a)
      left-going shifts: W1 (clears file h)

    Bit layout: bit = rank*8 + file, file 0 (a) is bit 0 of each byte
    */

    localparam [63:0] E1 = 64'b11111110_11111110_11111110_11111110_11111110_11111110_11111110_11111110;
    localparam [63:0] W1 = 64'b01111111_01111111_01111111_01111111_01111111_01111111_01111111_01111111;

    // apply file masks based on what color - don't want pawn going off the edge of board
    wire [63:0] right_attacks = WHITE ? ((pawns << 9) & E1) : ((pawns >> 7) & E1);
    wire [63:0] left_attacks  = WHITE ? ((pawns << 7) & W1) : ((pawns >> 9) & W1);

    assign attacks = right_attacks | left_attacks;

    // en passant - the target square is a normal capture square, so a pawn can land on it only if it is one of this side's diagonal attacks
    assign ep_captures = attacks & ep_target;

    // the pawn being captured sits one rank behind the landing square, on the enemy's side
    wire [63:0] ep_pawn_square = WHITE ? (ep_target >> 8) : (ep_target << 8); // forward 8 if white, backward 8 if black

    assign ep_removed = (ep_captures != 64'b0) ? (ep_pawn_square & enemy_pawns) : 64'b0;

    // forward motion - pawns move straight ahead onto empty squares only
    localparam [63:0] RANK3 = 64'h0000_0000_00FF_0000; // white's double push lands here after one step
    localparam [63:0] RANK6 = 64'h0000_FF00_0000_0000; // black's double push lands here after one step

    wire [63:0] empty = ~occ;

    // one step - shift the pawns forward and keep only empty squares
    assign single_pushes = (WHITE ? (pawns << 8) : (pawns >> 8)) & empty;

    // two steps - only a single push that landed on the double-push rank can take a second step so a pawn that is off its starting rank never double-pushes
    wire [63:0] double_step_from = single_pushes & (WHITE ? RANK3 : RANK6);
    assign double_pushes = (WHITE ? (double_step_from << 8) : (double_step_from >> 8)) & empty;

    // normal captures - a pawn takes a piece diagonally in front of it (en passant is separate)
    assign captures = attacks & enemy_occ;

endmodule
