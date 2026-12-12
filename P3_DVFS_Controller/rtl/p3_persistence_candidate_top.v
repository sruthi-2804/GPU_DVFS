
`timescale 1ns / 1ps

module p3_persistence_candidate_top #(
    parameter integer PERSIST_THRESHOLD = 3
)(
    input wire clk,
    input wire rst_n,
    input wire class_valid,
    input wire [1:0] workload_class,
    input wire [1:0] current_level,

    output wire [1:0] stable_class,
    output wire stable_valid,
    output wire [1:0] candidate_state,
    output wire transition_needed,
    output wire candidate_approved
);

    // Persistence counter
    p3_persistence_counter #(
        .PERSIST_THRESHOLD(PERSIST_THRESHOLD)
    ) u_persistence (
        .clk(clk),
        .rst_n(rst_n),
        .class_valid(class_valid),
        .workload_class(workload_class),
        .stable_class(stable_class),
        .stable_valid(stable_valid)
    );

    // Candidate selector uses stable workload
    p3_candidate_selector u_candidate (
        .workload_class(stable_class),
        .current_state(current_level),
        .candidate_state(candidate_state),
        .transition_needed(transition_needed)
    );

    // Approve only a valid, stable candidate
    
    //reset inactive,workload reach persistant thresh,candidate differs from the current GPU state,the accepted workload class is not the rejected 11 encoding.

   assign candidate_approved =
    rst_n &&
    stable_valid &&
    transition_needed;

endmodule
