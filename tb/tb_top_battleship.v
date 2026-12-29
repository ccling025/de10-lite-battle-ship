`timescale 1ns / 1ps
`include "../rtl/battleship_defs.vh"
// ============================================================================
// Testbench   : tb_top_battleship  (P1 頂層整合測試)
// Owner       : Member 8
//
// 三個部分互相獨立：
//   A. 裁判 (monitor)  ：每個時脈都在檢查，與劇本無關
//   B. 操作 (task)     ：模擬玩家撥 SW、按 KEY、按方向鍵
//   C. 劇本 (initial)  ：依序玩三局，並檢查每一步的結果
//
// 棋盤的正確答案存在 TB 自己的 m_board，不直接相信 DUT 的內部狀態。
// 只讀取 top_battleship 內的 w_* 接線與子模組接腳，不讀取子模組內部的 r_* 訊號。
// ============================================================================
module tb_top_battleship;

    localparam integer SIM_DEBOUNCE = 5;
    localparam integer SIM_AI_DELAY = 10;    // 規格 2.1：不得小於 8
    localparam integer CLK_PERIOD   = 20;    // 50 MHz
    localparam integer MAX_WAIT     = 20000; // 等待狀態的上限（時脈數）

    // 方向鍵在 GPIO[4:1] 中的位置（規格 2.3）
    localparam integer DIR_UP = 1, DIR_DOWN = 2, DIR_LEFT = 3, DIR_RIGHT = 4;

    localparam [6:0] SEG_R = 7'b0101111;     // 七段顯示器的 'r'

    // ------------------------------------------------------------------------
    // DUT
    // ------------------------------------------------------------------------
    reg        clk;
    reg  [9:0] SW;
    reg  [1:0] KEY;
    reg  [4:1] GPIO;

    wire [9:0] LEDR;
    wire [6:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;
    wire       VGA_HS, VGA_VS;
    wire [3:0] VGA_R, VGA_G, VGA_B;

    top_battleship #(
        .DEBOUNCE_CYCLES (SIM_DEBOUNCE),
        .AI_DELAY_CYCLES (SIM_AI_DELAY)
    ) u_dut (
        .MAX10_CLK1_50 (clk),
        .SW     (SW),     .KEY    (KEY),    .GPIO  (GPIO),
        .LEDR   (LEDR),
        .HEX0   (HEX0),   .HEX1   (HEX1),   .HEX2  (HEX2),
        .HEX3   (HEX3),   .HEX4   (HEX4),   .HEX5  (HEX5),
        .VGA_HS (VGA_HS), .VGA_VS (VGA_VS),
        .VGA_R  (VGA_R),  .VGA_G  (VGA_G),  .VGA_B (VGA_B)
    );

    initial clk = 1'b0;
    always #(CLK_PERIOD / 2) clk = ~clk;

    initial begin
        $dumpfile("tb_top_battleship.vcd");
        $dumpvars(0, tb_top_battleship);
    end

    // ------------------------------------------------------------------------
    // 檢查工具：所有檢查都經過 check，最後統計「檢查幾次、錯幾次」
    // ------------------------------------------------------------------------
    integer check_cnt, err_cnt;

    task check;
        input         ok;
        input [511:0] msg;
        begin
            check_cnt = check_cnt + 1;
            if (ok !== 1'b1) begin           // X 也算錯
                err_cnt = err_cnt + 1;
                if (err_cnt <= 20)
                    $display("[ERROR] t=%0t state=%0d | %0s", $time, u_dut.w_game_state, msg);
            end
        end
    endtask

    function [6:0] seg;                      // Active-Low 七段編碼
        input [3:0] d;
        case (d)
            4'd0: seg = 7'b1000000;  4'd1: seg = 7'b1111001;
            4'd2: seg = 7'b0100100;  4'd3: seg = 7'b0110000;
            4'd4: seg = 7'b0011001;  4'd5: seg = 7'b0010010;
            4'd6: seg = 7'b0000010;  4'd7: seg = 7'b1111000;
            4'd8: seg = 7'b0000000;  4'd9: seg = 7'b0010000;
            default: seg = 7'b1111111;
        endcase
    endfunction

    // ========================================================================
    // A. 裁判：在負緣取樣，此時所有訊號都已穩定，沒有 race condition
    // ========================================================================
    reg  [1:0] m_board [0:199];              // 0~99 玩家盤、100~199 AI 盤
    reg  [4:0] m_hp_pl, m_hp_ai;             // 由寫入動作推算的血量
    integer    wr_pl_cnt, wr_ai_cnt;         // 兩個盤被寫入的累計次數
    integer    adj_cnt;                      // 追擊規則實際檢查到的次數
    reg  [9:0] seen;                         // 曾經到過的狀態
    reg  [3:0] prev_state;
    reg        prev_ok;
    integer    i, wa;

    function [1:0] cell_at;                  // 查 TB 自己的棋盤
        input       b;
        input [3:0] x, y;
        cell_at = m_board[b * 100 + y * 10 + x];
    endfunction

    function is_untried;
        input [1:0] c;
        is_untried = (c == `CELL_EMPTY) || (c == `CELL_SHIP);
    endfunction

    function next_to_hit;                    // 玩家盤 (x,y) 旁邊是否有命中格
        input integer x, y;
        begin
            next_to_hit = 1'b0;
            if (y > 0 && m_board[(y-1)*10 + x] == `CELL_HIT) next_to_hit = 1'b1;
            if (y < 9 && m_board[(y+1)*10 + x] == `CELL_HIT) next_to_hit = 1'b1;
            if (x > 0 && m_board[y*10 + x - 1] == `CELL_HIT) next_to_hit = 1'b1;
            if (x < 9 && m_board[y*10 + x + 1] == `CELL_HIT) next_to_hit = 1'b1;
        end
    endfunction

    function has_target;                     // 是否還有「命中格旁的未開火格」
        input dummy;
        integer hx, hy;
        begin
            has_target = 1'b0;
            for (hy = 0; hy < 10; hy = hy + 1)
                for (hx = 0; hx < 10; hx = hx + 1)
                    if (is_untried(m_board[hy*10 + hx]) && next_to_hit(hx, hy))
                        has_target = 1'b1;
        end
    endfunction

    function legal_move;                     // 規格第 3 節的狀態轉移表
        input [3:0] from, to;
        case (from)
            `S_IDLE:         legal_move = (to == `S_PLACE_PLAYER);
            `S_PLACE_PLAYER: legal_move = (to == `S_PLACE_AI);
            `S_PLACE_AI:     legal_move = (to == `S_PLAYER_TURN);
            `S_PLAYER_TURN:  legal_move = (to == `S_CHECK_WIN_P) || (to == `S_SKILL_EXEC);
            `S_CHECK_WIN_P:  legal_move = (to == `S_GAME_OVER)   || (to == `S_AI_DELAY);
            `S_AI_DELAY:     legal_move = (to == `S_AI_TURN);
            `S_AI_TURN:      legal_move = (to == `S_CHECK_WIN_A);
            `S_GAME_OVER:    legal_move = (to == `S_IDLE);
            `S_SKILL_EXEC:   legal_move = (to == `S_CHECK_WIN_P) || (to == `S_PLAYER_TURN);
            `S_CHECK_WIN_A:  legal_move = (to == `S_GAME_OVER)   || (to == `S_PLAYER_TURN);
            default:         legal_move = 1'b0;
        endcase
    endfunction

    always @(negedge clk) begin
        if (u_dut.w_rst_n !== 1'b1) begin
            for (i = 0; i < 200; i = i + 1) m_board[i] = `CELL_EMPTY;
            m_hp_pl = `TOTAL_HP;
            m_hp_ai = `TOTAL_HP;
            prev_ok = 1'b0;
        end else begin
            // A1. 狀態轉移必須在規格的表格內
            if (prev_ok && u_dut.w_game_state !== prev_state)
                check(legal_move(prev_state, u_dut.w_game_state), "A1 illegal state transition");
            if (u_dut.w_game_state <= 4'd9) seen[u_dut.w_game_state] = 1'b1;
            prev_state = u_dut.w_game_state;
            prev_ok    = 1'b1;

            // A2. board_mem 四個讀取埠的資料，必須等於 TB 棋盤同一格的內容
            if (u_dut.w_rd_fsm_x <= 9 && u_dut.w_rd_fsm_y <= 9)
                check(u_dut.w_rd_fsm_data === cell_at(u_dut.w_rd_fsm_board_sel, u_dut.w_rd_fsm_x, u_dut.w_rd_fsm_y),
                      "A2 read port 1 (main_fsm) mismatch");
            if (u_dut.w_rd_chk_x <= 9 && u_dut.w_rd_chk_y <= 9)
                check(u_dut.w_rd_chk_data === cell_at(u_dut.w_rd_chk_board_sel, u_dut.w_rd_chk_x, u_dut.w_rd_chk_y),
                      "A2 read port 2 (ship_checker) mismatch");
            if (u_dut.w_rd_ai_x <= 9 && u_dut.w_rd_ai_y <= 9)
                check(u_dut.w_rd_ai_data === cell_at(`BOARD_PLAYER, u_dut.w_rd_ai_x, u_dut.w_rd_ai_y),
                      "A2 read port 3 (ai_engine) mismatch");
            if (u_dut.w_rd_vga_x <= 9 && u_dut.w_rd_vga_y <= 9)
                check(u_dut.w_rd_vga_data === cell_at(u_dut.w_rd_vga_board_sel, u_dut.w_rd_vga_x, u_dut.w_rd_vga_y),
                      "A2 read port 4 (vga_renderer) mismatch");

            // A3. 每次寫入都要合乎遊戲規則，並同步更新 TB 棋盤與血量
            if (u_dut.w_clear_all === 1'b1) begin
                for (i = 0; i < 200; i = i + 1) m_board[i] = `CELL_EMPTY;
                m_hp_pl = `TOTAL_HP;
                m_hp_ai = `TOTAL_HP;
            end else if (u_dut.w_wr_en !== 1'b0) begin
                check(u_dut.w_wr_en === 1'b1 && u_dut.w_wr_x <= 9 && u_dut.w_wr_y <= 9,
                      "A3 write outside the board");
                wa = u_dut.w_wr_board_sel * 100 + u_dut.w_wr_y * 10 + u_dut.w_wr_x;
                case (u_dut.w_wr_data)
                    `CELL_SHIP: check(m_board[wa] == `CELL_EMPTY, "A3 ship placed on a used cell");
                    `CELL_MISS: check(m_board[wa] == `CELL_EMPTY, "A3 MISS written on a non-empty cell");
                    `CELL_HIT:  check(m_board[wa] == `CELL_SHIP,  "A3 HIT written on a non-ship cell");
                    default:    check(1'b0,                       "A3 EMPTY or X written");
                endcase

                // A4. 追蹤模式：只要命中格旁還有未開火格，AI 就必須打那裡
                if (u_dut.w_ai_mode === 1'b1 && u_dut.w_wr_board_sel === `BOARD_PLAYER &&
                    u_dut.w_wr_data != `CELL_SHIP && has_target(1'b0)) begin
                    adj_cnt = adj_cnt + 1;
                    check(next_to_hit(u_dut.w_wr_x, u_dut.w_wr_y), "A4 AI did not chase a hit neighbour");
                end

                if (u_dut.w_wr_data == `CELL_HIT) begin
                    if (u_dut.w_wr_board_sel == `BOARD_AI) m_hp_ai = m_hp_ai - 5'd1;
                    else                                   m_hp_pl = m_hp_pl - 5'd1;
                end
                m_board[wa] = u_dut.w_wr_data;
                if (u_dut.w_wr_board_sel == `BOARD_AI) wr_ai_cnt = wr_ai_cnt + 1;
                else                                   wr_pl_cnt = wr_pl_cnt + 1;
            end

            // A5. DUT 血量必須等於由棋盤寫入推算的血量
            check(u_dut.w_player_hp === m_hp_pl, "A5 player HP mismatch");
            check(u_dut.w_ai_hp     === m_hp_ai, "A5 AI HP mismatch");

            // A6. 無法從外部行為看出的接線，直接比對兩端
            check(u_dut.u_ai_engine.i_clear_all     === u_dut.w_clear_all,    "A6 ai_engine.i_clear_all wiring");
            check(u_dut.u_ai_engine.i_ai_mode       === u_dut.w_ai_mode,      "A6 ai_engine.i_ai_mode wiring");
            check(u_dut.u_vga_renderer.i_game_state === u_dut.w_game_state,   "A6 vga_renderer.i_game_state wiring");
            check(u_dut.u_vga_renderer.i_skill_type === u_dut.w_skill_type,   "A6 vga_renderer.i_skill_type wiring");
            check(u_dut.u_vga_renderer.i_winner     === u_dut.w_winner,       "A6 vga_renderer.i_winner wiring");
            check(u_dut.u_vga_renderer.i_cursor_x   === u_dut.w_cursor_x &&
                  u_dut.u_vga_renderer.i_cursor_y   === u_dut.w_cursor_y,     "A6 vga_renderer cursor wiring");
            check(u_dut.u_vga_renderer.i_orient       === u_dut.w_orient &&
                  u_dut.u_vga_renderer.i_cur_ship_idx === u_dut.w_cur_ship_idx &&
                  u_dut.u_vga_renderer.i_place_valid  === u_dut.w_place_valid, "A6 vga_renderer preview wiring");
            check({VGA_VS, VGA_R, VGA_G, VGA_B} ===
                  {u_dut.u_vga_renderer.o_vga_vsync, u_dut.u_vga_renderer.o_vga_r,
                   u_dut.u_vga_renderer.o_vga_g,     u_dut.u_vga_renderer.o_vga_b}, "A6 VGA output wiring");
        end
    end

    // A7. 水平同步：週期 800 pixels、低電位 96 pixels（1 pixel = 2 個時脈）
    integer hs_cyc, hs_fall, hs_cnt;
    reg     hs_d;
    always @(negedge clk) begin
        if (u_dut.w_rst_n !== 1'b1) begin
            hs_cyc = 0; hs_fall = -1; hs_d = 1'b1;
        end else begin
            hs_cyc = hs_cyc + 1;
            if (hs_d === 1'b1 && VGA_HS === 1'b0) begin
                if (hs_fall >= 0) begin
                    check(hs_cyc - hs_fall == 1600, "A7 HSYNC period is not 1600 clocks");
                    hs_cnt = hs_cnt + 1;
                end
                hs_fall = hs_cyc;
            end
            if (hs_d === 1'b0 && VGA_HS === 1'b1 && hs_fall >= 0)
                check(hs_cyc - hs_fall == 192, "A7 HSYNC low width is not 192 clocks");
            hs_d = VGA_HS;
        end
    end

    // ========================================================================
    // B. 操作
    // ========================================================================
    integer m_stock, m_charge;               // TB 自己推算的技能次數與充能

    task tick;
        input integer n;
        begin
            repeat (n) @(posedge clk);
            @(negedge clk);                  // 一律在負緣改變輸入
        end
    endtask

    task press_key;                          // k = 0 或 1
        input integer k;
        begin
            KEY[k] = 1'b0;  tick(SIM_DEBOUNCE + 8);
            KEY[k] = 1'b1;  tick(SIM_DEBOUNCE + 8);
        end
    endtask

    task press_dir;
        input integer d;
        input integer hold;                  // 按住幾個時脈
        begin
            GPIO[d] = 1'b0;  tick(hold);
            GPIO[d] = 1'b1;  tick(SIM_DEBOUNCE + 8);
        end
    endtask

    task set_cursor;                         // 用 SW 指定座標
        input [3:0] x, y;
        begin
            SW[7:0] = ~{y, x};  tick(4);     // 先撥到別的值，確保產生變化
            SW[7:0] = {y, x};   tick(20);    // 等同步器與 ship_checker
        end
    endtask

    task wait_state;
        input [3:0] s;
        integer n;
        begin
            n = 0;
            while (u_dut.w_game_state !== s && n < MAX_WAIT) begin @(negedge clk); n = n + 1; end
            check(u_dut.w_game_state === s, "B  timeout waiting for a state");
        end
    endtask

    task wait_turn_end;                      // 等到又輪到玩家，或分出勝負
        integer n;
        begin
            n = 0;
            while (u_dut.w_game_state !== `S_PLAYER_TURN &&
                   u_dut.w_game_state !== `S_GAME_OVER && n < MAX_WAIT) begin
                @(negedge clk); n = n + 1;
            end
            check(n < MAX_WAIT, "B  timeout: turn never ended");
            tick(3);
        end
    endtask

    task check_cursor;
        input [3:0]   x, y;
        input [511:0] msg;
        // HUD 會把大於 9 的值顯示成 9，所以座標接線本身也要比對
        check(HEX5 === seg(x) && HEX4 === seg(y) &&
              u_dut.w_cursor_x === x && u_dut.w_cursor_y === y, msg);
    endtask

    task check_hud;                          // 血量、技能燈、勝負、狀態碼
        reg [4:0] skill;
        begin
            tick(3);
            check(HEX3 === seg(m_hp_pl / 10) && HEX2 === seg(m_hp_pl % 10), "HUD player HP on HEX3-2");
            check(HEX1 === seg(m_hp_ai / 10) && HEX0 === seg(m_hp_ai % 10), "HUD AI HP on HEX1-0");
            skill[1:0] = (m_stock  == 0) ? 2'b00  : (m_stock  == 1) ? 2'b01  : 2'b11;
            skill[4:2] = (m_charge == 0) ? 3'b000 : (m_charge == 1) ? 3'b001 :
                         (m_charge == 2) ? 3'b011 : 3'b111;
            check(LEDR[7:3] === skill,                   "HUD skill LEDs on LEDR[7:3]");
            check(LEDR[9:8] === u_dut.w_winner,          "HUD winner on LEDR[9:8]");
            check(LEDR[2:0] === u_dut.w_game_state[2:0], "HUD state on LEDR[2:0]");
        end
    endtask

    task check_new_game;                     // S_IDLE 的初始條件
        begin
            wait_state(`S_IDLE);
            tick(4);
            m_stock = 1; m_charge = 0;
            check(u_dut.w_winner === `WIN_NONE && u_dut.w_skill_type === `SKILL_NONE &&
                  u_dut.w_radar_valid === 1'b0, "IDLE winner/skill/radar not cleared");
            check(m_hp_pl == 17 && m_hp_ai == 17, "IDLE boards were not cleared");
            check_hud;
        end
    endtask

    task start_game;
        input mode;
        begin
            SW[8] = mode;  tick(6);
            press_key(0);
            check(u_dut.w_game_state === `S_PLACE_PLAYER, "KEY0 did not start the game");
            check(u_dut.w_ai_mode === mode, "AI mode was not latched from SW8");
        end
    endtask

    function integer count_cells;            // 某盤某種格子的數量
        input       b;
        input [1:0] kind;
        integer k;
        begin
            count_cells = 0;
            for (k = 0; k < 100; k = k + 1)
                if (m_board[b * 100 + k] == kind) count_cells = count_cells + 1;
        end
    endfunction

    task auto_place;                         // 一鍵佈船並等 AI 佈完
        begin
            press_key(1);
            wait_state(`S_PLAYER_TURN);
            tick(3);
            check(count_cells(`BOARD_PLAYER, `CELL_SHIP) == 17, "player fleet is not 17 cells");
            check(count_cells(`BOARD_AI,     `CELL_SHIP) == 17, "AI fleet is not 17 cells");
        end
    endtask

    // 在 AI 盤找指定種類的格子，結果放在 fx, fy；從 (9,9) 往回找，保留左上角給十字轟炸
    reg [3:0] fx, fy;
    reg       found;
    task find_ai_cell;
        input [1:0] kind;
        integer k;
        begin
            found = 1'b0;
            for (k = 99; k >= 0 && !found; k = k - 1)
                if (m_board[100 + k] == kind) begin
                    found = 1'b1;  fx = k % 10;  fy = k / 10;
                end
        end
    endtask

    // 普通開火一次，並檢查棋盤、充能與換回合
    task fire;
        input [3:0] x, y;
        reg [1:0] before;
        integer   ai0, pl0;
        begin
            set_cursor(x, y);
            before = cell_at(`BOARD_AI, x, y);
            ai0 = wr_ai_cnt;  pl0 = wr_pl_cnt;
            press_key(0);
            wait_turn_end;
            if (is_untried(before)) begin
                check(wr_ai_cnt == ai0 + 1, "FIRE must write exactly one AI cell");
                check(cell_at(`BOARD_AI, x, y) == ((before == `CELL_SHIP) ? `CELL_HIT : `CELL_MISS),
                      "FIRE wrong result at the target");
                if (m_hp_ai != 0)
                    check(wr_pl_cnt == pl0 + 1, "FIRE AI must answer with exactly one shot");
                if (m_stock == 2)       m_charge = 0;
                else if (m_charge == 3) begin m_charge = 0; m_stock = m_stock + 1; end
                else                    m_charge = m_charge + 1;
            end else
                check(wr_ai_cnt == ai0 && wr_pl_cnt == pl0, "FIRE repeated shot must do nothing");
            check_hud;
        end
    endtask

    task select_skill;                       // 按 KEY1 直到選到指定模式
        input [1:0] mode;
        integer n;
        begin
            n = 0;
            while (u_dut.w_skill_type !== mode && n < 3) begin press_key(1); n = n + 1; end
            check(u_dut.w_skill_type === mode, "KEY1 cannot select the skill");
        end
    endtask

    // 以 (x,y) 為中心施放技能；預期結果先由 TB 棋盤算出來
    task use_skill;
        input [1:0] mode;
        input [3:0] x, y;
        integer cx, cy, dx, dy, n_open, n_ship, ai0, pl0, hp0, left;
        begin
            cx = x;  cy = y;                 // 轉成有號整數，才能正確處理 -1
            select_skill(mode);
            set_cursor(x, y);
            n_open = 0;  n_ship = 0;
            for (dy = -1; dy <= 1; dy = dy + 1)
                for (dx = -1; dx <= 1; dx = dx + 1)
                    if (cx+dx >= 0 && cx+dx <= 9 && cy+dy >= 0 && cy+dy <= 9 &&
                        (mode == `SKILL_RADAR || dx == 0 || dy == 0)) begin
                        if (is_untried(m_board[100 + (cy+dy)*10 + cx+dx])) n_open = n_open + 1;
                        if (m_board[100 + (cy+dy)*10 + cx+dx] == `CELL_SHIP) n_ship = n_ship + 1;
                    end
            ai0 = wr_ai_cnt;  pl0 = wr_pl_cnt;  hp0 = m_hp_ai;
            press_key(0);
            wait_turn_end;

            if (mode == `SKILL_RADAR) begin
                check(wr_ai_cnt == ai0, "RADAR must not write the AI board");
                check(u_dut.w_radar_valid === 1'b1 && u_dut.w_radar_count === n_ship, "RADAR wrong count");
                check(HEX5 === SEG_R && HEX4 === seg(n_ship), "RADAR result not shown on HEX5-4");
                m_stock = m_stock - 1;
            end else begin
                left = 0;                    // 執行後範圍內還剩幾格沒打到
                for (dy = -1; dy <= 1; dy = dy + 1)
                    for (dx = -1; dx <= 1; dx = dx + 1)
                        if (cx+dx >= 0 && cx+dx <= 9 && cy+dy >= 0 && cy+dy <= 9 &&
                            (dx == 0 || dy == 0) && is_untried(m_board[100 + (cy+dy)*10 + cx+dx]))
                            left = left + 1;
                check(wr_ai_cnt == ai0 + n_open, "CROSS wrong number of cells written");
                check(left == 0,                 "CROSS left a cell unfired");
                check(m_hp_ai == hp0 - n_ship,   "CROSS wrong damage");
                if (n_open > 0) m_stock = m_stock - 1;
            end

            if (mode == `SKILL_CROSS && n_open == 0)
                check(wr_pl_cnt == pl0, "CROSS with no valid cell must keep the turn");
            else begin
                if (m_hp_ai != 0) check(wr_pl_cnt == pl0 + 1, "SKILL must pass the turn to AI");
                check(u_dut.w_skill_type === `SKILL_NONE, "SKILL must return to normal fire");
            end
            check_hud;
        end
    endtask

    // ========================================================================
    // C. 劇本
    // ========================================================================
    integer k;

    initial begin
        check_cnt = 0;  err_cnt = 0;  adj_cnt = 0;  hs_cnt = 0;  seen = 10'd0;
        wr_pl_cnt = 0;  wr_ai_cnt = 0;
        SW = 10'b10_0000_0000;  KEY = 2'b11;  GPIO = 4'b1111;

        // --- C1. 重置 -------------------------------------------------------
        tick(40);
        SW[9] = 1'b0;
        tick(10);
        check_new_game;

        // --- C2. 游標：SW 鉗制、方向鍵、並存規則 ----------------------------
        set_cursor(4'd15, 4'd12);          check_cursor(9, 9, "SW above 9 must clamp to 9");
        set_cursor(4'd5, 4'd5);            check_cursor(5, 5, "SW must set the cursor");
        press_dir(DIR_UP,    20);          check_cursor(5, 4, "D-pad UP");
        press_dir(DIR_RIGHT, 20);          check_cursor(6, 4, "D-pad RIGHT");
        press_dir(DIR_DOWN,  20);          check_cursor(6, 5, "D-pad DOWN");
        press_dir(DIR_LEFT,  20);          check_cursor(5, 5, "D-pad LEFT");
        press_dir(DIR_LEFT, 200);          check_cursor(4, 5, "D-pad long press must move once");
        press_dir(DIR_LEFT, SIM_DEBOUNCE - 3);
                                           check_cursor(4, 5, "D-pad short bounce must be ignored");
        SW[7:4] = 4'd2;  tick(8);          check_cursor(5, 2, "SW change must reload both X and Y");
        set_cursor(4'd0, 4'd0);
        press_dir(DIR_UP, 20);  press_dir(DIR_LEFT, 20);
                                           check_cursor(0, 0, "D-pad must stop at 0");
        set_cursor(4'd9, 4'd9);
        press_dir(DIR_DOWN, 20);  press_dir(DIR_RIGHT, 20);
                                           check_cursor(9, 9, "D-pad must stop at 9");

        // --- C3. 第一局：追蹤 AI、手動擺 2 艘後一鍵佈船 ---------------------
        $display("[INFO] Game 1: hunt AI, manual + auto placement, skills");
        start_game(1'b1);
        SW[8] = `ORIENT_H;
        set_cursor(4'd8, 4'd0);  press_key(0);
        check(count_cells(`BOARD_PLAYER, `CELL_SHIP) == 0, "PLACE out-of-board ship must be rejected");
        set_cursor(4'd0, 4'd0);  press_key(0);              // 5 格，水平 (0,0)~(4,0)
        check(count_cells(`BOARD_PLAYER, `CELL_SHIP) == 5, "PLACE ship 0 must be 5 cells");
        set_cursor(4'd1, 4'd0);  press_key(0);
        check(count_cells(`BOARD_PLAYER, `CELL_SHIP) == 5, "PLACE overlapping ship must be rejected");
        SW[8] = `ORIENT_V;
        set_cursor(4'd9, 4'd2);  press_key(0);              // 4 格，垂直 (9,2)~(9,5)
        check(count_cells(`BOARD_PLAYER, `CELL_SHIP) == 9, "PLACE ship 1 must be 4 cells");
        for (k = 0; k < 5; k = k + 1)
            check(cell_at(`BOARD_PLAYER, k, 0) == `CELL_SHIP, "PLACE horizontal ship cells");
        for (k = 2; k < 6; k = k + 1)
            check(cell_at(`BOARD_PLAYER, 9, k) == `CELL_SHIP, "PLACE vertical ship cells");
        SW[8] = 1'b0;                                       // 已開局，不可再影響 AI 模式
        tick(6);
        check(u_dut.w_ai_mode === 1'b1, "AI mode must stay latched");
        auto_place;
        check_hud;

        // 充能 1 → 2 → 3 → 次數 2；第 5 發確認上限
        find_ai_cell(`CELL_EMPTY);  fire(fx, fy);
        fire(fx, fy);                                       // 重複開火：什麼都不該發生
        find_ai_cell(`CELL_SHIP);   fire(fx, fy);
        find_ai_cell(`CELL_EMPTY);  fire(fx, fy);
        find_ai_cell(`CELL_EMPTY);  fire(fx, fy);
        check(m_stock == 2 && m_charge == 0, "TB  script expects two skills here");
        find_ai_cell(`CELL_EMPTY);  fire(fx, fy);

        // KEY1 循環：普通 → 十字 → 雷達 → 普通
        press_key(1);  check(u_dut.w_skill_type === `SKILL_CROSS, "KEY1 1st press must be CROSS");
        press_key(1);  check(u_dut.w_skill_type === `SKILL_RADAR, "KEY1 2nd press must be RADAR");
        press_key(1);  check(u_dut.w_skill_type === `SKILL_NONE,  "KEY1 3rd press must be NONE");

        use_skill(`SKILL_CROSS, 4'd0, 4'd0);                // 角落：越界的 2 格要跳過
        use_skill(`SKILL_CROSS, 4'd0, 4'd0);                // 同一處再放：全部無效，不扣次數
        find_ai_cell(`CELL_SHIP);
        use_skill(`SKILL_RADAR, fx, fy);                    // 船格為中心，數量至少 1
        press_key(1);
        check(u_dut.w_skill_type === `SKILL_NONE, "KEY1 with no stock must stay NONE");
        check(u_dut.w_radar_valid === 1'b0, "KEY1 must clear the radar result");
        check_cursor(fx, fy, "HEX5-4 must show the cursor again");

        // 逐格擊沉 AI 艦隊
        find_ai_cell(`CELL_SHIP);
        while (found && u_dut.w_game_state === `S_PLAYER_TURN && err_cnt < 20) begin
            fire(fx, fy);
            find_ai_cell(`CELL_SHIP);
        end
        check(u_dut.w_game_state === `S_GAME_OVER, "GAME1 must be over");
        check(u_dut.w_winner === ((m_hp_ai == 0) ? `WIN_PLAYER : `WIN_AI), "GAME1 wrong winner");
        $display("[INFO] Game 1 over: winner=%b, player HP=%0d, AI HP=%0d", LEDR[9:8], m_hp_pl, m_hp_ai);
        press_key(1);
        check_new_game;

        // --- C4. 第二局：隨機 AI、全部一鍵佈船、故意只打水讓 AI 獲勝 --------
        // 83 格水 + 充能換來的雷達超過 100 回合，AI 不重複開火，必定先獲勝
        $display("[INFO] Game 2: random AI, full auto placement, AI must win");
        start_game(1'b0);
        auto_place;
        for (k = 0; k < 110 && u_dut.w_game_state === `S_PLAYER_TURN && err_cnt < 20; k = k + 1) begin
            find_ai_cell(`CELL_EMPTY);
            if (m_stock > 0)  use_skill(`SKILL_RADAR, k % 10, (k / 10) % 10);
            else if (found)   fire(fx, fy);
        end
        check(u_dut.w_game_state === `S_GAME_OVER, "GAME2 must be over");
        check(u_dut.w_winner === `WIN_AI && m_hp_pl == 0, "GAME2 AI must win");
        $display("[INFO] Game 2 over: winner=%b after %0d turns", LEDR[9:8], k);
        press_key(0);
        check_new_game;

        // --- C5. 第三局：對戰中途用 SW9 重置 --------------------------------
        $display("[INFO] Game 3: reset in the middle of a game");
        start_game(1'b1);
        auto_place;
        find_ai_cell(`CELL_SHIP);  fire(fx, fy);
        SW[9] = 1'b1;  tick(6);
        SW[9] = 1'b0;  tick(6);
        check_new_game;

        // --- C6. 覆蓋率：確認上面的檢查真的有發生 ---------------------------
        check(seen == 10'h3FF, "COVER not every state was visited");
        check(adj_cnt > 0,     "COVER hunt rule A4 was never exercised");
        check(hs_cnt > 0,      "COVER HSYNC was never measured");

        $display("[INFO] checks=%0d  states=%b  hunt checks=%0d  hsync lines=%0d",
                 check_cnt, seen, adj_cnt, hs_cnt);
        if (err_cnt == 0) $display("[PASS] tb_top_battleship completed with 0 errors.");
        else              $display("[FAIL] tb_top_battleship failed with %0d errors.", err_cnt);
        $finish;
    end

    // 保險：DUT 卡死時強制結束
    initial begin
        #(CLK_PERIOD * 2_000_000);
        $display("[FAIL] watchdog timeout");
        $finish;
    end

endmodule
