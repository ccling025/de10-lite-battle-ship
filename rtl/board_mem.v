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

    (* ramstyle = "M9K" *) reg [1:0] r_board_fsm [0:255];
    (* ramstyle = "M9K" *) reg [1:0] r_board_chk [0:255];
    (* ramstyle = "M9K" *) reg [1:0] r_board_ai [0:255];
    (* ramstyle = "M9K" *) reg [1:0] r_board_vga [0:255];

    reg [99:0] r_player_valid;
    reg [99:0] r_ai_valid;
    reg r_cleared;

    reg [1:0] r_rd_fsm_data, r_rd_chk_data, r_rd_ai_data, r_rd_vga_data;
    reg r_rd_fsm_valid, r_rd_chk_valid, r_rd_ai_valid, r_rd_vga_valid;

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

    wire [7:0] w_wr_index;
    assign w_wr_index = {i_wr_board_sel, w_wr_addr};

    always @(posedge i_clk) begin
        r_cleared <= !i_rst_n || i_clear_all;
        if (!i_rst_n || i_clear_all) begin
            r_player_valid <= 100'b0;
            r_ai_valid <= 100'b0;
        end else if (i_wr_en && w_wr_valid) begin
            if (i_wr_board_sel == `BOARD_PLAYER)
                r_player_valid[w_wr_addr] <= 1'b1;
            else
                r_ai_valid[w_wr_addr] <= 1'b1;
        end
    end

    always @(posedge i_clk) begin
        if (i_rst_n && !i_clear_all && i_wr_en && w_wr_valid) begin
            r_board_fsm[w_wr_index] <= i_wr_data;
            r_board_chk[w_wr_index] <= i_wr_data;
            r_board_ai[w_wr_index]  <= i_wr_data;
            r_board_vga[w_wr_index] <= i_wr_data;
        end
    end

    always @(negedge i_clk) begin
        r_rd_fsm_data <= r_board_fsm[{i_rd_fsm_board_sel, w_rd_fsm_addr}];
        r_rd_chk_data <= r_board_chk[{i_rd_chk_board_sel, w_rd_chk_addr}];
        r_rd_ai_data <= r_board_ai[{`BOARD_PLAYER, w_rd_ai_addr}];
        r_rd_vga_data <= r_board_vga[{i_rd_vga_board_sel, w_rd_vga_addr}];

        r_rd_fsm_valid <= w_rd_fsm_valid &&
            ((i_rd_fsm_board_sel == `BOARD_PLAYER) ?
             r_player_valid[w_rd_fsm_addr] : r_ai_valid[w_rd_fsm_addr]);
        r_rd_chk_valid <= w_rd_chk_valid &&
            ((i_rd_chk_board_sel == `BOARD_PLAYER) ?
             r_player_valid[w_rd_chk_addr] : r_ai_valid[w_rd_chk_addr]);
        r_rd_ai_valid <= w_rd_ai_valid &&
            r_player_valid[w_rd_ai_addr];
        r_rd_vga_valid <= w_rd_vga_valid &&
            ((i_rd_vga_board_sel == `BOARD_PLAYER) ?
             r_player_valid[w_rd_vga_addr] : r_ai_valid[w_rd_vga_addr]);
    end

    assign o_rd_fsm_data = (!r_cleared && r_rd_fsm_valid) ? r_rd_fsm_data : `CELL_EMPTY;
    assign o_rd_chk_data = (!r_cleared && r_rd_chk_valid) ? r_rd_chk_data : `CELL_EMPTY;
    assign o_rd_ai_data = (!r_cleared && r_rd_ai_valid) ? r_rd_ai_data : `CELL_EMPTY;
    assign o_rd_vga_data = (!r_cleared && r_rd_vga_valid) ? r_rd_vga_data : `CELL_EMPTY;

endmodule