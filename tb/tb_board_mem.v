`timescale 1ns / 1ps
`include "battleship_defs.vh"

module tb_board_mem;

    localparam integer CLK_PERIOD = 20;

    reg        i_clk;
    reg        i_rst_n;
    reg        i_clear_all;
    reg        i_wr_en;
    reg        i_wr_board_sel;
    reg  [3:0] i_wr_x;
    reg  [3:0] i_wr_y;
    reg  [1:0] i_wr_data;

    reg        i_rd_fsm_board_sel;
    reg  [3:0] i_rd_fsm_x, i_rd_fsm_y;
    reg        i_rd_chk_board_sel;
    reg  [3:0] i_rd_chk_x, i_rd_chk_y;
    reg  [3:0] i_rd_ai_x,  i_rd_ai_y;
    reg        i_rd_vga_board_sel;
    reg  [3:0] i_rd_vga_x, i_rd_vga_y;

    wire [1:0] o_rd_fsm_data;
    wire [1:0] o_rd_chk_data;
    wire [1:0] o_rd_ai_data;
    wire [1:0] o_rd_vga_data;

    integer err_cnt;
    integer test_cnt;

    board_mem u_dut (
        .i_clk              (i_clk),
        .i_rst_n            (i_rst_n),
        .i_clear_all        (i_clear_all),
        .i_wr_en            (i_wr_en),
        .i_wr_board_sel     (i_wr_board_sel),
        .i_wr_x             (i_wr_x),
        .i_wr_y             (i_wr_y),
        .i_wr_data          (i_wr_data),
        .i_rd_fsm_board_sel (i_rd_fsm_board_sel),
        .i_rd_fsm_x         (i_rd_fsm_x),
        .i_rd_fsm_y         (i_rd_fsm_y),
        .o_rd_fsm_data      (o_rd_fsm_data),
        .i_rd_chk_board_sel (i_rd_chk_board_sel),
        .i_rd_chk_x         (i_rd_chk_x),
        .i_rd_chk_y         (i_rd_chk_y),
        .o_rd_chk_data      (o_rd_chk_data),
        .i_rd_ai_x          (i_rd_ai_x),
        .i_rd_ai_y          (i_rd_ai_y),
        .o_rd_ai_data       (o_rd_ai_data),
        .i_rd_vga_board_sel (i_rd_vga_board_sel),
        .i_rd_vga_x         (i_rd_vga_x),
        .i_rd_vga_y         (i_rd_vga_y),
        .o_rd_vga_data      (o_rd_vga_data)
    );

    initial i_clk = 1'b0;
    always #(CLK_PERIOD / 2) i_clk = ~i_clk;

    initial begin
        $dumpfile("tb_board_mem.vcd");
        $dumpvars(0, tb_board_mem);
    end

    task set_write;
        input board_sel;
        input [3:0] x;
        input [3:0] y;
        input [1:0] data;
        begin
            i_wr_board_sel = board_sel;
            i_wr_x = x; 
            i_wr_y = y;
            i_wr_data = data;
            i_wr_en = 1'b1;
        end
    endtask

    task write_cell;
        input       board_sel;
        input [3:0] x;
        input [3:0] y;
        input [1:0] data;
        begin
            @(negedge i_clk);
            set_write(board_sel, x, y, data);
            @(posedge i_clk);
            @(negedge i_clk); #1;
            i_wr_en        = 1'b0;
        end
    endtask

    task check_data;
        input [1:0] port_id;
        input [1:0] actual;
        input [1:0] expected;
        begin
            test_cnt = test_cnt + 1;
            if (actual !== expected) begin
                err_cnt = err_cnt + 1;
                $display("[FAIL] time=%0t RD%0d expected=%b got=%b",
                         $time, port_id + 1, expected, actual);
            end
        end
    endtask

    task check_reads;
        input [1:0] expected_fsm;
        input [1:0] expected_chk;
        input [1:0] expected_ai;
        input [1:0] expected_vga;
        begin
            @(negedge i_clk); #1;
            check_data(2'd0, o_rd_fsm_data, expected_fsm);
            check_data(2'd1, o_rd_chk_data, expected_chk);
            check_data(2'd2, o_rd_ai_data, expected_ai);
            check_data(2'd3, o_rd_vga_data, expected_vga);
        end
    endtask

    task select_pair;
        input [3:0] x;
        input [3:0] y;
        input fsm_board;
        input chk_board;
        input vga_board;
        begin
            i_rd_fsm_board_sel = fsm_board;
            i_rd_fsm_x = x; 
            i_rd_fsm_y = y;
            i_rd_chk_board_sel = chk_board;
            i_rd_chk_x = x; 
            i_rd_chk_y = y;
            i_rd_ai_x = x; 
            i_rd_ai_y = y;
            i_rd_vga_board_sel = vga_board;
            i_rd_vga_x = x; 
            i_rd_vga_y = y;
        end
    endtask

    task check_pair;
        input [3:0] x;
        input [3:0] y;
        input [1:0] expected_player;
        input [1:0] expected_ai;
        begin
            select_pair(x, y, `BOARD_PLAYER, `BOARD_AI, `BOARD_AI);
            check_reads(expected_player, expected_ai, expected_player, expected_ai);
        end
    endtask

    task check_boards;
        input [1:0] expected_player;
        input [1:0] expected_ai;
        integer x;
        integer y;
        begin
            i_rd_fsm_board_sel = `BOARD_PLAYER;
            i_rd_chk_board_sel = `BOARD_AI;
            for (y = 0; y < 10; y = y + 1) begin
                for (x = 0; x < 10; x = x + 1) begin
                    i_rd_fsm_x = x; 
                    i_rd_fsm_y = y;
                    i_rd_chk_x = x; 
                    i_rd_chk_y = y;
                    @(negedge i_clk); #1;
                    check_data(2'd0, o_rd_fsm_data, expected_player);
                    check_data(2'd1, o_rd_chk_data, expected_ai);
                end
            end
        end
    endtask

    task fill_boards;
        input [1:0] player_data;
        input [1:0] ai_data;
        integer x;
        integer y;
        begin
            for (y = 0; y < 10; y = y + 1) begin
                for (x = 0; x < 10; x = x + 1) begin
                    write_cell(`BOARD_PLAYER, x, y, player_data);
                    write_cell(`BOARD_AI, x, y, ai_data);
                end
            end
        end
    endtask

    initial begin
        err_cnt            = 0;
        test_cnt           = 0;
        i_rst_n            = 1'b0;
        i_clear_all        = 1'b0;
        i_wr_en            = 1'b0;
        i_wr_board_sel     = `BOARD_PLAYER;
        i_wr_x             = 4'd0;
        i_wr_y             = 4'd0;
        i_wr_data          = `CELL_EMPTY;
        i_rd_fsm_board_sel = `BOARD_PLAYER;
        i_rd_fsm_x         = 4'd0; i_rd_fsm_y = 4'd0;
        i_rd_chk_board_sel = `BOARD_PLAYER;
        i_rd_chk_x         = 4'd0; i_rd_chk_y = 4'd0;
        i_rd_ai_x          = 4'd0; i_rd_ai_y  = 4'd0;
        i_rd_vga_board_sel = `BOARD_AI;
        i_rd_vga_x         = 4'd0; i_rd_vga_y = 4'd0;

        @(posedge i_clk);
        @(negedge i_clk); #1;
        i_rst_n = 1'b1;
        repeat (512) @(posedge i_clk);
        check_boards(`CELL_EMPTY, `CELL_EMPTY);

        write_cell(`BOARD_PLAYER, 4'd3, 4'd5, `CELL_MISS);
        write_cell(`BOARD_AI, 4'd3, 4'd5, `CELL_HIT);
        write_cell(`BOARD_PLAYER, 4'd0, 4'd1, `CELL_SHIP);
        write_cell(`BOARD_PLAYER, 4'd9, 4'd9, `CELL_MISS);
        write_cell(`BOARD_AI, 4'd0, 4'd0, `CELL_HIT);
        write_cell(`BOARD_AI, 4'd9, 4'd9, `CELL_SHIP);

        @(posedge i_clk); #1;
        i_rd_fsm_board_sel = `BOARD_PLAYER;
        i_rd_fsm_x = 4'd3; 
        i_rd_fsm_y = 4'd5;
        i_rd_chk_board_sel = `BOARD_AI;
        i_rd_chk_x = 4'd0; 
        i_rd_chk_y = 4'd0;
        i_rd_ai_x = 4'd0; 
        i_rd_ai_y = 4'd1;
        i_rd_vga_board_sel = `BOARD_PLAYER;
        i_rd_vga_x = 4'd7; 
        i_rd_vga_y = 4'd3;
        check_reads(`CELL_MISS, `CELL_HIT, `CELL_SHIP, `CELL_EMPTY);
        i_rd_fsm_board_sel = `BOARD_AI;
        check_reads(`CELL_HIT, `CELL_HIT, `CELL_SHIP, `CELL_EMPTY);
        i_rd_chk_board_sel = `BOARD_PLAYER;
        i_rd_chk_x = 4'd0; 
        i_rd_chk_y = 4'd0;
        check_reads(`CELL_HIT, `CELL_EMPTY, `CELL_SHIP, `CELL_EMPTY);
        i_rd_ai_x = 4'd9; 
        i_rd_ai_y = 4'd9;
        check_reads(`CELL_HIT, `CELL_EMPTY, `CELL_MISS, `CELL_EMPTY);
        i_rd_vga_board_sel = `BOARD_AI;
        i_rd_vga_x = 4'd9; 
        i_rd_vga_y = 4'd9;
        check_reads(`CELL_HIT, `CELL_EMPTY, `CELL_MISS, `CELL_SHIP);
        @(posedge i_clk); #1;
        select_pair(4'd0, 4'd1, `BOARD_PLAYER, `BOARD_PLAYER, `BOARD_PLAYER);
        set_write(`BOARD_PLAYER, 4'd0, 4'd1, `CELL_HIT);
        check_reads(`CELL_SHIP, `CELL_SHIP, `CELL_SHIP, `CELL_SHIP);
        @(posedge i_clk);
        check_reads(`CELL_HIT, `CELL_HIT, `CELL_HIT, `CELL_HIT);
        i_wr_en = 1'b0;

        @(posedge i_clk); #1;
        i_rd_fsm_board_sel = `BOARD_PLAYER;
        i_rd_fsm_x = 4'd0; 
        i_rd_fsm_y = 4'd1;
        i_rd_chk_board_sel = `BOARD_AI;
        i_rd_chk_x = 4'd9; 
        i_rd_chk_y = 4'd9;
        i_rd_ai_x = 4'd3; 
        i_rd_ai_y = 4'd5;
        i_rd_vga_board_sel = `BOARD_PLAYER;
        i_rd_vga_x = 4'd0; 
        i_rd_vga_y = 4'd0;
        set_write(`BOARD_AI, 4'd0, 4'd0, `CELL_MISS);
        check_reads(`CELL_HIT, `CELL_SHIP, `CELL_MISS, `CELL_EMPTY);
        @(posedge i_clk);
        check_reads(`CELL_HIT, `CELL_SHIP, `CELL_MISS, `CELL_EMPTY);
        i_wr_en = 1'b0;

        i_rd_chk_board_sel = `BOARD_AI;
        i_rd_chk_x = 4'd0; 
        i_rd_chk_y = 4'd0;
        check_reads(`CELL_HIT, `CELL_MISS, `CELL_MISS, `CELL_EMPTY);

        @(negedge i_clk);
        i_wr_data = `CELL_HIT;
        i_wr_en = 1'b0;
        @(posedge i_clk);
        check_reads(`CELL_HIT, `CELL_MISS, `CELL_MISS, `CELL_EMPTY);

        write_cell(`BOARD_AI, 4'd0, 4'd1, `CELL_SHIP);
        write_cell(`BOARD_PLAYER, 4'd0, 4'd0, `CELL_SHIP);
        write_cell(`BOARD_PLAYER, 4'd7, 4'd3, `CELL_MISS);
        write_cell(`BOARD_AI, 4'd7, 4'd3, `CELL_HIT);

        write_cell(`BOARD_PLAYER, 4'd10, 4'd0, `CELL_EMPTY);
        check_pair(4'd0, 4'd1, `CELL_HIT, `CELL_SHIP);
        check_pair(4'd10, 4'd0, `CELL_EMPTY, `CELL_EMPTY);

        write_cell(`BOARD_AI, 4'd8, 4'd12, `CELL_EMPTY);
        check_pair(4'd0, 4'd0, `CELL_SHIP, `CELL_MISS);
        select_pair(4'd8, 4'd12, `BOARD_AI, `BOARD_PLAYER, `BOARD_PLAYER);
        check_reads(`CELL_EMPTY, `CELL_EMPTY, `CELL_EMPTY, `CELL_EMPTY);

        write_cell(`BOARD_PLAYER, 4'd15, 4'd15, `CELL_EMPTY);
        check_pair(4'd7, 4'd3, `CELL_MISS, `CELL_HIT);
        check_pair(4'd15, 4'd15, `CELL_EMPTY, `CELL_EMPTY);

        write_cell(`BOARD_PLAYER, 4'd7, 4'd3, `CELL_EMPTY);
        check_pair(4'd7, 4'd3, `CELL_EMPTY, `CELL_HIT);

        @(posedge i_clk); #1;
        i_rst_n = 1'b0;
        set_write(`BOARD_PLAYER, 4'd9, 4'd9, `CELL_HIT);
        check_pair(4'd9, 4'd9, `CELL_MISS, `CELL_SHIP);
        @(posedge i_clk);
        check_pair(4'd9, 4'd9, `CELL_EMPTY, `CELL_EMPTY);
        i_rst_n = 1'b1;
        i_wr_en = 1'b0;
        repeat (512) @(posedge i_clk);
        check_pair(4'd0, 4'd1, `CELL_EMPTY, `CELL_EMPTY);

        fill_boards(`CELL_MISS, `CELL_SHIP);
        check_boards(`CELL_MISS, `CELL_SHIP);
        @(posedge i_clk); #1;
        i_clear_all = 1'b1;
        set_write(`BOARD_AI, 4'd9, 4'd9, `CELL_HIT);
        check_pair(4'd9, 4'd9, `CELL_MISS, `CELL_SHIP);
        @(posedge i_clk);
        @(negedge i_clk); #1;
        i_clear_all = 1'b0;
        i_wr_en = 1'b0;
        repeat (512) @(posedge i_clk);
        check_boards(`CELL_EMPTY, `CELL_EMPTY);

        write_cell(`BOARD_PLAYER, 4'd9, 4'd9, `CELL_SHIP);
        write_cell(`BOARD_AI, 4'd9, 4'd9, `CELL_HIT);
        check_pair(4'd9, 4'd9, `CELL_SHIP, `CELL_HIT);

        if (err_cnt == 0)
            $display("[PASS] tb_board_mem M9K: %0d checks.", test_cnt);
        else
            $display("[FAIL] tb_board_mem M9K: %0d errors / %0d checks.", err_cnt, test_cnt);
        $finish;
    end

endmodule