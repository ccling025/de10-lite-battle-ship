// ============================================================================
// File        : tb/tb_vga_renderer.v
// DUT         : vga_renderer
// Owner       : Member 6
// Description : Unit testbench for 640x480@60Hz VGA renderer.
//
//   [Case 1] Sync timing   : HSYNC low = 96 px (192 clk), line = 800 px (1600 clk),
//                            frame = 525 lines, VSYNC low = 2 lines.
//                            Also checked every clock against an independent
//                            reference timing model.
//   [Case 2] Blanking      : RGB = 0 everywhere outside 640x480 (every clock).
//   [Case 3] Board query   : port-4 address matches the pixel's cell (every clock).
//   [Case 4] Enemy masking : AI ship hidden in placement/battle, revealed in
//                            S_GAME_OVER.
//   [Case 5] Placement preview : legal = green tint, illegal = magenta tint.
//   [Case 6] Skill overlay : cross (5 cells) and radar (3x3) on the enemy board,
//                            clipped at the board edge, blended from r_cell so the
//                            hidden enemy hull never shows; HIT cell blinks.
//   Extras   : cursor frame (placement and firing), grid, HIT / MISS markers,
//              status-bar winner colour, gutter colour.
//
// Each scene captures one complete frame into fb[][] and checks pixel colours.
// ============================================================================
`timescale 1ns / 1ps
`include "battleship_defs.vh"

