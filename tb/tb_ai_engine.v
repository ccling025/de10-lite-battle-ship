
`timescale 1ns / 1ps
`include "battleship_defs.vh"

module tb_ai_engine;

    reg i_clk, i_rst_n, i_ai_req;
    reg i_clear_all, i_ai_mode;

    wire [1:0] i_rd_ai_data;
    wire [3:0] o_rd_ai_x, o_rd_ai_y;
    wire [3:0] o_ai_target_x, o_ai_target_y;
    wire o_ai_valid;
    wire [7:0] o_rand_val;

    reg [1:0] board [0:99];

    ai_engine dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_clear_all(i_clear_all),
        .i_ai_mode(i_ai_mode),
        .i_ai_req(i_ai_req),
        .i_rd_ai_data(i_rd_ai_data),
        .o_rd_ai_x(o_rd_ai_x),
        .o_rd_ai_y(o_rd_ai_y),
        .o_ai_target_x(o_ai_target_x),
        .o_ai_target_y(o_ai_target_y),
        .o_ai_valid(o_ai_valid),
        .o_rand_val(o_rand_val)
    );

    assign i_rd_ai_data = board[10 * o_rd_ai_y + o_rd_ai_x];

    always #10 i_clk = ~i_clk;

    always @(negedge i_clk) begin
        if (i_rst_n) begin
            if (o_rd_ai_x > 9 || o_rd_ai_y > 9)
                $fatal(1, "Invalid address");
        end
    end

    task fill_board;
        input [1:0] value;
        integer i;
        begin
            for (i = 0; i < 100; i = i + 1)
                board[i] = value;
        end
    endtask

    task reset;
        input mode;
        begin
            @(negedge i_clk);
            i_rst_n = 0;
            i_ai_req = 0;
            i_clear_all = 0;
            i_ai_mode = mode;

            repeat (2) @(negedge i_clk);
            i_rst_n = 1;
        end
    endtask

    task wait_seed;
        input [7:0] seed;
        integer count;
        begin
            count = 0;

            while (o_rand_val !== seed && count < 255) begin
                @(negedge i_clk);
                count = count + 1;
            end

            if (o_rand_val !== seed)
                $fatal(1, "Seed not found");
        end
    endtask

    task request;
        begin
            i_ai_req = 1;
            @(negedge i_clk);
            i_ai_req = 0;
        end
    endtask

    task check_shot;
        input [3:0] x, y;
        input integer clocks;
        integer count, pos;
        begin
            request;

            count = 0;

            while (o_ai_valid !== 1'b1 && count < 400) begin
                @(negedge i_clk);
                count = count + 1;
            end

            if (o_ai_valid !== 1'b1)
                $fatal(1, "Timeout");

            if (o_ai_target_x !== x || o_ai_target_y !== y)
                $fatal(1, "Wrong target: (%d,%d), expected (%d,%d)",
                       o_ai_target_x, o_ai_target_y, x, y);

            if (count != clocks)
                $fatal(1, "Wrong clock count: %d", count);

            pos = 10 * o_ai_target_y + o_ai_target_x;

            if (board[pos] == `CELL_EMPTY)
                board[pos] = `CELL_MISS;
            else if (board[pos] == `CELL_SHIP)
                board[pos] = `CELL_HIT;
            else
                $fatal(1, "Repeated shot");

            @(negedge i_clk);

            if (o_ai_valid !== 1'b0)
                $fatal(1, "Valid pulse error");
        end
    endtask

    initial begin
        i_clk = 0;
        i_rst_n = 0;
        i_ai_req = 0;
        i_clear_all = 0;
        i_ai_mode = 0;

        fill_board(`CELL_EMPTY);
        reset(0);

        check_shot(9, 4, 1);
        $display("Test A1 PASS");


        fill_board(`CELL_EMPTY);

        board[49] = `CELL_MISS;
        board[94] = `CELL_HIT;
        board[29] = `CELL_SHIP;

        reset(0);

        check_shot(9, 2, 3);

        repeat (10) @(negedge i_clk);
        wait_seed(8'h80);

        check_shot(0, 0, 1);
        $display("Test A2 PASS");


        fill_board(`CELL_MISS);

        board[99] = `CELL_EMPTY;

        reset(0);
        wait_seed(8'h01);

        check_shot(9, 9, 245);
        $display("Test A3 PASS");


        fill_board(`CELL_MISS);
        reset(0);

        request;

        repeat (400) begin
            @(negedge i_clk);

            if (o_ai_valid !== 1'b0)
                $fatal(1, "Board is full");
        end

        $display("Test A4 PASS");


        fill_board(`CELL_EMPTY);

        board[39] = `CELL_MISS;
        board[49] = `CELL_SHIP;
        board[59] = `CELL_SHIP;

        reset(1);

        check_shot(9, 4, 1);

        repeat (10) @(negedge i_clk);
        check_shot(9, 5, 2);

        repeat (10) @(negedge i_clk);
        check_shot(8, 4, 1);

        repeat (10) @(negedge i_clk);
        check_shot(9, 6, 2);

        $display("Test B1 PASS");


        i_clear_all = 1;
        fill_board(`CELL_EMPTY);

        @(negedge i_clk);
        i_clear_all = 0;

        wait_seed(8'h80);

        check_shot(0, 0, 1);
        $display("Test B2 PASS");


        fill_board(`CELL_EMPTY);

        board[0] = `CELL_SHIP;
        board[10] = `CELL_MISS;
        board[1] = `CELL_HIT;

        reset(1);
        wait_seed(8'h80);

        check_shot(0, 0, 1);

        repeat (10) @(negedge i_clk);
        wait_seed(8'hA5);

        check_shot(3, 5, 4);
        $display("Test B3 PASS");


        $display("All tests PASS");
        $finish;
    end

endmodule

