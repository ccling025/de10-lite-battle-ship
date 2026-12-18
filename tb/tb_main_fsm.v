//覆寫 AI_DELAY_CYCLES = 10 並內建簡易 mock_board 同步響應 o_wr_en/o_clear_all，讓 main_fsm 可以獨立跑完 8 個狀態完整流程：

// ============================================================================
// File        : tb/tb_main_fsm.v
// DUT         : main_fsm
// Owner       : Member 4
// Description : Unit testbench for 8-state main_fsm with mock board, checker,
//               and AI handshake drivers.
// ============================================================================
`timescale 1ns / 1ps
`include "battleship_defs.vh"

module tb_main_fsm;

    localparam integer SIM_AI_DELAY = 10; // 實板預設 25_000_000 (0.5s)
    localparam integer CLK_PERIOD   = 20;

    // DUT Inputs
    reg        i_clk;
    reg        i_rst_n;
    reg  [3:0] i_cursor_x;
    reg  [3:0] i_cursor_y;
    reg        i_orient;
    reg        i_confirm_pulse;
    reg        i_func_pulse;
    wire [1:0] i_rd_fsm_data;
    reg        i_chk_done;
    reg        i_chk_valid;
    reg        i_ai_valid;
    reg  [3:0] i_ai_target_x;
    reg  [3:0] i_ai_target_y;
    reg  [7:0] i_rand_val;

    // DUT Outputs
    wire [2:0] o_game_state;
    wire [1:0] o_winner;
    wire [2:0] o_cur_ship_idx;
    wire       o_place_valid;
    wire [4:0] o_player_hp;
    wire [4:0] o_ai_hp;
    wire       o_clear_all;
    wire       o_wr_en;
    wire       o_wr_board_sel;
    wire [3:0] o_wr_x;
    wire [3:0] o_wr_y;
    wire [1:0] o_wr_data;
    wire       o_rd_fsm_board_sel;
    wire [3:0] o_rd_fsm_x;
    wire [3:0] o_rd_fsm_y;
    wire       o_chk_start;
    wire       o_chk_board_sel;
    wire [3:0] o_chk_x;
    wire [3:0] o_chk_y;
    wire       o_chk_orient;
    wire [2:0] o_chk_ship_idx;
    wire       o_ai_req;

    // Mock Board Memory (tracks FSM writes & clear_all)
    reg [1:0] mock_board [0:1][0:9][0:9];
    integer b, x, y, err_cnt;

    assign i_rd_fsm_data = (o_rd_fsm_x < 4'd10 && o_rd_fsm_y < 4'd10) ?
                           mock_board[o_rd_fsm_board_sel][o_rd_fsm_y][o_rd_fsm_x] :
                           `CELL_EMPTY;

    always @(posedge i_clk) begin
        if (!i_rst_n || o_clear_all) begin
            for (b = 0; b < 2; b = b + 1)
                for (y = 0; y < 10; y = y + 1)
                    for (x = 0; x < 10; x = x + 1)
                        mock_board[b][y][x] <= `CELL_EMPTY;
        end else if (o_wr_en && o_wr_x < 4'd10 && o_wr_y < 4'd10) begin
            mock_board[o_wr_board_sel][o_wr_y][o_wr_x] <= o_wr_data;
        end
    end

    // DUT Instantiation
    main_fsm #(
        .AI_DELAY_CYCLES (SIM_AI_DELAY)
    ) u_dut (
        .i_clk              (i_clk),
        .i_rst_n            (i_rst_n),
        .i_cursor_x         (i_cursor_x),
        .i_cursor_y         (i_cursor_y),
        .i_orient           (i_orient),
        .i_confirm_pulse    (i_confirm_pulse),
        .i_func_pulse       (i_func_pulse),
        .i_rd_fsm_data      (i_rd_fsm_data),
        .i_chk_done         (i_chk_done),
        .i_chk_valid        (i_chk_valid),
        .i_ai_valid         (i_ai_valid),
        .i_ai_target_x      (i_ai_target_x),
        .i_ai_target_y      (i_ai_target_y),
        .i_rand_val         (i_rand_val),
        .o_game_state       (o_game_state),
        .o_winner           (o_winner),
        .o_cur_ship_idx     (o_cur_ship_idx),
        .o_place_valid      (o_place_valid),
        .o_player_hp        (o_player_hp),
        .o_ai_hp            (o_ai_hp),
        .o_clear_all        (o_clear_all),
        .o_wr_en            (o_wr_en),
        .o_wr_board_sel     (o_wr_board_sel),
        .o_wr_x             (o_wr_x),
        .o_wr_y             (o_wr_y),
        .o_wr_data          (o_wr_data),
        .o_rd_fsm_board_sel (o_rd_fsm_board_sel),
        .o_rd_fsm_x         (o_rd_fsm_x),
        .o_rd_fsm_y         (o_rd_fsm_y),
        .o_chk_start        (o_chk_start),
        .o_chk_board_sel    (o_chk_board_sel),
        .o_chk_x            (o_chk_x),
        .o_chk_y            (o_chk_y),
        .o_chk_orient       (o_chk_orient),
        .o_chk_ship_idx     (o_chk_ship_idx),
        .o_ai_req           (o_ai_req)
    );

    initial i_clk = 1'b0;
    always #(CLK_PERIOD / 2) i_clk = ~i_clk;

    initial begin
        $dumpfile("tb_main_fsm.vcd");
        $dumpvars(0, tb_main_fsm);
    end

    // Helper Task: 1-cycle confirm pulse
    task pulse_confirm;
        begin
            @(negedge i_clk); i_confirm_pulse = 1'b1;
            @(posedge i_clk);
            @(negedge i_clk); i_confirm_pulse = 1'b0;
        end
    endtask


    // ship_checker
    reg        r_mchk_busy;
    reg  [1:0] r_mchk_wait;
    reg        r_mchk_board;
    reg  [3:0] r_mchk_x, r_mchk_y;
    reg        r_mchk_orient;
    reg  [2:0] r_mchk_idx;
    reg  [2:0] r_ship_len;
    reg        r_chk_ok;
    integer    int_chk_k;
    
    always @(posedge i_clk) begin
        i_chk_done <= 1'b0;
        if (!i_rst_n) begin
            r_mchk_busy <= 1'b0;
            i_chk_valid <= 1'b0;
        end else if (o_chk_start) begin                 // 模擬延遲
            r_mchk_busy   <= 1'b1;
            r_mchk_wait   <= 2'd2;
            r_mchk_board  <= o_chk_board_sel;
            r_mchk_x      <= o_chk_x;
            r_mchk_y      <= o_chk_y;
            r_mchk_orient <= o_chk_orient;
            r_mchk_idx    <= o_chk_ship_idx;
        end else if (r_mchk_busy) begin
            if (r_mchk_wait != 2'd0) begin
                r_mchk_wait <= r_mchk_wait - 2'd1;
            end else begin
                case (r_mchk_idx) 
                    3'd0: r_ship_len       <= 3'd5;
                    3'd1: r_ship_len       <= 3'd4;
                    3'd2, 3'd3: r_ship_len <= 3'd3;
                    default: r_ship_len    <= 3'd2;
                endcase
                r_chk_ok = 1'b1;
                for (int_chk_k = 0; int_chk_k < chk_len; int_chk_k = int_chk_k + 1) begin
                    case (r_mchk_orient)
                        `ORIENT_H: begin
                            if (r_mchk_x + int_chk_k > 9 || r_mchk_y > 9)
                                r_chk_ok = 1'b0;
                            else if (mock_board[r_mchk_board][r_mchk_y][r_mchk_x + int_chk_k] != `CELL_EMPTY)
                                r_chk_ok = 1'b0;
                        end
                        default: begin
                            if (r_mchk_y + int_chk_k > 9 || r_mchk_x > 9)
                                r_chk_ok = 1'b0;
                            else if (mock_board[r_mchk_board][r_mchk_y + int_chk_k][r_mchk_x] != `CELL_EMPTY)
                                r_chk_ok = 1'b0;
                        end
                    endcase
                end
                i_chk_valid <= r_chk_ok;
                i_chk_done  <= 1'b1;
                r_mchk_busy <= 1'b0;
            end
        end
    end


    // ai_engine
    always @(posedge i_clk) begin // 偽隨機模擬
        if (!i_rst_n) i_rand_val <= 8'hA5;
        else i_rand_val <= {i_rand_val[6:0], i_rand_val[7]^i_rand_val[5]^i_rand_val[4]^i_rand_val[3]};
    end

    reg        r_ai_hit_mode; // 1:射擊有船的地方, 0:射擊空位
    reg        r_ai_cnt_clr;
    reg        r_ai_busy;
    reg  [1:0] r_ai_wait;
    reg [31:0] r_ai_shot_cnt;
    reg  [3:0] r_shot_x, r_shot_y;
    wire [7:0] w_shot = {r_shot_y, r_shot_x};

    always @(*) begin
        case (r_ai_hit_mode)
            1'b1: begin
                case (1'b1)
                    (r_ai_shot_cnt < 32'd5): begin
                        r_shot_x = r_ai_shot_cnt;
                        r_shot_y = 4'd0;
                    end
                    (r_ai_shot_cnt < 32'd9): begin
                        r_shot_x = r_ai_shot_cnt - 32'd5;
                        r_shot_y = 4'd2;
                    end
                    (r_ai_shot_cnt < 32'd12): begin
                        r_shot_x = r_ai_shot_cnt - 32'd9;
                        r_shot_y = 4'd4;
                    end
                    (r_ai_shot_cnt < 32'd15): begin
                        r_shot_x = r_ai_shot_cnt - 32'd12;
                        r_shot_y = 4'd6;
                    end
                    default: begin
                        r_shot_x = r_ai_shot_cnt - 32'd15;
                        r_shot_y = 4'd8;
                    end
                endcase
            end
            default: begin
                r_shot_x = r_ai_shot_cnt % 10;
                r_shot_y = 1 + 2 * (r_ai_shot_cnt / 10);
            end
        endcase
    end

    always @(posedge i_clk) begin
        i_ai_valid <= 1'b0;
        if (!i_rst_n || r_ai_cnt_clr) r_ai_shot_cnt <= 32'd0;
        if (!i_rst_n) begin
            r_ai_busy     <= 1'b0;
            i_ai_target_x <= 4'd0;
            i_ai_target_y <= 4'd0;
        end else if (o_ai_req) begin
            r_ai_busy <= 1'b1;
            r_ai_wait <= 2'd3;
        end else if (r_ai_busy) begin
            if (r_ai_wait != 2'd0) begin
                r_ai_wait <= r_ai_wait - 2'd1;
            end else begin
                r_ai_busy     <= 1'b0;
                i_ai_valid    <= 1'b1;
                i_ai_target_x <= w_shot[3:0];
                i_ai_target_y <= w_shot[7:4];
                r_ai_shot_cnt <= r_ai_shot_cnt + 32'd1;
            end
        end
    end

    // monitors
    reg        r_prev_clear, r_prev_chk, r_prev_req;
    reg        r_seen_place_ai = 1'b0;
    reg [31:0] r_delay_cnt, r_last_delay;
    reg [31:0] r_wr_total    = 32'd0;
    reg [31:0] r_mon_err_cnt = 32'd0;

    always @(posedge i_clk) begin
        r_prev_clear <= o_clear_all;
        r_prev_chk   <= o_chk_start;
        r_prev_req   <= o_ai_req;
        if (o_clear_all && r_prev_clear) begin
            r_mon_err_cnt <= r_mon_err_cnt + 32'd1;
            $display("[ERR] o_clear_all >1 cycle");
        end
        if (o_chk_start && r_prev_chk) begin
            r_mon_err_cnt <= r_mon_err_cnt + 32'd1;
            $display("[ERR] o_chk_start >1 cycle");
        end
        if (o_ai_req    && r_prev_req) begin
            r_mon_err_cnt <= r_mon_err_cnt + 32'd1;
            $display("[ERR] o_ai_req >1 cycle");
        end
        if (o_wr_en) r_wr_total <= r_wr_total + 32'd1;
        if (o_game_state == `S_PLACE_AI) r_seen_place_ai <= 1'b1;
        if (o_game_state == `S_AI_DELAY) r_delay_cnt <= r_delay_cnt + 32'd1;
        else                             r_delay_cnt <= 32'd0;
        if (o_ai_req) r_last_delay <= r_delay_cnt;
    end

    // 
    reg [3:0] r_fx, r_fy, r_sx, r_sy;
    integer   ii, r_hp_before, r_wr_before;

    task check;
        input cond;
        input [8*48-1:0] msg;
        begin
            if (!cond) begin
                err_cnt = err_cnt + 1;
                $display("[ERR %0t] %0s", $time, msg);
            end
            else $display("[ ok ] %0s", msg);
        end
    endtask

    task pulse_func;
        begin
            @(negedge i_clk); i_func_pulse = 1'b1;
            @(posedge i_clk);
            @(negedge i_clk); i_func_pulse = 1'b0;
        end
    endtask

    integer cell_count;
    task count_cells;
        input b;
        input [1:0] kind;
        output integer total;
        integer i, j;
        begin
            total = 0;
            for (j = 0; j < 10; j = j + 1) begin
                for (i = 0; i < 10; i = i + 1) begin
                    case (mock_board[b][j][i] == kind)
                        1'b1: total = total + 1;
                        default: ;
                    endcase
                end
            end
        end
    endtask

    task find_cell;
        input b;
        input [1:0] kind;
        output [3:0] ox, oy;
        integer i, j;
        reg found;
        begin
            ox = 0; oy = 0; found = 0;
            for (j = 0; j < 10; j = j + 1)
                for (i = 0; i < 10; i = i + 1)
                    if (!found && mock_board[b][j][i] == kind) begin
                        found = 1;
                        ox    = i;
                        oy    = j;
                    end
            check(found, "find_cell found one");
        end
    endtask

    task wait_state;
        input [2:0] st;
        input integer max_cyc;
        integer n;
        begin
            n = 0;
            while (o_game_state != st && n < max_cyc) begin
                @(posedge i_clk);
                n = n + 1;
            end
            repeat (2) @(posedge i_clk);
            check(o_game_state == st, "reach expected state");
        end
    endtask

    task place_player_ship;
        input [3:0] px, py;
        input       po;
        begin
            @(negedge i_clk);
            i_cursor_x = px;
            i_cursor_y = py;
            i_orient = po;
            repeat (20) @(posedge i_clk);
            check(o_place_valid, "o_place_valid rises for legal spot");
            pulse_confirm;
        end
    endtask

    task fire;
        input [3:0] tx, ty;
        begin
            @(negedge i_clk);
            i_cursor_x = tx;
            i_cursor_y = ty;
            @(posedge i_clk);
            pulse_confirm;
        end
    endtask

    task wait_round_done;
        integer n;
        begin
            n = 0;
            while (o_game_state == `S_PLAYER_TURN && n < 20) begin
                @(posedge i_clk);
                n = n + 1;
            end
            n = 0;
            while (o_game_state != `S_PLAYER_TURN && o_game_state != `S_GAME_OVER && n < 500) begin
                @(posedge i_clk);
                n = n + 1;
            end
            check(n < 500, "round finishes in time");
        end
    endtask

    task clear_ai_shot_cnt;
        begin
            @(negedge i_clk); r_ai_cnt_clr = 1'b1;
            @(negedge i_clk); r_ai_cnt_clr = 1'b0;
        end
    endtask

    task new_game_to_player_turn;
        begin
            @(negedge i_clk); i_rst_n = 1'b0;
            repeat (3) @(posedge i_clk);
            @(negedge i_clk); i_rst_n = 1'b1;
            repeat (3) @(posedge i_clk);
            pulse_confirm; repeat (2) @(posedge i_clk);
            place_player_ship(4'd0, 4'd0, `ORIENT_H); repeat (10) @(posedge i_clk);
            place_player_ship(4'd0, 4'd2, `ORIENT_H); repeat (10) @(posedge i_clk);
            place_player_ship(4'd0, 4'd4, `ORIENT_H); repeat (10) @(posedge i_clk);
            place_player_ship(4'd0, 4'd6, `ORIENT_H); repeat (10) @(posedge i_clk);
            place_player_ship(4'd0, 4'd8, `ORIENT_H); repeat (10) @(posedge i_clk);
            wait_state(`S_PLAYER_TURN, 5000);
        end
    endtask

    initial begin #20_000_000; $display("[FAIL] global timeout"); $finish; end

    initial begin
        err_cnt         = 0;
        r_ai_hit_mode = 1'b0;
        r_ai_cnt_clr  = 1'b0;
        i_rst_n         = 1'b0;
        i_cursor_x      = 4'd0;
        i_cursor_y      = 4'd0;
        i_orient        = `ORIENT_H;
        i_confirm_pulse = 1'b0;
        i_func_pulse    = 1'b0;
        i_chk_done      = 1'b0;
        i_chk_valid     = 1'b0;
        i_ai_valid      = 1'b0;
        i_ai_target_x   = 4'd0;
        i_ai_target_y   = 4'd0;

        repeat (3) @(posedge i_clk);
        i_rst_n = 1'b1;
        @(posedge i_clk);

        // TODO (Member 4): 補齊以下測資與自動檢查
        // [Case 1] S_IDLE 初始化：驗證 hp=17, ship_idx=0, winner=WIN_NONE，按 confirm 進 S_PLACE_PLAYER
        repeat (3) @(posedge i_clk);
        check(o_game_state == `S_IDLE, "C1 state==S_IDLE");
        check(o_player_hp == `TOTAL_HP && o_ai_hp == `TOTAL_HP, "C1 hp==17");
        check(o_cur_ship_idx == 3'd0, "C1 ship_idx==0");
        check(o_winner == `WIN_NONE, "C1 winner==NONE");
        pulse_confirm; repeat (2) @(posedge i_clk);
        check(o_game_state == `S_PLACE_PLAYER, "C1 confirm -> S_PLACE_PLAYER");

        // [Case 2] 寫船座標鎖存防斷裂：確認擺放第 0 艘船後立刻改動 i_cursor_x/y，驗證寫入的 5 格仍連續未斷裂
        place_player_ship(4'd0, 4'd0, `ORIENT_H);
        i_cursor_x = 4'd7; i_cursor_y = 4'd7; i_orient = `ORIENT_V;
        repeat (10) @(posedge i_clk);
        for (ii = 0; ii < 5; ii = ii + 1)
            check(mock_board[`BOARD_PLAYER][0][ii] == `CELL_SHIP, "C2 ship0 5 cells contiguous");
        count_cells(`BOARD_PLAYER, `CELL_SHIP, cell_count);
        check(cell_count == 5, "C2 only 5 cells written");
        check(o_cur_ship_idx == 3'd1, "C2 ship_idx==1");
        repeat (20) @(posedge i_clk);
        check(!o_place_valid, "C2 (7,7)V len4 illegal");
        r_wr_before = r_wr_total; pulse_confirm; repeat (10) @(posedge i_clk);
        check(r_wr_total == r_wr_before, "C2 illegal confirm ignored");

        // [Case 3] 雙方 5 艘船擺完：依序回應 i_chk_done/i_chk_valid，驗證正確進入 S_PLACE_AI -> S_PLAYER_TURN
        place_player_ship(4'd0, 4'd2, `ORIENT_H); repeat (10) @(posedge i_clk);
        place_player_ship(4'd0, 4'd4, `ORIENT_H); repeat (10) @(posedge i_clk);
        place_player_ship(4'd0, 4'd6, `ORIENT_H); repeat (10) @(posedge i_clk);
        place_player_ship(4'd0, 4'd8, `ORIENT_H);
        wait_state(`S_PLAYER_TURN, 5000);
        check(r_seen_place_ai, "C3 visited S_PLACE_AI");
        count_cells(`BOARD_PLAYER, `CELL_SHIP, cell_count);
        check(cell_count == 17, "C3 player 17");
        count_cells(`BOARD_AI, `CELL_SHIP, cell_count);
        check(cell_count == 17, "C3 ai 17");

        // [Case 4] 玩家開火與重複開火忽略：打 EMPTY 寫 MISS、打 SHIP 寫 HIT 且 ai_hp-1、重打同格留在 S_PLAYER_TURN
        r_ai_hit_mode = 0;
        find_cell(`BOARD_AI, `CELL_EMPTY, r_fx, r_fy);
        r_hp_before = o_ai_hp;
        fire(r_fx, r_fy); wait_round_done;
        check(mock_board[`BOARD_AI][r_fy][r_fx] == `CELL_MISS, "C4 EMPTY->MISS");
        check(o_ai_hp == r_hp_before, "C4 MISS keeps hp");
        find_cell(`BOARD_AI, `CELL_SHIP, r_sx, r_sy);
        fire(r_sx, r_sy); wait_round_done;
        check(mock_board[`BOARD_AI][r_sy][r_sx] == `CELL_HIT, "C4 SHIP->HIT");
        check(o_ai_hp == r_hp_before - 1, "C4 ai_hp-1");
        fire(r_sx, r_sy); repeat (15) @(posedge i_clk);
        check(o_game_state == `S_PLAYER_TURN, "C4 refire HIT stays");
        check(o_ai_hp == r_hp_before - 1, "C4 refire HIT keeps hp");
        fire(r_fx, r_fy); repeat (15) @(posedge i_clk);
        check(o_game_state == `S_PLAYER_TURN, "C4 refire MISS stays");

        // [Case 5] S_AI_DELAY 與 S_AI_TURN：驗證延遲 SIM_AI_DELAY 拍發出 o_ai_req，收到 i_ai_valid 正確更新玩家盤與扣血
        check(r_last_delay >= SIM_AI_DELAY && r_last_delay <= SIM_AI_DELAY + 3, "C5 delay ~ SIM_AI_DELAY");
        r_ai_hit_mode = 1; clear_ai_shot_cnt;
        r_hp_before = o_player_hp;
        find_cell(`BOARD_AI, `CELL_EMPTY, r_fx, r_fy);
        fire(r_fx, r_fy); wait_round_done;
        check(mock_board[`BOARD_PLAYER][0][0] == `CELL_HIT, "C5 AI hit written");
        check(o_player_hp == r_hp_before - 1, "C5 player_hp-1");

        // [Case 6] 勝負與重開：分別測 ai_hp==0 (WIN_PLAYER) 與 player_hp==0 (WIN_AI) 進 S_GAME_OVER，按 func/confirm 回 S_IDLE
        // [Case 6a]
        new_game_to_player_turn;
        r_ai_hit_mode = 0;
        for (ii = 0; ii < 17; ii = ii + 1) begin
            find_cell(`BOARD_AI, `CELL_SHIP, r_sx, r_sy);
            fire(r_sx, r_sy); wait_round_done;
        end
        check(o_game_state == `S_GAME_OVER, "C6a GAME_OVER");
        check(o_winner == `WIN_PLAYER && o_ai_hp == 5'd0, "C6a WIN_PLAYER");
        r_wr_before = r_wr_total; repeat (10) @(posedge i_clk);
        check(r_wr_total == r_wr_before, "C6a locked");
        pulse_func; repeat (3) @(posedge i_clk);
        check(o_game_state == `S_IDLE, "C6a func->IDLE");
        // [Case 6b]
        new_game_to_player_turn;
        r_ai_hit_mode = 1;
        for (ii = 0; ii < 17; ii = ii + 1) begin
            find_cell(`BOARD_AI, `CELL_EMPTY, r_fx, r_fy);
            fire(r_fx, r_fy); wait_round_done;
        end
        check(o_game_state == `S_GAME_OVER, "C6b GAME_OVER");
        check(o_winner == `WIN_AI && o_player_hp == 5'd0, "C6b WIN_AI");
        pulse_confirm; repeat (3) @(posedge i_clk);
        check(o_game_state == `S_IDLE, "C6b confirm->IDLE");


        repeat (5) @(posedge i_clk);
        if (err_cnt == 0)
            $display("[PASS] tb_main_fsm completed with 0 errors.");
        else
            $display("[FAIL] tb_main_fsm failed with %0d errors.", err_cnt);
        $finish;
    end

endmodule
