// ============================================================================
// Module      : main_fsm
// Owner       : Member 4
// Description : Top-level game state machine controlling placement, firing,
//               AI turn pacing, HP tracking, and win/loss detection.
// ============================================================================
`include "battleship_defs.vh"

module main_fsm #(
    parameter AI_DELAY_CYCLES = `DEF_AI_DELAY_CYCLES
)(
    input  wire       i_clk,
    input  wire       i_rst_n,

    // From input_ctrl
    input  wire [3:0] i_cursor_x,
    input  wire [3:0] i_cursor_y,
    input  wire       i_orient,
    input  wire       i_confirm_pulse,
    input  wire       i_func_pulse,

    // From board_mem Read Port 1
    input  wire [1:0] i_rd_fsm_data,

    // From ship_checker
    input  wire       i_chk_done,
    input  wire       i_chk_valid,

    // From ai_engine
    input  wire       i_ai_valid,
    input  wire [3:0] i_ai_target_x,
    input  wire [3:0] i_ai_target_y,
    input  wire [7:0] i_rand_val,

    // Status Outputs (to vga_renderer & hud_ctrl)
    output reg  [3:0] o_game_state,
    output reg  [1:0] o_winner,
    output reg  [2:0] o_cur_ship_idx,
    output reg        o_place_valid,
    output reg  [4:0] o_player_hp,
    output reg  [4:0] o_ai_hp,

    // [P1 新增] 技能與 AI 模式
    output reg        o_ai_mode,       // 0: 隨機, 1: 追蹤（離開 S_IDLE 時鎖存）
    output reg  [1:0] o_skill_type,    // SKILL_NONE / SKILL_CROSS / SKILL_RADAR
    output reg  [1:0] o_skill_stock,   // 可用技能次數 0~2
    output reg  [1:0] o_skill_charge,  // 充能進度 0~3
    output reg        o_radar_valid,
    output reg  [3:0] o_radar_count,   // 0~9

    // Board Write & Read Control (to board_mem)
    output reg        o_clear_all,
    output reg        o_wr_en,
    output reg        o_wr_board_sel,
    output reg  [3:0] o_wr_x,
    output reg  [3:0] o_wr_y,
    output reg  [1:0] o_wr_data,
    output reg        o_rd_fsm_board_sel,
    output reg  [3:0] o_rd_fsm_x,
    output reg  [3:0] o_rd_fsm_y,

    // Checker Control (to ship_checker)
    output reg        o_chk_start,
    output reg        o_chk_board_sel,
    output reg  [3:0] o_chk_x,
    output reg  [3:0] o_chk_y,
    output reg        o_chk_orient,
    output reg  [2:0] o_chk_ship_idx,

    // AI Control (to ai_engine)
    output reg        o_ai_req
);

    // TODO (Member 4):
    // 1. Implement 8 states defined in battleship_defs.vh (S_IDLE ~ S_GAME_OVER)
    // 2. In S_PLACE_PLAYER: trigger ship_checker whenever cursor/orient/ship_idx changes;
    //    on i_confirm_pulse && o_place_valid, LATCH (x, y, orient) and write cells sequentially
    // 3. In S_PLACE_AI: sample i_rand_val -> check via ship_checker -> write 5 ships
    // 4. In S_PLAYER_TURN: ignore already-fired cells (MISS/HIT); update cell & ai_hp
    // 5. In S_AI_DELAY: wait AI_DELAY_CYCLES then pulse o_ai_req

    reg  [2:0] r_phase; // 8個state裡面分別的小階段

    reg  [3:0] r_prev_x;
    reg  [3:0] r_prev_y;
    reg        r_prev_orient;
    reg  [2:0] r_prev_idx;
    
    reg  [2:0] r_ship_len;
    reg  [2:0] r_wr_cnt;

    reg [24:0] r_time_cnt;

    wire [7:0] w_rand_val = i_rand_val - 8'd1; // 讓0x00有機會出現
    reg        r_rand_orient;

    // P1 新增
    reg        r_auto_place;
    reg  [3:0] r_skill_x [0:8];
    reg  [3:0] r_skill_y [0:8];
    reg  [3:0] r_skill_cnt;
    reg        r_cross_success;

    // Temporary stub for clean compilation
    always @(posedge i_clk) begin
        if (!i_rst_n) begin
            // default
            o_game_state       <= `S_IDLE;
            o_winner           <= `WIN_NONE;
            o_cur_ship_idx     <= 3'd0;
            o_place_valid      <= 1'b0;
            o_player_hp        <= `TOTAL_HP;
            o_ai_hp            <= `TOTAL_HP;
            o_clear_all        <= 1'b0;
            o_wr_en            <= 1'b0;
            o_wr_board_sel     <= `BOARD_PLAYER;
            o_wr_x             <= 4'd0;
            o_wr_y             <= 4'd0;
            o_wr_data          <= `CELL_EMPTY;
            o_rd_fsm_board_sel <= `BOARD_AI;
            o_rd_fsm_x         <= 4'd0;
            o_rd_fsm_y         <= 4'd0;
            o_chk_start        <= 1'b0;
            o_chk_board_sel    <= `BOARD_PLAYER;
            o_chk_x            <= 4'd0;
            o_chk_y            <= 4'd0;
            o_chk_orient       <= `ORIENT_H;
            o_chk_ship_idx     <= 3'd0;
            o_ai_req           <= 1'b0;

            // custom
            r_phase            <= 3'd0;
            r_prev_x           <= 4'hF;
            r_prev_y           <= 4'hF;
            r_prev_orient      <= 1'b0;
            r_prev_idx         <= 3'd0;
            r_ship_len         <= 3'd0;
            r_wr_cnt           <= 3'd0;
            r_time_cnt         <= 25'd0;
            r_rand_orient      <= 1'b0;

            // P1 新增
            o_ai_mode          <= 1'b0;
            o_skill_type       <= `SKILL_NONE;
            o_skill_stock      <= 2'd1;
            o_skill_charge     <= 2'd0;
            o_radar_valid      <= 1'b0;
            o_radar_count      <= 4'd0;
            r_auto_place       <= 1'b0;
            r_skill_cnt        <= 4'd0;
            r_cross_success    <= 1'b0;

        end else begin
            r_rand_orient <= ~r_rand_orient;
            o_clear_all   <= 1'b0;
            o_wr_en       <= 1'b0;
            o_chk_start   <= 1'b0;
            o_ai_req      <= 1'b0;
            case (o_game_state)
                `S_IDLE: begin
                    case (r_phase)
                        3'd0: begin // 重設遊戲
                            o_clear_all    <= 1'b1;
                            o_player_hp    <= `TOTAL_HP;
                            o_ai_hp        <= `TOTAL_HP;
                            o_cur_ship_idx <= 3'd0;
                            o_chk_orient   <= `ORIENT_H;
                            o_chk_ship_idx <= 3'd0;
                            o_place_valid  <= 1'b0;
                            o_winner       <= `WIN_NONE;
                            r_phase        <= 3'd1;

                            // P1 新增
                            o_skill_type       <= `SKILL_NONE;
                            o_skill_stock      <= 2'd1;
                            o_skill_charge     <= 2'd0;
                            o_radar_valid      <= 1'b0;
                            o_radar_count      <= 4'd0;
                            r_auto_place       <= 1'b0;
                            r_skill_cnt        <= 4'd0;
                            r_cross_success    <= 1'b0;

                        end
                        3'd1: begin // 等待玩家確認
                            if (i_confirm_pulse) begin
                                o_game_state <= `S_PLACE_PLAYER;
                                o_ai_mode    <= i_orient;
                                r_phase      <= 3'd0;
                                o_clear_all  <= 1'b0;
                                r_prev_x     <= 4'hF; // 大於9 保證S_PLACE_PLAYER會馬上檢查
                            end else begin
                                r_phase <= 3'd1;
                            end
                        end
                        default: r_phase <= 3'd0;
                    endcase
                end

                `S_PLACE_PLAYER: begin
                    if (i_func_pulse || r_auto_place) r_auto_place <= 1'b1;
                    else r_auto_place <= 1'b0;
                    case (r_phase)
                        3'd0: begin // 等待輸入有變化
                            if (r_auto_place == 1'b1) begin
                                o_place_valid <= 1'b0;
                                r_phase       <= 3'd3;
                            end else if ((i_cursor_x != r_prev_x) || (i_cursor_y != r_prev_y) || (i_orient != r_prev_orient) || (o_cur_ship_idx != r_prev_idx)) begin
                                o_place_valid   <= 1'b0;
                                o_chk_start     <= 1'b1;
                                o_chk_board_sel <= `BOARD_PLAYER;
                                r_prev_x        <= i_cursor_x;
                                r_prev_y        <= i_cursor_y;
                                r_prev_orient   <= i_orient;
                                r_prev_idx      <= o_cur_ship_idx;
                                o_chk_x         <= i_cursor_x;
                                o_chk_y         <= i_cursor_y;
                                o_chk_orient    <= i_orient;
                                o_chk_ship_idx  <= o_cur_ship_idx;
                                r_phase         <= 3'd1;
                            end else begin
                                if (i_confirm_pulse && o_place_valid) begin
                                    o_place_valid <= 1'b0;
                                    r_phase       <= 3'd2;
                                    r_wr_cnt      <= 3'd0;
                                    case (o_chk_ship_idx) 
                                        3'd0: r_ship_len       <= 3'd5;
                                        3'd1: r_ship_len       <= 3'd4;
                                        3'd2, 3'd3: r_ship_len <= 3'd3;
                                        default: r_ship_len    <= 3'd2;
                                    endcase
                                end else begin
                                    r_phase <= 3'd0;
                                end
                            end
                        end

                        3'd1: begin // 等待 ship_checker 檢查
                            if (i_chk_done) begin
                                o_place_valid <= i_chk_valid;
                                r_phase <= 3'd0;
                            end else begin
                                r_phase <= 3'd1;
                            end
                        end
                        
                        3'd2: begin // 寫入座標
                            o_wr_en        <= 1'b1;
                            o_wr_board_sel <= `BOARD_PLAYER;
                            o_wr_x         <= r_prev_orient ? r_prev_x : r_prev_x + r_wr_cnt;
                            o_wr_y         <= r_prev_orient ? r_prev_y + r_wr_cnt : r_prev_y;
                            o_wr_data      <= `CELL_SHIP;
                            r_wr_cnt       <= r_wr_cnt + 3'd1;
                            if (r_ship_len - 3'd1 == r_wr_cnt) begin
                                if (o_cur_ship_idx == 3'd4) begin
                                    o_game_state   <= `S_PLACE_AI;
                                    r_phase        <= 3'd0;
                                    o_cur_ship_idx <= 3'd0;
                                    r_auto_place     <= 1'b0;
                                end else begin
                                    if (r_auto_place) r_phase <= 3'd3;
                                    else r_phase <= 3'd0;
                                    o_cur_ship_idx <= o_cur_ship_idx + 3'd1;
                                end 
                            end else begin
                                r_phase <= 3'd2;
                            end
                        end

                        3'd3: begin // 自動佈船
                            if (o_place_valid) begin
                                o_place_valid <= 1'b0;
                                r_phase       <= 3'd2;
                                r_wr_cnt      <= 3'd0;
                                case (o_chk_ship_idx) 
                                    3'd0: r_ship_len       <= 3'd5;
                                    3'd1: r_ship_len       <= 3'd4;
                                    3'd2, 3'd3: r_ship_len <= 3'd3;
                                    default: r_ship_len    <= 3'd2;
                                endcase
                            end else begin
                                if (w_rand_val [3:0] < 4'd10 && w_rand_val[7:4] < 4'd10) begin // 讓 0~9 出現機率更平均
                                    o_chk_start     <= 1'b1;
                                    o_chk_board_sel <= `BOARD_PLAYER;
                                    r_prev_x        <= w_rand_val[3:0];
                                    r_prev_y        <= w_rand_val[7:4];
                                    r_prev_orient   <= r_rand_orient;
                                    o_chk_x         <= w_rand_val[3:0];
                                    o_chk_y         <= w_rand_val[7:4];
                                    o_chk_orient    <= r_rand_orient;
                                    o_chk_ship_idx  <= o_cur_ship_idx;
                                    r_phase         <= 3'd4;
                                end else begin
                                    r_phase <= 3'd3;
                                end
                            end
                        end

                        3'd4: begin // 把手動跟自動佈船的等待分開，避免在手動佈船等待時按下 func 被誤認為是自動佈船
                            if (i_chk_done) begin
                                o_place_valid <= i_chk_valid;
                                r_phase <= 3'd3;
                            end else begin
                                r_phase <= 3'd4;
                            end
                        end

                        default: r_phase <= 3'd0;
                    endcase
                end

                `S_PLACE_AI: begin
                    case (r_phase)
                        3'd0: begin // 用 i_rand_val 決定 x, y, orient
                            if (o_place_valid) begin
                                o_place_valid <= 1'b0;
                                r_phase       <= 3'd2;
                                r_wr_cnt      <= 3'd0;
                                case (o_chk_ship_idx) 
                                    3'd0: r_ship_len       <= 3'd5;
                                    3'd1: r_ship_len       <= 3'd4;
                                    3'd2, 3'd3: r_ship_len <= 3'd3;
                                    default: r_ship_len    <= 3'd2;
                                endcase
                            end else begin
                                if (w_rand_val [3:0] < 4'd10 && w_rand_val[7:4] < 4'd10) begin // 讓 0~9 出現機率更平均
                                    o_chk_start     <= 1'b1;
                                    o_chk_board_sel <= `BOARD_AI;
                                    r_prev_x        <= w_rand_val[3:0];
                                    r_prev_y        <= w_rand_val[7:4];
                                    r_prev_orient   <= r_rand_orient;
                                    o_chk_x         <= w_rand_val[3:0];
                                    o_chk_y         <= w_rand_val[7:4];
                                    o_chk_orient    <= r_rand_orient;
                                    o_chk_ship_idx  <= o_cur_ship_idx;
                                    r_phase         <= 3'd1;
                                end else begin
                                    r_phase <= 3'd0;
                                end
                            end
                        end

                        3'd1: begin // 等待 ship_checker 檢查
                            if (i_chk_done) begin
                                o_place_valid <= i_chk_valid;
                                r_phase       <= 3'd0;
                            end else begin
                                r_phase <= 3'd1;
                            end
                        end
                        
                        3'd2: begin // 寫入座標
                            o_wr_en        <= 1'b1;
                            o_wr_board_sel <= `BOARD_AI;
                            o_wr_x         <= r_prev_orient ? r_prev_x : r_prev_x + r_wr_cnt;
                            o_wr_y         <= r_prev_orient ? r_prev_y + r_wr_cnt : r_prev_y;
                            o_wr_data      <= `CELL_SHIP;
                            r_wr_cnt       <= r_wr_cnt + 3'd1;
                            if (r_ship_len - 3'd1 == r_wr_cnt) begin
                                if (o_cur_ship_idx == 3'd4) begin
                                    o_game_state <= `S_PLAYER_TURN;
                                    r_phase      <= 3'd0;
                                end else begin
                                    r_phase        <= 3'd0;
                                    o_cur_ship_idx <= o_cur_ship_idx + 3'd1;
                                end 
                            end else begin
                                r_phase <= 3'd2;
                            end
                        end
                        
                        default: r_phase <= 3'd0;
                    endcase
                end

                `S_PLAYER_TURN: begin
                    case (r_phase)
                        3'd0: begin // 等待玩家點擊
                            if (i_confirm_pulse) begin
                                o_radar_valid <= 1'b0;
                                if (o_skill_stock >= 2'd1 && o_skill_type != `SKILL_NONE) begin
                                    r_prev_x      <= i_cursor_x;
                                    r_prev_y      <= i_cursor_y;
                                    o_skill_stock <= o_skill_stock - 2'd1;
                                    o_game_state  <= `S_SKILL_EXEC;
                                    r_phase       <= 3'd0;
                                end else begin
                                    o_rd_fsm_board_sel <= `BOARD_AI;
                                    o_rd_fsm_x         <= i_cursor_x;
                                    o_rd_fsm_y         <= i_cursor_y;
                                    r_prev_x           <= i_cursor_x;
                                    r_prev_y           <= i_cursor_y;
                                    r_phase            <= 3'd1;
                                end
                            end else if (i_func_pulse) begin // 切換攻擊模式
                                o_radar_valid <= 1'b0;
                                if (o_skill_stock == 2'd0) o_skill_type <= `SKILL_NONE;
                                else if (o_skill_type == `SKILL_RADAR) o_skill_type <= `SKILL_NONE;
                                else o_skill_type <= o_skill_type + 2'd1;
                            end else begin
                                r_phase <= 3'd0;
                            end
                            
                        end

                        3'd1: begin // 攻擊AI盤目
                            case (i_rd_fsm_data)
                                `CELL_EMPTY: begin
                                    o_wr_en        <= 1'b1;
                                    o_wr_board_sel <= `BOARD_AI;
                                    o_wr_x         <= r_prev_x;
                                    o_wr_y         <= r_prev_y;
                                    o_wr_data      <= `CELL_MISS;
                                    o_game_state   <= `S_CHECK_WIN_P;
                                    r_phase <= 3'd0;
                                    if (o_skill_stock < 2'd2) begin
                                        if (o_skill_charge == 2'd3) o_skill_stock <= o_skill_stock + 2'd1;
                                        else o_skill_stock <= o_skill_stock;
                                        o_skill_charge <= o_skill_charge + 2'd1;
                                    end else begin
                                        o_skill_stock  <= 2'd2;
                                        o_skill_charge <= 2'd0;
                                    end
                                end

                                `CELL_SHIP: begin
                                    o_wr_en        <= 1'b1;
                                    o_wr_board_sel <= `BOARD_AI;
                                    o_wr_x         <= r_prev_x;
                                    o_wr_y         <= r_prev_y;
                                    o_wr_data      <= `CELL_HIT;
                                    o_ai_hp        <= o_ai_hp - 5'd1;
                                    o_game_state   <= `S_CHECK_WIN_P;
                                    r_phase <= 3'd0;
                                    if (o_skill_stock < 2'd2) begin
                                        if (o_skill_charge == 2'd3) o_skill_stock <= o_skill_stock + 2'd1;
                                        else o_skill_stock <= o_skill_stock;
                                        o_skill_charge <= o_skill_charge + 2'd1;
                                    end else begin
                                        o_skill_stock  <= 2'd2;
                                        o_skill_charge <= 2'd0;
                                    end
                                end 

                                default: r_phase <= 3'd0;
                            endcase
                        end

                        default: r_phase <= 3'd0;
                    endcase
                end

                `S_CHECK_WIN_P: begin // 判斷勝負
                    if (o_ai_hp == 5'd0) begin
                        o_winner     <= `WIN_PLAYER;
                        o_game_state <= `S_GAME_OVER;
                    end else begin
                        o_game_state <= `S_AI_DELAY;
                        r_time_cnt   <= 25'd0;
                    end
                end

                `S_AI_DELAY: begin
                    if (AI_DELAY_CYCLES <= 1 || r_time_cnt == AI_DELAY_CYCLES - 1) begin
                        o_game_state <= `S_AI_TURN;
                        r_time_cnt   <= 25'd0;
                        r_phase      <= 3'd0;
                        o_ai_req     <= 1'b1;
                    end else begin
                        r_time_cnt <= r_time_cnt + 1'b1;
                    end
                end

                `S_AI_TURN: begin
                    case (r_phase)
                        3'd0: begin // 取得合法開火座標
                            if (i_ai_valid) begin
                                o_rd_fsm_board_sel <= `BOARD_PLAYER;
                                o_rd_fsm_x         <= i_ai_target_x;
                                o_rd_fsm_y         <= i_ai_target_y;
                                r_prev_x           <= i_ai_target_x;
                                r_prev_y           <= i_ai_target_y;
                                r_phase            <= 3'd1;
                            end else begin
                                r_phase <= 3'd0;
                            end
                        end

                        3'd1: begin // 查詢玩家盤目
                            case (i_rd_fsm_data)
                                `CELL_EMPTY: begin
                                    o_wr_en        <= 1'b1;
                                    o_wr_board_sel <= `BOARD_PLAYER;
                                    o_wr_x         <= r_prev_x;
                                    o_wr_y         <= r_prev_y;
                                    o_wr_data      <= `CELL_MISS;
                                    o_game_state   <= `S_CHECK_WIN_A;
                                end

                                `CELL_SHIP: begin
                                    o_wr_en        <= 1'b1;
                                    o_wr_board_sel <= `BOARD_PLAYER;
                                    o_wr_x         <= r_prev_x;
                                    o_wr_y         <= r_prev_y;
                                    o_wr_data      <= `CELL_HIT;
                                    o_player_hp    <= o_player_hp - 5'd1;
                                    o_game_state   <= `S_CHECK_WIN_A;
                                end 

                                default: begin
                                    o_ai_req <= 1'b1;
                                    r_phase  <= 3'd0;
                                end
                            endcase
                        end

                        default: r_phase <= 3'd0;
                    endcase
                end

                `S_GAME_OVER: begin // 等待按鈕被點
                    if (i_confirm_pulse || i_func_pulse) begin
                        o_game_state <= `S_IDLE;
                        r_phase      <= 3'd0;
                    end else begin
                        o_game_state <= `S_GAME_OVER;
                    end
                end

                `S_SKILL_EXEC: begin // 技能效果
                    case (r_phase)
                        3'd0: begin // 依據技能新增待攻擊/掃描的格子
                            if (o_skill_type == `SKILL_CROSS) begin
                                r_skill_x[0]    <= r_prev_x;
                                r_skill_y[0]    <= r_prev_y;
                                r_skill_x[1]    <= r_prev_x - 4'd1;
                                r_skill_y[1]    <= r_prev_y;
                                r_skill_x[2]    <= r_prev_x + 4'd1;
                                r_skill_y[2]    <= r_prev_y;
                                r_skill_x[3]    <= r_prev_x;
                                r_skill_y[3]    <= r_prev_y - 4'd1;
                                r_skill_x[4]    <= r_prev_x;
                                r_skill_y[4]    <= r_prev_y + 4'd1;
                                r_cross_success <= 1'b0;
                                r_skill_cnt     <= 4'd0;
                                r_phase         <= 3'd1;
                            end else begin
                                r_skill_x[0]  <= r_prev_x - 4'd1;
                                r_skill_y[0]  <= r_prev_y - 4'd1;
                                r_skill_x[1]  <= r_prev_x;
                                r_skill_y[1]  <= r_prev_y - 4'd1;
                                r_skill_x[2]  <= r_prev_x + 4'd1;
                                r_skill_y[2]  <= r_prev_y - 4'd1;
                                r_skill_x[3]  <= r_prev_x - 4'd1;
                                r_skill_y[3]  <= r_prev_y;
                                r_skill_x[4]  <= r_prev_x;
                                r_skill_y[4]  <= r_prev_y;
                                r_skill_x[5]  <= r_prev_x + 4'd1;
                                r_skill_y[5]  <= r_prev_y;
                                r_skill_x[6]  <= r_prev_x - 4'd1;
                                r_skill_y[6]  <= r_prev_y + 4'd1;
                                r_skill_x[7]  <= r_prev_x;
                                r_skill_y[7]  <= r_prev_y + 4'd1;
                                r_skill_x[8]  <= r_prev_x + 4'd1;
                                r_skill_y[8]  <= r_prev_y + 4'd1;
                                o_radar_valid <= 1'b1;
                                o_radar_count <= 4'd0;
                                r_skill_cnt   <= 4'd0;
                                r_phase       <= 3'd3;
                            end
                            o_skill_type <= `SKILL_NONE;
                        end

                        3'd1: begin
                            if (r_skill_x[r_skill_cnt] > 4'd9 || r_skill_y[r_skill_cnt] > 4'd9) begin // 0-1=15, 9+1=10, 不合法格子皆大於9
                                r_skill_cnt <= r_skill_cnt + 4'd1;
                                if (r_skill_cnt == 4'd4) begin
                                    r_phase <= 3'd0;
                                    if (r_cross_success == 1'b0) begin
                                        o_game_state  <= `S_PLAYER_TURN;
                                        o_skill_stock <= o_skill_stock + 2'd1;
                                    end else o_game_state <= `S_CHECK_WIN_P;
                                end else r_phase <= 3'd1;
                            end else begin
                                o_rd_fsm_board_sel <= `BOARD_AI;
                                o_rd_fsm_x         <= r_skill_x[r_skill_cnt];
                                o_rd_fsm_y         <= r_skill_y[r_skill_cnt];
                                r_prev_x           <= r_skill_x[r_skill_cnt];
                                r_prev_y           <= r_skill_y[r_skill_cnt];
                                r_phase            <= 3'd2;
                            end
                        end

                        3'd2: begin // 攻擊AI盤目
                            case (i_rd_fsm_data)
                                `CELL_EMPTY: begin
                                    o_wr_en         <= 1'b1;
                                    o_wr_board_sel  <= `BOARD_AI;
                                    o_wr_x          <= r_prev_x;
                                    o_wr_y          <= r_prev_y;
                                    o_wr_data       <= `CELL_MISS;
                                    r_cross_success <= 1'b1;
                                end

                                `CELL_SHIP: begin
                                    o_wr_en        <= 1'b1;
                                    o_wr_board_sel <= `BOARD_AI;
                                    o_wr_x         <= r_prev_x;
                                    o_wr_y         <= r_prev_y;
                                    o_wr_data      <= `CELL_HIT;
                                    o_ai_hp        <= o_ai_hp - 5'd1;
                                    r_cross_success <= 1'b1;
                                end 

                                default: r_phase <= 3'd1;
                            endcase

                            r_skill_cnt <= r_skill_cnt + 4'd1;
                            if (r_skill_cnt == 4'd4) begin
                                r_phase <= 3'd0;
                                if (r_cross_success == 1'b0 && i_rd_fsm_data != `CELL_EMPTY && i_rd_fsm_data != `CELL_SHIP) begin // 避免 nonblocking assignment 的時序問題
                                    o_game_state  <= `S_PLAYER_TURN;
                                    o_skill_stock <= o_skill_stock + 2'd1;
                                end else o_game_state <= `S_CHECK_WIN_P;
                            end else r_phase <= 3'd1;
                        end

                        3'd3: begin
                            if (r_skill_x[r_skill_cnt] > 4'd9 || r_skill_y[r_skill_cnt] > 4'd9) begin
                                r_skill_cnt <= r_skill_cnt + 4'd1;
                                if (r_skill_cnt == 4'd8) begin
                                    r_phase      <= 3'd0;
                                    o_game_state <= `S_CHECK_WIN_P;
                                end else r_phase <= 3'd3;
                            end else begin
                                o_rd_fsm_board_sel <= `BOARD_AI;
                                o_rd_fsm_x         <= r_skill_x[r_skill_cnt];
                                o_rd_fsm_y         <= r_skill_y[r_skill_cnt];
                                r_prev_x           <= r_skill_x[r_skill_cnt];
                                r_prev_y           <= r_skill_y[r_skill_cnt];
                                r_phase            <= 3'd4;
                            end
                        end

                        3'd4: begin // 掃描AI盤目
                            if (i_rd_fsm_data == `CELL_SHIP) begin
                                o_radar_count <= o_radar_count + 4'd1;
                            end else begin
                                r_phase <= 3'd3;
                            end

                            r_skill_cnt <= r_skill_cnt + 4'd1;
                            if (r_skill_cnt == 4'd8) begin
                                r_phase      <= 3'd0;
                                o_game_state <= `S_CHECK_WIN_P;
                            end else r_phase <= 3'd3;
                        end

                        default: r_phase <= 3'd0;
                    endcase
                end

                `S_CHECK_WIN_A: begin // 判斷AI有沒有贏
                    if (o_player_hp == 5'd0) begin
                        o_winner     <= `WIN_AI;
                        o_game_state <= `S_GAME_OVER;
                        r_phase      <= 3'd0;
                    end else begin
                        o_game_state <= `S_PLAYER_TURN;
                        r_phase      <= 3'd0;
                    end
                end

                default: o_game_state <= `S_IDLE;
            endcase
        end
    end

endmodule