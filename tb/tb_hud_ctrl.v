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
reg [2:0] i_game_state;
reg [1:0] i_winner;
reg [3:0] i_cursor_x;
reg [3:0] i_cursor_y;
reg [4:0] i_player_hp;
reg [4:0] i_ai_hp;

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
integer y;
integer hp;
integer state_num;
integer winner_num;

hud_ctrl u_dut(
    .i_clk(i_clk),
    .i_rst_n(i_rst_n),
    .i_game_state(i_game_state),
    .i_winner(i_winner),
    .i_cursor_x(i_cursor_x),
    .i_cursor_y(i_cursor_y),
    .i_player_hp(i_player_hp),
    .i_ai_hp(i_ai_hp),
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
    $dumpfile("tb_hud_ctrl.vcd");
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

task check_outputs;
    input [3:0] cursor_x;
    input [3:0] cursor_y;
    input [4:0] player_hp;
    input [4:0] ai_hp;
    input [2:0] game_state;
    input [1:0] winner;
    reg [3:0] x_value;
    reg [3:0] y_value;
    reg [3:0] player_tens;
    reg [3:0] player_ones;
    reg [3:0] ai_tens;
    reg [3:0] ai_ones;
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

        // Wait for nonblocking assignments in hud_ctrl to finish.
        #1;
        if (o_hex5 !== seven_seg(x_value)       ||
            o_hex4 !== seven_seg(y_value)       ||
            o_hex3 !== seven_seg(player_tens)   ||
            o_hex2 !== seven_seg(player_ones)   ||
            o_hex1 !== seven_seg(ai_tens)       ||
            o_hex0 !== seven_seg(ai_ones)       ||
            o_ledr !== {winner, 5'b00000, game_state}) begin
            err_cnt = err_cnt + 1;
            $display("[ERROR] HUD output mismatch at time %0t", $time);
            $display("        HEX5~HEX0 = %b %b %b %b %b %b",
                     o_hex5, o_hex4, o_hex3, o_hex2, o_hex1, o_hex0);
            $display("        LEDR      = %b", o_ledr);
        end
    end
endtask

// Change inputs at the falling edge and check after the next rising edge.
task apply_and_check;
    input [3:0] cursor_x;
    input [3:0] cursor_y;
    input [4:0] player_hp;
    input [4:0] ai_hp;
    input [2:0] game_state;
    input [1:0] winner;
    begin
        @(negedge i_clk);
        i_cursor_x   = cursor_x;
        i_cursor_y   = cursor_y;
        i_player_hp  = player_hp;
        i_ai_hp      = ai_hp;
        i_game_state = game_state;
        i_winner     = winner;
        @(posedge i_clk);
        check_outputs(cursor_x, cursor_y, player_hp, ai_hp,
                      game_state, winner);
    end
endtask

initial begin
    err_cnt      = 0;
    i_rst_n      = 1'b0;
    i_game_state = 3'd0;
    i_winner     = 2'b00;
    i_cursor_x   = 4'd0;
    i_cursor_y   = 4'd0;
    i_player_hp  = 5'd17;
    i_ai_hp      = 5'd17;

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
    // The paired values still cover every digit on both displays.
    for (x = 0; x <= 9; x = x + 1) begin
        apply_and_check(x, 9-x, 5'd17, 5'd17, 3'd1, 2'b00);
    end

    // Case 2: Test both HP displays through the full range 0~17.
    // This includes the important values 9, 10 and 17.
    for (hp = 0; hp <= 17; hp = hp + 1) begin
        apply_and_check(4'd2, 4'd8, hp, 17-hp, 3'd3, 2'b00);
    end

    // Case 3: Test all 8 game states and all 3 winner codes.
    for (state_num = 0; state_num <= 7; state_num = state_num + 1) begin
        for (winner_num = 0; winner_num <= 2; winner_num = winner_num + 1) begin
            apply_and_check(4'd4, 4'd6, 5'd9, 5'd10,
                            state_num, winner_num);
        end
    end

    // Extra defensive test: cursor inputs above 9 should display 9.
    apply_and_check(4'd15, 4'd12, 5'd0, 5'd17, 3'd7, 2'b10);

    if (err_cnt == 0)
        $display("[PASS] tb_hud_ctrl completed with 0 errors.");
    else
        $display("[FAIL] tb_hud_ctrl failed with %0d errors.", err_cnt);

    $finish;
end

endmodule
