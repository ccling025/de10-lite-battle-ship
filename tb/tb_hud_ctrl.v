// ============================================================
// File : tb_hud_ctrl.v
// DUT  : hud_ctrl
// Owner: 陳軒偉 (組員 7)
// Test : HEX5~HEX0 Active-Low display and LEDR status.
// ============================================================
`timescale 1ns / 1ps
`include "battleship_defs.vh"

module tb_hud_ctrl;

localparam integer CLK_PERIOD = 20;

// inputs
reg i_clk;
reg i_rst_n;
reg [3:0] i_game_state;
reg [1:0] i_winner;
reg [3:0] i_cursor_x;
reg [3:0] i_cursor_y;
reg [4:0] i_player_hp;
reg [4:0] i_ai_hp;
reg [1:0] i_skill_stock;
reg [1:0] i_skill_charge;
reg i_radar_valid;
reg [3:0] i_radar_count;

// outputs
wire [6:0] o_hex5;
wire [6:0] o_hex4;
wire [6:0] o_hex3;
wire [6:0] o_hex2;
wire [6:0] o_hex1;
wire [6:0] o_hex0;
wire [9:0] o_ledr;

integer err_cnt;
integer x;
integer hp;
integer state_num;
integer winner_num;
integer stock_num;
integer charge_num;
integer radar_num;

hud_ctrl u_dut(
    .i_clk(i_clk),
    .i_rst_n(i_rst_n),
    .i_game_state(i_game_state),
    .i_winner(i_winner),
    .i_cursor_x(i_cursor_x),
    .i_cursor_y(i_cursor_y),
    .i_player_hp(i_player_hp),
    .i_ai_hp(i_ai_hp),
    .i_skill_stock(i_skill_stock),
    .i_skill_charge(i_skill_charge),
    .i_radar_valid(i_radar_valid),
    .i_radar_count(i_radar_count),
    .o_hex5(o_hex5),
    .o_hex4(o_hex4),
    .o_hex3(o_hex3),
    .o_hex2(o_hex2),
    .o_hex1(o_hex1),
    .o_hex0(o_hex0),
    .o_ledr(o_ledr)
);

initial i_clk = 1'b0;
always #(CLK_PERIOD / 2) i_clk = ~i_clk;

initial begin
    $dumpfile("tb_hud_ctrl_p1.vcd");
    $dumpvars(0, tb_hud_ctrl);
end

function [6:0] seven_seg;
    input [3:0] digit;
    begin
        case (digit)
            4'd0: seven_seg = 7'b1000000;
            4'd1: seven_seg = 7'b1111001;
            4'd2: seven_seg = 7'b0100100;
            4'd3: seven_seg = 7'b0110000;
            4'd4: seven_seg = 7'b0011001;
            4'd5: seven_seg = 7'b0010010;
            4'd6: seven_seg = 7'b0000010;
            4'd7: seven_seg = 7'b1111000;
            4'd8: seven_seg = 7'b0000000;
            4'd9: seven_seg = 7'b0010000;
            default: seven_seg = 7'b1111111;
        endcase
    end
endfunction

function [1:0] stock_led;
    input [1:0] stock;
    begin
        case (stock)
            2'd0: stock_led = 2'b00;
            2'd1: stock_led = 2'b01;
            2'd2: stock_led = 2'b11;
            default: stock_led = 2'b00;
        endcase
    end
endfunction

function [2:0] charge_led;
    input [1:0] charge;
    begin
        case (charge)
            2'd0: charge_led = 3'b000;
            2'd1: charge_led = 3'b001;
            2'd2: charge_led = 3'b011;
            2'd3: charge_led = 3'b111;
            default: charge_led = 3'b000;
        endcase
    end
endfunction

