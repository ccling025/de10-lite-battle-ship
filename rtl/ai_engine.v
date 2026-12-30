`timescale 1ns / 1ps
`include "battleship_defs.vh"

module ai_engine (
    input  wire       i_clk,
    input  wire       i_rst_n,
    input wire i_clear_all,
    input wire i_ai_mode,

    input  wire       i_ai_req,
	 input  wire [1:0] i_rd_ai_data,
	 output reg [3:0] o_rd_ai_x,
	 output reg [3:0] o_rd_ai_y,
    output reg  [3:0] o_ai_target_x,
    output reg  [3:0] o_ai_target_y,
    output reg        o_ai_valid,
    output wire [7:0] o_rand_val
);

//add target and push -> 2**3
    localparam [2:0] ST_IDLE   = 3'd0;
    localparam [2:0] ST_RANDOM = 3'd1;
    localparam [2:0] ST_SCAN   = 3'd2;
    localparam [2:0] ST_TARGET = 3'd3;
    localparam [2:0] ST_PUSH   = 3'd4;

    //direction of push
    localparam [1:0] DIR_UP    = 2'd0;
    localparam [1:0] DIR_DOWN  = 2'd1;
    localparam [1:0] DIR_LEFT  = 2'd2;
    localparam [1:0] DIR_RIGHT = 2'd3;

    // The counter holds the number of previous collisions, from 0 to 63.
	 
    localparam [5:0] LAST_RETRY = 6'd63;

    reg  [2:0] r_state;
    reg  [5:0] r_fail_count;
    reg  [3:0] r_scan_x, r_scan_y;
    reg  [7:0] r_lfsr;


    //FIFO Q store 8*64 {y, x}
    reg [7:0] r_fifo [0:63];
    reg [6:0] r_read_ptr, r_write_ptr;
    reg [1:0] r_push_dir;

    wire w_fifo_empty = (r_read_ptr == r_write_ptr);

    wire w_fifo_full =
        (r_read_ptr[5:0] == r_write_ptr[5:0]) &&
        (r_read_ptr[6] != r_write_ptr[6]);

    wire [7:0] w_fifo_head = r_fifo[r_read_ptr[5:0]];

    // 1. random number
    wire w_feedback = r_lfsr[7] ^ r_lfsr[5] ^ r_lfsr[4] ^ r_lfsr[3];
    assign o_rand_val = r_lfsr;


    always @(posedge i_clk) begin
        if (!i_rst_n || r_lfsr == 8'h00)
            r_lfsr <= 8'hA5;
        else begin
            r_lfsr[7] <= r_lfsr[6];
				r_lfsr[6] <= r_lfsr[5];
				r_lfsr[5] <= r_lfsr[4];
				r_lfsr[4] <= r_lfsr[3];
				r_lfsr[3] <= r_lfsr[2];
				r_lfsr[2] <= r_lfsr[1];
				r_lfsr[1] <= r_lfsr[0];
				r_lfsr[0] <= w_feedback;
                end
    end

    // 2. trans to coordinate
    wire [7:0] w_sample = r_lfsr - 8'd1;
    wire [3:0] w_rand_x = w_sample[3:0];
    wire [3:0] w_rand_y = w_sample[7:4];
    wire w_random_probe = (r_state == ST_RANDOM)&&(w_rand_x <= `MAX_COORD)&& (w_rand_y <= `MAX_COORD);
    wire w_scanning = (r_state == ST_SCAN);
    
    wire w_target_probe = (r_state == ST_TARGET) && !w_fifo_empty;

//MUX
     always @(*) begin
        if (w_target_probe) begin
            o_rd_ai_x = w_fifo_head[3:0];
            o_rd_ai_y = w_fifo_head[7:4];
        end else if (w_scanning) begin
            o_rd_ai_x = r_scan_x;
            o_rd_ai_y = r_scan_y;
        end else if (w_random_probe) begin
            o_rd_ai_x = w_rand_x;
            o_rd_ai_y = w_rand_y;
        end else begin
            o_rd_ai_x = 4'd0;
            o_rd_ai_y = 4'd0;
        end
    end




    // 3. is attackable
    wire w_untried = (i_rd_ai_data == `CELL_EMPTY) || (i_rd_ai_data == `CELL_SHIP);
    wire w_accept = (w_random_probe || w_scanning || w_target_probe) && w_untried;

    // CHECK neighbor IS accepted shot.
    reg [3:0] w_push_x, w_push_y;
    reg       w_push_valid;

    always @(*) begin
        w_push_x = o_ai_target_x;
        w_push_y = o_ai_target_y;
        w_push_valid = 1'b0;

        case (r_push_dir)
            DIR_UP: begin
                if (o_ai_target_y > 4'd0) begin
                    w_push_y = o_ai_target_y - 4'd1;
                    w_push_valid = 1'b1;
                end
            end
            DIR_DOWN: begin
                if (o_ai_target_y < `MAX_COORD) begin
                    w_push_y = o_ai_target_y + 4'd1;
                    w_push_valid = 1'b1;
                end
            end
            DIR_LEFT: begin
                if (o_ai_target_x > 4'd0) begin
                    w_push_x = o_ai_target_x - 4'd1;
                    w_push_valid = 1'b1;
                end
            end
            DIR_RIGHT: begin
                if (o_ai_target_x < `MAX_COORD) begin
                    w_push_x = o_ai_target_x + 4'd1;
                    w_push_valid = 1'b1;
                end
            end
            default: w_push_valid = 1'b0;
        endcase
    end


    // 4. small fsm for this part
    always @(posedge i_clk) begin
        if (!i_rst_n|| i_clear_all) begin
            r_state       <= ST_IDLE;
            r_fail_count  <= 6'd0;
            r_scan_x      <= 4'd0;
            r_scan_y      <= 4'd0;
            r_read_ptr    <= 7'd0;
            r_write_ptr   <= 7'd0;
            r_push_dir    <= DIR_UP;
            o_ai_target_x <= 4'd0;
            o_ai_target_y <= 4'd0;
            o_ai_valid    <= 1'b0;
		end else begin
            o_ai_valid <= 1'b0;

        if (w_target_probe)
            r_read_ptr <= r_read_ptr + 7'd1;

				// until accetable coordinate 
        if (w_accept) begin
            o_ai_target_x <= o_rd_ai_x;
            o_ai_target_y <= o_rd_ai_y;
            o_ai_valid    <= 1'b1;

            if (i_ai_mode && i_rd_ai_data == `CELL_SHIP) begin
                r_push_dir <= DIR_UP;
                r_state    <= ST_PUSH;
            end else begin
                
                r_state <= ST_IDLE;
            end
        end else begin
            // inform fsm

            case (r_state)
					// =1 go to randum
                ST_IDLE: begin
                    if (i_ai_req) begin
                        r_fail_count <= 6'd0;

                        if (i_ai_mode && !w_fifo_empty)
	                                r_state <= ST_TARGET;
	                            else

                        r_state      <= ST_RANDOM;
                    end
                end

					 //only in range count
                ST_RANDOM: begin
                    // over 64, by scan
                    if (w_random_probe) begin
                        if (r_fail_count == LAST_RETRY) begin
                            r_scan_x <= 4'd0;
                            r_scan_y <= 4'd0;
                            r_state  <= ST_SCAN;
                        end else begin
                            r_fail_count <= r_fail_count + 6'd1;
                        end
                    end
                end

                ST_SCAN: begin
                    // search in order
                    if (r_scan_x < `MAX_COORD) begin
                        r_scan_x <= r_scan_x + 4'd1;
                    end else if (r_scan_y < `MAX_COORD) begin
                        r_scan_x <= 4'd0;
                        r_scan_y <= r_scan_y + 4'd1;
                    end else begin
                        // undefine behavior back to state 
                        r_state <= ST_IDLE;
                    end
                end
	
	                    ST_TARGET: begin
	                        if (w_fifo_empty)
	                            r_state <= ST_RANDOM;
	                    end
	
	                    ST_PUSH: begin
	                        if (w_push_valid&& !w_fifo_full) begin
	                            r_fifo[r_write_ptr[5:0]] <= {w_push_y, w_push_x};
	                            r_write_ptr <= r_write_ptr + 7'd1;
	                        end
	
	                        if (r_push_dir == DIR_RIGHT)
	                            r_state <= ST_IDLE;
	                        else
	                            r_push_dir <= r_push_dir + 2'd1;
                end


                default: r_state <= ST_IDLE;
            endcase
        end
    end
end
endmodule
