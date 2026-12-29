`timescale 1ns / 1ps
`include "battleship_defs.vh"


module ai_engine (
    input  wire       i_clk,
    input  wire       i_rst_n,
    input  wire       i_ai_req,
	 input  wire [1:0] i_rd_ai_data,
	 output reg [3:0] o_rd_ai_x,
	 output reg [3:0] o_rd_ai_y,
    output reg  [3:0] o_ai_target_x,
    output reg  [3:0] o_ai_target_y,
    output reg        o_ai_valid,
    output wire [7:0] o_rand_val
);

    localparam [1:0] ST_IDLE   = 2'd0;
    localparam [1:0] ST_RANDOM = 2'd1;
    localparam [1:0] ST_SCAN   = 2'd2;
    // The counter holds the number of previous collisions, from 0 to 63.
    localparam [5:0] LAST_RETRY = 6'd63;

    reg  [1:0] r_state;
    reg  [5:0] r_fail_count;
    reg  [3:0] r_scan_x, r_scan_y;
    reg  [7:0] r_lfsr;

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

	 
    // Keep the address in range even on discarded samples. The parked
    // address (0,0) counts as a probe only when selected by either mode.
    always @(*) begin
		 if (w_scanning) begin
			  o_rd_ai_x = r_scan_x;
			  o_rd_ai_y = r_scan_y;
		 end
		 else if (w_random_probe) begin
			  o_rd_ai_x = w_rand_x;
			  o_rd_ai_y = w_rand_y;
		 end
		 else begin
			  o_rd_ai_x = 4'd0;
			  o_rd_ai_y = 4'd0;
		 end
	end

    // 3. is attackable
    wire w_untried = (i_rd_ai_data == `CELL_EMPTY) || (i_rd_ai_data == `CELL_SHIP);
    wire w_accept  = (w_random_probe || w_scanning) && w_untried;

    // 4. small fsm for this part
    always @(posedge i_clk) begin
        if (!i_rst_n) begin
            r_state       <= ST_IDLE;
            r_fail_count  <= 6'd0;
            r_scan_x      <= 4'd0;
            r_scan_y      <= 4'd0;
            o_ai_target_x <= 4'd0;
            o_ai_target_y <= 4'd0;
            o_ai_valid    <= 1'b0;
				
				// until accetable coordinate 
        end else if (w_accept) begin
            o_ai_target_x <= o_rd_ai_x;
            o_ai_target_y <= o_rd_ai_y;
            o_ai_valid    <= 1'b1;
            r_state       <= ST_IDLE;
        end else begin
            // inform fsm
            o_ai_valid <= 1'b0;
            case (r_state)
					// =1 go to randum
                ST_IDLE: begin
                    if (i_ai_req) begin
                        r_fail_count <= 6'd0;
                        r_state      <= ST_RANDOM;
                    end
                end

					 // 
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

                default: r_state <= ST_IDLE;
            endcase
        end
    end
endmodule
