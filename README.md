# ChessFPGA

A chess move generator in Verilog that counts legal move sequences (perft) to depth 3. It runs on a Tang Nano 9K (Gowin GW1NR-9C) and shows the count on the board's LEDs.

## Status

The first run on the board was on 2026-12-24. It counted 8,902 for the starting position at depth 3, which is the correct value.

| Position | Depth 3 count | Clock cycles (simulation) | Time at 27 MHz | Run on the board |
|---|---|---|---|---|
| Starting position | 8,902 | 63,993 | 2.37 ms | Yes, correct |
| Kiwipete | 97,862 | 397,296 | 14.7 ms | No, simulation only |

Times are worked out from the simulated cycles, not measured on the board.

Place and route for the build with the current pins:

| Resource | Used | Available |
|---|---|---|
| Logic | 7,863 | 8,640 (91%) |
| Registers | 1,737 | 6,693 (26%) |
| CLS | 4,026 | 4,320 (94%) |
| Block RAM | 25 | 26 (97%) |

### Known limits

- Timing is not met. The tools report a max frequency of 22.1 MHz and the board clock is 27 MHz. The run above was correct, but that is not guaranteed for every run or board.
- `chess_top` only counts the starting position. Other positions can be loaded through the `perft` ports in simulation.
- The depth is fixed at 3.

## How it works

- `move_gen` produces candidate moves from 64-bit bitboards (a1 is bit 0).
- `legal_filter` plays each move on a copy of the position and checks whether the king is attacked afterwards. It is a two-stage pipeline.
- `game_state` holds the position, stored as the side to move and the enemy, so playing a move swaps the two.
- `perft` walks the move tree and counts the leaves. When black is to move the board is mirrored, so one generator and one filter serve both colors.
- `chess_top` connects the buttons and LEDs.

## Run the tests

Needs Icarus Verilog and make.

```
make
make perft
```

`make` runs every testbench and `make perft` runs one of them. The perft test takes a few minutes.

## Run it on the board

1. Open `chess_move_generator/chess_move_generator.gprj` in the Gowin IDE, with `chess_top` as the top module.
2. Run synthesis and place and route. The bitstream is written to `chess_move_generator/impl/pnr/chess_move_generator.fs`.
3. Load it with the Gowin Programmer using SRAM Program. The design is lost when the board loses power.
4. Press S1 to reset, then S2 to count.

| Signal | Board | Pin |
|---|---|---|
| Reset | S1 | 4 |
| Start | S2 | 3 |
| Count, one bit at a time | LED 0 | 10 |
| Readout running | LED 1 | 11 |

The 32-bit count is sent lowest bit first, about 39 ms per bit and 1.24 s in total. A slow motion video makes it readable. 8,902 shows as 4 flashes, because neighbouring 1s blend together.

## Layout

- `rtl/` is the source for the design.
- `tb/` has one testbench per module.
- `chess_move_generator/` is the Gowin project. Its `src/` folder has copies of the `rtl/` files, so copy any change in `rtl/` there before building.
