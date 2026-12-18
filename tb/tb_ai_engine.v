`timescale 1ns / 1ps
`include "battleship_defs.vh"

module tb_ai_engine;

    reg        i_clk, i_rst_n, i_ai_req;
    wire [1:0] i_rd_ai_data;
    wire [3:0] o_rd_ai_x, o_rd_ai_y;
    wire [3:0] o_ai_target_x, o_ai_target_y;
    wire       o_ai_valid;
    wire [7:0] o_rand_val;

    ai_engine dut (
        .i_clk         (i_clk),
        .i_rst_n       (i_rst_n),
        .i_ai_req      (i_ai_req),
        .i_rd_ai_data  (i_rd_ai_data),
        .o_rd_ai_x     (o_rd_ai_x),
        .o_rd_ai_y     (o_rd_ai_y),
        .o_ai_target_x (o_ai_target_x),
        .o_ai_target_y (o_ai_target_y),
        .o_ai_valid    (o_ai_valid),
        .o_rand_val    (o_rand_val)
    );

    reg [1:0] r_board [0:99];
    assign i_rd_ai_data = r_board[10 * o_rd_ai_y + o_rd_ai_x];

    integer i;

    always #10 i_clk = ~i_clk;

    initial begin
        i_clk = 0;
        i_rst_n = 0;
        i_ai_req = 0;

        for (i = 0; i < 100; i = i + 1)
            r_board[i] = `CELL_EMPTY;

        // Test 1: The first target (9,4) is empty.
        repeat (2) @(negedge i_clk);
        i_rst_n = 1;
        i_ai_req = 1;
        @(negedge i_clk);
        i_ai_req = 0;

        @(negedge i_clk);
        if (o_ai_valid && o_ai_target_x == 9 && o_ai_target_y == 4)
            $display("Test 1 PASS");
        else
            $display("Test 1 FAIL");

        // Test 2: Reset to repeat the same random sequence.
        // Board index = 10*y + x.
        i_rst_n = 0;
        r_board[49] = `CELL_MISS;  // (9,4)
        r_board[94] = `CELL_HIT;   // (4,9)
        r_board[29] = `CELL_SHIP;  // (9,2)

        repeat (2) @(negedge i_clk);
        i_rst_n = 1;
        i_ai_req = 1;
        @(negedge i_clk);
        i_ai_req = 0;

        // Skip the two cells that were already attacked.
        repeat (2) begin
            @(negedge i_clk);
            if (o_ai_valid !== 1'b0) begin
                $display("Test 2 FAIL: early response");
                $finish;
            end
        end

        @(negedge i_clk);
        if (o_ai_valid && o_ai_target_x == 9 && o_ai_target_y == 2)
            $display("Test 2 PASS");
        else
            $display("Test 2 FAIL");

        $finish;
    end
endmodule
