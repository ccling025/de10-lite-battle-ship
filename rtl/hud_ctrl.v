// ============================================================================
// Module      : hud_ctrl
// Owner       : Member 7
// Description : Drives DE10-Lite 6x Active-Low 7-segment displays (cursor X/Y
//               and Player/AI HP) and 10x LEDRs (FSM state & winner flags).
// ============================================================================
`include "battleship_defs.vh"

module hud_ctrl (
    input  wire       i_clk,
    input  wire       i_rst_n,

    input  wire [2:0] i_game_state,
    input  wire [1:0] i_winner,
    input  wire [3:0] i_cursor_x,
    input  wire [3:0] i_cursor_y,
    input  wire [4:0] i_player_hp,         // 0~17
    input  wire [4:0] i_ai_hp,             // 0~17

    // Active-Low 7-Segment Displays (0=ON, 1=OFF)
    output reg  [6:0] o_hex5,              // Cursor X (0~9)
    output reg  [6:0] o_hex4,              // Cursor Y (0~9)
    output reg  [6:0] o_hex3,              // Player HP tens (0~1)
    output reg  [6:0] o_hex2,              // Player HP ones (0~9)
    output reg  [6:0] o_hex1,              // AI HP tens     (0~1)
    output reg  [6:0] o_hex0,              // AI HP ones     (0~9)
    output reg  [9:0] o_ledr               // [2:0]=state, [9:8]=winner
);

    // TODO (Member 7):
    // 1. Convert i_player_hp / i_ai_hp (0~17) to tens & ones digits
    // 2. Decode 4-bit digits to 7-bit Active-Low segment patterns
    // 3. Drive o_ledr[2:0] = i_game_state, o_ledr[9:8] = i_winner

    // Temporary stub for clean compilation (all segments OFF)
    always @(*) begin
        o_hex5 = 7'b111_1111;
        o_hex4 = 7'b111_1111;
        o_hex3 = 7'b111_1111;
        o_hex2 = 7'b111_1111;
        o_hex1 = 7'b111_1111;
        o_hex0 = 7'b111_1111;
        o_ledr = {i_winner, 5'd0, i_game_state};
    end

endmodule