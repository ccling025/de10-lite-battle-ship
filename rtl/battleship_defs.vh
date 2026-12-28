`ifndef BATTLESHIP_DEFS_VH
`define BATTLESHIP_DEFS_VH

// --- Board Geometry ---
`define BOARD_SIZE      4'd10
`define MAX_COORD       4'd9
`define TOTAL_HP        5'd17
`define NUM_SHIPS       3'd5

// --- 2-bit Cell State Encoding ---
`define CELL_EMPTY      2'b00
`define CELL_SHIP       2'b01
`define CELL_MISS       2'b10
`define CELL_HIT        2'b11

// --- Board Selection ---
`define BOARD_PLAYER    1'b0
`define BOARD_AI        1'b1

// --- Ship Orientation ---
`define ORIENT_H        1'b0   // Horizontal (X increases)
`define ORIENT_V        1'b1   // Vertical   (Y increases)

// --- Main FSM States (4-bit) ---
`define S_IDLE          4'd0
`define S_PLACE_PLAYER  4'd1
`define S_PLACE_AI      4'd2
`define S_PLAYER_TURN   4'd3
`define S_CHECK_WIN_P   4'd4
`define S_AI_DELAY      4'd5
`define S_AI_TURN       4'd6
`define S_GAME_OVER     4'd7
`define S_SKILL_EXEC    4'd8   // [P1] Cross strike / radar scan
`define S_CHECK_WIN_A   4'd9   // [P1] AI win check

// --- Winner Codes (2-bit) ---
`define WIN_NONE        2'b00
`define WIN_PLAYER      2'b01
`define WIN_AI          2'b10

// --- [P1] Skill Aim Modes (2-bit) ---
`define SKILL_NONE      2'b00
`define SKILL_CROSS     2'b01
`define SKILL_RADAR     2'b10

// --- Default Timing Counts (50 MHz System Clock) ---
`define DEF_DEBOUNCE_CYCLES  20'd500_000     // 10 ms
`define DEF_AI_DELAY_CYCLES  25'd25_000_000  // 0.5 s

`endif // BATTLESHIP_DEFS_VH