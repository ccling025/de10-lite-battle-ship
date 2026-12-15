`include "battleship_defs.vh"

module ship_checker (
    input  wire       i_clk,
    input  wire       i_rst_n,

    // Command Interface
    input  wire       i_chk_start,
    input  wire       i_chk_board_sel,
    input  wire [3:0] i_chk_x,
    input  wire [3:0] i_chk_y,
    input  wire       i_chk_orient,
    input  wire [2:0] i_chk_ship_idx,

    // Board Read Interface
    input  wire [1:0] i_rd_chk_data,
    output reg        o_rd_chk_board_sel,
    output reg  [3:0] o_rd_chk_x,
    output reg  [3:0] o_rd_chk_y,

    // Result Interface
    output reg        o_chk_done,
    output reg        o_chk_valid
);

    // TODO (Member 3):
    // 1. Map i_chk_ship_idx to ship length
    // 2. Latch inputs and check boundaries
    // 3. Scan each cell and check overlap
    // 4. Generate o_chk_done and o_chk_valid

    // Temporary stub for clean compilation
    always @(posedge i_clk) begin
        if (!i_rst_n) begin
            o_rd_chk_board_sel <= `BOARD_PLAYER;
            o_rd_chk_x         <= 4'd0;
            o_rd_chk_y         <= 4'd0;
            o_chk_done         <= 1'b0;
            o_chk_valid        <= 1'b0;
        end else begin
            o_chk_done <= 1'b0;
        end
    end

endmodule