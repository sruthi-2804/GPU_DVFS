
`timescale 1ns / 1ps

module p3_candidate_cost_top (
    input wire [1:0] workload_class,
    input wire [1:0] current_level,

    output wire [1:0] candidate_state,
    output wire transition_needed,

    output wire [31:0] settle_ps,
    output wire [15:0] settle_cycles,
    output wire [31:0] energy_fj,
    output wire cost_valid
);

    // P3 candidate selection
    p3_candidate_selector u_candidate (
        .workload_class(workload_class),
        .current_state(current_level),
        .candidate_state(candidate_state),
        .transition_needed(transition_needed)
    );

    // Reuse P1's existing transition-cost matrix
    p1_pll_transition_cost u_cost (
        .from_sel(current_level),
        .to_sel(candidate_state),
        .settle_ps(settle_ps),
        .settle_cycles(settle_cycles),
        .energy_fj(energy_fj),
        .cost_valid(cost_valid)
    );

endmodule
