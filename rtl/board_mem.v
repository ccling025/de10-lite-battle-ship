`include "battleship_defs.vh"

module board_mem (
    input  wire       i_clk,
    input  wire       i_rst_n,

    input  wire       i_clear_all,         
    input  wire       i_wr_en,             
    input  wire       i_wr_board_sel,      
    input  wire [3:0] i_wr_x,              
    input  wire [3:0] i_wr_y,              
    input  wire [1:0] i_wr_data,           

    input  wire       i_rd_fsm_board_sel,
    input  wire [3:0] i_rd_fsm_x,
    input  wire [3:0] i_rd_fsm_y,
    output wire [1:0] o_rd_fsm_data,

    input  wire       i_rd_chk_board_sel,
    input  wire [3:0] i_rd_chk_x,
    input  wire [3:0] i_rd_chk_y,
    output wire [1:0] o_rd_chk_data,

    input  wire [3:0] i_rd_ai_x,
    input  wire [3:0] i_rd_ai_y,
    output wire [1:0] o_rd_ai_data,

    input  wire       i_rd_vga_board_sel,
    input  wire [3:0] i_rd_vga_x,
    input  wire [3:0] i_rd_vga_y,
    output wire [1:0] o_rd_vga_data
);

    reg [1:0] r_player_board [0:99];
    reg [1:0] r_ai_board [0:99];

    wire [6:0] w_wr_addr;
    wire [6:0] w_rd_fsm_addr;
    wire [6:0] w_rd_chk_addr;
    wire [6:0] w_rd_ai_addr;
    wire [6:0] w_rd_vga_addr;

    wire w_wr_valid;
    wire w_rd_fsm_valid;
    wire w_rd_chk_valid;
    wire w_rd_ai_valid;
    wire w_rd_vga_valid;

    assign w_wr_addr = i_wr_y * `BOARD_SIZE + i_wr_x;
    assign w_rd_fsm_addr = i_rd_fsm_y * `BOARD_SIZE + i_rd_fsm_x;
    assign w_rd_chk_addr = i_rd_chk_y * `BOARD_SIZE + i_rd_chk_x;
    assign w_rd_ai_addr = i_rd_ai_y * `BOARD_SIZE + i_rd_ai_x;
    assign w_rd_vga_addr = i_rd_vga_y * `BOARD_SIZE + i_rd_vga_x;

    assign w_wr_valid = (i_wr_x <= `MAX_COORD) &&
                        (i_wr_y <= `MAX_COORD);
    assign w_rd_fsm_valid = (i_rd_fsm_x <= `MAX_COORD) &&
                            (i_rd_fsm_y <= `MAX_COORD);
    assign w_rd_chk_valid = (i_rd_chk_x <= `MAX_COORD) &&
                            (i_rd_chk_y <= `MAX_COORD);
    assign w_rd_ai_valid = (i_rd_ai_x <= `MAX_COORD) &&
                           (i_rd_ai_y <= `MAX_COORD);
    assign w_rd_vga_valid = (i_rd_vga_x <= `MAX_COORD) &&
                            (i_rd_vga_y <= `MAX_COORD);

    integer idx;

    always @(posedge i_clk) begin
        if (!i_rst_n) begin
            for (idx = 0; idx < 100; idx = idx + 1) begin
                r_player_board[idx] <= `CELL_EMPTY;
                r_ai_board[idx] <= `CELL_EMPTY;
            end
        end else if (i_clear_all) begin
            for (idx = 0; idx < 100; idx = idx + 1) begin
                r_player_board[idx] <= `CELL_EMPTY;
                r_ai_board[idx] <= `CELL_EMPTY;
            end
        end else if (i_wr_en && w_wr_valid) begin
            if (i_wr_board_sel == `BOARD_PLAYER)
                r_player_board[w_wr_addr] <= i_wr_data;
            else
                r_ai_board[w_wr_addr] <= i_wr_data;
        end
    end

    assign w_rd_fsm_data = 
    (i_rd_fsm_board_sel == `BOARD_PLAYER) ?
    r_player_board[w_rd_fsm_addr] :
    r_ai_board[w_rd_fsm_addr];

    assign w_rd_chk_data = 
    (i_rd_chk_board_sel == `BOARD_PLAYER) ?
    r_player_board[w_rd_chk_addr] : 
    r_ai_board[w_rd_chk_addr];

    assign w_rd_vga_data = 
    (i_rd_vga_board_sel == `BOARD_PLAYER) ?
    r_player_board[w_rd_vga_addr] : 
    r_ai_board[w_rd_vga_addr];

    assign o_rd_fsm_data =
    w_rd_fsm_valid ? w_rd_fsm_data : `CELL_EMPTY;
    assign o_rd_chk_data = 
    w_rd_chk_valid ? w_rd_chk_data : `CELL_EMPTY;
    assign o_rd_ai_data = 
    w_rd_ai_valid ? r_player_board[w_rd_ai_addr] : `CELL_EMPTY;
    assign o_rd_vga_data = 
    w_rd_vga_valid ? w_rd_vga_data : `CELL_EMPTY;

endmodule