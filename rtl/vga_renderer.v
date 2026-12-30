// ============================================================================
// Module      : vga_renderer
// Owner       : Member 6
// Description : 640x480 @ 60Hz VGA timing generator and on-the-fly dual-board
//               renderer with enemy ship masking during active gameplay.
//
// Screen layout (pixel coordinates)
//   Status bar    : y in [0, 60)                      (winner colour bar)
//   Player board  : x in [20, 300),  y in [100, 380)  (10x10, 28 px / cell)
//   AI board      : x in [340, 620), y in [100, 380)  (10x10, 28 px / cell)
//
// Pipeline (all stages on i_clk; counters only advance on i_pixel_tick)
//   Stage 0 : h/v pixel counters
//   Stage 1 : timing + board decode -> board read address (port 4, registered)
//             and overlay flags -> r_s1_* registers
//   Stage 2 : colour mux using i_rd_vga_data and r_s1_* -> o_vga_* registers
//   Latency : counter -> VGA pins = 2 clock cycles (one pixel = 2 clocks)
// ============================================================================
`timescale 1ns / 1ps
`include "battleship_defs.vh"

module vga_renderer (
    input  wire       i_clk,
    input  wire       i_rst_n,
    input  wire       i_pixel_tick,        // 25 MHz clock enable pulse

    // Game State & Cursor Info
    input  wire [3:0] i_game_state,        // 4-bit FSM state (P1: 10 states)
    input  wire [1:0] i_winner,
    input  wire [3:0] i_cursor_x,
    input  wire [3:0] i_cursor_y,
    input  wire       i_orient,
    input  wire [2:0] i_cur_ship_idx,
    input  wire       i_place_valid,
    input  wire [1:0] i_skill_type,        // 00: none, 01: cross 5 cells, 10: radar 3x3

    // Board Query (to/from board_mem Read Port 4)
    input  wire [1:0] i_rd_vga_data,
    output reg        o_rd_vga_board_sel,  // 0 = player (left), 1 = AI (right)
    output reg  [3:0] o_rd_vga_x,
    output reg  [3:0] o_rd_vga_y,

    // Registered VGA Physical Outputs
    output reg        o_vga_hsync,         // Negative polarity
    output reg        o_vga_vsync,         // Negative polarity
    output reg  [3:0] o_vga_r,
    output reg  [3:0] o_vga_g,
    output reg  [3:0] o_vga_b
);

    // ------------------------------------------------------------------------
    // Timing constants (640x480 @ 60 Hz, 800x525 total, 25 MHz pixel clock)
    // ------------------------------------------------------------------------
    localparam integer H_ACTIVE     = 640;
    localparam integer H_SYNC_START = 656;   // 640 + 16 front porch
    localparam integer H_SYNC_END   = 752;   // 656 + 96 sync pulse
    localparam integer H_TOTAL      = 800;   // 752 + 48 back porch
    localparam integer V_ACTIVE     = 480;
    localparam integer V_SYNC_START = 490;   // 480 + 10 front porch
    localparam integer V_SYNC_END   = 492;   // 490 + 2 sync lines
    localparam integer V_TOTAL      = 525;   // 492 + 33 back porch

    // ------------------------------------------------------------------------
    // Layout constants (pixels). Cell = 28 px, board = 10 cells = 280 px.
    // Division by CELL is avoided: cell index is found by comparison.
    // ------------------------------------------------------------------------
    // Pixel-coordinate constants are sized to the 10-bit counters so that all
    // arithmetic on them stays 10 bits wide (no implicit width changes).
    localparam [9:0] CELL     = 10'd28;
    localparam [9:0] BOARD    = 10'd280;
    localparam [9:0] L_X0     = 10'd20;      // player board x origin
    localparam [9:0] R_X0     = 10'd340;     // AI board x origin
    localparam [9:0] BOARD_Y0 = 10'd100;     // both boards y origin
    localparam [9:0] BANNER_H = 10'd60;      // status bar height
    localparam [9:0] BORDER   = 10'd2;       // cursor frame thickness (px)
    localparam [9:0] MARK_LO  = 10'd11;      // MISS marker: 5x5 centred square
    localparam [9:0] MARK_HI  = 10'd16;      //   covers [11, 16) in x and y

    // ------------------------------------------------------------------------
    // Palette (RGB444)
    // ------------------------------------------------------------------------
    localparam [11:0] C_BLACK    = 12'b0000_0000_0000;
    localparam [11:0] C_BG       = 12'b0001_0001_0010;  // gutter / background
    localparam [11:0] C_BANNER   = 12'b0010_0010_0110;  // status bar, game in progress
    localparam [11:0] C_WIN_P    = 12'b0000_1100_0010;  // status bar, player won
    localparam [11:0] C_WIN_A    = 12'b1100_0010_0000;  // status bar, AI won
    localparam [11:0] C_OCEAN    = 12'b0001_0011_0101;  // sea: deep blue 12'h135 (also masked enemy hull)
    localparam [11:0] C_SHIP     = 12'b1000_1000_1000;  // own hull: armour grey 12'h888
    localparam [11:0] C_HIT      = 12'b1111_0011_0000;  // hit: bright red 12'hF30 (blink on)
    localparam [11:0] C_HIT_DIM  = 12'b1000_0000_0000;  // hit: dark red 12'h800 (blink off)
    localparam [11:0] C_MISS_MK  = 12'b0111_1101_1111;  // miss splash: light cyan 12'h7DF
    localparam [11:0] C_GRID     = 12'b0000_0010_0100;  // cell grid line
    localparam [11:0] C_CURSOR   = 12'b1111_1111_0000;  // cursor frame
    localparam [11:0] C_PREV_OK  = 12'b0011_1111_0011;  // legal placement preview: green 12'h3F3
    localparam [11:0] C_PREV_BAD = 12'b1111_0010_0010;  // illegal placement preview: red 12'hF22
    localparam [11:0] C_SKILL    = 12'b1111_1010_0000;  // skill overlay tint: orange 12'hFA0

    // ------------------------------------------------------------------------
    // Functions
    // ------------------------------------------------------------------------

    // floor(off / CELL) for 0 <= off < BOARD, without a divider
    function [3:0] f_cell_idx;
        input [9:0] off;
        integer     k;
        begin
            f_cell_idx = 4'd0;
            for (k = 1; k < 10; k = k + 1)
                if (off >= k * CELL)
                    f_cell_idx = k[3:0];         // k <= 9, so the slice is exact
        end
    endfunction

    // Ship length for ship_idx: 0:5, 1:4, 2:3, 3:3, 4:2 (0 = no preview)
    function [4:0] f_ship_len;
        input [2:0] idx;
        begin
            case (idx)
                3'd0:    f_ship_len = 5'd5;
                3'd1:    f_ship_len = 5'd4;
                3'd2:    f_ship_len = 5'd3;
                3'd3:    f_ship_len = 5'd3;
                3'd4:    f_ship_len = 5'd2;
                default: f_ship_len = 5'd0;
            endcase
        end
    endfunction

    // Per-channel average of two RGB444 colours (used for the skill overlay)
    function [11:0] f_blend;
        input [11:0] a;
        input [11:0] b;
        reg   [4:0]  sr, sg, sb;
        begin
            sr = {1'b0, a[11:8]} + {1'b0, b[11:8]};
            sg = {1'b0, a[7:4]}  + {1'b0, b[7:4]};
            sb = {1'b0, a[3:0]}  + {1'b0, b[3:0]};
            f_blend = {sr[4:1], sg[4:1], sb[4:1]};
        end
    endfunction

    // ------------------------------------------------------------------------
    // Stage 0 : pixel counters (advance on i_pixel_tick)
    // ------------------------------------------------------------------------
    reg [9:0] r_h_cnt;
    reg [9:0] r_v_cnt;

    // Frame counter (advances once per completed frame) drives the hit blink
    reg [4:0] r_flash_cnt;
    wire      w_frame_end = i_pixel_tick && (r_h_cnt == H_TOTAL - 1) &&
                            (r_v_cnt == V_TOTAL - 1);

    always @(posedge i_clk) begin
        if (!i_rst_n)
            r_flash_cnt <= 5'd0;
        else if (w_frame_end)
            r_flash_cnt <= r_flash_cnt + 5'd1;
    end

    always @(posedge i_clk) begin
        if (!i_rst_n) begin
            r_h_cnt <= 10'd0;
            r_v_cnt <= 10'd0;
        end else if (i_pixel_tick) begin
            if (r_h_cnt == H_TOTAL - 1) begin
                r_h_cnt <= 10'd0;
                if (r_v_cnt == V_TOTAL - 1)
                    r_v_cnt <= 10'd0;
                else
                    r_v_cnt <= r_v_cnt + 10'd1;
            end else begin
                r_h_cnt <= r_h_cnt + 10'd1;
            end
        end
    end

    // ------------------------------------------------------------------------
    // Stage 1 : decode the current counter position (combinational)
    // ------------------------------------------------------------------------
    wire w_active   = (r_h_cnt < H_ACTIVE) && (r_v_cnt < V_ACTIVE);
    wire w_hsync    = ~((r_h_cnt >= H_SYNC_START) && (r_h_cnt < H_SYNC_END));
    wire w_vsync    = ~((r_v_cnt >= V_SYNC_START) && (r_v_cnt < V_SYNC_END));
    wire w_banner   = (r_v_cnt < BANNER_H);

    wire w_in_left  = (r_h_cnt >= L_X0) && (r_h_cnt < L_X0 + BOARD) &&
                      (r_v_cnt >= BOARD_Y0) && (r_v_cnt < BOARD_Y0 + BOARD);
    wire w_in_right = (r_h_cnt >= R_X0) && (r_h_cnt < R_X0 + BOARD) &&
                      (r_v_cnt >= BOARD_Y0) && (r_v_cnt < BOARD_Y0 + BOARD);

    // Board-local pixel offset (only meaningful when w_in_left / w_in_right)
    wire [9:0] w_bx     = w_in_right ? (r_h_cnt - R_X0) : (r_h_cnt - L_X0);
    wire [9:0] w_by     = r_v_cnt - BOARD_Y0;

    // Cell index and in-cell pixel offset
    wire [3:0] w_cx     = f_cell_idx(w_bx);
    wire [3:0] w_cy     = f_cell_idx(w_by);
    wire [9:0] w_base_x = w_cx * CELL;
    wire [9:0] w_base_y = w_cy * CELL;
    wire [9:0] w_px     = w_bx - w_base_x;   // in-cell offset, 0..27
    wire [9:0] w_py     = w_by - w_base_y;   // in-cell offset, 0..27

    // Placement preview (player board, S_PLACE_PLAYER only, live cursor)
    wire [4:0] w_len    = f_ship_len(i_cur_ship_idx);
    wire [4:0] w_cur_x  = {1'b0, i_cursor_x};
    wire [4:0] w_cur_y  = {1'b0, i_cursor_y};
    wire [4:0] w_pcx    = {1'b0, w_cx};
    wire [4:0] w_pcy    = {1'b0, w_cy};
    wire       w_prev_h = ~i_orient && (w_pcy == w_cur_y) &&
                          (w_pcx >= w_cur_x) && (w_pcx < w_cur_x + w_len);
    wire       w_prev_v =  i_orient && (w_pcx == w_cur_x) &&
                          (w_pcy >= w_cur_y) && (w_pcy < w_cur_y + w_len);
    wire       w_prev_cell = (i_game_state == `S_PLACE_PLAYER) && w_in_left &&
                             (w_prev_h || w_prev_v);

    // Enemy-board skill preview (battle only, skill selected). Each board cell
    // is compared with the live cursor; cells outside the board are never drawn
    // because w_in_right is false there, so the overlay is clipped at the edge.
    wire       w_adj_x = (w_pcx + 5'd1 >= w_cur_x) && (w_cur_x + 5'd1 >= w_pcx);  // |dx| <= 1
    wire       w_adj_y = (w_pcy + 5'd1 >= w_cur_y) && (w_cur_y + 5'd1 >= w_pcy);  // |dy| <= 1
    wire       w_skill_cross = (w_adj_x && (w_pcy == w_cur_y)) ||
                               (w_adj_y && (w_pcx == w_cur_x));
    wire       w_skill_radar = w_adj_x && w_adj_y;
    wire       w_skill_cell  = (i_game_state == `S_PLAYER_TURN) && w_in_right &&
                               ((i_skill_type == 2'b01) && w_skill_cross ||
                                (i_skill_type == 2'b10) && w_skill_radar);

    // Cursor: on player board in idle and placement, on AI board while firing
    wire       w_cur_on_left  = w_in_left  && ((i_game_state == `S_IDLE) ||
                                              (i_game_state == `S_PLACE_PLAYER));
    wire       w_cur_on_right = w_in_right && (i_game_state == `S_PLAYER_TURN);
    wire       w_cursor_cell  = (w_cur_on_left || w_cur_on_right) &&
                                (w_cx == i_cursor_x) && (w_cy == i_cursor_y);
    wire       w_cursor_edge  = (w_px < BORDER) || (w_px >= CELL - BORDER) ||
                                (w_py < BORDER) || (w_py >= CELL - BORDER);

    // Grid lines: top/left edge of every cell, plus the board's last pixel
    // column and row (w_bx / w_by == 279) so the outer frame is closed on the
    // right and bottom as well. Only used inside a board (see stage 2).
    wire       w_grid   = (w_px == 10'd0) || (w_py == 10'd0) ||
                          (w_bx == BOARD - 10'd1) || (w_by == BOARD - 10'd1);
    wire       w_center = (w_px >= MARK_LO) && (w_px < MARK_HI) &&
                          (w_py >= MARK_LO) && (w_py < MARK_HI);

    // Status bar colour: in progress, player won, or AI won
    wire [11:0] w_banner_col = (i_game_state != `S_GAME_OVER) ? C_BANNER :
                               (i_winner == `WIN_PLAYER)      ? C_WIN_P  :
                               (i_winner == `WIN_AI)          ? C_WIN_A  :
                                                                C_BANNER;

    // Stage 1 registers
    reg        r_s1_active;
    reg        r_s1_hsync;
    reg        r_s1_vsync;
    reg        r_s1_banner;
    reg [11:0] r_s1_banner_col;
    reg        r_s1_in_left;
    reg        r_s1_in_right;
    reg        r_s1_mask_ai;      // hide AI hull unless S_GAME_OVER
    reg        r_s1_prev_cell;
    reg        r_s1_prev_ok;
    reg        r_s1_cur_cell;
    reg        r_s1_cur_edge;
    reg        r_s1_grid;
    reg        r_s1_center;
    reg        r_s1_skill;        // enemy-board cell inside the skill pattern

    always @(posedge i_clk) begin
        if (!i_rst_n) begin
            o_rd_vga_board_sel <= `BOARD_PLAYER;
            o_rd_vga_x         <= 4'd0;
            o_rd_vga_y         <= 4'd0;
            r_s1_active        <= 1'b0;
            r_s1_hsync         <= 1'b1;
            r_s1_vsync         <= 1'b1;
            r_s1_banner        <= 1'b0;
            r_s1_banner_col    <= C_BANNER;
            r_s1_in_left       <= 1'b0;
            r_s1_in_right      <= 1'b0;
            r_s1_mask_ai       <= 1'b0;
            r_s1_prev_cell     <= 1'b0;
            r_s1_prev_ok       <= 1'b0;
            r_s1_cur_cell      <= 1'b0;
            r_s1_cur_edge      <= 1'b0;
            r_s1_grid          <= 1'b0;
            r_s1_center        <= 1'b0;
            r_s1_skill         <= 1'b0;
        end else begin
            // Board read address for port 4 (0-cycle data comes back next clock)
            o_rd_vga_board_sel <= w_in_right ? `BOARD_AI : `BOARD_PLAYER;
            o_rd_vga_x         <= w_cx;
            o_rd_vga_y         <= w_cy;

            r_s1_active        <= w_active;
            r_s1_hsync         <= w_hsync;
            r_s1_vsync         <= w_vsync;
            r_s1_banner        <= w_banner;
            r_s1_banner_col    <= w_banner_col;
            r_s1_in_left       <= w_in_left;
            r_s1_in_right      <= w_in_right;
            r_s1_mask_ai       <= w_in_right && (i_game_state != `S_GAME_OVER);
            r_s1_prev_cell     <= w_prev_cell;
            r_s1_prev_ok       <= i_place_valid;
            r_s1_cur_cell      <= w_cursor_cell;
            r_s1_cur_edge      <= w_cursor_edge;
            r_s1_grid          <= w_grid;
            r_s1_center        <= w_center;
            r_s1_skill         <= w_skill_cell;
        end
    end

    // ------------------------------------------------------------------------
    // Stage 2 : colour mux (combinational, uses port-4 data for this pixel)
    // ------------------------------------------------------------------------
    reg [11:0] r_col;
    reg [1:0]  r_cell;
    reg [11:0] r_cellcol;
    wire       w_hit_on  = r_flash_cnt[3];                 // blink: 8 frames on, 8 off
    wire [11:0] w_hit_col = w_hit_on ? C_HIT : C_HIT_DIM;

    always @(*) begin
        // Enemy hull is disguised as water during battle. The skill overlay
        // blends with r_cell (already masked), never with i_rd_vga_data.
        r_cell = i_rd_vga_data;
        if (r_s1_mask_ai && (i_rd_vga_data == `CELL_SHIP))
            r_cell = `CELL_EMPTY;

        case (r_cell)
            `CELL_SHIP: r_cellcol = C_SHIP;
            `CELL_HIT:  r_cellcol = w_hit_col;
            `CELL_MISS: r_cellcol = r_s1_center ? C_MISS_MK : C_OCEAN;
            default:    r_cellcol = C_OCEAN;
        endcase

        if (!r_s1_active)
            r_col = C_BLACK;                     // blanking: forced black
        else if (r_s1_banner)
            r_col = r_s1_banner_col;
        else if (!(r_s1_in_left || r_s1_in_right))
            r_col = C_BG;
        else if (r_s1_cur_cell && r_s1_cur_edge)
            r_col = C_CURSOR;
        else if (r_s1_grid)
            r_col = C_GRID;
        else if (r_s1_prev_cell)
            r_col = r_s1_prev_ok ? C_PREV_OK : C_PREV_BAD;
        else if (r_s1_skill)
            r_col = f_blend(r_cellcol, C_SKILL);
        else
            r_col = r_cellcol;
    end

    // ------------------------------------------------------------------------
    // Registered VGA outputs (sync and RGB both pass through flip-flops)
    // ------------------------------------------------------------------------
    always @(posedge i_clk) begin
        if (!i_rst_n) begin
            o_vga_hsync <= 1'b1;
            o_vga_vsync <= 1'b1;
            o_vga_r     <= 4'h0;
            o_vga_g     <= 4'h0;
            o_vga_b     <= 4'h0;
        end else begin
            o_vga_hsync <= r_s1_hsync;
            o_vga_vsync <= r_s1_vsync;
            o_vga_r     <= r_s1_active ? r_col[11:8] : 4'h0;
            o_vga_g     <= r_s1_active ? r_col[7:4]  : 4'h0;
            o_vga_b     <= r_s1_active ? r_col[3:0]  : 4'h0;
        end
    end

endmodule