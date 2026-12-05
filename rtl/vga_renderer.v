// ============================================================================
// Module      : vga_renderer
// Owner       : Member 6
// Description : 640x480 @ 60Hz VGA timing generator and on-the-fly dual-board
//               renderer with enemy ship masking during active gameplay.
// ============================================================================
`include "battleship_defs.vh"

module vga_renderer (
    input  wire       i_clk,
    input  wire       i_rst_n,
    input  wire       i_pixel_tick,        // 25 MHz clock enable pulse

    // Game State & Cursor Info
    input  wire [2:0] i_game_state,
    input  wire [1:0] i_winner,
    input  wire [3:0] i_cursor_x,
    input  wire [3:0] i_cursor_y,
    input  wire       i_orient,
    input  wire [2:0] i_cur_ship_idx,
    input  wire       i_place_valid,

    // Board Query (to/from board_mem Read Port 4)
    input  wire [1:0] i_rd_vga_data,
    output reg        o_rd_vga_board_sel,
    output reg  [3:0] o_rd_vga_x,
    output reg  [3:0] o_rd_vga_y,

    // Registered VGA Physical Outputs
    output reg        o_vga_hsync,         // Negative polarity
    output reg        o_vga_vsync,         // Negative polarity
    output reg  [3:0] o_vga_r,
    output reg  [3:0] o_vga_g,
    output reg  [3:0] o_vga_b
);

    // TODO (Member 6):
    // 1. 640x480@60Hz counters driven on i_pixel_tick (H: 0~799, V: 0~524)
    // 2. Map pixel (h_cnt, v_cnt) to left (Player) and right (AI) 10x10 boards
    // 3. Mask AI CELL_SHIP as ocean unless i_game_state == S_GAME_OVER
    // 4. Overlay grid lines, cursor box, and green/red ship placement preview
    // 5. Force RGB = 4'h0 during blanking period and register all outputs

    // Temporary stub for clean compilation
    always @(posedge i_clk) begin
        if (!i_rst_n) begin
            o_rd_vga_board_sel <= `BOARD_PLAYER;
            o_rd_vga_x         <= 4'd0;
            o_rd_vga_y         <= 4'd0;
            o_vga_hsync        <= 1'b1;
            o_vga_vsync        <= 1'b1;
            o_vga_r            <= 4'h0;
            o_vga_g            <= 4'h0;
            o_vga_b            <= 4'h0;
        end
    end

endmodule