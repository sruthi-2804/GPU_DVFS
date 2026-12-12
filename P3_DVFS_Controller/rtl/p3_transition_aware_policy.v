
`timescale 1ns / 1ps

// Final transition approval for the P3 DVFS controller.
// This is the only module that decides whether a transition may start.
// It is purely combinational. The FSM carries out the approved transition.

module p3_transition_aware_policy (

    // Level the GPU is running at now (owned by the FSM)
    input wire [1:0] current_level,

    // Level wanted by the workload (from the candidate selector)
    input wire [1:0] candidate_state,

    // Level suggested by the utilization hysteresis controller
    input wire [1:0] recommended_level,
    input wire utilization_valid,

    input wire candidate_valid,   // a stable workload class exists
    input wire persistence_ok,    // the class has persisted and is still fresh
    input wire residency_ok,      // minimum time at the current level has passed

    input wire cost_valid,        // transition cost is known for this move
    input wire transition_worthy, // energy saved > transition energy (downshift)
    input wire performance_ok,    // candidate still meets performance (downshift)

    input wire urgent_change,     // raw urgent request from outside
    input wire fsm_busy,          // a transition is already in progress

    output wire hysteresis_ok,    // utilization agrees with the direction
    output wire urgent_upshift,   // qualified urgent request for the residency timer

    output reg transition_approved,
    output reg [1:0] requested_level

);

    // Operating levels. 2'b11 is not a valid level.

    localparam LOW    = 2'b00;
    localparam MEDIUM = 2'b01;
    localparam HIGH   = 2'b10;

    wire states_valid;
    wire upshift;
    wire downshift;
    wire common_ok;

    // Check operating state encodings

    assign states_valid =
        (current_level <= HIGH)   &&
        (candidate_state <= HIGH) &&
        (recommended_level <= HIGH);


    // Direction wanted by the workload candidate

    assign upshift   = (candidate_state > current_level);
    assign downshift = (candidate_state < current_level);


    // Hysteresis arbitration.
    // The candidate chooses the target level. The utilization only has to
    // agree with the direction, not with the exact level.
    // Example: LOW now, candidate HIGH, utilization says MEDIUM -> allowed.
    // If utilization says "stay" or the opposite direction -> rejected.

    assign hysteresis_ok =
        utilization_valid &&
        states_valid      &&
        ((upshift   && (recommended_level > current_level)) ||
         (downshift && (recommended_level < current_level)));


    // An urgent request only counts for a valid, persistent upshift
    // that the utilization also agrees with.
    // It never applies to a downshift.
    // This signal does not depend on residency_ok, so sending it to the
    // residency timer does not create a combinational loop.

    assign urgent_upshift =
        urgent_change   &&
        candidate_valid &&
        persistence_ok  &&
        upshift         &&
        hysteresis_ok;


    // Conditions needed for both upshifts and downshifts

    assign common_ok =
        states_valid     &&
        candidate_valid  &&
        persistence_ok   &&
        hysteresis_ok    &&
        residency_ok     &&
        cost_valid       &&
        !fsm_busy;


    always @(*) begin

        // Default: reject transition

        transition_approved = 1'b0;
        requested_level = current_level;


        if (common_ok) begin

            // CASE 1: Upshift
            // Not checked against transition_worthy or performance_ok.
            // The comparator only measures energy saved, which is zero for
            // an upshift, and going faster cannot break the performance need.

            if (upshift) begin

                transition_approved = 1'b1;
                requested_level = candidate_state;

            end


            // CASE 2: Downshift
            // Must save more energy than the transition costs
            // and must still meet the performance requirement.

            else if (downshift) begin

                if (transition_worthy && performance_ok) begin

                    transition_approved = 1'b1;
                    requested_level = candidate_state;

                end

            end


            // CASE 3: Same operating state

            else begin

                transition_approved = 1'b0;
                requested_level = current_level;

            end

        end

    end

endmodule
