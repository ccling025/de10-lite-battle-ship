// ============================================================================
// File        : tb/tb_input_ctrl.v
// DUT         : input_ctrl
// Owner       : Member 1
// Description : Unit testbench for input_ctrl (SW/KEY/D-pad sync, SW[9] reset,
//               0~9 coordinate clamping, orientation, D-pad cursor move,
//               debounce & 1-cycle pulse).
// ============================================================================
`timescale 1ns / 1ps
`include "battleship_defs.vh"

module tb_input_ctrl;

    // 模擬縮短防彈跳週期（實板預設 500_000）
    localparam integer SIM_DEBOUNCE = 5;
    localparam integer CLK_PERIOD   = 20; // 50 MHz

    // D-pad bit index (i_dpad_n = {Right, Left, Down, Up})
    localparam integer UP    = 0;
    localparam integer DOWN  = 1;
    localparam integer LEFT  = 2;
    localparam integer RIGHT = 3;

    // DUT Inputs
    reg        i_clk;
    reg  [9:0] i_sw;
    reg  [1:0] i_key_n;
    reg  [3:0] i_dpad_n;

    // DUT Outputs
    wire       o_rst_n;
    wire [3:0] o_cursor_x;
    wire [3:0] o_cursor_y;
    wire       o_orient;
    wire       o_confirm_pulse;
    wire       o_func_pulse;

    integer err_cnt;
    integer confirm_pulse_count;
    integer func_pulse_count;
    integer k10;

    // DUT Instantiation
    input_ctrl #(
        .DEBOUNCE_CYCLES (SIM_DEBOUNCE)
    ) u_dut (
        .i_clk           (i_clk),
        .i_sw            (i_sw),
        .i_key_n         (i_key_n),
        .i_dpad_n        (i_dpad_n),
        .o_rst_n         (o_rst_n),
        .o_cursor_x      (o_cursor_x),
        .o_cursor_y      (o_cursor_y),
        .o_orient        (o_orient),
        .o_confirm_pulse (o_confirm_pulse),
        .o_func_pulse    (o_func_pulse)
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
            i_sw[3:0] = x_in;
            i_sw[7:4] = y_in;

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
            i_dpad_n[btn] = 1'b0;   // press (Active-Low)
            wait_clks(hold_clks);

            i_dpad_n[btn] = 1'b1;   // release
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
        err_cnt  = 0;
        i_sw     = 10'b1_0_0101_0011;   // SW[9]=1 reset, Y=5, X=3
        i_key_n  = 2'b11;               // Active-Low, unpressed
        i_dpad_n = 4'b1111;             // Active-Low, unpressed
        confirm_pulse_count = 0;
        func_pulse_count = 0;

        wait_clks(5);
        i_sw[9] = 1'b0;                 // Release reset
        wait_clks(20);                  // wait power-on reset

        // TODO (Member 1): 補齊以下測資與自動檢查
        // [Case 1] SW[9] 同步重置：拉高 SW[9] 後 o_rst_n 應於 2~3 拍內變為 0
        // [Case 2] 座標鉗制 0~9：測試 SW[3:0] / SW[7:4] 輸入 0, 9, 10, 15（超過 9 須鎖在 9）
        // [Case 3] 方向同步：切換 SW[8] 確認 o_orient 正確跟隨
        // [Case 4] 彈跳雜訊濾除：KEY[0] 拉低少於 SIM_DEBOUNCE 拍，確認不觸發 o_confirm_pulse
        // [Case 5] 長按單週期脈衝：KEY[0] 與 KEY[1] 持續拉低 20 拍，確認各只產生剛好 1 拍 Pulse

        //case 1
        $display("\n[TEST] Case 1: Reset Synchronizer");

        i_sw[9] = 1'b1;
        wait_clks(2);

        if (o_rst_n !== 1'b0) begin
            wait_clks(1);

            if (o_rst_n !== 1'b0) begin
                $display("[FAIL] SW[9] Reset");
                err_cnt = err_cnt + 1;
            end
            else begin
                $display("[PASS] SW[9] Reset (3 cycles)");
            end
        end
        else begin
            $display("[PASS] SW[9] Reset (2 cycles)");
        end

        wait_clks(2);

        if ((o_cursor_x !== 4'd0) || (o_cursor_y !== 4'd0)) begin
            $display("[FAIL] Cursor during Reset: X=%0d Y=%0d",
                     o_cursor_x, o_cursor_y);
            err_cnt = err_cnt + 1;
        end
        else begin
            $display("[PASS] Cursor during Reset = (0,0)");
        end

        i_sw[9] = 1'b0;
        wait_clks(4);

        if (o_rst_n !== 1'b1) begin
            $display("[FAIL] Reset Release");
            err_cnt = err_cnt + 1;
        end
        else begin
            $display("[PASS] Reset Release");
        end

        wait_clks(2);

        if ((o_cursor_x !== 4'd3) || (o_cursor_y !== 4'd5)) begin
            $display("[FAIL] Cursor after Reset: X=%0d Y=%0d",
                     o_cursor_x, o_cursor_y);
            err_cnt = err_cnt + 1;
        end
        else begin
            $display("[PASS] Cursor after Reset loads SW (X=3 Y=5)");
        end

        //case 2
        $display("\n[TEST] Case 2: Coordinate Clamp");

        check_coords(4'd0,  4'd0, 4'd0, 4'd0);
        check_coords(4'd9,  4'd9, 4'd9, 4'd9);
        check_coords(4'd10, 4'd15, 4'd9, 4'd9);
        check_coords(4'd15, 4'd10, 4'd9, 4'd9);

        //case 3
        $display("\n[TEST] Case 3: Orientation");

        i_sw[8] = 1'b0;
        wait_clks(4);

        if (o_orient !== 1'b0) begin
            $display("[FAIL] Orientation Horizontal");
            err_cnt = err_cnt + 1;
        end
        else begin
            $display("[PASS] Orientation Horizontal");
        end

        i_sw[8] = 1'b1;
        wait_clks(4);

        if (o_orient !== 1'b1) begin
            $display("[FAIL] Orientation Vertical");
            err_cnt = err_cnt + 1;
        end
        else begin
            $display("[PASS] Orientation Vertical");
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

        //case 9
        $display("\n[TEST] Case 9: D-pad Opposite Keys Together");

        check_coords(4'd5, 4'd5, 4'd5, 4'd5);

        i_dpad_n[LEFT]  = 1'b0;
        i_dpad_n[RIGHT] = 1'b0;
        i_dpad_n[UP]    = 1'b0;
        i_dpad_n[DOWN]  = 1'b0;
        wait_clks(20);
        i_dpad_n = 4'b1111;
        wait_clks(20);

        if ((o_cursor_x !== 4'd5) || (o_cursor_y !== 4'd5)) begin
            $display("[FAIL] Opposite Keys: X=%0d Y=%0d",
                     o_cursor_x, o_cursor_y);
            err_cnt = err_cnt + 1;
        end
        else begin
            $display("[PASS] Opposite Keys: no move (X=5 Y=5)");
        end

                //case 10
        $display("\n[TEST] Case 10: SW Overrides D-pad");

        check_coords(4'd0, 4'd0, 4'd0, 4'd0);   // SW all 0 -> (0,0)

        // D-pad: Right x5, Down x5 -> (5,5)
        for (k10 = 0; k10 < 5; k10 = k10 + 1) begin
            i_dpad_n[RIGHT] = 1'b0; wait_clks(20);
            i_dpad_n[RIGHT] = 1'b1; wait_clks(20);
            i_dpad_n[DOWN]  = 1'b0; wait_clks(20);
            i_dpad_n[DOWN]  = 1'b1; wait_clks(20);
        end

        if ((o_cursor_x !== 4'd5) || (o_cursor_y !== 4'd5)) begin
            $display("[FAIL] D-pad to (5,5): X=%0d Y=%0d",
                     o_cursor_x, o_cursor_y);
            err_cnt = err_cnt + 1;
        end
        else begin
            $display("[PASS] D-pad to (5,5)");
        end

        i_sw[1] = 1'b1;                         // flip SW1 -> SW = (2,0)
        wait_clks(4);

        if ((o_cursor_x !== 4'd2) || (o_cursor_y !== 4'd0)) begin
            $display("[FAIL] Flip SW1: X=%0d Y=%0d (expect X=2 Y=0)",
                     o_cursor_x, o_cursor_y);
            err_cnt = err_cnt + 1;
        end
        else begin
            $display("[PASS] Flip SW1: jump to SW (X=2 Y=0)");
        end

        i_sw[4] = 1'b1;                         // flip SW4 -> SW = (2,1)
        wait_clks(4);

        if ((o_cursor_x !== 4'd2) || (o_cursor_y !== 4'd1)) begin
            $display("[FAIL] Flip SW4: X=%0d Y=%0d (expect X=2 Y=1)",
                     o_cursor_x, o_cursor_y);
            err_cnt = err_cnt + 1;
        end
        else begin
            $display("[PASS] Flip SW4: jump to SW (X=2 Y=1)");
        end

        wait_clks(10);
        if (err_cnt == 0)
            $display("[PASS] tb_input_ctrl completed with 0 errors.");
        else
            $display("[FAIL] tb_input_ctrl failed with %0d errors.", err_cnt);
        $finish;
    end

endmodule