// ============================================================================
// Module      : main_fsm
// Owner       : Member 4
// Description : Top-level game state machine controlling placement, firing,
//               AI turn pacing, HP tracking, and win/loss detection.
// ============================================================================
`include "battleship_defs.vh"

module main_fsm #(
    parameter AI_DELAY_CYCLES = `DEF_AI_DELAY_CYCLES
)(
    input  wire       i_clk,
    input  wire       i_rst_n,

    // From input_ctrl
    input  wire [3:0] i_cursor_x,
    input  wire [3:0] i_cursor_y,
    input  wire       i_orient,
    input  wire       i_confirm_pulse,
    input  wire       i_func_pulse,

    // From board_mem Read Port 1
    input  wire [1:0] i_rd_fsm_data,

    // From ship_checker
    input  wire       i_chk_done,
    input  wire       i_chk_valid,

    // From ai_engine
    input  wire       i_ai_valid,
    input  wire [3:0] i_ai_target_x,
    input  wire [3:0] i_ai_target_y,
    input  wire [7:0] i_rand_val,

    // Status Outputs (to vga_renderer & hud_ctrl)
    output reg  [2:0] o_game_state,
    output reg  [1:0] o_winner,
    output reg  [2:0] o_cur_ship_idx,
    output reg        o_place_valid,
    output reg  [4:0] o_player_hp,
    output reg  [4:0] o_ai_hp,

    // Board Write & Read Control (to board_mem)
    output reg        o_clear_all,
    output reg        o_wr_en,
    output reg        o_wr_board_sel,
    output reg  [3:0] o_wr_x,
    output reg  [3:0] o_wr_y,
    output reg  [1:0] o_wr_data,
    output reg        o_rd_fsm_board_sel,
    output reg  [3:0] o_rd_fsm_x,
    output reg  [3:0] o_rd_fsm_y,

    // Checker Control (to ship_checker)
    output reg        o_chk_start,
    output reg        o_chk_board_sel,
    output reg  [3:0] o_chk_x,
    output reg  [3:0] o_chk_y,
    output reg        o_chk_orient,
    output reg  [2:0] o_chk_ship_idx,

    // AI Control (to ai_engine)
    output reg        o_ai_req
);

    // TODO (Member 4):
    // 1. Implement 8 states defined in battleship_defs.vh (S_IDLE ~ S_GAME_OVER)
    // 2. In S_PLACE_PLAYER: trigger ship_checker whenever cursor/orient/ship_idx changes;
    //    on i_confirm_pulse && o_place_valid, LATCH (x, y, orient) and write cells sequentially
    // 3. In S_PLACE_AI: sample i_rand_val -> check via ship_checker -> write 5 ships
    // 4. In S_PLAYER_TURN: ignore already-fired cells (MISS/HIT); update cell & ai_hp
    // 5. In S_AI_DELAY: wait AI_DELAY_CYCLES then pulse o_ai_req

    reg [2:0] r_phase; // 8個state裡面分別的小階段



    // Temporary stub for clean compilation
    always @(posedge i_clk) begin
        if (!i_rst_n) begin
            // default
            o_game_state       <= `S_IDLE;
            o_winner           <= `WIN_NONE;
            //o_cur_ship_idx     <= 3'd0;
            o_place_valid      <= 1'b0;
            o_player_hp        <= `TOTAL_HP;
            o_ai_hp            <= `TOTAL_HP;
            o_clear_all        <= 1'b0;
            o_wr_en            <= 1'b0;
            o_wr_board_sel     <= `BOARD_PLAYER;
            o_wr_x             <= 4'd0;
            o_wr_y             <= 4'd0;
            o_wr_data          <= `CELL_EMPTY;
            o_rd_fsm_board_sel <= `BOARD_AI;
            o_rd_fsm_x         <= 4'd0;
            o_rd_fsm_y         <= 4'd0;
            o_chk_start        <= 1'b0;
            o_chk_board_sel    <= `BOARD_PLAYER;
            o_chk_x            <= 4'd0;
            o_chk_y            <= 4'd0;
            //o_chk_orient       <= `ORIENT_H;
            //o_chk_ship_idx     <= 3'd0;
            o_ai_req           <= 1'b0;

            // custom
            r_phase            <= 3'd0;

        end else begin
            //o_clear_all <= 1'b0;
            o_wr_en     <= 1'b0;
            o_chk_start <= 1'b0;
            o_ai_req    <= 1'b0;
            case (o_game_state)
                `S_IDLE: begin
                    case (r_phase)
                        3'd0: begin
                            o_clear_all    <= 1'b1;
                            o_player_hp    <= `TOTAL_HP;
                            o_ai_hp        <= `TOTAL_HP;
                            o_cur_ship_idx <= 3'd0;;
                            o_chk_orient   <= `ORIENT_H;
                            o_chk_ship_idx <= 3'd0;
                            o_winner       <= 2'b0;
                        end
                        3'd1: begin
                            if (i_confirm_pulse) begin
                                o_game_state <= `S_PLACE_PLAYER;
                                r_phase      <= 3'd0;
                                o_clear_all  <= 1'b0;
                            end
                        end
                        default: r_phase <= 3'd0;
                    endcase
                end

                `S_PLACE_PLAYER: begin

                end

                `S_PLACE_AI: begin

                end

                `S_PLAYER_TURN: begin

                end

                `S_CHECK_WIN_P: begin

                end

                `S_AI_DELAY: begin

                end

                `S_AI_TURN: begin

                end

                `S_GAME_OVER: begin

                end

                default: o_game_state <= `S_IDLE;
            endcase
        end
    end

endmodule