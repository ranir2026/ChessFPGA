module ray_fill #(
    parameter integer STEP = 1, // bit distance of one square in this direction 1 = east, 8 = north, etc
    parameter LEFT = 1, // 1 = shift toward higher bits, 0 = toward lower bits
    parameter [63:0]  M1 = 64'hFFFF_FFFF_FFFF_FFFF, // destination mask for a jump of 1 square
    parameter [63:0]  M2 = 64'hFFFF_FFFF_FFFF_FFFF, // destination mask for a jump of 2 
    parameter [63:0]  M4 = 64'hFFFF_FFFF_FFFF_FFFF  // destination mask for a jump of 4 
) (
    input  wire [63:0] start, // pieces whose rays we are generating (rooks, bishops, ...)
    input  wire [63:0] empty, // squares a ray may pass through
    output wire [63:0] attacks // squares reached by the ray, including the first blocker
);

    /*
    Occluded fill, one stage per doubling: jump by 1, then 2, then 4 squares.
      gen  - squares the ray has reached so far (starts as the pieces)
      prop - squares a jump of the current size can cross (only empty squares)
    The masks clear destinations that a shift wrapped onto. For east/west the masks depend on file; for north/south and other vertical moves they are all ones
    */

    function [63:0] sh (input [63:0] x, input integer n);
        sh = LEFT ? (x << n) : (x >> n);
    endfunction

    wire [63:0] gen1  = start | (empty & (sh(start, STEP) & M1)); // move each piece one square along the direction if the square is empty, account for wrapping
    wire [63:0] prop1 = empty & (sh(empty, STEP) & M1); // shift empty squares one square along the direction, account for wrap, and keep squares that have their previous square empty
    wire [63:0] gen2  = gen1 | (prop1 & (sh(gen1, 2*STEP) & M2)); // repeat above process but moving two squares along the direction
    wire [63:0] prop2 = prop1 & (sh(prop1, 2*STEP) & M2);
    wire [63:0] gen3  = gen2 | (prop2 & (sh(gen2, 4*STEP) & M4));

    // one more step adds the first blocker (attacked, but never propagated through)
    assign attacks = sh(gen3, STEP) & M1;

endmodule
