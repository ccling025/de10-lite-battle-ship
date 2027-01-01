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

    (* ramstyle = "M9K, no_rw_check" *) reg [1:0] r_board_fsm [0:511];
    (* ramstyle = "M9K, no_rw_check" *) reg [1:0] r_board_chk [0:511];
    (* ramstyle = "M9K, no_rw_check" *) reg [1:0] r_board_ai [0:511];
    (* ramstyle = "M9K, no_rw_check" *) reg [1:0] r_board_vga [0:511];

    reg r_clearing;
    reg [8:0] r_clr_addr;
    reg r_rd_clearing;
    reg [1:0] r_rd_fsm_data, r_rd_chk_data, r_rd_ai_data, r_rd_vga_data;

    wire w_wr_valid;
    wire w_wr_en;
    wire [8:0] w_wr_addr;
    wire [1:0] w_wr_data;

    assign w_wr_valid = (i_wr_x <= `MAX_COORD) &&
                        (i_wr_y <= `MAX_COORD);
    assign w_wr_en = i_rst_n && !i_clear_all &&
                     (r_clearing || (i_wr_en && w_wr_valid));
    assign w_wr_addr = r_clearing ? r_clr_addr : {i_wr_board_sel, i_wr_y, i_wr_x};
    assign w_wr_data = r_clearing ? `CELL_EMPTY : i_wr_data;

    always @(posedge i_clk) begin
        if (!i_rst_n || i_clear_all) begin
            r_clearing <= 1'b1;
            r_clr_addr <= 9'd0;
        end else if (r_clearing) begin
            r_clr_addr <= r_clr_addr + 9'd1;
            if (r_clr_addr == 9'd511)
                r_clearing <= 1'b0;
        end
    end

    always @(posedge i_clk) begin
        if (w_wr_en) begin
            r_board_fsm[w_wr_addr] <= w_wr_data;
            r_board_chk[w_wr_addr] <= w_wr_data;
            r_board_ai[w_wr_addr]  <= w_wr_data;
            r_board_vga[w_wr_addr] <= w_wr_data;
        end
    end

    always @(negedge i_clk) begin
        r_rd_clearing <= r_clearing;
        r_rd_fsm_data <= r_board_fsm[{i_rd_fsm_board_sel, i_rd_fsm_y, i_rd_fsm_x}];
        r_rd_chk_data <= r_board_chk[{i_rd_chk_board_sel, i_rd_chk_y, i_rd_chk_x}];
        r_rd_ai_data  <= r_board_ai[{`BOARD_PLAYER, i_rd_ai_y, i_rd_ai_x}];
        r_rd_vga_data <= r_board_vga[{i_rd_vga_board_sel, i_rd_vga_y, i_rd_vga_x}];
    end

    assign o_rd_fsm_data = (r_clearing || r_rd_clearing) ? `CELL_EMPTY : r_rd_fsm_data;
    assign o_rd_chk_data = (r_clearing || r_rd_clearing) ? `CELL_EMPTY : r_rd_chk_data;
    assign o_rd_ai_data  = (r_clearing || r_rd_clearing) ? `CELL_EMPTY : r_rd_ai_data;
    assign o_rd_vga_data = (r_clearing || r_rd_clearing) ? `CELL_EMPTY : r_rd_vga_data;

endmodule