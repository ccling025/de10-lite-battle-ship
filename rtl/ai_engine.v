// ============================================================================
// Module      : ai_engine
// Owner       : Member 5
// Description : Free-running 8-bit LFSR random generator and non-repeating
//               target selector with linear-scan fallback to prevent deadlock.
// ============================================================================
`include "battleship_defs.vh"

module ai_engine (
    input  wire       i_clk,
    input  wire       i_rst_n,

    // Request from main_fsm
    input  wire       i_ai_req,            // 1-cycle pulse requesting a valid target

    // Player Board Query (to/from board_mem Read Port 3)
    input  wire [1:0] i_rd_ai_data,
    output reg  [3:0] o_rd_ai_x,
    output reg  [3:0] o_rd_ai_y,

    // Result to main_fsm
    output reg  [3:0] o_ai_target_x,
    output reg  [3:0] o_ai_target_y,
    output reg        o_ai_valid,          // 1-cycle pulse when target is ready

    // Free-running random value (used by main_fsm for AI ship placement)
    output reg  [7:0] o_rand_val
);

    // TODO (Member 5):
    // 1. Free-running 8-bit LFSR (non-zero seed e.g. 8'hA5, taps 7,5,4,3)
    // 2. On i_ai_req, pick candidate (x, y) in 0~9 and inspect i_rd_ai_data
    // 3. Valid iff (i_rd_ai_data == CELL_EMPTY || i_rd_ai_data == CELL_SHIP)
    // 4. Fallback to linear scan after 64 misses so endgame never hangs

    // Temporary stub for clean compilation
    always @(posedge i_clk) begin
        if (!i_rst_n) begin
            o_rd_ai_x     <= 4'd0;
            o_rd_ai_y     <= 4'd0;
            o_ai_target_x <= 4'd0;
            o_ai_target_y <= 4'd0;
            o_ai_valid    <= 1'b0;
            o_rand_val    <= 8'hA5;
        end else begin
            o_ai_valid <= 1'b0;
            o_rand_val <= {o_rand_val[6:0], o_rand_val[7] ^ o_rand_val[5] ^ o_rand_val[4] ^ o_rand_val[3]};
        end
    end

endmodule