task check_outputs;
    input [3:0] cursor_x;
    input [3:0] cursor_y;
    input [4:0] player_hp;
    input [4:0] ai_hp;
    input [3:0] game_state;
    input [1:0] winner;
    input [1:0] skill_stock;
    input [1:0] skill_charge;
    input radar_valid;
    input [3:0] radar_count;
    reg [3:0] x_value;
    reg [3:0] y_value;
    reg [3:0] player_tens;
    reg [3:0] player_ones;
    reg [3:0] ai_tens;
    reg [3:0] ai_ones;
    reg [9:0] expected_ledr;
    begin
        if (cursor_x > 4'd9)
            x_value = 4'd9;
        else
            x_value = cursor_x;

        if (cursor_y > 4'd9)
            y_value = 4'd9;
        else
            y_value = cursor_y;

        if (player_hp >= 5'd10) begin
            player_tens = 4'd1;
            player_ones = player_hp - 5'd10;
        end
        else begin
            player_tens = 4'd0;
            player_ones = player_hp[3:0];
        end

        if (ai_hp >= 5'd10) begin
            ai_tens = 4'd1;
            ai_ones = ai_hp - 5'd10;
        end
        else begin
            ai_tens = 4'd0;
            ai_ones = ai_hp[3:0];
        end

        expected_ledr = {winner, charge_led(skill_charge),
                         stock_led(skill_stock), game_state[2:0]};

        #1;
        if ((radar_valid ? 7'b0101111 : seven_seg(x_value)) !== o_hex5 ||
            (radar_valid ? seven_seg(radar_count) : seven_seg(y_value)) !== o_hex4 ||
            seven_seg(player_tens) !== o_hex3 ||
            seven_seg(player_ones) !== o_hex2 ||
            seven_seg(ai_tens) !== o_hex1 ||
            seven_seg(ai_ones) !== o_hex0 ||
            expected_ledr !== o_ledr) begin
            err_cnt = err_cnt + 1;
            $display("[ERROR] HUD output mismatch at time %0t", $time);
            $display("        HEX5~HEX0 = %b %b %b %b %b %b",
                     o_hex5, o_hex4, o_hex3, o_hex2, o_hex1, o_hex0);
            $display("        LEDR      = %b, expected = %b", o_ledr, expected_ledr);
        end
    end
endtask

task apply_and_check;
    input [3:0] cursor_x;
    input [3:0] cursor_y;
    input [4:0] player_hp;
    input [4:0] ai_hp;
    input [3:0] game_state;
    input [1:0] winner;
    input [1:0] skill_stock;
    input [1:0] skill_charge;
    input radar_valid;
    input [3:0] radar_count;
    begin
        @(negedge i_clk);
        i_cursor_x = cursor_x;
        i_cursor_y = cursor_y;
        i_player_hp = player_hp;
        i_ai_hp = ai_hp;
        i_game_state = game_state;
        i_winner = winner;
        i_skill_stock = skill_stock;
        i_skill_charge = skill_charge;
        i_radar_valid = radar_valid;
        i_radar_count = radar_count;
        @(posedge i_clk);
        check_outputs(cursor_x, cursor_y, player_hp, ai_hp,
                      game_state, winner, skill_stock, skill_charge,
                      radar_valid, radar_count);
    end
endtask

initial begin
    err_cnt = 0;
    i_rst_n = 1'b0;
    i_game_state = 4'd0;
    i_winner = 2'b00;
    i_cursor_x = 4'd0;
    i_cursor_y = 4'd0;
    i_player_hp = 5'd17;
    i_ai_hp = 5'd17;
    i_skill_stock = 2'd0;
    i_skill_charge = 2'd0;
    i_radar_valid = 1'b0;
    i_radar_count = 4'd0;

    // Case 0: synchronous active-low reset.
    @(posedge i_clk);
    #1;
    if (o_hex5 !== 7'b1111111 || o_hex4 !== 7'b1111111 ||
        o_hex3 !== 7'b1111111 || o_hex2 !== 7'b1111111 ||
        o_hex1 !== 7'b1111111 || o_hex0 !== 7'b1111111 ||
        o_ledr !== 10'b0000000000) begin
        err_cnt = err_cnt + 1;
        $display("[ERROR] Reset output is incorrect.");
    end

    @(negedge i_clk);
    i_rst_n = 1'b1;

    // Case 1: Test every cursor X/Y digit from 0 to 9.
    for (x = 0; x <= 9; x = x + 1) begin
        apply_and_check(x, 9-x, 5'd17, 5'd17, 4'd1, 2'b00,
                        2'd1, 2'd0, 1'b0, 4'd0);
    end

    // Case 2: Test both HP displays through the full range 0~17.
    for (hp = 0; hp <= 17; hp = hp + 1) begin
        apply_and_check(4'd2, 4'd8, hp, 17-hp, 4'd3, 2'b00,
                        2'd1, 2'd1, 1'b0, 4'd0);
    end

    // Case 3: Test all 10 P1 game states (0~9) and all winner codes (0~2).
    for (state_num = 0; state_num <= 9; state_num = state_num + 1) begin
        for (winner_num = 0; winner_num <= 2; winner_num = winner_num + 1) begin
            apply_and_check(4'd4, 4'd6, 5'd9, 5'd10,
                            state_num, winner_num, 2'd1, 2'd2,
                            1'b0, 4'd0);
        end
    end

    // Case 4: Test all skill-stock and charge combinations in the valid range.
    for (stock_num = 0; stock_num <= 2; stock_num = stock_num + 1) begin
        for (charge_num = 0; charge_num <= 3; charge_num = charge_num + 1) begin
            apply_and_check(4'd4, 4'd6, 5'd9, 5'd10,
                            4'd3, 2'b00, stock_num, charge_num,
                            1'b0, 4'd0);
        end
    end

    // Case 5: Radar result replaces HEX5/HEX4 with 'r' and the radar count.
    for (radar_num = 0; radar_num <= 9; radar_num = radar_num + 1) begin
        apply_and_check(4'd2, 4'd7, 5'd17, 5'd12,
                        4'd3, 2'b00, 2'd1, 2'd0,
                        1'b1, radar_num);
    end

    // Case 6: When radar_valid returns to 0, cursor display is restored.
    apply_and_check(4'd6, 4'd8, 5'd10, 5'd9,
                    4'd3, 2'b00, 2'd1, 2'd0,
                    1'b0, 4'd4);

    // Case 7: Extra defensive test for cursor inputs above 9.
    apply_and_check(4'd15, 4'd12, 5'd0, 5'd17,
                    4'd9, 2'b10, 2'd2, 2'd3,
                    1'b0, 4'd0);

    if (err_cnt == 0)
        $display("[PASS] tb_hud_ctrl completed with 0 errors.");
    else
        $display("[FAIL] tb_hud_ctrl failed with %0d errors.", err_cnt);

    $finish;
end

endmodule
