`timescale 1ns / 1ps
`include "../rtl/battleship_defs.vh"

module tb_top_battleship;

    localparam integer SIM_DEBOUNCE = 5;
    localparam integer SIM_AI_DELAY = 10;
    localparam integer CLK_PERIOD   = 20; // 50 MHz

    // Active-Low 7-Segment 預期編碼（0=亮, 1=滅，供自動比對）
    localparam [6:0] SEG_0 = 7'b100_0000;
    localparam [6:0] SEG_1 = 7'b111_1001;
    localparam [6:0] SEG_7 = 7'b111_1000;
    localparam [6:0] SEG_9 = 7'b001_0000;

    // DE10-Lite Top-Level I/O
    reg        MAX10_CLK1_50;
    reg  [9:0] SW;
    reg  [1:0] KEY;

    wire [9:0] LEDR;
    wire [6:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;
    wire       VGA_HS, VGA_VS;
    wire [3:0] VGA_R, VGA_G, VGA_B;

    integer err_cnt;
    integer fx, fy;
    reg     game_finished;

    // 1. 例化 Top Module（覆寫短延遲參數）
    top_battleship #(
        .DEBOUNCE_CYCLES (SIM_DEBOUNCE),
        .AI_DELAY_CYCLES (SIM_AI_DELAY)
    ) u_dut (
        .MAX10_CLK1_50 (MAX10_CLK1_50),
        .SW            (SW),
        .KEY           (KEY),
        .LEDR          (LEDR),
        .HEX0          (HEX0),
        .HEX1          (HEX1),
        .HEX2          (HEX2),
        .HEX3          (HEX3),
        .HEX4          (HEX4),
        .HEX5          (HEX5),
        .VGA_HS        (VGA_HS),
        .VGA_VS        (VGA_VS),
        .VGA_R         (VGA_R),
        .VGA_G         (VGA_G),
        .VGA_B         (VGA_B)
    );

    // 2. 產生 50 MHz 時脈與 VCD 波形
    initial MAX10_CLK1_50 = 1'b0;
    always #(CLK_PERIOD / 2) MAX10_CLK1_50 = ~MAX10_CLK1_50;

    initial begin
        $dumpfile("tb_top_battleship.vcd");
        $dumpvars(0, tb_top_battleship);
    end

    // 3. 封裝操作與檢核 Task
    task check_state;
        input [2:0] exp_state;
        input [127:0] label;
        begin
            if (LEDR[2:0] !== exp_state) begin
                $display("[ERROR] %0s | state got=%0d exp=%0d at %0t",
                         label, LEDR[2:0], exp_state, $time);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    task wait_for_state;
        input [2:0]   target_state;
        input integer max_cycles;
        input [127:0] label;
        integer cyc;
        begin
            cyc = 0;
            while (LEDR[2:0] !== target_state && cyc < max_cycles) begin
                @(posedge MAX10_CLK1_50);
                cyc = cyc + 1;
            end
            if (LEDR[2:0] !== target_state) begin
                $display("[ERROR] Timeout (%0s) | got=%0d exp=%0d at %0t",
                         label, LEDR[2:0], target_state, $time);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    task press_key0;
        input [3:0] x;
        input [3:0] y;
        input       orient;
        begin
            @(negedge MAX10_CLK1_50);
            SW[3:0] = x;
            SW[7:4] = y;
            SW[8]   = orient;
            repeat (15) @(posedge MAX10_CLK1_50); // 等待同步與 ship_checker 更新
            @(negedge MAX10_CLK1_50) KEY[0] = 1'b0;
            repeat (SIM_DEBOUNCE + 4) @(posedge MAX10_CLK1_50);
            @(negedge MAX10_CLK1_50) KEY[0] = 1'b1;
            repeat (SIM_DEBOUNCE + 10) @(posedge MAX10_CLK1_50);
        end
    endtask

    task press_key1;
        begin
            @(negedge MAX10_CLK1_50) KEY[1] = 1'b0;
            repeat (SIM_DEBOUNCE + 4) @(posedge MAX10_CLK1_50);
            @(negedge MAX10_CLK1_50) KEY[1] = 1'b1;
            repeat (SIM_DEBOUNCE + 10) @(posedge MAX10_CLK1_50);
        end
    endtask

    // 4. 主測試劇本
    initial begin
        err_cnt       = 0;
        game_finished = 1'b0;
        SW            = 10'b1_0_0000_0000; // SW[9]=1 觸發重置
        KEY           = 2'b11;             // Active-Low 未按下

        // [Phase 0] 重置與輸入鉗制 / HUD 基本檢核
        repeat (10) @(posedge MAX10_CLK1_50);
        @(negedge MAX10_CLK1_50) SW[9] = 1'b0; // 釋放重置
        repeat (10) @(posedge MAX10_CLK1_50);

        check_state(`S_IDLE, "After Reset");

        // 測試越界座標鉗制：SW[3:0]=15, SW[7:4]=12 -> HEX5/4 皆應顯示 9
        @(negedge MAX10_CLK1_50);
        SW[3:0] = 4'd15;
        SW[7:4] = 4'd12;
        repeat (6) @(posedge MAX10_CLK1_50);
        if (HEX5 !== SEG_9 || HEX4 !== SEG_9) begin
            $display("[ERROR] Clamp/HEX5-4 failed | HEX5=%b HEX4=%b", HEX5, HEX4);
            err_cnt = err_cnt + 1;
        end
        // 初始雙方血量應為 17（HEX3:2 與 HEX1:0 顯示 1, 7）
        if (HEX3 !== SEG_1 || HEX2 !== SEG_7 || HEX1 !== SEG_1 || HEX0 !== SEG_7) begin
            $display("[ERROR] Initial HP 17 mismatch on HEX3~0");
            err_cnt = err_cnt + 1;
        end

        // [Phase 1] 按 KEY[0] 離開 S_IDLE -> S_PLACE_PLAYER
        press_key0(4'd0, 4'd0, `ORIENT_H);
        check_state(`S_PLACE_PLAYER, "Enter PLACE_PLAYER");

        // [Phase 2] 依序擺放 5 艘玩家船艦（Y=0,2,4,6,8 水平放 X=0，互不重疊）
        // 先故意測一次非法越界擺放（船長 5 放 X=8 水平），應留在 S_PLACE_PLAYER
        press_key0(4'd8, 4'd0, `ORIENT_H);
        check_state(`S_PLACE_PLAYER, "Reject OOB ship");

        press_key0(4'd0, 4'd0, `ORIENT_H); // Carrier (5)
        press_key0(4'd0, 4'd2, `ORIENT_H); // Battleship (4)
        press_key0(4'd0, 4'd4, `ORIENT_H); // Cruiser (3)
        press_key0(4'd0, 4'd6, `ORIENT_H); // Submarine (3)
        press_key0(4'd0, 4'd8, `ORIENT_H); // Destroyer (2)

        // [Phase 3] 等待 AI 自動佈船完成進入 S_PLAYER_TURN
        wait_for_state(`S_PLAYER_TURN, 5000, "Wait AI placement done");

        // [Phase 4] 執行對戰迴圈直至 S_GAME_OVER（並穿插一次重複開火防呆測試）
        press_key0(4'd0, 4'd0, `ORIENT_H); // 第一發打 (0,0)
        wait_for_state(`S_PLAYER_TURN, 2000, "Return after 1st shot");

        // 重複打 (0,0)：應被忽略、狀態維持 S_PLAYER_TURN
        press_key0(4'd0, 4'd0, `ORIENT_H);
        check_state(`S_PLAYER_TURN, "Ignore duplicate shot");

        // 逐格掃射直到分出勝負（最多 100 格）
        for (fy = 0; fy < 10; fy = fy + 1) begin
            for (fx = 0; fx < 10; fx = fx + 1) begin
                if (!game_finished && !(fx == 0 && fy == 0)) begin
                    press_key0(fx[3:0], fy[3:0], `ORIENT_H);
                    // 等待回到玩家回合或進入終局
                    begin : wait_turn_or_end
                        integer w_cyc;
                        w_cyc = 0;
                        while (LEDR[2:0] !== `S_PLAYER_TURN &&
                               LEDR[2:0] !== `S_GAME_OVER &&
                               w_cyc < 2000) begin
                            @(posedge MAX10_CLK1_50);
                            w_cyc = w_cyc + 1;
                        end
                        if (LEDR[2:0] === `S_GAME_OVER) begin
                            game_finished = 1'b1;
                            $display("[INFO] Game Over reached! winner=%b at %0t", LEDR[9:8], $time);
                        end else if (LEDR[2:0] !== `S_PLAYER_TURN) begin
                            $display("[ERROR] Stuck in state %0d during battle", LEDR[2:0]);
                            err_cnt = err_cnt + 1;
                            game_finished = 1'b1;
                        end
                    end
                end
            end
        end

        // [Phase 5] 驗證勝負旗標有效並按 KEY[1] 回到 S_IDLE
        check_state(`S_GAME_OVER, "Reached GAME_OVER");
        if (LEDR[9:8] !== `WIN_PLAYER && LEDR[9:8] !== `WIN_AI) begin
            $display("[ERROR] Invalid winner code LEDR[9:8]=%b", LEDR[9:8]);
            err_cnt = err_cnt + 1;
        end

        press_key1();
        check_state(`S_IDLE, "Restart to IDLE via KEY[1]");

        repeat (20) @(posedge MAX10_CLK1_50);
        if (err_cnt == 0)
            $display("[PASS] tb_top_battleship completed with 0 errors.");
        else
            $display("[FAIL] tb_top_battleship failed with %0d errors.", err_cnt);
        $finish;
    end

endmodule