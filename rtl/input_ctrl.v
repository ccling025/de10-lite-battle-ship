// ============================================================================
// Module      : input_ctrl
// Owner       : Member 1
// Description : Synchronizes SW/KEY, generates active-low synchronous reset
//               from SW[9], clamps cursor X/Y to 0~9, debounces KEY[1:0] into
//               single-cycle pulses.
// ============================================================================
`include "battleship_defs.vh"

module input_ctrl #(
    parameter DEBOUNCE_CYCLES = `DEF_DEBOUNCE_CYCLES
)(
    input  wire       i_clk,            // 50 MHz system clock
    input  wire [9:0] i_sw,             // SW[3:0]=X, SW[7:4]=Y, SW[8]=orient, SW[9]=reset(1=rst)
    input  wire [1:0] i_key_n,          // KEY[0]=confirm/fire, KEY[1]=func/restart (Active-Low)

    output reg        o_rst_n,          // Synchronized Active-Low global reset
    output reg  [3:0] o_cursor_x,       // Clamped 0~9
    output reg  [3:0] o_cursor_y,       // Clamped 0~9
    output reg        o_orient,         // 0=Horizontal, 1=Vertical
    output reg        o_confirm_pulse,  // 1-cycle pulse on KEY[0] press
    output reg        o_func_pulse      // 1-cycle pulse on KEY[1] press
);

    // TODO (Member 1):
    // 1. 2-FF synchronizer for i_sw[9] -> invert to drive o_rst_n
    // 2. 2-FF synchronizer for i_sw[8:0] and i_key_n[1:0]
    // 3. Clamp synced X/Y > 9 to 4'd9
    // 4. Counter-based debounce (DEBOUNCE_CYCLES) + falling-edge detector for KEY[1:0]

    // Temporary stub for clean compilation
    always @(posedge i_clk) begin
        o_rst_n         <= ~i_sw[9];
        o_cursor_x      <= (i_sw[3:0] > `MAX_COORD) ? `MAX_COORD : i_sw[3:0];
        o_cursor_y      <= (i_sw[7:4] > `MAX_COORD) ? `MAX_COORD : i_sw[7:4];
        o_orient        <= i_sw[8];
        o_confirm_pulse <= 1'b0;
        o_func_pulse    <= 1'b0;
    end

endmodule