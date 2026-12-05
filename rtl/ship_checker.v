// ============================================================================
// Module      : ship_checker
// Owner       : Member 3
// Description : Checks boundary limits and existing ship overlap for a given
//               ship index (length 5,4,3,3,2) via multi-cycle board scan.
// ============================================================================
`include "battleship_defs.vh"

module ship_checker (
    input  wire       i_clk,
    input  wire       i_rst_n,

    // Command Interface (from main_fsm)
    input  wire       i_chk_start,         // 1-cycle pulse to start checking
    input  wire       i_chk_board_sel,     // 0=Player, 1=AI
    input  wire [3:0] i_chk_x,             // Start X (0~9)
    input  wire [3:0] i_chk_y,             // Start Y (0~9)
    input  wire       i_chk_orient,        // 0=Horizontal, 1=Vertical
    input  wire [2:0] i_chk_ship_idx,      // 0:5, 1:4, 2:3, 3:3, 4:2

    // Board Read Interface (to/from board_mem Read Port 2)
    input  wire [1:0] i_rd_chk_data,
    output reg        o_rd_chk_board_sel,
    output reg  [3:0] o_rd_chk_x,
    output reg  [3:0] o_rd_chk_y,

    // Result Interface (to main_fsm)
    output reg        o_chk_done,          // 1-cycle pulse when check completes
    output reg        o_chk_valid          // 1=Valid placement, 0=Out-of-bounds or overlap
);

    // TODO (Member 3):
    // 1. Map i_chk_ship_idx to ship length (0->5, 1->4, 2->3, 3->3, 4->2)
    // 2. On i_chk_start, latch inputs and check bounds:
    //    ORIENT_H: (x + len <= 10), ORIENT_V: (y + len <= 10)
    // 3. Scan k = 0 .. len-1 against board_mem; if any cell != CELL_EMPTY -> invalid
    // 4. Assert o_chk_done for 1 cycle and hold o_chk_valid until next i_chk_start

    // Temporary stub for clean compilation
    always @(posedge i_clk) begin
        if (!i_rst_n) begin
            o_rd_chk_board_sel <= `BOARD_PLAYER;
            o_rd_chk_x         <= 4'd0;
            o_rd_chk_y         <= 4'd0;
            o_chk_done         <= 1'b0;
            o_chk_valid        <= 1'b0;
        end else begin
            o_chk_done <= 1'b0;
        end
    end

endmodule