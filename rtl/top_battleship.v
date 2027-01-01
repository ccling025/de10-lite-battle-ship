`include "battleship_defs.vh"

module top_battleship #(
    parameter DEBOUNCE_CYCLES = `DEF_DEBOUNCE_CYCLES,
    parameter AI_DELAY_CYCLES = `DEF_AI_DELAY_CYCLES
)(
    input  wire       MAX10_CLK1_50,
    input  wire [9:0] SW,
    input  wire [1:0] KEY,
    input  wire [4:1] GPIO,
    output wire [1:0] KEYPAD_COM,

    output wire [9:0] LEDR,
    output wire [6:0] HEX0,
    output wire [6:0] HEX1,
    output wire [6:0] HEX2,
    output wire [6:0] HEX3,
    output wire [6:0] HEX4,
    output wire [6:0] HEX5,

    output wire       VGA_HS,
    output wire       VGA_VS,
    output wire [3:0] VGA_R,
    output wire [3:0] VGA_G,
    output wire [3:0] VGA_B
);

    // ------------------------------------------------------------------------
    // 1. Global Clock, Synchronized Reset, and 25 MHz Pixel Tick
    // ------------------------------------------------------------------------
    wire w_clk = MAX10_CLK1_50;
    assign KEYPAD_COM = 2'b00;
    wire w_rst_n;
    reg  r_pixel_tick;

    always @(posedge w_clk) begin
        if (!w_rst_n)
            r_pixel_tick <= 1'b0;
        else
            r_pixel_tick <= ~r_pixel_tick;
    end

    // ------------------------------------------------------------------------
    // 2. Internal Interconnect Wires
    // ------------------------------------------------------------------------
    // Group A: From input_ctrl
    wire [3:0] w_cursor_x;
    wire [3:0] w_cursor_y;
    wire       w_orient;
    wire       w_confirm_pulse;
    wire       w_func_pulse;

    // Group B: Between main_fsm and board_mem (Write + Read Port 1)
    wire       w_clear_all;
    wire       w_wr_en;
    wire       w_wr_board_sel;
    wire [3:0] w_wr_x;
    wire [3:0] w_wr_y;
    wire [1:0] w_wr_data;
    wire       w_rd_fsm_board_sel;
    wire [3:0] w_rd_fsm_x;
    wire [3:0] w_rd_fsm_y;
    wire [1:0] w_rd_fsm_data;

    // Group C: Between main_fsm, ship_checker, and board_mem (Read Port 2)
    wire       w_chk_start;
    wire       w_chk_board_sel;
    wire [3:0] w_chk_x;
    wire [3:0] w_chk_y;
    wire       w_chk_orient;
    wire [2:0] w_chk_ship_idx;
    wire       w_chk_done;
    wire       w_chk_valid;
    wire       w_rd_chk_board_sel;
    wire [3:0] w_rd_chk_x;
    wire [3:0] w_rd_chk_y;
    wire [1:0] w_rd_chk_data;

    // Group D: Between main_fsm, ai_engine, and board_mem (Read Port 3)
    wire       w_ai_req;
    wire       w_ai_valid;
    wire [3:0] w_ai_target_x;
    wire [3:0] w_ai_target_y;
    wire [7:0] w_rand_val;
    wire [3:0] w_rd_ai_x;
    wire [3:0] w_rd_ai_y;
    wire [1:0] w_rd_ai_data;

    // Group E: Between main_fsm, vga_renderer, hud_ctrl, and board_mem (Read Port 4)
    wire [3:0] w_game_state;
    wire [1:0] w_winner;
    wire [2:0] w_cur_ship_idx;
    wire       w_place_valid;
    wire [4:0] w_player_hp;
    wire [4:0] w_ai_hp;
    wire       w_rd_vga_board_sel;
    wire [3:0] w_rd_vga_x;
    wire [3:0] w_rd_vga_y;
    wire [1:0] w_rd_vga_data;

    // [P1 新增] 技能與 AI 模式
    wire        w_ai_mode;       // 0: 隨機, 1: 追蹤（離開 S_IDLE 時鎖存）
    wire  [1:0] w_skill_type;    // SKILL_NONE / SKILL_CROSS / SKILL_RADAR
    wire  [1:0] w_skill_stock;   // 可用技能次數 0~2
    wire  [1:0] w_skill_charge;  // 充能進度 0~3
    wire        w_radar_valid;
    wire  [3:0] w_radar_count;   // 0~9

    // ------------------------------------------------------------------------
    // 3. Submodule Instantiations
    // ------------------------------------------------------------------------
    input_ctrl #(
        .DEBOUNCE_CYCLES (DEBOUNCE_CYCLES)
    ) u_input_ctrl (
        .i_clk           (w_clk),
        .i_sw            (SW),
        .i_key_n         (KEY),
        .i_dpad_n        (GPIO),
        .o_rst_n         (w_rst_n),
        .o_cursor_x      (w_cursor_x),
        .o_cursor_y      (w_cursor_y),
        .o_orient        (w_orient),
        .o_confirm_pulse (w_confirm_pulse),
        .o_func_pulse    (w_func_pulse)
    );

    board_mem u_board_mem (
        .i_clk              (w_clk),
        .i_rst_n            (w_rst_n),
        .i_clear_all        (w_clear_all),
        .i_wr_en            (w_wr_en),
        .i_wr_board_sel     (w_wr_board_sel),
        .i_wr_x             (w_wr_x),
        .i_wr_y             (w_wr_y),
        .i_wr_data          (w_wr_data),
        .i_rd_fsm_board_sel (w_rd_fsm_board_sel),
        .i_rd_fsm_x         (w_rd_fsm_x),
        .i_rd_fsm_y         (w_rd_fsm_y),
        .o_rd_fsm_data      (w_rd_fsm_data),
        .i_rd_chk_board_sel (w_rd_chk_board_sel),
        .i_rd_chk_x         (w_rd_chk_x),
        .i_rd_chk_y         (w_rd_chk_y),
        .o_rd_chk_data      (w_rd_chk_data),
        .i_rd_ai_x          (w_rd_ai_x),
        .i_rd_ai_y          (w_rd_ai_y),
        .o_rd_ai_data       (w_rd_ai_data),
        .i_rd_vga_board_sel (w_rd_vga_board_sel),
        .i_rd_vga_x         (w_rd_vga_x),
        .i_rd_vga_y         (w_rd_vga_y),
        .o_rd_vga_data      (w_rd_vga_data)
    );

    ship_checker u_ship_checker (
        .i_clk              (w_clk),
        .i_rst_n            (w_rst_n),
        .i_chk_start        (w_chk_start),
        .i_chk_board_sel    (w_chk_board_sel),
        .i_chk_x            (w_chk_x),
        .i_chk_y            (w_chk_y),
        .i_chk_orient       (w_chk_orient),
        .i_chk_ship_idx     (w_chk_ship_idx),
        .i_rd_chk_data      (w_rd_chk_data),
        .o_rd_chk_board_sel (w_rd_chk_board_sel),
        .o_rd_chk_x         (w_rd_chk_x),
        .o_rd_chk_y         (w_rd_chk_y),
        .o_chk_done         (w_chk_done),
        .o_chk_valid        (w_chk_valid)
    );

    main_fsm #(
        .AI_DELAY_CYCLES (AI_DELAY_CYCLES)
    ) u_main_fsm (
        .i_clk              (w_clk),
        .i_rst_n            (w_rst_n),
        .i_cursor_x         (w_cursor_x),
        .i_cursor_y         (w_cursor_y),
        .i_orient           (w_orient),
        .i_confirm_pulse    (w_confirm_pulse),
        .i_func_pulse       (w_func_pulse),
        .i_rd_fsm_data      (w_rd_fsm_data),
        .i_chk_done         (w_chk_done),
        .i_chk_valid        (w_chk_valid),
        .i_ai_valid         (w_ai_valid),
        .i_ai_target_x      (w_ai_target_x),
        .i_ai_target_y      (w_ai_target_y),
        .i_rand_val         (w_rand_val),
        .o_game_state       (w_game_state),
        .o_winner           (w_winner),
        .o_cur_ship_idx     (w_cur_ship_idx),
        .o_place_valid      (w_place_valid),
        .o_player_hp        (w_player_hp),
        .o_ai_hp            (w_ai_hp),
        .o_ai_mode          (w_ai_mode),
        .o_skill_type       (w_skill_type),
        .o_skill_stock      (w_skill_stock),
        .o_skill_charge     (w_skill_charge),
        .o_radar_valid      (w_radar_valid),
        .o_radar_count      (w_radar_count),
        .o_clear_all        (w_clear_all),
        .o_wr_en            (w_wr_en),
        .o_wr_board_sel     (w_wr_board_sel),
        .o_wr_x             (w_wr_x),
        .o_wr_y             (w_wr_y),
        .o_wr_data          (w_wr_data),
        .o_rd_fsm_board_sel (w_rd_fsm_board_sel),
        .o_rd_fsm_x         (w_rd_fsm_x),
        .o_rd_fsm_y         (w_rd_fsm_y),
        .o_chk_start        (w_chk_start),
        .o_chk_board_sel    (w_chk_board_sel),
        .o_chk_x            (w_chk_x),
        .o_chk_y            (w_chk_y),
        .o_chk_orient       (w_chk_orient),
        .o_chk_ship_idx     (w_chk_ship_idx),
        .o_ai_req           (w_ai_req)
    );

    ai_engine u_ai_engine (
        .i_clk         (w_clk),
        .i_rst_n       (w_rst_n),
        .i_clear_all   (w_clear_all),
        .i_ai_mode     (w_ai_mode),
        .i_ai_req      (w_ai_req),
        .i_rd_ai_data  (w_rd_ai_data),
        .o_rd_ai_x     (w_rd_ai_x),
        .o_rd_ai_y     (w_rd_ai_y),
        .o_ai_target_x (w_ai_target_x),
        .o_ai_target_y (w_ai_target_y),
        .o_ai_valid    (w_ai_valid),
        .o_rand_val    (w_rand_val)
    );

    vga_renderer u_vga_renderer (
        .i_clk              (w_clk),
        .i_rst_n            (w_rst_n),
        .i_pixel_tick       (r_pixel_tick),
        .i_game_state       (w_game_state),
        .i_winner           (w_winner),
        .i_cursor_x         (w_cursor_x),
        .i_cursor_y         (w_cursor_y),
        .i_orient           (w_orient),
        .i_cur_ship_idx     (w_cur_ship_idx),
        .i_place_valid      (w_place_valid),
        .i_skill_type       (w_skill_type),
        .i_rd_vga_data      (w_rd_vga_data),
        .o_rd_vga_board_sel (w_rd_vga_board_sel),
        .o_rd_vga_x         (w_rd_vga_x),
        .o_rd_vga_y         (w_rd_vga_y),
        .o_vga_hsync        (VGA_HS),
        .o_vga_vsync        (VGA_VS),
        .o_vga_r            (VGA_R),
        .o_vga_g            (VGA_G),
        .o_vga_b            (VGA_B)
    );

    hud_ctrl u_hud_ctrl (
        .i_clk          (w_clk),
        .i_rst_n        (w_rst_n),
        .i_game_state   (w_game_state),
        .i_winner       (w_winner),
        .i_cursor_x     (w_cursor_x),
        .i_cursor_y     (w_cursor_y),
        .i_player_hp    (w_player_hp),
        .i_ai_hp        (w_ai_hp),
        .i_skill_stock  (w_skill_stock),
        .i_skill_charge (w_skill_charge),
        .i_radar_valid  (w_radar_valid),
        .i_radar_count  (w_radar_count),
        .o_hex5         (HEX5),
        .o_hex4         (HEX4),
        .o_hex3         (HEX3),
        .o_hex2         (HEX2),
        .o_hex1         (HEX1),
        .o_hex0         (HEX0),
        .o_ledr         (LEDR)
    );

endmodule