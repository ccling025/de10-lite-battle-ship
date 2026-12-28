// ============================================================================
// File        : tb/tb_input_ctrl.v
// DUT         : input_ctrl
// Owner       : Member 1
// Description : Unit testbench for input_ctrl (SW/KEY sync, SW[9] reset,
//               0~9 coordinate clamping, debounce & 1-cycle pulse).
// ============================================================================
`timescale 1ns / 1ps
`include "battleship_defs.vh"

module tb_input_ctrl;

    // 模擬縮短防彈跳週期（實板預設 500_000）
    localparam integer SIM_DEBOUNCE = 5;
    localparam integer CLK_PERIOD   = 20; // 50 MHz

    // D-pad bit index (i_gpio_dpad)
    localparam integer UP    = 0;
    localparam integer DOWN  = 1;
    localparam integer LEFT  = 2;
    localparam integer RIGHT = 3;

    // DUT Inputs
    reg        i_clk;
    reg        i_rst_n;
    reg  [1:0] i_key_n;
    reg  [7:0] i_sw_coord;
    reg  [3:0] i_gpio_dpad;
    reg        i_sw_ai_mode;

    // DUT Outputs
    wire [3:0] o_cursor_x;
    wire [3:0] o_cursor_y;
    wire       o_confirm_pulse;
    wire       o_func_pulse;
    wire       o_ai_mode;

    integer err_cnt;
    integer confirm_pulse_count;
    integer func_pulse_count;

    // DUT Instantiation
    input_ctrl #(
        .DEBOUNCE_CYCLES (SIM_DEBOUNCE)
    ) u_dut (
        .i_clk           (i_clk),
        .i_rst_n         (i_rst_n),
        .i_key_n         (i_key_n),
        .i_sw_coord      (i_sw_coord),
        .i_gpio_dpad     (i_gpio_dpad),
        .i_sw_ai_mode    (i_sw_ai_mode),
        .o_cursor_x      (o_cursor_x),
        .o_cursor_y      (o_cursor_y),
        .o_confirm_pulse (o_confirm_pulse),
        .o_func_pulse    (o_func_pulse),
        .o_ai_mode       (o_ai_mode)
    );

    // 50 MHz Clock
    initial i_clk = 1'b0;
    always #(CLK_PERIOD / 2) i_clk = ~i_clk;

    // Waveform Dump
    initial begin
        $dumpfile("tb_input_ctrl.vcd");
        $dumpvars(0, tb_input_ctrl);
    end

    // Count output pulse cycles
    always @(negedge i_clk) begin

        if (o_confirm_pulse === 1'b1)
            confirm_pulse_count = confirm_pulse_count + 1;

        if (o_func_pulse === 1'b1)
            func_pulse_count = func_pulse_count + 1;

    end

    // Helper Task: Wait N clocks
    task wait_clks;
        input integer n;
        integer k;
        begin
            for (k = 0; k < n; k = k + 1) @(posedge i_clk);
            #1;
        end
    endtask

    // Helper Task: Check X/Y coordinates
    task check_coords;
        input [3:0] x_in;
        input [3:0] y_in;
        input [3:0] x_expected;
        input [3:0] y_expected;

        begin
            i_sw_coord[3:0] = x_in;
            i_sw_coord[7:4] = y_in;

            wait_clks(4);

            if ((o_cursor_x !== x_expected) ||
            (o_cursor_y !== y_expected)) begin

                $display("[FAIL] Clamp: X=%0d Y=%0d",
                     o_cursor_x, o_cursor_y);

                err_cnt = err_cnt + 1;
            end
            else begin
                $display("[PASS] Clamp: X=%0d Y=%0d",
                     o_cursor_x, o_cursor_y);
            end
        end
    endtask

    // Helper Task: Press one D-pad button, then check X/Y
    task press_dpad;
        input integer     btn;
        input integer     hold_clks;
        input [3:0]       x_expected;
        input [3:0]       y_expected;

        begin
            i_gpio_dpad[btn] = 1'b0;   // press (Active-Low)
            wait_clks(hold_clks);

            i_gpio_dpad[btn] = 1'b1;   // release
            wait_clks(20);

            if ((o_cursor_x !== x_expected) ||
            (o_cursor_y !== y_expected)) begin

                $display("[FAIL] D-pad[%0d] hold %0d: X=%0d Y=%0d (expect X=%0d Y=%0d)",
                     btn, hold_clks, o_cursor_x, o_cursor_y, x_expected, y_expected);

                err_cnt = err_cnt + 1;
            end
            else begin
                $display("[PASS] D-pad[%0d] hold %0d: X=%0d Y=%0d",
                     btn, hold_clks, o_cursor_x, o_cursor_y);
            end
        end
    endtask

    // Test Stimulus
    initial begin
        err_cnt      = 0;
        i_rst_n      = 1'b0;           // Reset active
        i_key_n      = 2'b11;          // Active-Low, unpressed
        i_gpio_dpad  = 4'b1111;        // Active-Low, unpressed
        i_sw_coord   = {4'd5, 4'd3};   // Y=5, X=3
        i_sw_ai_mode = 1'b0;
        confirm_pulse_count = 0;
        func_pulse_count = 0;

        // TODO (Member 1): 補齊以下測資與自動檢查
        // [Case 1] SW[9] 同步重置：拉高 SW[9] 後 o_rst_n 應於 2~3 拍內變為 0
        // [Case 2] 座標鉗制 0~9：測試 SW[3:0] / SW[7:4] 輸入 0, 9, 10, 15（超過 9 須鎖在 9）
        // [Case 3] 方向同步：切換 SW[8] 確認 o_orient 正確跟隨
        // [Case 4] 彈跳雜訊濾除：KEY[0] 拉低少於 SIM_DEBOUNCE 拍，確認不觸發 o_confirm_pulse
        // [Case 5] 長按單週期脈衝：KEY[0] 與 KEY[1] 持續拉低 20 拍，確認各只產生剛好 1 拍 Pulse

        //case 1
        $display("\n[TEST] Case 1: Reset");

        wait_clks(5);

        if ((o_cursor_x !== 4'd3) || (o_cursor_y !== 4'd5) ||
            (o_confirm_pulse !== 1'b0) || (o_func_pulse !== 1'b0)) begin
            $display("[FAIL] During Reset: X=%0d Y=%0d",
                     o_cursor_x, o_cursor_y);
            err_cnt = err_cnt + 1;
        end
        else begin
            $display("[PASS] During Reset: cursor loads SW (X=%0d Y=%0d), no pulse",
                     o_cursor_x, o_cursor_y);
        end

        i_rst_n = 1'b1;                // Release reset
        wait_clks(5);

        //case 2
        $display("\n[TEST] Case 2: Coordinate Clamp");

        check_coords(4'd0,  4'd0, 4'd0, 4'd0);
        check_coords(4'd9,  4'd9, 4'd9, 4'd9);
        check_coords(4'd10, 4'd15, 4'd9, 4'd9);
        check_coords(4'd15, 4'd10, 4'd9, 4'd9);

        //case 3
        $display("\n[TEST] Case 3: AI Mode");

        i_sw_ai_mode = 1'b0;
        wait_clks(4);

        if (o_ai_mode !== 1'b0) begin
            $display("[FAIL] AI Mode Random");
            err_cnt = err_cnt + 1;
        end
        else begin
            $display("[PASS] AI Mode Random");
        end

        i_sw_ai_mode = 1'b1;
        wait_clks(4);

        if (o_ai_mode !== 1'b1) begin
            $display("[FAIL] AI Mode Hunt&Target");
            err_cnt = err_cnt + 1;
        end
        else begin
            $display("[PASS] AI Mode Hunt&Target");
        end

        //case 4
         $display("\n[TEST] Case 4: Debounce Short Bounce");

        confirm_pulse_count = 0;
        func_pulse_count = 0;

        i_key_n[0] = 1'b0;
        wait_clks(2);

        i_key_n[0] = 1'b1;
        wait_clks(12);

        if ((confirm_pulse_count != 0) ||
            (o_confirm_pulse !== 1'b0)) begin

            $display("[FAIL] Debounce Short Bounce");
            err_cnt = err_cnt + 1;
        end
        else begin
            $display("[PASS] Debounce Short Bounce");
        end

        //case 5
        $display("\n[TEST] Case 5: Long Press Pulse");

        confirm_pulse_count = 0;
        func_pulse_count = 0;

        i_key_n = 2'b00;

        // Hold both buttons for 20 clocks
        wait_clks(20);

        // Release both buttons
        i_key_n = 2'b11;

        wait_clks(10);

        if (confirm_pulse_count != 1) begin
            $display("[FAIL] KEY[0] Pulse Count = %0d",
                     confirm_pulse_count);
            err_cnt = err_cnt + 1;
        end
        else begin
            $display("[PASS] KEY[0] One-cycle Pulse");
        end

        if (func_pulse_count != 1) begin
            $display("[FAIL] KEY[1] Pulse Count = %0d",
                     func_pulse_count);
            err_cnt = err_cnt + 1;
        end
        else begin
            $display("[PASS] KEY[1] One-cycle Pulse");
        end

        //case 6
        $display("\n[TEST] Case 6: D-pad Move");

        check_coords(4'd4, 4'd4, 4'd4, 4'd4);   // start from (4,4)

        press_dpad(RIGHT, 20, 4'd5, 4'd4);
        press_dpad(LEFT,  20, 4'd4, 4'd4);
        press_dpad(UP,    20, 4'd4, 4'd3);
        press_dpad(DOWN,  20, 4'd4, 4'd4);

        //case 7
        $display("\n[TEST] Case 7: D-pad Edge Clamp");

        check_coords(4'd0, 4'd0, 4'd0, 4'd0);
        press_dpad(LEFT,  20, 4'd0, 4'd0);      // stay at 0
        press_dpad(UP,    20, 4'd0, 4'd0);

        check_coords(4'd9, 4'd9, 4'd9, 4'd9);
        press_dpad(RIGHT, 20, 4'd9, 4'd9);      // stay at 9
        press_dpad(DOWN,  20, 4'd9, 4'd9);

        //case 8
        $display("\n[TEST] Case 8: D-pad Long Press & Bounce");

        check_coords(4'd2, 4'd2, 4'd2, 4'd2);
        press_dpad(RIGHT, 60, 4'd3, 4'd2);      // long press -> only 1 step
        press_dpad(RIGHT, 2,  4'd3, 4'd2);      // short bounce -> no move


        wait_clks(10);
        if (err_cnt == 0)
            $display("[PASS] tb_input_ctrl completed with 0 errors.");
        else
            $display("[FAIL] tb_input_ctrl failed with %0d errors.", err_cnt);
        $finish;
    end

endmodule