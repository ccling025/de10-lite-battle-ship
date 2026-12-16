`include "battleship_defs.vh"

module ship_checker (
    input  wire       i_clk,
    input  wire       i_rst_n,

    // Command Interface (from main_fsm)
    input  wire       i_chk_start,
    input  wire       i_chk_board_sel,
    input  wire [3:0] i_chk_x,
    input  wire [3:0] i_chk_y,
    input  wire       i_chk_orient,
    input  wire [2:0] i_chk_ship_idx,

    // Board Read Interface (to/from board_mem Read Port 2)
    input  wire [1:0] i_rd_chk_data,
    output reg        o_rd_chk_board_sel,
    output reg  [3:0] o_rd_chk_x,
    output reg  [3:0] o_rd_chk_y,

    // Result Interface (to main_fsm)
    output reg        o_chk_done,
    output reg        o_chk_valid
);

    // =========================================================
    // 1. State Definition
    // =========================================================

    localparam ST_IDLE = 1'b0;
    localparam ST_SCAN = 1'b1;

    reg r_state;


    // =========================================================
    // 2. Internal Registers
    // =========================================================

    reg [3:0] r_start_x;
    reg [3:0] r_start_y;

    reg       r_orient;

    reg [2:0] r_ship_len_dec;
    reg [2:0] r_ship_len_latched;

    reg [2:0] r_scan_idx;


    // =========================================================
    // 3. Ship Length Decoder
    // =========================================================

    always @(*) begin
        case (i_chk_ship_idx)

            3'd0: r_ship_len_dec = 3'd5;
            3'd1: r_ship_len_dec = 3'd4;
            3'd2: r_ship_len_dec = 3'd3;
            3'd3: r_ship_len_dec = 3'd3;
            3'd4: r_ship_len_dec = 3'd2;

            default: r_ship_len_dec = 3'd0;

        endcase
    end


    // =========================================================
    // 4. Main Sequential Logic
    // =========================================================

    always @(posedge i_clk) begin

        if (!i_rst_n) begin

            // Reset

            r_state            <= ST_IDLE;

            r_start_x          <= 4'd0;
            r_start_y          <= 4'd0;

            r_orient            <= `ORIENT_H;

            r_ship_len_latched <= 3'd0;
            r_scan_idx         <= 3'd0;

            o_rd_chk_board_sel <= `BOARD_PLAYER;
            o_rd_chk_x         <= 4'd0;
            o_rd_chk_y         <= 4'd0;

            o_chk_done         <= 1'b0;
            o_chk_valid        <= 1'b0;

        end else begin

            // Default: done is a 1-cycle pulse

            o_chk_done <= 1'b0;


            case (r_state)


                // =================================================
                // STATE 0: IDLE
                // Wait for checking request
                // =================================================

                ST_IDLE: begin

                    if (i_chk_start) begin

                        // Latch input information

                        r_start_x          <= i_chk_x;
                        r_start_y          <= i_chk_y;

                        r_orient            <= i_chk_orient;

                        r_ship_len_latched <= r_ship_len_dec;

                        r_scan_idx         <= 3'd0;

                        o_rd_chk_board_sel <= i_chk_board_sel;

                        o_rd_chk_x         <= i_chk_x;
                        o_rd_chk_y         <= i_chk_y;

                        // Clear previous result

                        o_chk_valid <= 1'b0;


                        // Boundary Check

                        if (
                            (r_ship_len_dec == 3'd0) ||
                                (i_chk_x > 4'd9) ||
                                (i_chk_y > 4'd9) ||

                            ((i_chk_orient == `ORIENT_H) &&
                             ({1'b0, i_chk_x} +
                              {2'b00, r_ship_len_dec} > 5'd10)) ||

                            ((i_chk_orient == `ORIENT_V) &&
                             ({1'b0, i_chk_y} +
                              {2'b00, r_ship_len_dec} > 5'd10))
                        ) begin

                            // Out of bounds

                            o_chk_valid <= 1'b0;
                            o_chk_done  <= 1'b1;

                            r_state <= ST_IDLE;

                        end else begin

                            // Boundary is valid
                            // Start scanning board cells

                            r_state <= ST_SCAN;

                        end

                    end

                end


                // =================================================
                // STATE 1: SCAN
                // Check every cell occupied by the ship
                // =================================================

                ST_SCAN: begin

                    // Check whether current cell is empty

                    if (i_rd_chk_data == `CELL_EMPTY) begin


                        // Check whether this is the last cell

                        if (r_scan_idx == (r_ship_len_latched - 3'd1)) begin

                            // All cells are empty
                            // Ship placement is valid

                            o_chk_valid <= 1'b1;
                            o_chk_done  <= 1'b1;

                            r_state <= ST_IDLE;

                        end else begin

                            // Move to next cell

                            r_scan_idx <= r_scan_idx + 3'd1;


                            if (r_orient == `ORIENT_H) begin

                                // Horizontal:
                                // X increases, Y remains unchanged

                                o_rd_chk_x <= r_start_x +
                                              r_scan_idx + 4'd1;

                                o_rd_chk_y <= r_start_y;

                            end else begin

                                // Vertical:
                                // Y increases, X remains unchanged

                                o_rd_chk_x <= r_start_x;

                                o_rd_chk_y <= r_start_y +
                                              r_scan_idx + 4'd1;

                            end

                        end

                    end else begin

                        // Cell is occupied
                        // Ship placement is invalid

                        o_chk_valid <= 1'b0;
                        o_chk_done  <= 1'b1;

                        r_state <= ST_IDLE;

                    end

                end


                // =================================================
                // DEFAULT
                // =================================================

                default: begin

                    r_state <= ST_IDLE;

                end

            endcase

        end

    end

endmodule