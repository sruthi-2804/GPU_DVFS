`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 09.11.2026 05:46:29
// Design Name: 
// Module Name: p3_adaptive_residency
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

// residency lengths are counted in epochs
module p3_adaptive_residency #(
    parameter SHORT_CYCLES  = 2,
    parameter NORMAL_CYCLES = 4,
    parameter LONG_CYCLES   = 8,
    parameter COUNT_WIDTH   = 4
)(
    input wire clk,
    input wire rst_n,

    input wire epoch_done, // one pulse per workload epoch
    input wire transition_done,
    input wire urgent_change,
    input wire frequent_switching,

    output wire residency_done // determines whether it permits transition or not
);
reg [COUNT_WIDTH-1:0] residency_count; // how many epochs have passed
reg [COUNT_WIDTH-1:0] residency_limit; //the controller blocks new transitions until residency_count is met

wire [COUNT_WIDTH-1:0] selected_limit; //duration currently recommended by the adaptive policy

// frequent_switching has priority over urgent_change
assign selected_limit = frequent_switching ? LONG_CYCLES : urgent_change ? SHORT_CYCLES : NORMAL_CYCLES;

// never done in the cycle a transition completes
assign residency_done = (residency_count >= residency_limit) && !transition_done;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        residency_count <= 0;
        residency_limit <= 0;
    end
    else if (transition_done) begin
        residency_count <= 0;
        residency_limit <= selected_limit;
    end
    else begin
        // count epochs, not clock cycles
        if (epoch_done && residency_count < residency_limit) begin
            residency_count <= residency_count + 1'b1;
        end

        // an urgent request shortens the remaining wait to SHORT
        if (urgent_change && !frequent_switching && residency_limit > SHORT_CYCLES) begin
            residency_limit <= SHORT_CYCLES;
        end
    end
end




endmodule
