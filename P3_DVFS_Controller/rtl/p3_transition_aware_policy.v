
`timescale 1ns / 1ps

module p3_transition_aware_policy (

    input wire [1:0] current_level,
    input wire [1:0] candidate_state,

    input wire candidate_valid,
    input wire persistence_ok,
    input wire hysteresis_ok,
    input wire residency_ok,

    input wire cost_valid,
    input wire transition_worthy,
    input wire performance_ok,

    input wire fsm_busy,

    output reg transition_approved,
    output reg [1:0] requested_level

);

    localparam LOW    = 2'b00;
    localparam MEDIUM = 2'b01;
    localparam HIGH   = 2'b10;

    wire states_valid;
    wire common_ok;

    // Check operating state encodings

    assign states_valid =
        (current_level <= HIGH) &&
        (candidate_state <= HIGH);


    // Combine all common decision conditions

    assign common_ok =
        states_valid     &&
        candidate_valid  &&
        persistence_ok   &&
        hysteresis_ok    &&
        residency_ok     &&
        cost_valid       &&
        performance_ok   &&
        !fsm_busy;


    always @(*) begin

        // Default: reject transition

        transition_approved = 1'b0;
        requested_level = current_level;


        if (common_ok) begin

            // CASE 1: Upshift

            if (candidate_state > current_level) begin

                transition_approved = 1'b1;
                requested_level = candidate_state;

            end


            // CASE 2: Downshift

            else if (candidate_state < current_level) begin

                if (transition_worthy) begin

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
