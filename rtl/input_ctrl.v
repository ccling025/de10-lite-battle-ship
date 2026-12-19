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

    //1.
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


    always @(*)begin
        o_rst_n = ~r_sw9_sync2; 
    end

    //2.
    //sw[8:0] synchronizer
    reg [8:0] r_sw_sync1;
    reg [8:0] r_sw_sync2;

    //key [1:0] synchronizer
    reg [1:0] r_key_sync1;
    reg [1:0] r_key_sync2;

    always @(posedge i_clk)begin
        r_sw_sync1 <= i_sw[8:0];
        r_sw_sync2 <= r_sw_sync1;
    
        r_key_sync1 <= i_key_n[1:0];
        r_key_sync2 <= r_key_sync1;
    end

    //3.
    always @(posedge i_clk)begin
        if (!o_rst_n) begin
            o_cursor_x <= 4'd0;
            o_cursor_y <= 4'd0;
            o_orient   <= 1'b0;
        end
        else begin
            o_cursor_x <= (r_sw_sync2[3:0] > `MAX_COORD) ? `MAX_COORD : r_sw_sync2[3:0];
            o_cursor_y <= (r_sw_sync2[7:4] > `MAX_COORD) ? `MAX_COORD : r_sw_sync2[7:4];

            o_orient <= r_sw_sync2[8];
        end
    end

    //4.
    //debounce
    reg [1:0] r_key_debounced_n;
    localparam CNT_W = $clog2(DEBOUNCE_CYCLES + 1);
    reg [CNT_W-1:0] r_key0_debounce_count;
    reg [CNT_W-1:0] r_key1_debounce_count;

    always @(posedge i_clk)begin
        if(!o_rst_n)begin
            r_key_debounced_n <= 2'b11;
            r_key0_debounce_count <= {CNT_W{1'b0}};
            r_key1_debounce_count <= {CNT_W{1'b0}};
        end

        else begin
            //key[0]
            if(r_key_sync2[0] == r_key_debounced_n[0]) begin
                r_key0_debounce_count <= {CNT_W{1'b0}};
            end

            else if(r_key0_debounce_count >= DEBOUNCE_CYCLES - 1)begin
                r_key_debounced_n[0] <= r_key_sync2[0];
                r_key0_debounce_count <= {CNT_W{1'b0}};
            end

            else begin
                r_key0_debounce_count <= r_key0_debounce_count + 1'b1;
            end

            //key[1]
            if(r_key_sync2[1] == r_key_debounced_n[1]) begin
                r_key1_debounce_count <= {CNT_W{1'b0}};
            end

            else if(r_key1_debounce_count >= DEBOUNCE_CYCLES - 1)begin
                r_key_debounced_n[1] <= r_key_sync2[1];
                r_key1_debounce_count <= {CNT_W{1'b0}};
            end

            else begin
                r_key1_debounce_count <= r_key1_debounce_count + 1'b1;
            end
        end
    end

    //falling edge detection + pulse
    reg [1:0] r_key_debounced_prev;
    always @(posedge i_clk)begin
        if(!o_rst_n)begin
            r_key_debounced_prev <= 2'b11;

            o_confirm_pulse <= 1'b0;
            o_func_pulse <= 1'b0;
        end

        else begin
            o_confirm_pulse <= r_key_debounced_prev[0] && !r_key_debounced_n[0];
            o_func_pulse <= r_key_debounced_prev[1] && !r_key_debounced_n[1];

            r_key_debounced_prev <= r_key_debounced_n;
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