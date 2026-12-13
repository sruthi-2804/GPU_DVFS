
`timescale 1ns / 1ps

// Candidate selector together with the standalone transition-cost lookup.
// This is an older wrapper. It is not part of p3_dvfs_top.
// It used to take the cost from P1's table. It now uses the same synthetic
// energy values as p3_dvfs_top, so no P1 file is needed.

module p3_candidate_cost_top #(

    // SYNTHETIC transition energy in femtojoules, same defaults as p3_dvfs_top.
    // A value of 0 means "not characterized".
    parameter ENERGY_LOW_MED_FJ  = 450000000,   // 450 nJ
    parameter ENERGY_LOW_HIGH_FJ = 900000000,   // 900 nJ
    parameter ENERGY_MED_LOW_FJ  = 300000000,   // 300 nJ
    parameter ENERGY_MED_HIGH_FJ = 600000000,   // 600 nJ
    parameter ENERGY_HIGH_LOW_FJ = 720000000,   // 720 nJ
    parameter ENERGY_HIGH_MED_FJ = 360000000    // 360 nJ

)(
    input wire [1:0] workload_class,
    input wire [1:0] current_level,

    output wire [1:0] candidate_state,
    output wire transition_needed,

    output reg [31:0] energy_fj,
    output wire cost_valid
);

    localparam LOW    = 2'b00;
    localparam MEDIUM = 2'b01;
    localparam HIGH   = 2'b10;

    // P3 candidate selection
    p3_candidate_selector u_candidate (
        .workload_class(workload_class),
        .current_state(current_level),
        .candidate_state(candidate_state),
        .transition_needed(transition_needed)
    );

    // Energy of the transition from current_level to candidate_state.
    // Same level or an invalid level code gives 0.
    always @(*) begin
        case ({current_level, candidate_state})
            {LOW, MEDIUM}:  energy_fj = ENERGY_LOW_MED_FJ;
            {LOW, HIGH}:    energy_fj = ENERGY_LOW_HIGH_FJ;
            {MEDIUM, LOW}:  energy_fj = ENERGY_MED_LOW_FJ;
            {MEDIUM, HIGH}: energy_fj = ENERGY_MED_HIGH_FJ;
            {HIGH, LOW}:    energy_fj = ENERGY_HIGH_LOW_FJ;
            {HIGH, MEDIUM}: energy_fj = ENERGY_HIGH_MED_FJ;
            default:        energy_fj = 32'd0;
        endcase
    end

    // The cost is usable only for a real transition with a known energy
    assign cost_valid = (energy_fj != 32'd0);

endmodule
