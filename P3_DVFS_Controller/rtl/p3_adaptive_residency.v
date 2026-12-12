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

// Adaptive residency timer.
// After every completed transition the controller must stay at the new
// level for a minimum number of workload epochs before it may move again.
//   SHORT  = qualified urgent upshift
//   LONG   = frequent switching was seen when the last transition finished
//   NORMAL = everything else
// The lengths are counted in epochs. The parameter names still say CYCLES
// because the first version of this module counted clock cycles.
module p3_adaptive_residency #(
    parameter SHORT_CYCLES  = 2,
    parameter NORMAL_CYCLES = 4,
    parameter LONG_CYCLES   = 8,
    parameter COUNT_WIDTH   = 4
)(
    input wire clk,
    input wire rst_n,

    input wire epoch_done, // one pulse per workload epoch
    input wire transition_done, // one pulse when the FSM commits a new level

    // Must already be qualified: only high for a valid, persistent upshift
    // candidate that the utilization agrees with (see the policy module)
    input wire urgent_change,
    input wire frequent_switching, // from the switching detector

    output wire residency_done // determines whether it permits transition or not
);
reg [COUNT_WIDTH-1:0] residency_count; // how many epochs have passed since the last transition
reg [COUNT_WIDTH-1:0] residency_limit; // NORMAL or LONG, chosen when the last transition finished

wire [COUNT_WIDTH-1:0] selected_limit; // limit that applies right now

// A qualified urgent upshift has priority and only needs the SHORT wait.
// Urgency is not stored. It is used only while it is asserted, so an old
// urgent request cannot shorten a later downshift.
// It can only shorten the wait, never lengthen it.
assign selected_limit = (urgent_change && residency_limit > SHORT_CYCLES) ? SHORT_CYCLES : residency_limit;

// never done in the cycle a transition completes
assign residency_done = (residency_count >= selected_limit) && !transition_done;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        // No transition has happened yet, so nothing has to be waited for
        residency_count <= 0;
        residency_limit <= 0;
    end
    else if (transition_done) begin
        // Restart the wait. LONG or NORMAL is fixed here for this residency
        // period. A later change of frequent_switching applies next time.
        residency_count <= 0;
        if (frequent_switching)
            residency_limit <= LONG_CYCLES;
        else
            residency_limit <= NORMAL_CYCLES;
    end
    else begin
        // count epochs, not clock cycles, and stop at the limit
        if (epoch_done && residency_count < residency_limit) begin
            residency_count <= residency_count + 1'b1;
        end
    end
end




endmodule
