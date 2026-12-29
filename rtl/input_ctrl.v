// ============================================================================
// Module      : input_ctrl
// Owner       : Member 1
// Description : Synchronizes SW/KEY/D-pad, generates reset from SW[9] with power-on reset, cursor loaded by SW or moved by D-pad (clamped 0~9), debounces 6 buttons into 1-cycle pulses.
// ============================================================================
`include "battleship_defs.vh"

module input_ctrl #(
    parameter DEBOUNCE_CYCLES = `DEF_DEBOUNCE_CYCLES
)(
    input  wire       i_clk,            // 50 MHz system clock
    input  wire [9:0] i_sw,             // SW[3:0]=X, SW[7:4]=Y, SW[8]=orient/AI mode, SW[9]=reset(1=rst)
    input  wire [1:0] i_key_n,          // KEY[0]=confirm/fire, KEY[1]=func (Active-Low)
    input  wire [3:0] i_dpad_n,         // [P1] {Right, Left, Down, Up} = GPIO[4:1] (Active-Low)

    output wire       o_rst_n,          // [P1] Synchronized Active-Low global reset (assign)
    output reg  [3:0] o_cursor_x,       // Clamped 0~9
    output reg  [3:0] o_cursor_y,       // Clamped 0~9
    output reg        o_orient,         // 0=Horizontal, 1=Vertical (S_IDLE: AI mode)
    output reg        o_confirm_pulse,  // 1-cycle pulse on KEY[0] press
    output reg        o_func_pulse      // 1-cycle pulse on KEY[1] press
);

    //1. power-on reset + SW[9] synchronizer
    reg [3:0] r_por_cnt = 4'd0;
    wire w_por_done = &r_por_cnt;
    reg r_sw9_sync1 = 1'b1;
    reg r_sw9_sync2 = 1'b1;

    always @(posedge i_clk)begin
        if (!w_por_done)
            r_por_cnt <= r_por_cnt + 1'b1;
    end

    always @(posedge i_clk) begin
        r_sw9_sync1 <= i_sw[9] | ~w_por_done;
        r_sw9_sync2 <= r_sw9_sync1;
    end

    assign o_rst_n = ~r_sw9_sync2;

    //2. synchronizer
    //sw[8:0] synchronizer
    reg [8:0] r_sw_sync1;
    reg [8:0] r_sw_sync2;

    // button bits: [1:0]=KEY, [5:2]=D-pad (Up, Down, Left, Right)
    reg [5:0] r_btn_sync1 = 6'b111111;
    reg [5:0] r_btn_sync2 = 6'b111111;

    always @(posedge i_clk)begin
        r_sw_sync1 <= i_sw[8:0];
        r_sw_sync2 <= r_sw_sync1;

        r_btn_sync1 <= {i_dpad_n, i_key_n};
        r_btn_sync2 <= r_btn_sync1;
    end

    //debounce
    localparam CNT_W = $clog2(DEBOUNCE_CYCLES + 1);
    reg [5:0]       r_btn_debounced_n;
    reg [CNT_W-1:0] r_btn_debounce_count [0:5];
    integer i;

    always @(posedge i_clk)begin
        if(!o_rst_n)begin
            r_btn_debounced_n <= 6'b111111;
            for (i = 0; i < 6; i = i + 1)
                r_btn_debounce_count[i] <= {CNT_W{1'b0}};
        end

        else begin
            for (i = 0; i < 6; i = i + 1) begin
                if(r_btn_sync2[i] == r_btn_debounced_n[i]) begin
                    r_btn_debounce_count[i] <= {CNT_W{1'b0}};
                end

                else if(r_btn_debounce_count[i] >= DEBOUNCE_CYCLES - 1)begin
                    r_btn_debounced_n[i] <= r_btn_sync2[i];
                    r_btn_debounce_count[i] <= {CNT_W{1'b0}};
                end

                else begin
                    r_btn_debounce_count[i] <= r_btn_debounce_count[i] + 1'b1;
                end
            end
        end
    end

    //falling edge detection + pulse
    reg [5:0] r_btn_debounced_prev;
    reg [3:0] r_dpad_pulse; // [0]=Up [1]=Down [2]=Left [3]=Right

    always @(posedge i_clk)begin
        if(!o_rst_n)begin
            r_btn_debounced_prev <= 6'b111111;
            o_confirm_pulse <= 1'b0;
            o_func_pulse <= 1'b0;
            r_dpad_pulse <= 4'b0000;
        end

        else begin
            o_confirm_pulse <= r_btn_debounced_prev[0] & ~r_btn_debounced_n[0];
            o_func_pulse    <= r_btn_debounced_prev[1] & ~r_btn_debounced_n[1];
            r_dpad_pulse    <= r_btn_debounced_prev[5:2] & ~r_btn_debounced_n[5:2];
            r_btn_debounced_prev <= r_btn_debounced_n;
        end
    end

    wire w_up_pulse    = r_dpad_pulse[0];
    wire w_down_pulse  = r_dpad_pulse[1];
    wire w_left_pulse  = r_dpad_pulse[2];
    wire w_right_pulse = r_dpad_pulse[3];

    //4. cursor register: SW change loads, D-pad moves +/-1, clamp 0~9
    reg [7:0] r_sw_prev;

    wire [3:0] w_sw_x = (r_sw_sync2[3:0] > `MAX_COORD) ? `MAX_COORD : r_sw_sync2[3:0];
    wire [3:0] w_sw_y = (r_sw_sync2[7:4] > `MAX_COORD) ? `MAX_COORD : r_sw_sync2[7:4];
    
    always @(posedge i_clk)begin
        if (!o_rst_n) begin
            o_cursor_x <= 4'd0;
            o_cursor_y <= 4'd0;
            o_orient <= 1'b0;
            r_sw_prev  <= 8'd0;
        end
        else begin
            r_sw_prev <= r_sw_sync2[7:0];
            o_orient  <= r_sw_sync2[8];

            if (r_sw_sync2[7:0] != r_sw_prev) begin
                // any SW[7:0] changed: SW wins, load BOTH X and Y
                o_cursor_x <= w_sw_x;
                o_cursor_y <= w_sw_y;
            end
            else begin
                // X (Left + Right together: no move)
                if (w_left_pulse && !w_right_pulse && (o_cursor_x != 4'd0))
                    o_cursor_x <= o_cursor_x - 1'b1;
                else if (w_right_pulse && !w_left_pulse && (o_cursor_x < `MAX_COORD))
                    o_cursor_x <= o_cursor_x + 1'b1;

                // Y (Up = -1, Down = +1; Up + Down together: no move)
                if (w_up_pulse && !w_down_pulse && (o_cursor_y != 4'd0))
                    o_cursor_y <= o_cursor_y - 1'b1;
                else if (w_down_pulse && !w_up_pulse && (o_cursor_y < `MAX_COORD))
                    o_cursor_y <= o_cursor_y + 1'b1;
            end
        end
    end

    // Temporary stub for clean compilation
    /*always @(posedge i_clk) begin
        o_rst_n         <= ~i_sw[9];
        o_cursor_x      <= (i_sw[3:0] > `MAX_COORD) ? `MAX_COORD : i_sw[3:0];
        o_cursor_y      <= (i_sw[7:4] > `MAX_COORD) ? `MAX_COORD : i_sw[7:4];
        o_orient        <= i_sw[8];
        o_confirm_pulse <= 1'b0;
        o_func_pulse    <= 1'b0;
    end
    */

endmodule