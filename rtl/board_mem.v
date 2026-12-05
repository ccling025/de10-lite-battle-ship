// ============================================================================
// Module      : board_mem
// Owner       : Member 2
// Description : 1-Write 4-Read register-based storage for Player & AI 10x10
//               boards (2 bits/cell, 400 bits total).
// ============================================================================
`include "battleship_defs.vh"

module board_mem (
    input  wire       i_clk,
    input  wire       i_rst_n,

    // Write Port (from main_fsm)
    input  wire       i_clear_all,         // 1-cycle pulse: clear both boards to CELL_EMPTY
    input  wire       i_wr_en,             // Write enable
    input  wire       i_wr_board_sel,      // 0=Player, 1=AI
    input  wire [3:0] i_wr_x,              // 0~9
    input  wire [3:0] i_wr_y,              // 0~9
    input  wire [1:0] i_wr_data,           // 2-bit cell state

    // Read Port 1: main_fsm (0-cycle combinational)
    input  wire       i_rd_fsm_board_sel,
    input  wire [3:0] i_rd_fsm_x,
    input  wire [3:0] i_rd_fsm_y,
    output wire [1:0] o_rd_fsm_data,

    // Read Port 2: ship_checker (0-cycle combinational)
    input  wire       i_rd_chk_board_sel,
    input  wire [3:0] i_rd_chk_x,
    input  wire [3:0] i_rd_chk_y,
    output wire [1:0] o_rd_chk_data,

    // Read Port 3: ai_engine (always reads Player board, 0-cycle combinational)
    input  wire [3:0] i_rd_ai_x,
    input  wire [3:0] i_rd_ai_y,
    output wire [1:0] o_rd_ai_data,

    // Read Port 4: vga_renderer (0-cycle combinational)
    input  wire       i_rd_vga_board_sel,
    input  wire [3:0] i_rd_vga_x,
    input  wire [3:0] i_rd_vga_y,
    output wire [1:0] o_rd_vga_data
);

    // TODO (Member 2):
    // 1. Declare 200-bit register vectors or 2-bit x 100 arrays for Player & AI boards
    // 2. Synchronous reset / i_clear_all -> clear all 200 cells to CELL_EMPTY
    // 3. Synchronous write when i_wr_en is asserted (guard x < 10 && y < 10)
    // 4. Combinational read logic for all 4 independent read ports

    // Temporary stub for clean compilation
    assign o_rd_fsm_data = `CELL_EMPTY;
    assign o_rd_chk_data = `CELL_EMPTY;
    assign o_rd_ai_data  = `CELL_EMPTY;
    assign o_rd_vga_data = `CELL_EMPTY;

endmodule