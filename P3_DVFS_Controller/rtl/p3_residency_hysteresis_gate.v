
`timescale 1ns / 1ps

module p3_residency_hysteresis_gate #(
    parameter integer RESIDENCY_WIDTH = 16,
    parameter integer HYST_THRESHOLD = 3
)(
    input wire clk,
    input wire rst_n,
    input wire epoch_done,

    input wire [1:0] current_level,
    input wire [1:0] candidate_state,
    input wire candidate_valid,

    input wire [RESIDENCY_WIDTH-1:0] min_residency,

    output wire residency_ok,
    output wire hysteresis_ok,
    output wire transition_approved,

    output reg [RESIDENCY_WIDTH-1:0] residency_count,
    output reg [15:0] hysteresis_count
);

    reg [1:0] last_candidate;
    reg [1:0] last_level;
    reg have_candidate;

    wire valid_states;
    wire change_requested;

    assign valid_states =
        (current_level != 2'b11) &&
        (candidate_state != 2'b11);

    assign change_requested =
        candidate_valid &&
        valid_states &&
        (candidate_state != current_level);

    assign residency_ok =
        (residency_count >= min_residency);

    assign hysteresis_ok =
    have_candidate &&
    change_requested &&
    (candidate_state == last_candidate) &&
    (current_level == last_level) &&
    (hysteresis_count >= HYST_THRESHOLD);

    assign transition_approved =
        rst_n &&
        change_requested &&
        residency_ok &&
        hysteresis_ok;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            residency_count <= 0;
            hysteresis_count <= 0;
            last_candidate <= 0;
            last_level <= 0;
            have_candidate <= 0;
        end
        else begin

            // Reset residency when GPU operating level changes
            if (current_level != last_level) begin
                last_level <= current_level;
                residency_count <= 0;
                hysteresis_count <= 0;
                have_candidate <= 0;
            end

            else if (epoch_done) begin

                // Count completed epochs at current level
                if (residency_count !=
                    {RESIDENCY_WIDTH{1'b1}})
                    residency_count <= residency_count + 1'b1;

                // Count consecutive matching candidates
                if (!change_requested) begin
                    hysteresis_count <= 0;
                    have_candidate <= 0;
                end
                else if (!have_candidate ||
                         candidate_state != last_candidate) begin

                    last_candidate <= candidate_state;
                    have_candidate <= 1'b1;
                    hysteresis_count <= 1;
                end
                else if (hysteresis_count < HYST_THRESHOLD) begin
                    hysteresis_count <= hysteresis_count + 1'b1;
                end
            end
        end
    end

endmodule
