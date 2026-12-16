// ============================================================================
// File        : tb/tb_ship_checker.v
// DUT         : ship_checker
// Owner       : Member 3
// Description : Unit testbench for ship_checker with built-in mock board_mem.
// ============================================================================

`timescale 1ns / 1ps
`include "battleship_defs.vh"

module tb_ship_checker;

    localparam integer CLK_PERIOD = 20;

    // =========================================================
    // 1. DUT Inputs
    // =========================================================

    reg        i_clk;
    reg        i_rst_n;
    reg        i_chk_start;
    reg        i_chk_board_sel;
    reg  [3:0] i_chk_x;
    reg  [3:0] i_chk_y;
    reg        i_chk_orient;
    reg  [2:0] i_chk_ship_idx;

    wire [1:0] i_rd_chk_data;


    // =========================================================
    // 2. DUT Outputs
    // =========================================================

    wire       o_rd_chk_board_sel;
    wire [3:0] o_rd_chk_x;
    wire [3:0] o_rd_chk_y;

    wire       o_chk_done;
    wire       o_chk_valid;


    // =========================================================
    // 3. Mock Board Memory
    // =========================================================

    reg [1:0] mock_board [0:1][0:9][0:9];

    assign i_rd_chk_data =
        (o_rd_chk_x < 4'd10 && o_rd_chk_y < 4'd10) ?
        mock_board[o_rd_chk_board_sel][o_rd_chk_y][o_rd_chk_x] :
        `CELL_EMPTY;


    // =========================================================
    // 4. Test Variables
    // =========================================================

    integer err_cnt;
    integer b, x, y;

    reg last_result;


    // =========================================================
    // 5. DUT Instantiation
    // =========================================================

    ship_checker u_dut (
        .i_clk              (i_clk),
        .i_rst_n            (i_rst_n),

        .i_chk_start        (i_chk_start),
        .i_chk_board_sel    (i_chk_board_sel),
        .i_chk_x            (i_chk_x),
        .i_chk_y            (i_chk_y),
        .i_chk_orient       (i_chk_orient),
        .i_chk_ship_idx     (i_chk_ship_idx),

        .i_rd_chk_data      (i_rd_chk_data),

        .o_rd_chk_board_sel (o_rd_chk_board_sel),
        .o_rd_chk_x         (o_rd_chk_x),
        .o_rd_chk_y         (o_rd_chk_y),

        .o_chk_done         (o_chk_done),
        .o_chk_valid        (o_chk_valid)
    );


    // =========================================================
    // 6. Clock Generator
    // =========================================================

    initial i_clk = 1'b0;

    always #(CLK_PERIOD / 2)
        i_clk = ~i_clk;


    // =========================================================
    // 7. Waveform Dump
    // =========================================================

    initial begin
        $dumpfile("tb_ship_checker.vcd");
        $dumpvars(0, tb_ship_checker);
    end


    // =========================================================
    // 8. Task: Run One Check
    // =========================================================

    task run_check;

        input       board_sel;
        input [3:0] sx;
        input [3:0] sy;
        input       orient;
        input [2:0] ship_idx;

        integer cyc;

        begin

            @(negedge i_clk);

            i_chk_board_sel = board_sel;
            i_chk_x         = sx;
            i_chk_y         = sy;
            i_chk_orient    = orient;
            i_chk_ship_idx  = ship_idx;

            i_chk_start = 1'b1;

            @(posedge i_clk);

            @(negedge i_clk);

            i_chk_start = 1'b0;

            cyc = 0;

            while (o_chk_done !== 1'b1 && cyc < 30) begin

                @(negedge i_clk);

                cyc = cyc + 1;

            end

            if (o_chk_done !== 1'b1) begin

                $display("[ERROR] Timeout waiting for o_chk_done!");

                err_cnt = err_cnt + 1;

                last_result = 1'b0;

            end else begin

                last_result = o_chk_valid;

                @(posedge i_clk);

                @(negedge i_clk);

                if (o_chk_done !== 1'b0) begin

                    $display("[ERROR] o_chk_done is not a 1-cycle pulse!");

                    err_cnt = err_cnt + 1;

                end

            end

        end

    endtask


    // =========================================================
    // 9. Task: Check Expected Result
    // =========================================================

    task check_case;

        input       board_sel;
        input [3:0] sx;
        input [3:0] sy;
        input       orient;
        input [2:0] ship_idx;
        input       expected_valid;
        input integer case_id;

        begin

            run_check(
                board_sel,
                sx,
                sy,
                orient,
                ship_idx
            );

            if (last_result !== expected_valid) begin

                $display(
                    "[ERROR] Case %0d: Expected %b, Got %b",
                    case_id,
                    expected_valid,
                    last_result
                );

                err_cnt = err_cnt + 1;

            end else begin

                $display(
                    "[PASS] Case %0d",
                    case_id
                );

            end

        end

    endtask


    // =========================================================
    // 10. Test: Input Latching & Done Pulse
    // =========================================================

    task test_latch_and_pulse;

        integer expected_x;
        integer cyc;

        begin

            @(negedge i_clk);

            i_chk_board_sel = `BOARD_PLAYER;
            i_chk_x         = 4'd1;
            i_chk_y         = 4'd4;
            i_chk_orient    = `ORIENT_H;
            i_chk_ship_idx  = 3'd0;

            i_chk_start = 1'b1;

            @(posedge i_clk);

            @(negedge i_clk);

            i_chk_start = 1'b0;

            // Change inputs during scanning

            i_chk_board_sel = `BOARD_AI;
            i_chk_x         = 4'd8;
            i_chk_y         = 4'd8;
            i_chk_orient    = `ORIENT_V;
            i_chk_ship_idx  = 3'd4;


            // Check latched starting address

            if (
                o_rd_chk_board_sel !== `BOARD_PLAYER ||
                o_rd_chk_x !== 4'd1 ||
                o_rd_chk_y !== 4'd4
            ) begin

                $display("[ERROR] Initial inputs were not latched!");

                err_cnt = err_cnt + 1;

            end


            // Check horizontal scanning coordinates

            for (
                expected_x = 2;
                expected_x <= 5;
                expected_x = expected_x + 1
            ) begin

                @(negedge i_clk);

                if (
                    o_rd_chk_board_sel !== `BOARD_PLAYER ||
                    o_rd_chk_x !== expected_x[3:0] ||
                    o_rd_chk_y !== 4'd4
                ) begin

                    $display(
                        "[ERROR] Latching/scan error at X=%0d",
                        expected_x
                    );

                    err_cnt = err_cnt + 1;

                end

            end


            // Wait for completion

            cyc = 0;

            while (o_chk_done !== 1'b1 && cyc < 10) begin

                @(negedge i_clk);

                cyc = cyc + 1;

            end


            if (o_chk_done !== 1'b1) begin

                $display("[ERROR] Latch test timeout!");

                err_cnt = err_cnt + 1;

            end else if (o_chk_valid !== 1'b1) begin

                $display("[ERROR] Latch test result incorrect!");

                err_cnt = err_cnt + 1;

            end else begin

                $display("[PASS] Input Latching");

            end


            // Verify done pulse returns to zero

            @(posedge i_clk);

            @(negedge i_clk);

            if (o_chk_done !== 1'b0) begin

                $display("[ERROR] Done pulse width incorrect!");

                err_cnt = err_cnt + 1;

            end else begin

                $display("[PASS] Done Pulse");

            end


            // Verify valid result is held

            if (o_chk_valid !== 1'b1) begin

                $display("[ERROR] Result was not held!");

                err_cnt = err_cnt + 1;

            end

        end

    endtask


    // =========================================================
    // 11. Main Test Sequence
    // =========================================================

    initial begin

        err_cnt         = 0;

        i_rst_n         = 1'b0;

        i_chk_start     = 1'b0;
        i_chk_board_sel = `BOARD_PLAYER;
        i_chk_x         = 4'd0;
        i_chk_y         = 4'd0;
        i_chk_orient    = `ORIENT_H;
        i_chk_ship_idx  = 3'd0;

        last_result = 1'b0;


        // Initialize both boards to EMPTY

        for (b = 0; b < 2; b = b + 1) begin

            for (y = 0; y < 10; y = y + 1) begin

                for (x = 0; x < 10; x = x + 1) begin

                    mock_board[b][y][x] = `CELL_EMPTY;

                end

            end

        end


        // Reset

        repeat (3) @(posedge i_clk);

        @(negedge i_clk);

        i_rst_n = 1'b1;

        @(posedge i_clk);


        // =====================================================
        // CASE 1: Horizontal Boundary Check
        // =====================================================

        $display("");
        $display("===== CASE 1: Horizontal Boundary =====");

        // Ship 0: Length 5

        check_case(`BOARD_PLAYER, 4'd5, 4'd0, `ORIENT_H, 3'd0, 1'b1, 1);
        check_case(`BOARD_PLAYER, 4'd6, 4'd0, `ORIENT_H, 3'd0, 1'b0, 2);

        // Ship 1: Length 4

        check_case(`BOARD_PLAYER, 4'd6, 4'd0, `ORIENT_H, 3'd1, 1'b1, 3);
        check_case(`BOARD_PLAYER, 4'd7, 4'd0, `ORIENT_H, 3'd1, 1'b0, 4);

        // Ship 2: Length 3

        check_case(`BOARD_PLAYER, 4'd7, 4'd0, `ORIENT_H, 3'd2, 1'b1, 5);
        check_case(`BOARD_PLAYER, 4'd8, 4'd0, `ORIENT_H, 3'd2, 1'b0, 6);

        // Ship 3: Length 3

        check_case(`BOARD_PLAYER, 4'd7, 4'd0, `ORIENT_H, 3'd3, 1'b1, 7);
        check_case(`BOARD_PLAYER, 4'd8, 4'd0, `ORIENT_H, 3'd3, 1'b0, 8);

        // Ship 4: Length 2

        check_case(`BOARD_PLAYER, 4'd8, 4'd0, `ORIENT_H, 3'd4, 1'b1, 9);
        check_case(`BOARD_PLAYER, 4'd9, 4'd0, `ORIENT_H, 3'd4, 1'b0, 10);

        // Invalid ship index

        check_case(`BOARD_PLAYER, 4'd0, 4'd0, `ORIENT_H, 3'd5, 1'b0, 11);


        // =====================================================
        // CASE 2: Vertical Boundary Check
        // =====================================================

        $display("");
        $display("===== CASE 2: Vertical Boundary =====");

        check_case(`BOARD_PLAYER, 4'd0, 4'd5, `ORIENT_V, 3'd0, 1'b1, 12);
        check_case(`BOARD_PLAYER, 4'd0, 4'd6, `ORIENT_V, 3'd0, 1'b0, 13);

        check_case(`BOARD_PLAYER, 4'd0, 4'd6, `ORIENT_V, 3'd1, 1'b1, 14);
        check_case(`BOARD_PLAYER, 4'd0, 4'd7, `ORIENT_V, 3'd1, 1'b0, 15);

        check_case(`BOARD_PLAYER, 4'd0, 4'd7, `ORIENT_V, 3'd2, 1'b1, 16);
        check_case(`BOARD_PLAYER, 4'd0, 4'd8, `ORIENT_V, 3'd2, 1'b0, 17);

        check_case(`BOARD_PLAYER, 4'd0, 4'd7, `ORIENT_V, 3'd3, 1'b1, 18);
        check_case(`BOARD_PLAYER, 4'd0, 4'd8, `ORIENT_V, 3'd3, 1'b0, 19);

        check_case(`BOARD_PLAYER, 4'd0, 4'd8, `ORIENT_V, 3'd4, 1'b1, 20);
        check_case(`BOARD_PLAYER, 4'd0, 4'd9, `ORIENT_V, 3'd4, 1'b0, 21);


        // =====================================================
        // CASE 3: Overlap Check
        // =====================================================

        $display("");
        $display("===== CASE 3: Overlap Check =====");


        // Collision at starting cell

        mock_board[`BOARD_PLAYER][1][1] = `CELL_SHIP;

        check_case(`BOARD_PLAYER, 4'd1, 4'd1, `ORIENT_H, 3'd0, 1'b0, 22);

        mock_board[`BOARD_PLAYER][1][1] = `CELL_EMPTY;


        // Collision at middle cell

        mock_board[`BOARD_PLAYER][1][3] = `CELL_SHIP;

        check_case(`BOARD_PLAYER, 4'd1, 4'd1, `ORIENT_H, 3'd0, 1'b0, 23);

        mock_board[`BOARD_PLAYER][1][3] = `CELL_EMPTY;


        // Collision at ending cell

        mock_board[`BOARD_PLAYER][1][5] = `CELL_SHIP;

        check_case(`BOARD_PLAYER, 4'd1, 4'd1, `ORIENT_H, 3'd0, 1'b0, 24);

        mock_board[`BOARD_PLAYER][1][5] = `CELL_EMPTY;


        // Vertical middle collision

        mock_board[`BOARD_PLAYER][3][1] = `CELL_SHIP;

        check_case(`BOARD_PLAYER, 4'd1, 4'd1, `ORIENT_V, 3'd0, 1'b0, 25);

        mock_board[`BOARD_PLAYER][3][1] = `CELL_EMPTY;


        // =====================================================
        // CASE 4: Board Isolation
        // =====================================================

        $display("");
        $display("===== CASE 4: Board Isolation =====");

        // Only PLAYER board has a ship at (2,2)

        mock_board[`BOARD_PLAYER][2][2] = `CELL_SHIP;


        // AI board should still be empty

        check_case(`BOARD_AI, 4'd2, 4'd2, `ORIENT_H, 3'd4, 1'b1, 26);


        // PLAYER board should detect collision

        check_case(`BOARD_PLAYER, 4'd2, 4'd2, `ORIENT_H, 3'd4, 1'b0, 27);


        mock_board[`BOARD_PLAYER][2][2] = `CELL_EMPTY;


        // =====================================================
        // CASE 5: Input Latching & Pulse
        // =====================================================

        $display("");
        $display("===== CASE 5: Input Latching & Pulse =====");

        test_latch_and_pulse;


        // =====================================================
        // FINAL RESULT
        // =====================================================

        repeat (3) @(posedge i_clk);

        $display("");

        if (err_cnt == 0)

            $display("[PASS] tb_ship_checker completed with 0 errors.");

        else

            $display("[FAIL] tb_ship_checker failed with %0d errors.", err_cnt);

        $finish;

    end

endmodule