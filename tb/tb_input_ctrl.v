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

    // DUT Inputs
    reg        i_clk;
    reg  [9:0] i_sw;
    reg  [1:0] i_key_n;

    // DUT Outputs
    wire       o_rst_n;
    wire [3:0] o_cursor_x;
    wire [3:0] o_cursor_y;
    wire       o_orient;
    wire       o_confirm_pulse;
    wire       o_func_pulse;

    integer err_cnt;

    // DUT Instantiation
    input_ctrl #(
        .DEBOUNCE_CYCLES (SIM_DEBOUNCE)
    ) u_dut (
        .i_clk           (i_clk),
        .i_sw            (i_sw),
        .i_key_n         (i_key_n),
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

    // Helper Task: Wait N clocks
    task wait_clks;
        input integer n;
        integer k;
        begin
            for (k = 0; k < n; k = k + 1) @(posedge i_clk);
        end
    endtask

    // Test Stimulus
    initial begin
        err_cnt = 0;
        i_sw    = 10'b1_0_0000_0000; // SW[9]=1 -> Reset active
        i_key_n = 2'b11;             // Active-Low, unpressed

        wait_clks(5);
        i_sw[9] = 1'b0;              // Release reset
        wait_clks(5);

        // TODO (Member 1): 補齊以下測資與自動檢查
        // [Case 1] SW[9] 同步重置：拉高 SW[9] 後 o_rst_n 應於 2~3 拍內變為 0
        // [Case 2] 座標鉗制 0~9：測試 SW[3:0] / SW[7:4] 輸入 0, 9, 10, 15（超過 9 須鎖在 9）
        // [Case 3] 方向同步：切換 SW[8] 確認 o_orient 正確跟隨
        // [Case 4] 彈跳雜訊濾除：KEY[0] 拉低少於 SIM_DEBOUNCE 拍，確認不觸發 o_confirm_pulse
        // [Case 5] 長按單週期脈衝：KEY[0] 與 KEY[1] 持續拉低 20 拍，確認各只產生剛好 1 拍 Pulse

        wait_clks(10);
        if (err_cnt == 0)
            $display("[PASS] tb_input_ctrl completed with 0 errors.");
        else
            $display("[FAIL] tb_input_ctrl failed with %0d errors.", err_cnt);
        $finish;
    end

endmodule