module tb_vga_renderer;

    localparam integer CLK_PERIOD = 20;      // 50 MHz

    // Expected colours (must match the RTL palette)
    localparam [11:0] C_BLACK    = 12'b0000_0000_0000;
    localparam [11:0] C_BG       = 12'b0001_0001_0010;
    localparam [11:0] C_BANNER   = 12'b0010_0010_0110;
    localparam [11:0] C_WIN_P    = 12'b0000_1100_0010;
    localparam [11:0] C_WIN_A    = 12'b1100_0010_0000;
    localparam [11:0] C_OCEAN    = 12'b0001_0011_0101;
    localparam [11:0] C_SHIP     = 12'b1000_1000_1000;
    localparam [11:0] C_HIT      = 12'b1111_0011_0000;
    localparam [11:0] C_HIT_DIM  = 12'b1000_0000_0000;
    localparam [11:0] C_SKILL_W  = 12'b1000_0110_0010;  // water under skill overlay: avg(C_OCEAN, 12'hFA0)
    localparam [11:0] C_MISS_MK  = 12'b0111_1101_1111;
    localparam [11:0] C_GRID     = 12'b0000_0010_0100;
    localparam [11:0] C_CURSOR   = 12'b1111_1111_0000;
    localparam [11:0] C_PREV_OK  = 12'b0011_1111_0011;
    localparam [11:0] C_PREV_BAD = 12'b1111_0010_0010;

    // DUT Inputs
    reg        i_clk;
    reg        i_rst_n;
    reg        i_pixel_tick;
    reg  [3:0] i_game_state;
    reg  [1:0] i_winner;
    reg  [3:0] i_cursor_x;
    reg  [3:0] i_cursor_y;
    reg        i_orient;
    reg  [2:0] i_cur_ship_idx;
    reg        i_place_valid;
    reg  [1:0] i_skill_type;
    wire [1:0] i_rd_vga_data;

    // DUT Outputs
    wire       o_rd_vga_board_sel;
    wire [3:0] o_rd_vga_x;
    wire [3:0] o_rd_vga_y;
    wire       o_vga_hsync;
    wire       o_vga_vsync;
    wire [3:0] o_vga_r;
    wire [3:0] o_vga_g;
    wire [3:0] o_vga_b;

    integer err_cnt;

    // Mock board_mem Read Port 4 (0-cycle combinational read, like board_mem)
    reg [1:0] mock_board [0:1][0:9][0:9];
    assign i_rd_vga_data = (o_rd_vga_x < 4'd10 && o_rd_vga_y < 4'd10) ?
                           mock_board[o_rd_vga_board_sel][o_rd_vga_y][o_rd_vga_x] :
                           `CELL_EMPTY;

    // DUT Instantiation
    vga_renderer u_dut (
        .i_clk              (i_clk),
        .i_rst_n            (i_rst_n),
        .i_pixel_tick       (i_pixel_tick),
        .i_game_state       (i_game_state),
        .i_winner           (i_winner),
        .i_cursor_x         (i_cursor_x),
        .i_cursor_y         (i_cursor_y),
        .i_orient           (i_orient),
        .i_cur_ship_idx     (i_cur_ship_idx),
        .i_place_valid      (i_place_valid),
        .i_skill_type       (i_skill_type),
        .i_rd_vga_data      (i_rd_vga_data),
        .o_rd_vga_board_sel (o_rd_vga_board_sel),
        .o_rd_vga_x         (o_rd_vga_x),
        .o_rd_vga_y         (o_rd_vga_y),
        .o_vga_hsync        (o_vga_hsync),
        .o_vga_vsync        (o_vga_vsync),
        .o_vga_r            (o_vga_r),
        .o_vga_g            (o_vga_g),
        .o_vga_b            (o_vga_b)
    );

    // 50 MHz Clock & 25 MHz Pixel Tick (same generator as top_battleship)
    initial i_clk = 1'b0;
    always #(CLK_PERIOD / 2) i_clk = ~i_clk;

    always @(posedge i_clk) begin
        if (!i_rst_n)
            i_pixel_tick <= 1'b0;
        else
            i_pixel_tick <= ~i_pixel_tick;
    end

    // Waveform dump is optional: run with +vcd (one full run is ~1 GB of VCD)
    initial begin
        if ($test$plusargs("vcd")) begin
            $dumpfile("tb_vga_renderer.vcd");
            $dumpvars(0, tb_vga_renderer);
        end
    end

    // ------------------------------------------------------------------------
    // Reference timing model (independent of the RTL).
    // The DUT output seen at posedge j is generated from the counter that the
    // reference model held 3 clocks earlier; the port-4 address seen at posedge
    // j is generated from the counter held 2 clocks earlier.
    // ------------------------------------------------------------------------
    reg  [9:0] m_h, m_v;
    reg  [9:0] m_h_d1, m_v_d1, m_h_d2, m_v_d2;
    integer    m_frame;

    always @(posedge i_clk) begin
        if (!i_rst_n) begin
            m_h     <= 10'd0;
            m_v     <= 10'd0;
            m_frame <= 0;
        end else if (i_pixel_tick) begin
            if (m_h == 10'd799) begin
                m_h <= 10'd0;
                if (m_v == 10'd524) begin
                    m_v     <= 10'd0;
                    m_frame <= m_frame + 1;
                end else begin
                    m_v <= m_v + 10'd1;
                end
            end else begin
                m_h <= m_h + 10'd1;
            end
        end
        m_h_d1 <= m_h;
        m_v_d1 <= m_v;
        m_h_d2 <= m_h_d1;
        m_v_d2 <= m_v_d1;
    end

    // Expected outputs for the pixel currently leaving the pipeline
    wire       w_exp_act = (m_h_d2 < 10'd640) && (m_v_d2 < 10'd480);
    wire       w_exp_hs  = ~((m_h_d2 >= 10'd656) && (m_h_d2 < 10'd752));
    wire       w_exp_vs  = ~((m_v_d2 >= 10'd490) && (m_v_d2 < 10'd492));
    wire [11:0] w_act_rgb = {o_vga_r, o_vga_g, o_vga_b};

    // Captured frame (one pixel per entry, last complete frame wins)
    reg [11:0] fb [0:479][0:639];

    reg mon_en;

    task report_err;
        input [8*48-1:0] msg;
        begin
            err_cnt = err_cnt + 1;
            if (err_cnt <= 20)
                $display("[ERROR] t=%0t %0s (h=%0d v=%0d)", $time, msg, m_h_d2, m_v_d2);
        end
    endtask

    // ------------------------------------------------------------------------
    // Monitor 1: every clock, check sync, blanking, board address, and
    //            capture the frame buffer.
    // ------------------------------------------------------------------------
    integer ih, iv, esel, ex, ey;
    always @(posedge i_clk) begin
        if (mon_en) begin
            // Case 1 / 2 : sync levels and blanking
            if (o_vga_hsync !== w_exp_hs)
                report_err("HSYNC mismatch vs reference model");
            if (o_vga_vsync !== w_exp_vs)
                report_err("VSYNC mismatch vs reference model");
            if (!w_exp_act && (w_act_rgb !== 12'b0000_0000_0000))
                report_err("RGB not zero in blanking region");

            // Case 3 : port-4 address (only checked for on-board pixels)
            ih = m_h_d1;
            iv = m_v_d1;
            if (ih >= 340 && ih < 620 && iv >= 100 && iv < 380) begin
                esel = 1;
                ex   = (ih - 340) / 28;
                ey   = (iv - 100) / 28;
            end else if (ih >= 20 && ih < 300 && iv >= 100 && iv < 380) begin
                esel = 0;
                ex   = (ih - 20) / 28;
                ey   = (iv - 100) / 28;
            end else begin
                esel = -1;
            end
            if (esel >= 0) begin
                if ((o_rd_vga_board_sel !== esel[0]) ||
                    (o_rd_vga_x !== ex) || (o_rd_vga_y !== ey))
                    report_err("port-4 address does not match pixel cell");
            end

            // Frame capture
            if (w_exp_act)
                fb[m_v_d2][m_h_d2] = w_act_rgb;
        end
    end

    // ------------------------------------------------------------------------
    // Monitor 2: Case 1 explicit counts, measured on the DUT outputs.
    //   1 pixel = 2 clocks, so HSYNC low = 96 px = 192 clk, line = 1600 clk.
    // ------------------------------------------------------------------------
    reg     p_hs, p_vs;
    integer clk_n, prev_hs_fall, hs_low_clks, hs_falls_frame, vs_lines, frames_seen;

    initial begin
        p_hs          = 1'b1;
        p_vs          = 1'b1;
        clk_n         = 0;
        prev_hs_fall  = -1;
        hs_low_clks   = 0;
        hs_falls_frame = 0;
        vs_lines      = 0;
        frames_seen   = 0;
    end

    always @(posedge i_clk) begin
        if (mon_en) begin
            clk_n = clk_n + 1;

            // HSYNC falling edge: start of a line
            if (p_hs === 1'b1 && o_vga_hsync === 1'b0) begin
                if (prev_hs_fall >= 0 && (clk_n - prev_hs_fall) != 2 * 800)
                    report_err("line period is not 800 px (1600 clk)");
                prev_hs_fall   = clk_n;
                hs_low_clks    = 0;
                hs_falls_frame = hs_falls_frame + 1;
                if (o_vga_vsync === 1'b0)
                    vs_lines = vs_lines + 1;
            end

            // HSYNC rising edge: end of sync pulse
            if (p_hs === 1'b0 && o_vga_hsync === 1'b1) begin
                if (hs_low_clks != 2 * 96)
                    report_err("HSYNC low width is not 96 px (192 clk)");
            end

            if (o_vga_hsync === 1'b0)
                hs_low_clks = hs_low_clks + 1;

            // VSYNC falling edge: start of a frame
            if (p_vs === 1'b1 && o_vga_vsync === 1'b0) begin
                if (frames_seen > 0 && hs_falls_frame != 525)
                    report_err("frame is not 525 lines");
                frames_seen    = frames_seen + 1;
                hs_falls_frame = 0;
                vs_lines       = 0;
            end

            // VSYNC rising edge: end of vertical sync
            if (p_vs === 1'b0 && o_vga_vsync === 1'b1) begin
                if (vs_lines != 2)
                    report_err("VSYNC low width is not 2 lines");
            end
        end
        p_hs = o_vga_hsync;
        p_vs = o_vga_vsync;
    end

    // ------------------------------------------------------------------------
    // Helper tasks
    // ------------------------------------------------------------------------
    integer ii, jj, bb;

    task clear_boards;
        begin
            for (bb = 0; bb < 2; bb = bb + 1)
                for (jj = 0; jj < 10; jj = jj + 1)
                    for (ii = 0; ii < 10; ii = ii + 1)
                        mock_board[bb][jj][ii] = `CELL_EMPTY;
        end
    endtask

    task put;
        input       b;
        input integer x;
        input integer y;
        input [1:0] v;
        begin
            mock_board[b][y][x] = v;
        end
    endtask

    // Apply a scene at a negedge so inputs are stable for the next posedge
    task set_scene;
        input [3:0] st;
        input [1:0] win;
        input [3:0] cx;
        input [3:0] cy;
        input       ori;
        input [2:0] idx;
        input       valid;
        begin
            @(negedge i_clk);
            i_skill_type   = 2'b00;      // scenes start with no skill selected
            i_game_state   = st;
            i_winner       = win;
            i_cursor_x     = cx;
            i_cursor_y     = cy;
            i_orient       = ori;
            i_cur_ship_idx = idx;
            i_place_valid  = valid;
        end
    endtask

    // Wait for n frame boundaries
    task wait_frames;
        input integer n;
        integer i;
        begin
            for (i = 0; i < n; i = i + 1)
                @(m_frame);
        end
    endtask

    task chk_px;
        input integer x;
        input integer y;
        input [11:0]  ex_rgb;
        input [8*40-1:0] lbl;
        begin
            if (fb[y][x] !== ex_rgb) begin
                err_cnt = err_cnt + 1;
                $display("[ERROR] %0s pixel(%0d,%0d): got %h, expected %h",
                         lbl, x, y, fb[y][x], ex_rgb);
            end
        end
    endtask

    // ------------------------------------------------------------------------
    // A HIT cell blinks between bright and dark red: accept either phase
    task chk_hit;
        input integer x;
        input integer y;
        input [8*40-1:0] lbl;
        begin
            if ((fb[y][x] !== C_HIT) && (fb[y][x] !== C_HIT_DIM)) begin
                err_cnt = err_cnt + 1;
                $display("[ERROR] %0s pixel(%0d,%0d): got %h, expected %h or %h",
                         lbl, x, y, fb[y][x], C_HIT, C_HIT_DIM);
            end
        end
    endtask

    // Test stimulus
    // Board pixel helpers: centre of cell (cx,cy) is at
    //   player: (34 + 28*cx, 114 + 28*cy)   AI: (354 + 28*cx, 114 + 28*cy)
    //   cell top-left corner: player (20 + 28*cx, 100 + 28*cy), AI (340 + 28*cx, 100 + 28*cy)
    // ------------------------------------------------------------------------
    initial begin
        err_cnt      = 0;
        mon_en       = 1'b0;
        i_rst_n      = 1'b0;
        i_game_state = `S_IDLE;
        i_winner     = `WIN_NONE;
        i_cursor_x   = 4'd0;
        i_cursor_y   = 4'd0;
        i_orient     = `ORIENT_H;
        i_cur_ship_idx = 3'd0;
        i_place_valid  = 1'b1;
        i_skill_type   = 2'b00;
        clear_boards;

        repeat (5) @(posedge i_clk);
        i_rst_n = 1'b1;
        repeat (5) @(posedge i_clk);
        mon_en = 1'b1;               // reference pipeline is warm from here on

        // -------------------------------------------------------------------
        // Scene 0 : S_IDLE (power-on default), cursor (4,6) must be visible on
        //           the player board; no preview, no cursor on the AI board
        // -------------------------------------------------------------------
        clear_boards;
        set_scene(`S_IDLE, `WIN_NONE, 4'd4, 4'd6, `ORIENT_H, 3'd0, 1'b1);
        wait_frames(2);

        chk_px(5, 5,     C_BANNER,   "S0 status bar (idle)");
        chk_px(132, 268, C_CURSOR,   "S0 cursor frame on player (4,6)");
        chk_px(146, 282, C_OCEAN,    "S0 cursor cell interior (4,6)");
        chk_px(118, 198, C_OCEAN,    "S0 no preview in idle (3,3)");
        chk_px(452, 268, C_GRID,     "S0 no cursor on AI board (4,6)");

        // Shared board content: player ship on row 0 (x=0..4), AI ship at (5,5)
        // -------------------------------------------------------------------
        // Scene 1 : S_PLACE_PLAYER, carrier (len 5) horizontal at (2,3), legal
        //           -> Case 4 (AI hull hidden), Case 5 (green preview), cursor, grid
        // -------------------------------------------------------------------
        clear_boards;
        for (ii = 0; ii < 5; ii = ii + 1) put(0, ii, 0, `CELL_SHIP);
        put(1, 5, 5, `CELL_SHIP);
        set_scene(`S_PLACE_PLAYER, `WIN_NONE, 4'd2, 4'd3, `ORIENT_H, 3'd0, 1'b1);
        wait_frames(2);

        chk_px(5, 5,     C_BANNER,   "S1 status bar (in progress)");
        chk_px(34, 114,  C_SHIP,     "S1 player (0,0) hull");
        chk_px(34, 142,  C_OCEAN,    "S1 player (0,1) water");
        chk_px(118, 198, C_PREV_OK,  "S1 preview (3,3) legal");
        chk_px(202, 198, C_PREV_OK,  "S1 preview (6,3) legal");
        chk_px(230, 198, C_OCEAN,    "S1 beyond preview (7,3)");
        chk_px(76, 184,  C_CURSOR,   "S1 cursor frame (2,3)");
        chk_px(132, 198, C_GRID,     "S1 grid line (4,3)");
        chk_px(310, 150, C_BG,       "S1 gutter between boards");
        chk_px(494, 254, C_OCEAN,    "S1 AI ship hidden (5,5)");
        chk_px(410, 198, C_OCEAN,    "S1 AI board no preview (2,3)");

        // Outer frame: last pixel column / row of each board is grid colour,
        // and the gutter just outside the player board stays background.
        chk_px(299, 150, C_GRID,     "S1 player board right edge (x=299)");
        chk_px(150, 379, C_GRID,     "S1 player board bottom edge (y=379)");
        chk_px(619, 150, C_GRID,     "S1 AI board right edge (x=619)");
        chk_px(450, 379, C_GRID,     "S1 AI board bottom edge (y=379)");
        chk_px(300, 150, C_BG,       "S1 gutter just outside player right edge");

        // -------------------------------------------------------------------
        // Scene 2 : S_PLACE_PLAYER, submarine (len 3) vertical at (8,8), illegal
        //           -> Case 5 (magenta preview, clipped at the board edge)
        // -------------------------------------------------------------------
        set_scene(`S_PLACE_PLAYER, `WIN_NONE, 4'd8, 4'd8, `ORIENT_V, 3'd2, 1'b0);
        wait_frames(2);

        chk_px(258, 338, C_PREV_BAD, "S2 preview (8,8) illegal");
        chk_px(258, 366, C_PREV_BAD, "S2 preview (8,9) illegal");
        chk_px(258, 310, C_OCEAN,    "S2 not preview (8,7)");
        chk_px(230, 338, C_OCEAN,    "S2 not preview (7,8)");
        chk_px(244, 324, C_CURSOR,   "S2 cursor frame (8,8)");

        // -------------------------------------------------------------------
        // Scene 3 : S_PLAYER_TURN, cursor (7,1) on AI board
        //           AI: ship (5,5) hidden, HIT (1,1), MISS (2,2)
        //           -> Case 4 (masking in battle), cursor on AI board, HIT/MISS
        // -------------------------------------------------------------------
        clear_boards;
        for (ii = 0; ii < 5; ii = ii + 1) put(0, ii, 0, `CELL_SHIP);
        put(1, 5, 5, `CELL_SHIP);
        put(1, 1, 1, `CELL_HIT);
        put(1, 2, 2, `CELL_MISS);
        set_scene(`S_PLAYER_TURN, `WIN_NONE, 4'd7, 4'd1, `ORIENT_H, 3'd0, 1'b1);
        wait_frames(2);

        chk_px(5, 5,     C_BANNER,   "S3 status bar (in progress)");
        chk_px(34, 114,  C_SHIP,     "S3 player (0,0) hull");
        chk_px(76, 184,  C_GRID,     "S3 no cursor on player board");
        chk_px(118, 198, C_OCEAN,    "S3 no preview during firing");
        chk_px(494, 254, C_OCEAN,    "S3 AI ship hidden (5,5)");
        chk_hit(382, 142,            "S3 AI HIT (1,1) blinks");
        chk_px(410, 170, C_MISS_MK,  "S3 AI MISS marker (2,2)");
        chk_px(398, 158, C_OCEAN,    "S3 AI MISS water (2,2) corner");
        chk_px(536, 128, C_CURSOR,   "S3 cursor frame on AI (7,1)");
        chk_px(550, 142, C_OCEAN,    "S3 cursor cell interior (7,1)");

        // Blink: over 16 frames the HIT cell must show both red phases and
        // nothing else (the period is 16 frames: 8 bright, 8 dark)
        begin : blink_check
            integer s, n_hi, n_dim, n_other;
            n_hi = 0; n_dim = 0; n_other = 0;
            for (s = 0; s < 16; s = s + 1) begin
                wait_frames(1);
                if (fb[142][382] == C_HIT)          n_hi    = n_hi + 1;
                else if (fb[142][382] == C_HIT_DIM) n_dim   = n_dim + 1;
                else                                n_other = n_other + 1;
            end
            if (n_hi == 0 || n_dim == 0 || n_other != 0) begin
                err_cnt = err_cnt + 1;
                $display("[ERROR] HIT blink: bright=%0d dim=%0d other=%0d over 16 frames",
                         n_hi, n_dim, n_other);
            end
        end

        // -------------------------------------------------------------------
        // Scene 4 : S_GAME_OVER, winner = player -> AI hull revealed, green bar
        // -------------------------------------------------------------------
        set_scene(`S_GAME_OVER, `WIN_PLAYER, 4'd7, 4'd1, `ORIENT_H, 3'd0, 1'b1);
        wait_frames(2);

        chk_px(5, 5,     C_WIN_P,    "S4 status bar (player won)");
        chk_px(494, 254, C_SHIP,     "S4 AI ship revealed (5,5)");
        chk_hit(382, 142,            "S4 AI HIT (1,1) still shown");
        chk_px(536, 128, C_GRID,     "S4 no cursor at game over");

        // -------------------------------------------------------------------
        // Scene 5 : S_GAME_OVER, winner = AI -> red status bar
        // -------------------------------------------------------------------
        set_scene(`S_GAME_OVER, `WIN_AI, 4'd7, 4'd1, `ORIENT_H, 3'd0, 1'b1);
        wait_frames(2);

        chk_px(5, 5,     C_WIN_A,    "S5 status bar (AI won)");
        chk_px(494, 254, C_SHIP,     "S5 AI ship revealed (5,5)");

        // -------------------------------------------------------------------
        // Scene 6 : S_PLAYER_TURN, cross strike (skill 01) from corner cursor (9,0).
        //           Enemy ship at (9,1) lies inside the cross: it must blend as
        //           water (never grey). Cross arms past the board are clipped.
        //           Grid lines stay visible under the overlay.
        // -------------------------------------------------------------------
        clear_boards;
        put(1, 9, 1, `CELL_SHIP);
        set_scene(`S_PLAYER_TURN, `WIN_NONE, 4'd9, 4'd0, `ORIENT_H, 3'd0, 1'b1);
        i_skill_type = 2'b01;
        wait_frames(2);

        chk_px(5, 5,     C_BANNER,   "S6 status bar (in progress)");
        chk_px(592, 114, C_CURSOR,   "S6 cursor frame (9,0) corner");
        chk_px(606, 114, C_SKILL_W,  "S6 cursor cell interior (9,0)");
        chk_px(578, 114, C_SKILL_W,  "S6 cross left arm (8,0)");
        chk_px(606, 142, C_SKILL_W,  "S6 cross down arm (9,1), hidden ship");
        chk_px(578, 142, C_OCEAN,    "S6 outside cross (8,1)");
        chk_px(606, 170, C_OCEAN,    "S6 outside cross (9,2)");
        chk_px(619, 150, C_GRID,     "S6 grid kept under overlay (9,1)");
        chk_px(625, 114, C_BG,       "S6 gutter right of AI board");

        // -------------------------------------------------------------------
        // Scene 7 : S_PLAYER_TURN, radar scan (skill 10) from corner cursor (0,9).
        //           3x3 area is clipped to cells x 0..1, y 8..9. Hidden ship at (1,8).
        // -------------------------------------------------------------------
        clear_boards;
        put(1, 1, 8, `CELL_SHIP);
        set_scene(`S_PLAYER_TURN, `WIN_NONE, 4'd0, 4'd9, `ORIENT_H, 3'd0, 1'b1);
        i_skill_type = 2'b10;
        wait_frames(2);

        chk_px(340, 360, C_CURSOR,   "S7 cursor frame (0,9) left edge");
        chk_px(354, 366, C_SKILL_W,  "S7 radar corner cell (0,9)");
        chk_px(382, 338, C_SKILL_W,  "S7 radar cell (1,8), hidden ship");
        chk_px(382, 366, C_SKILL_W,  "S7 radar cell (1,9)");
        chk_px(410, 338, C_OCEAN,    "S7 outside radar (2,8)");
        chk_px(382, 310, C_OCEAN,    "S7 outside radar (1,7)");

        // ------------------------------------------------------------------
        repeat (5) @(posedge i_clk);
        if (err_cnt == 0)
            $display("[PASS] tb_vga_renderer completed with 0 errors.");
        else
            $display("[FAIL] tb_vga_renderer failed with %0d errors.", err_cnt);
        $finish;
    end

endmodule