// ============================================================================
// Module      : input_ctrl
// Owner       : Member 1
// Description : Synchronizes SW/KEY/GPIO D-pad, clamps cursor X/Y to 0~9, D-pad moves cursor +/-1, debounces 6 buttons into 1-cycle pulses, outputs synced AI mode.
// ============================================================================
`include "battleship_defs.vh"

module input_ctrl #(
    parameter DEBOUNCE_CYCLES = `DEF_DEBOUNCE_CYCLES
)(
    input  wire       i_clk,
    input  wire       i_rst_n,
    input  wire [1:0] i_key_n,        // 板載 KEY[1:0] (Active-Low)
    input  wire [7:0] i_sw_coord,     // 板載 SW[7:0] X/Y 座標

    // [P1 新增 Port] GPIO 外接按鈕與 AI 模式開關
    input  wire [3:0] i_gpio_dpad,    // GPIO[4:1] Up/Down/Left/Right (Active-Low)
    input  wire       i_sw_ai_mode,   // SW[8] AI 模式 (0: Random, 1: Hunt&Target)

    output wire [3:0] o_cursor_x,     // 游標 X 座標 (0~9)
    output wire [3:0] o_cursor_y,     // 游標 Y 座標 (0~9)
    output wire       o_confirm_pulse,// 確定/開火 1-cycle 脈衝
    output wire       o_func_pulse,   // 旋轉/一鍵佈船/技能 1-cycle 脈衝
    output wire       o_ai_mode       // 鎖存之 AI 模式標記
);

    //sw[7:0] synchronizer
    reg [7:0] r_sw_sync1;
    reg [7:0] r_sw_sync2;

    //SW[8] AI mode synchronizer
    reg  r_ai_sync1;
    reg  r_ai_sync2;

    // button bits: [1:0]=KEY, [5:2]=D-pad (Up, Down, Left, Right)
    reg [5:0] r_btn_sync1 = 6'b111111;
    reg [5:0] r_btn_sync2 = 6'b111111;

    always @(posedge i_clk)begin
        r_sw_sync1 <= i_sw_coord;
        r_sw_sync2 <= r_sw_sync1;
    
        r_ai_sync1 <= i_sw_ai_mode;
        r_ai_sync2 <= r_ai_sync1;

        r_btn_sync1 <= {i_gpio_dpad, i_key_n};
        r_btn_sync2 <= r_btn_sync1;
    end

    //debounce
    localparam CNT_W = $clog2(DEBOUNCE_CYCLES + 1);
    reg [5:0]       r_btn_debounced_n;
    reg [CNT_W-1:0] r_btn_debounce_count [0:5];
    integer i;

    always @(posedge i_clk)begin
        if(!i_rst_n)begin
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
    reg [5:0] r_btn_pulse;

    always @(posedge i_clk)begin
        if(!i_rst_n)begin
            r_btn_debounced_prev <= 6'b111111;
            r_btn_pulse <= 6'b000000;
        end

        else begin
            r_btn_pulse <= r_btn_debounced_prev & ~r_btn_debounced_n;
            r_btn_debounced_prev <= r_btn_debounced_n;
        end
    end

    wire w_up_pulse    = r_btn_pulse[2];
    wire w_down_pulse  = r_btn_pulse[3];
    wire w_left_pulse  = r_btn_pulse[4];
    wire w_right_pulse = r_btn_pulse[5];

    //cursor register: SW change loads, D-pad moves +/-1, clamp 0~9
    reg [3:0] r_cursor_x;
    reg [3:0] r_cursor_y;
    reg [7:0] r_sw_prev;

    wire [3:0] w_sw_x = (r_sw_sync2[3:0] > `MAX_COORD) ? `MAX_COORD : r_sw_sync2[3:0];
    wire [3:0] w_sw_y = (r_sw_sync2[7:4] > `MAX_COORD) ? `MAX_COORD : r_sw_sync2[7:4];
    
    always @(posedge i_clk)begin
        if (!i_rst_n) begin
            r_cursor_x <= w_sw_x;
            r_cursor_y <= w_sw_y;
            r_sw_prev  <= r_sw_sync2;
        end
        else begin
            r_sw_prev <= r_sw_sync2;

            // X
            if (r_sw_sync2[3:0] != r_sw_prev[3:0])
                r_cursor_x <= w_sw_x;
            else if (w_left_pulse && (r_cursor_x != 4'd0))
                r_cursor_x <= r_cursor_x - 1'b1;
            else if (w_right_pulse && (r_cursor_x < `MAX_COORD))
                r_cursor_x <= r_cursor_x + 1'b1;

            // Y (Up = -1, Down = +1)
            if (r_sw_sync2[7:4] != r_sw_prev[7:4])
                r_cursor_y <= w_sw_y;
            else if (w_up_pulse && (r_cursor_y != 4'd0))
                r_cursor_y <= r_cursor_y - 1'b1;
            else if (w_down_pulse && (r_cursor_y < `MAX_COORD))
                r_cursor_y <= r_cursor_y + 1'b1;
        end
    end

    
    //outputs
    assign o_cursor_x      = r_cursor_x;
    assign o_cursor_y      = r_cursor_y;
    assign o_confirm_pulse = r_btn_pulse[0];
    assign o_func_pulse    = r_btn_pulse[1];
    assign o_ai_mode       = r_ai_sync2;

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