// ============================================================
// Module : hud_ctrl
// Owner  : 陳軒偉 (組員 7)
// Function:
//   HEX5 : cursor X
//   HEX4 : cursor Y
//   HEX3 : player HP tens digit
//   HEX2 : player HP ones digit
//   HEX1 : AI HP tens digit
//   HEX0 : AI HP ones digit
//
//   LEDR[2:0] : game state
//   LEDR[9:8] : winner
//   LEDR[7:3] : reserved (0)
//
// ============================================================
`include "battleship_defs.vh"

module hud_ctrl(i_clk, i_rst_n, i_game_state, i_winner,
                i_cursor_x, i_cursor_y, i_player_hp, i_ai_hp,
                i_skill_charge,
                o_hex5, o_hex4, o_hex3, o_hex2, o_hex1, o_hex0,
                o_ledr, o_skill_led);

input i_clk;
input i_rst_n;
input [3:0] i_game_state;
input [1:0] i_winner;
input [3:0] i_cursor_x;
input [3:0] i_cursor_y;
input [4:0] i_player_hp;
input [4:0] i_ai_hp;
input [2:0] i_skill_charge;

output [6:0] o_hex5;
output [6:0] o_hex4;
output [6:0] o_hex3;
output [6:0] o_hex2;
output [6:0] o_hex1;
output [6:0] o_hex0;
output reg [9:0] o_ledr;
output [4:0] o_skill_led;

reg [3:0] r_hex5_value;
reg [3:0] r_hex4_value;
reg [3:0] r_hex3_value;
reg [3:0] r_hex2_value;
reg [3:0] r_hex1_value;
reg [3:0] r_hex0_value;
reg [4:0] r_skill_led;

wire [4:0] w_player_hp_minus10;
wire [4:0] w_ai_hp_minus10;

assign w_player_hp_minus10 = i_player_hp - 5'd10;
assign w_ai_hp_minus10 = i_ai_hp - 5'd10;
assign o_skill_led = r_skill_led;

always @(*) begin
    case (i_skill_charge)
        3'd0: r_skill_led = 5'b00000;
        3'd1: r_skill_led = 5'b00001;
        3'd2: r_skill_led = 5'b00011;
        3'd3: r_skill_led = 5'b00111;
        3'd4: r_skill_led = 5'b01111;
        default: r_skill_led = 5'b00000;
    endcase
end

always @(posedge i_clk) begin
    if (!i_rst_n) begin
        r_hex5_value <= 4'd15;
        r_hex4_value <= 4'd15;
        r_hex3_value <= 4'd15;
        r_hex2_value <= 4'd15;
        r_hex1_value <= 4'd15;
        r_hex0_value <= 4'd15;
        o_ledr <= 10'b0000000000;
    end
    else begin
        if (i_cursor_x > 4'd9)
            r_hex5_value <= 4'd9;
        else
            r_hex5_value <= i_cursor_x;

        if (i_cursor_y > 4'd9)
            r_hex4_value <= 4'd9;
        else
            r_hex4_value <= i_cursor_y;

        if (i_player_hp >= 5'd10) begin
            r_hex3_value <= 4'd1;
            r_hex2_value <= w_player_hp_minus10[3:0];
        end
        else begin
            r_hex3_value <= 4'd0;
            r_hex2_value <= i_player_hp[3:0];
        end

        if (i_ai_hp >= 5'd10) begin
            r_hex1_value <= 4'd1;
            r_hex0_value <= w_ai_hp_minus10[3:0];
        end
        else begin
            r_hex1_value <= 4'd0;
            r_hex0_value <= i_ai_hp[3:0];
        end

        o_ledr <= {i_winner, r_skill_led, i_game_state[2:0]};
    end
end

hud_seven_display U1(r_hex5_value, o_hex5);
hud_seven_display U2(r_hex4_value, o_hex4);
hud_seven_display U3(r_hex3_value, o_hex3);
hud_seven_display U4(r_hex2_value, o_hex2);
hud_seven_display U5(r_hex1_value, o_hex1);
hud_seven_display U6(r_hex0_value, o_hex0);

endmodule

module hud_seven_display(in, out);

input [3:0] in;
output reg [6:0] out;

always @(*) begin
    out = 7'b1111111;
    case (in)
        4'd0: out = 7'b1000000;
        4'd1: out = 7'b1111001;
        4'd2: out = 7'b0100100;
        4'd3: out = 7'b0110000;
        4'd4: out = 7'b0011001;
        4'd5: out = 7'b0010010;
        4'd6: out = 7'b0000010;
        4'd7: out = 7'b1111000;
        4'd8: out = 7'b0000000;
        4'd9: out = 7'b0010000;
        default: out = 7'b1111111;
    endcase
end

endmodule
