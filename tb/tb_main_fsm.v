// ============================================================================
// File        : tb/tb_main_fsm.v
// DUT         : main_fsm (P1)
// Owner       : Member 4
// Description : Self-checking unit testbench with mock board, ship_checker and
//               AI engine. Inputs are driven and outputs checked on negedge.
// ============================================================================
`timescale 1ns / 1ps
`include "battleship_defs.vh"

module tb_main_fsm;

    localparam integer SIM_AI_DELAY = 10;
    localparam integer CLK_PERIOD   = 20;

    // DUT inputs
    reg        i_clk, i_rst_n;
    reg  [3:0] i_cursor_x, i_cursor_y;
    reg        i_orient, i_confirm_pulse, i_func_pulse;
    reg  [1:0] i_rd_fsm_data;
    reg        i_chk_done, i_chk_valid;
    reg        i_ai_valid;
    reg  [3:0] i_ai_target_x, i_ai_target_y;
    reg  [7:0] i_rand_val;

    // DUT outputs
    wire [3:0] o_game_state;
    wire [1:0] o_winner;
    wire [2:0] o_cur_ship_idx;
    wire       o_place_valid;
    wire [4:0] o_player_hp, o_ai_hp;
    wire       o_ai_mode;
    wire [1:0] o_skill_type, o_skill_stock, o_skill_charge;
    wire       o_radar_valid;
    wire [3:0] o_radar_count;
    wire       o_clear_all, o_wr_en, o_wr_board_sel;
    wire [3:0] o_wr_x, o_wr_y;
    wire [1:0] o_wr_data;
    wire       o_rd_fsm_board_sel;
    wire [3:0] o_rd_fsm_x, o_rd_fsm_y;
    wire       o_chk_start, o_chk_board_sel;
    wire [3:0] o_chk_x, o_chk_y;
    wire       o_chk_orient;
    wire [2:0] o_chk_ship_idx;
    wire       o_ai_req;

    main_fsm #(.AI_DELAY_CYCLES(SIM_AI_DELAY)) u_dut (
        .i_clk(i_clk), .i_rst_n(i_rst_n),
        .i_cursor_x(i_cursor_x), .i_cursor_y(i_cursor_y), .i_orient(i_orient),
        .i_confirm_pulse(i_confirm_pulse), .i_func_pulse(i_func_pulse),
        .i_rd_fsm_data(i_rd_fsm_data),
        .i_chk_done(i_chk_done), .i_chk_valid(i_chk_valid),
        .i_ai_valid(i_ai_valid), .i_ai_target_x(i_ai_target_x),
        .i_ai_target_y(i_ai_target_y), .i_rand_val(i_rand_val),
        .o_game_state(o_game_state), .o_winner(o_winner),
        .o_cur_ship_idx(o_cur_ship_idx), .o_place_valid(o_place_valid),
        .o_player_hp(o_player_hp), .o_ai_hp(o_ai_hp),
        .o_ai_mode(o_ai_mode), .o_skill_type(o_skill_type),
        .o_skill_stock(o_skill_stock), .o_skill_charge(o_skill_charge),
        .o_radar_valid(o_radar_valid), .o_radar_count(o_radar_count),
        .o_clear_all(o_clear_all), .o_wr_en(o_wr_en),
        .o_wr_board_sel(o_wr_board_sel), .o_wr_x(o_wr_x), .o_wr_y(o_wr_y),
        .o_wr_data(o_wr_data), .o_rd_fsm_board_sel(o_rd_fsm_board_sel),
        .o_rd_fsm_x(o_rd_fsm_x), .o_rd_fsm_y(o_rd_fsm_y),
        .o_chk_start(o_chk_start), .o_chk_board_sel(o_chk_board_sel),
        .o_chk_x(o_chk_x), .o_chk_y(o_chk_y), .o_chk_orient(o_chk_orient),
        .o_chk_ship_idx(o_chk_ship_idx), .o_ai_req(o_ai_req)
    );

    initial i_clk = 1'b0;
    always #(CLK_PERIOD / 2) i_clk = ~i_clk;

    initial begin
        $dumpfile("tb_main_fsm.vcd");
        $dumpvars(0, tb_main_fsm);
    end

    initial begin
        #20_000_000;
        $display("[FAIL] global timeout");
        $finish;
    end

    // ------------------------------------------------------------------ board
    reg [1:0] mb [0:199];   // [board*100 + y*10 + x]
    integer   k;

    always @(posedge i_clk) begin
        if (!i_rst_n || o_clear_all) begin
            for (k = 0; k < 200; k = k + 1) mb[k] <= `CELL_EMPTY;
        end else if (o_wr_en && o_wr_x < 10 && o_wr_y < 10) begin
            mb[o_wr_board_sel * 100 + o_wr_y * 10 + o_wr_x] <= o_wr_data;
        end
    end

    // Address changes on posedge, data is ready before the next posedge
    always @(negedge i_clk) begin
        if (o_rd_fsm_x < 10 && o_rd_fsm_y < 10)
            i_rd_fsm_data = mb[o_rd_fsm_board_sel * 100 + o_rd_fsm_y * 10 + o_rd_fsm_x];
        else
            i_rd_fsm_data = `CELL_EMPTY;
    end

    // ----------------------------------------------------------- ship_checker
    reg       mchk_busy, mchk_board, mchk_orient, mchk_ok;
    reg [1:0] mchk_wait;
    reg [3:0] mchk_x, mchk_y;
    reg [2:0] mchk_idx;
    integer   c, len, cx, cy;

    always @(posedge i_clk) begin
        i_chk_done <= 1'b0;
        if (!i_rst_n) begin
            mchk_busy   <= 1'b0;
            i_chk_valid <= 1'b0;
        end else if (o_chk_start) begin
            mchk_busy   <= 1'b1;
            mchk_wait   <= 2'd2;
            mchk_board  <= o_chk_board_sel;
            mchk_x      <= o_chk_x;
            mchk_y      <= o_chk_y;
            mchk_orient <= o_chk_orient;
            mchk_idx    <= o_chk_ship_idx;
        end else if (mchk_busy) begin
            if (mchk_wait != 2'd0) begin
                mchk_wait <= mchk_wait - 2'd1;
            end else begin
                case (mchk_idx)
                    3'd0:       len = 5;
                    3'd1:       len = 4;
                    3'd2, 3'd3: len = 3;
                    default:    len = 2;
                endcase
                mchk_ok = 1'b1;
                for (c = 0; c < len; c = c + 1) begin
                    cx = mchk_x;
                    cy = mchk_y;
                    if (mchk_orient == `ORIENT_H) cx = cx + c;
                    else                          cy = cy + c;
                    if (cx > 9 || cy > 9)
                        mchk_ok = 1'b0;
                    else if (mb[mchk_board * 100 + cy * 10 + cx] != `CELL_EMPTY)
                        mchk_ok = 1'b0;
                end
                i_chk_valid <= mchk_ok;
                i_chk_done  <= 1'b1;
                mchk_busy   <= 1'b0;
            end
        end
    end

    // -------------------------------------------------------------- ai_engine
    always @(posedge i_clk) begin
        if (!i_rst_n) i_rand_val <= 8'hA5;
        else i_rand_val <= {i_rand_val[6:0],
                            i_rand_val[7] ^ i_rand_val[5] ^ i_rand_val[4] ^ i_rand_val[3]};
    end

    reg [3:0] ai_x, ai_y;             // next answer
    reg [3:0] ai_next_x, ai_next_y;   // answer after that
    reg       ai_busy;
    reg [1:0] ai_wait;

    always @(posedge i_clk) begin
        i_ai_valid <= 1'b0;
        if (!i_rst_n) begin
            ai_busy       <= 1'b0;
            i_ai_target_x <= 4'd0;
            i_ai_target_y <= 4'd0;
        end else if (o_ai_req) begin
            ai_busy <= 1'b1;
            ai_wait <= 2'd3;
        end else if (ai_busy) begin
            if (ai_wait != 2'd0) begin
                ai_wait <= ai_wait - 2'd1;
            end else begin
                ai_busy       <= 1'b0;
                i_ai_valid    <= 1'b1;
                i_ai_target_x <= ai_x;
                i_ai_target_y <= ai_y;
                ai_x          <= ai_next_x;
                ai_y          <= ai_next_y;
            end
        end
    end

    // --------------------------------------------------------------- monitors
    integer    err_cnt;
    reg [15:0] seen;              // states visited since last clear
    reg        prev_clear, prev_chk, prev_req;
    integer    wr_total, ai_req_total, delay_cnt, last_delay;
    integer    chk_after;         // checker requests since last clear
    reg        got_first, first_was_sampled;

    initial begin
        err_cnt = 0; wr_total = 0; ai_req_total = 0; delay_cnt = 0; last_delay = 0;
        seen = 16'd0; chk_after = 0; got_first = 1'b0; first_was_sampled = 1'b0;
    end

    task fail;
        input [8*64-1:0] msg;
        begin
            err_cnt = err_cnt + 1;
            $display("[ERR %0t] %0s", $time, msg);
        end
    endtask

    task check;
        input cond;
        input [8*64-1:0] msg;
        begin
            if (cond !== 1'b1) fail(msg);
            else $display("[ ok ] %0s", msg);
        end
    endtask

    always @(posedge i_clk) begin
        if (i_rst_n) begin
            seen[o_game_state] <= 1'b1;
            prev_clear <= o_clear_all;
            prev_chk   <= o_chk_start;
            prev_req   <= o_ai_req;
            if (o_clear_all && prev_clear) fail("o_clear_all longer than 1 cycle");
            if (o_chk_start && prev_chk)   fail("o_chk_start longer than 1 cycle");
            if (o_ai_req && prev_req)      fail("o_ai_req longer than 1 cycle");
            if (o_wr_en && (o_wr_x > 9 || o_wr_y > 9)) fail("write outside board");
            if (o_skill_stock > 2'd2)      fail("o_skill_stock > 2");
            if (o_wr_en)     wr_total     <= wr_total + 1;
            if (o_ai_req)    ai_req_total <= ai_req_total + 1;
            if (o_chk_start) chk_after    <= chk_after + 1;
            if (o_wr_en && !got_first) begin
                got_first         <= 1'b1;
                first_was_sampled <= (chk_after != 0);
            end
            if (o_game_state == `S_AI_DELAY) delay_cnt <= delay_cnt + 1;
            else                             delay_cnt <= 0;
            if (o_ai_req && delay_cnt != 0)  last_delay <= delay_cnt;
        end else begin
            prev_clear <= 1'b0;
            prev_chk   <= 1'b0;
            prev_req   <= 1'b0;
        end
    end

    // ---------------------------------------------------------------- helpers
    function integer count;
        input       brd;
        input [1:0] kind;
        integer     n;
        begin
            count = 0;
            for (n = 0; n < 100; n = n + 1)
                if (mb[brd * 100 + n] == kind) count = count + 1;
        end
    endfunction

    function [1:0] cell_at;
        input       brd;
        input [3:0] x, y;
        begin
            cell_at = mb[brd * 100 + y * 10 + x];
        end
    endfunction

    task set_cell;
        input       brd;
        input [3:0] x, y;
        input [1:0] v;
        begin
            mb[brd * 100 + y * 10 + x] = v;
        end
    endtask

    task clear_board;
        input brd;
        integer n;
        begin
            for (n = 0; n < 100; n = n + 1) mb[brd * 100 + n] = `CELL_EMPTY;
        end
    endtask

    // AI fleet: 17 ship cells, cell n is at (n % 10, 2 * (n / 10))
    task load_ai_fleet;
        integer n;
        begin
            clear_board(`BOARD_AI);
            for (n = 0; n < 17; n = n + 1)
                mb[`BOARD_AI * 100 + 20 * (n / 10) + (n % 10)] = `CELL_SHIP;
        end
    endtask

    task tick;
        input integer n;
        begin
            repeat (n) @(negedge i_clk);
        end
    endtask

    task press;
        input confirm, func;
        begin
            @(negedge i_clk);
            i_confirm_pulse = confirm;
            i_func_pulse    = func;
            @(negedge i_clk);
            i_confirm_pulse = 1'b0;
            i_func_pulse    = 1'b0;
        end
    endtask

    task wait_state;
        input [3:0]   st;
        input integer max_cyc;
        integer n;
        begin
            n = 0;
            while (o_game_state !== st && n < max_cyc) begin
                @(negedge i_clk);
                n = n + 1;
            end
            if (o_game_state !== st) fail("timeout waiting for state");
        end
    endtask

    // Wait until the AI turn has finished (or the game is over)
    task finish_round;
        integer n;
        begin
            n = 0;
            while (!(o_game_state == `S_GAME_OVER ||
                     (seen[`S_CHECK_WIN_A] && o_game_state == `S_PLAYER_TURN)) && n < 500) begin
                @(negedge i_clk);
                n = n + 1;
            end
            if (n >= 500) fail("round did not finish");
        end
    endtask

    // Point the mock AI at the first player cell of the requested kind
    task ai_aim;
        input [1:0] kind;
        integer n;
        reg found;
        begin
            found = 1'b0;
            for (n = 0; n < 100; n = n + 1)
                if (!found && mb[`BOARD_PLAYER * 100 + n] == kind) begin
                    found = 1'b1;
                    ai_x = n % 10;  ai_next_x = n % 10;
                    ai_y = n / 10;  ai_next_y = n / 10;
                end
            if (!found) fail("ai_aim found no cell");
        end
    endtask

    task move_to;
        input [3:0] x, y;
        begin
            @(negedge i_clk);
            i_cursor_x = x;
            i_cursor_y = y;
        end
    endtask

    // One player action followed by a full AI turn (AI misses)
    task shoot;
        input [3:0] x, y;
        begin
            ai_aim(`CELL_EMPTY);
            move_to(x, y);
            seen = 16'd0;
            press(1'b1, 1'b0);
            finish_round;
        end
    endtask

    task select_mode;
        input [1:0] mode;
        integer n;
        begin
            for (n = 0; n < 3; n = n + 1)
                if (o_skill_type != mode) press(1'b0, 1'b1);
            if (o_skill_type !== mode) fail("cannot select skill mode");
        end
    endtask

    task reset_dut;
        begin
            @(negedge i_clk);
            i_rst_n = 1'b0;
            i_cursor_x = 4'd0; i_cursor_y = 4'd0; i_orient = `ORIENT_H;
            i_confirm_pulse = 1'b0; i_func_pulse = 1'b0;
            ai_x = 4'd0; ai_y = 4'd0; ai_next_x = 4'd0; ai_next_y = 4'd0;
            tick(3);
            i_rst_n = 1'b1;
            tick(3);
        end
    endtask

    task start_game;
        input ai_mode;
        begin
            i_orient = ai_mode;
            press(1'b1, 1'b0);
            tick(1);
            i_orient = `ORIENT_H;
            tick(10);
        end
    endtask

    // Manually place the first n ships at x=0, rows 0,2,4,6,8
    task place_manual;
        input integer n;
        integer s;
        begin
            for (s = 0; s < n; s = s + 1) begin
                move_to(4'd0, 2 * s);
                tick(12);
                if (o_place_valid !== 1'b1) fail("legal spot not valid");
                press(1'b1, 1'b0);
                tick(12);
            end
        end
    endtask

    task to_player_turn;
        begin
            reset_dut;
            start_game(1'b0);
            place_manual(5);
            wait_state(`S_PLAYER_TURN, 5000);
            tick(2);
        end
    endtask

    // ------------------------------------------------------------------ tests
    integer i, d, wr0, req0;
    reg [3:0] qx, qy;

    // cross at a corner: exactly 3 cells on the AI board
    task cross_corner;
        input [3:0] x, y;
        begin
            to_player_turn;
            clear_board(`BOARD_AI);
            select_mode(`SKILL_CROSS);
            wr0 = wr_total;
            shoot(x, y);
            check(count(`BOARD_AI, `CELL_MISS) == 3, "cross corner marks 3 cells");
            check(wr_total - wr0 == 4, "cross corner: 3 player writes + 1 AI write");
            check(o_skill_stock == 2'd0, "cross corner consumes stock");
        end
    endtask

    initial begin
        // T1: reset values
        reset_dut;
        check(o_game_state == `S_IDLE, "T1 idle");
        check(o_player_hp == `TOTAL_HP && o_ai_hp == `TOTAL_HP, "T1 hp");
        check(o_winner == `WIN_NONE && o_cur_ship_idx == 3'd0, "T1 winner, ship idx");
        check(o_skill_stock == 2'd1 && o_skill_charge == 2'd0, "T1 stock=1 charge=0");
        check(o_skill_type == `SKILL_NONE && !o_radar_valid && !o_ai_mode, "T1 modes clear");

        // T2: AI mode latched when leaving S_IDLE
        start_game(1'b1);
        check(o_game_state == `S_PLACE_PLAYER, "T2 enter PLACE_PLAYER");
        check(o_ai_mode == 1'b1, "T2 ai_mode latched and held");

        // T3: coordinates latched during ship write, illegal confirm ignored
        reset_dut; start_game(1'b0);
        move_to(4'd0, 4'd0); tick(12);
        press(1'b1, 1'b0);
        i_cursor_x = 4'd7; i_cursor_y = 4'd7; i_orient = `ORIENT_V;
        tick(20);
        for (i = 0; i < 5; i = i + 1)
            check(cell_at(`BOARD_PLAYER, i, 0) == `CELL_SHIP, "T3 ship contiguous");
        check(count(`BOARD_PLAYER, `CELL_SHIP) == 5, "T3 only 5 cells");
        check(!o_place_valid, "T3 (7,7) vertical len 4 illegal");
        wr0 = wr_total; press(1'b1, 1'b0); tick(10);
        check(wr_total == wr0, "T3 illegal confirm ignored");

        // T4: one-key placement after 0, 2, 4 manual ships, cursor not moving
        for (d = 0; d <= 4; d = d + 2) begin
            reset_dut; start_game(1'b0);
            place_manual(d);
            seen = 16'd0;
            press(1'b0, 1'b1);
            wait_state(`S_PLAYER_TURN, 20000);
            tick(2);
            check(seen[`S_PLACE_AI], "T4 passed PLACE_AI");
            check(count(`BOARD_PLAYER, `CELL_SHIP) == 17, "T4 player has 17 cells");
            check(count(`BOARD_AI, `CELL_SHIP) == 17, "T4 AI has 17 cells");
            for (i = 0; i < d; i = i + 1)
                check(cell_at(`BOARD_PLAYER, 0, 2 * i) == `CELL_SHIP, "T4 manual ship kept");
        end

        // T5: KEY[1] around a cursor check must not write at the cursor
        for (d = 0; d <= 3; d = d + 1) begin
            reset_dut; start_game(1'b0);
            @(negedge i_clk);
            i_cursor_x = 4'd3; i_cursor_y = 4'd7;
            if (d == 0) i_func_pulse = 1'b1;
            else begin
                tick(d);
                i_func_pulse = 1'b1;
            end
            tick(1);
            i_func_pulse = 1'b0;
            tick(1);
            chk_after = 0; got_first = 1'b0; first_was_sampled = 1'b0;
            wait_state(`S_PLAYER_TURN, 20000);
            check(got_first && first_was_sampled, "T5 first ship comes from a random sample");
        end

        // T5b: KEY[1] while a manual ship is being written
        reset_dut; start_game(1'b0);
        move_to(4'd0, 4'd0); tick(12);
        press(1'b1, 1'b0);
        press(1'b0, 1'b1);
        wait_state(`S_PLAYER_TURN, 20000);
        tick(2);
        check(count(`BOARD_PLAYER, `CELL_SHIP) == 17, "T5b request not lost, 17 cells");
        for (i = 0; i < 5; i = i + 1)
            check(cell_at(`BOARD_PLAYER, i, 0) == `CELL_SHIP, "T5b manual ship intact");

        // T6: KEY[0] has priority over KEY[1]
        reset_dut; start_game(1'b0);
        move_to(4'd0, 4'd0); tick(12);
        press(1'b1, 1'b1);
        tick(100);
        check(o_game_state == `S_PLACE_PLAYER, "T6 placement: stays in PLACE_PLAYER");
        check(count(`BOARD_PLAYER, `CELL_SHIP) == 5, "T6 placement: only the manual ship");
        to_player_turn;
        clear_board(`BOARD_AI);
        ai_aim(`CELL_EMPTY);
        move_to(4'd5, 4'd5);
        seen = 16'd0;
        press(1'b1, 1'b1);
        finish_round;
        check(o_skill_type == `SKILL_NONE, "T6 turn: mode unchanged");
        check(cell_at(`BOARD_AI, 5, 5) == `CELL_MISS, "T6 turn: shot fired");

        // T7: normal fire, refire, charging and stock limit
        to_player_turn;
        clear_board(`BOARD_AI);
        set_cell(`BOARD_AI, 4'd1, 4'd1, `CELL_SHIP);
        shoot(4'd0, 4'd0);
        check(cell_at(`BOARD_AI, 0, 0) == `CELL_MISS && o_ai_hp == 17, "T7 miss");
        check(o_skill_charge == 2'd1, "T7 charge 1");
        shoot(4'd1, 4'd1);
        check(cell_at(`BOARD_AI, 1, 1) == `CELL_HIT && o_ai_hp == 16, "T7 hit");
        check(o_skill_charge == 2'd2, "T7 charge 2");
        wr0 = wr_total; seen = 16'd0;
        press(1'b1, 1'b0); tick(20);
        move_to(4'd0, 4'd0);
        press(1'b1, 1'b0); tick(20);
        check(o_game_state == `S_PLAYER_TURN && wr_total == wr0, "T7 refire ignored");
        check(o_skill_charge == 2'd2 && o_ai_hp == 16, "T7 refire: no charge, no damage");
        shoot(4'd2, 4'd0);
        check(o_skill_charge == 2'd3 && o_skill_stock == 2'd1, "T7 charge 3");
        shoot(4'd3, 4'd0);
        check(o_skill_charge == 2'd0 && o_skill_stock == 2'd2, "T7 4th shot gives stock");
        shoot(4'd4, 4'd0);
        check(o_skill_charge == 2'd0 && o_skill_stock == 2'd2, "T7 capped at 2");

        // T8: mode cycle
        press(1'b0, 1'b1);
        check(o_skill_type == `SKILL_CROSS, "T8 none -> cross");
        press(1'b0, 1'b1);
        check(o_skill_type == `SKILL_RADAR, "T8 cross -> radar");
        press(1'b0, 1'b1);
        check(o_skill_type == `SKILL_NONE, "T8 radar -> none");

        // T9: cross in the middle of the board
        to_player_turn;
        clear_board(`BOARD_AI);
        set_cell(`BOARD_AI, 4'd5, 4'd5, `CELL_SHIP);
        set_cell(`BOARD_AI, 4'd4, 4'd5, `CELL_SHIP);
        set_cell(`BOARD_AI, 4'd6, 4'd5, `CELL_MISS);
        select_mode(`SKILL_CROSS);
        shoot(4'd5, 4'd5);
        check(cell_at(`BOARD_AI, 5, 5) == `CELL_HIT && cell_at(`BOARD_AI, 4, 5) == `CELL_HIT,
              "T9 ships hit");
        check(cell_at(`BOARD_AI, 5, 4) == `CELL_MISS && cell_at(`BOARD_AI, 5, 6) == `CELL_MISS,
              "T9 empties missed");
        check(count(`BOARD_AI, `CELL_EMPTY) == 95, "T9 nothing outside the cross");
        check(o_ai_hp == 15, "T9 hp -2");
        check(o_skill_stock == 2'd0 && o_skill_charge == 2'd0, "T9 stock used, no charge");
        check(o_skill_type == `SKILL_NONE, "T9 back to normal");
        press(1'b0, 1'b1);
        check(o_skill_type == `SKILL_NONE, "T9 no stock: mode stays normal");

        // T10: cross at the four corners
        cross_corner(4'd0, 4'd0);
        cross_corner(4'd9, 4'd0);
        cross_corner(4'd0, 4'd9);
        cross_corner(4'd9, 4'd9);

        // T11a: only the last cell of the cross is valid
        to_player_turn;
        clear_board(`BOARD_AI);
        set_cell(`BOARD_AI, 4'd5, 4'd5, `CELL_MISS);
        set_cell(`BOARD_AI, 4'd4, 4'd5, `CELL_MISS);
        set_cell(`BOARD_AI, 4'd6, 4'd5, `CELL_MISS);
        set_cell(`BOARD_AI, 4'd5, 4'd4, `CELL_MISS);
        set_cell(`BOARD_AI, 4'd5, 4'd6, `CELL_SHIP);
        select_mode(`SKILL_CROSS);
        shoot(4'd5, 4'd5);
        check(cell_at(`BOARD_AI, 5, 6) == `CELL_HIT && o_ai_hp == 16, "T11a last cell hit");
        check(o_skill_stock == 2'd0, "T11a counts as used");

        // T11b/c: all 5 cells invalid (middle, then corner ending on a skipped cell)
        for (d = 0; d < 2; d = d + 1) begin
            to_player_turn;
            clear_board(`BOARD_AI);
            qx = (d == 0) ? 4'd5 : 4'd9;
            qy = qx;
            set_cell(`BOARD_AI, qx, qy, `CELL_MISS);
            set_cell(`BOARD_AI, qx - 4'd1, qy, `CELL_MISS);
            set_cell(`BOARD_AI, qx, qy - 4'd1, `CELL_MISS);
            if (d == 0) begin
                set_cell(`BOARD_AI, qx + 4'd1, qy, `CELL_MISS);
                set_cell(`BOARD_AI, qx, qy + 4'd1, `CELL_MISS);
            end
            select_mode(`SKILL_CROSS);
            move_to(qx, qy);
            wr0 = wr_total; req0 = ai_req_total; seen = 16'd0;
            press(1'b1, 1'b0);
            tick(40);
            check(seen[`S_SKILL_EXEC] && o_game_state == `S_PLAYER_TURN,
                  "T11 all invalid returns to PLAYER_TURN");
            check(o_skill_stock == 2'd1, "T11 stock refunded");
            check(wr_total == wr0 && ai_req_total == req0, "T11 no write, no AI turn");
        end

        // T12: radar counts only undamaged ship cells, writes nothing
        to_player_turn;
        clear_board(`BOARD_AI);
        set_cell(`BOARD_AI, 4'd4, 4'd4, `CELL_SHIP);
        set_cell(`BOARD_AI, 4'd6, 4'd4, `CELL_SHIP);
        set_cell(`BOARD_AI, 4'd5, 4'd6, `CELL_SHIP);
        set_cell(`BOARD_AI, 4'd5, 4'd5, `CELL_HIT);
        set_cell(`BOARD_AI, 4'd7, 4'd5, `CELL_SHIP);   // outside 3x3
        set_cell(`BOARD_AI, 4'd1, 4'd1, `CELL_SHIP);
        select_mode(`SKILL_RADAR);
        wr0 = wr_total;
        shoot(4'd5, 4'd5);
        check(o_radar_valid && o_radar_count == 4'd3, "T12 radar count 3");
        check(wr_total - wr0 == 1, "T12 only the AI wrote");
        check(o_ai_hp == 17 && o_skill_stock == 2'd0, "T12 no damage, stock used");
        check(o_skill_type == `SKILL_NONE, "T12 back to normal");
        press(1'b0, 1'b1);
        check(!o_radar_valid, "T12 KEY[1] clears radar result");

        // recharge, then radar again: count must not accumulate
        for (i = 0; i < 4; i = i + 1) shoot(i, 9);
        check(o_skill_stock == 2'd1, "T12 recharged");
        select_mode(`SKILL_RADAR);
        shoot(4'd0, 4'd0);
        check(o_radar_valid && o_radar_count == 4'd1, "T12 corner radar count 1");
        move_to(4'd9, 4'd8);
        ai_aim(`CELL_EMPTY);
        seen = 16'd0;
        press(1'b1, 1'b0);
        check(!o_radar_valid, "T12 KEY[0] clears radar result");
        finish_round;

        // T13: AI delay, AI hit, AI retry on an already fired cell
        to_player_turn;
        clear_board(`BOARD_AI);
        ai_aim(`CELL_SHIP);
        move_to(4'd0, 4'd0); seen = 16'd0;
        press(1'b1, 1'b0); finish_round;
        check(last_delay == SIM_AI_DELAY, "T13 AI delay cycles");
        check(cell_at(`BOARD_PLAYER, 0, 0) == `CELL_HIT && o_player_hp == 16, "T13 AI hit");
        ai_x = 4'd0; ai_y = 4'd0; ai_next_x = 4'd9; ai_next_y = 4'd9;
        req0 = ai_req_total;
        move_to(4'd1, 4'd0); seen = 16'd0;
        press(1'b1, 1'b0); finish_round;
        check(ai_req_total - req0 == 2, "T13 AI asked again");
        check(cell_at(`BOARD_PLAYER, 9, 9) == `CELL_MISS && o_player_hp == 16, "T13 AI miss");

        // T14: player wins with normal shots
        to_player_turn;
        load_ai_fleet;
        for (i = 0; i < 17; i = i + 1) shoot(i % 10, 2 * (i / 10));
        check(o_game_state == `S_GAME_OVER, "T14 game over");
        check(o_winner == `WIN_PLAYER && o_ai_hp == 0, "T14 player wins");
        wr0 = wr_total; tick(20);
        check(wr_total == wr0, "T14 locked");
        press(1'b0, 1'b1); tick(3);
        check(o_game_state == `S_IDLE, "T14 KEY[1] -> IDLE");

        // T15: last cell sunk by cross strike
        to_player_turn;
        load_ai_fleet;
        for (i = 0; i < 16; i = i + 1) shoot(i % 10, 2 * (i / 10));
        select_mode(`SKILL_CROSS);
        move_to(4'd6, 4'd2); seen = 16'd0;
        press(1'b1, 1'b0);
        wait_state(`S_GAME_OVER, 200);
        check(o_winner == `WIN_PLAYER && o_ai_hp == 0, "T15 cross wins");
        check(!seen[`S_AI_TURN], "T15 no AI turn after win");

        // T16: AI wins, then a new game without reset is fully initialised
        to_player_turn;
        clear_board(`BOARD_AI);
        for (i = 0; i < 17; i = i + 1) begin
            ai_aim(`CELL_SHIP);
            move_to(i % 10, i / 10); seen = 16'd0;
            press(1'b1, 1'b0);
            finish_round;
        end
        check(o_game_state == `S_GAME_OVER, "T16 game over");
        check(o_winner == `WIN_AI && o_player_hp == 0, "T16 AI wins");
        press(1'b1, 1'b0); tick(5);
        check(o_game_state == `S_IDLE, "T16 KEY[0] -> IDLE");
        check(o_player_hp == `TOTAL_HP && o_ai_hp == `TOTAL_HP && o_winner == `WIN_NONE,
              "T16 hp and winner reset");
        check(o_skill_stock == 2'd1 && o_skill_charge == 2'd0 && !o_radar_valid,
              "T16 skills reset");
        check(count(`BOARD_PLAYER, `CELL_EMPTY) == 100 && count(`BOARD_AI, `CELL_EMPTY) == 100,
              "T16 boards cleared");

        tick(5);
        if (err_cnt == 0) $display("[PASS] tb_main_fsm completed with 0 errors.");
        else              $display("[FAIL] tb_main_fsm failed with %0d errors.", err_cnt);
        $finish;
    end

endmodule
