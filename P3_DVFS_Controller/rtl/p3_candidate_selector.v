
`timescale 1ns / 1ps

module p3_candidate_selector (
    input wire [1:0] workload_class,
    input wire [1:0] current_state,

    output reg [1:0] candidate_state,
    output wire transition_needed
);

    // GPU voltage/frequency operating states
    localparam [1:0]
        LOW_STATE    = 2'b00,
        MEDIUM_STATE = 2'b01,
        HIGH_STATE   = 2'b10;

    // Select the target state based on workload
    always @(*) begin
        case (workload_class)

            2'b00: begin
                // IDLE workload -> LOW frequency
                candidate_state = LOW_STATE;
            end

            2'b01: begin
                // COMPUTE-BOUND -> HIGH frequency
                candidate_state = HIGH_STATE;
            end

            2'b10: begin
                // MEMORY-BOUND -> MEDIUM frequency
                candidate_state = MEDIUM_STATE;
            end

            2'b11: begin
                // MIXED workload -> MEDIUM frequency
                candidate_state = MEDIUM_STATE;
            end

            default: begin
                candidate_state = LOW_STATE;
            end

        endcase
    end

    // Check whether a frequency transition is needed
    assign transition_needed =
        (candidate_state != current_state);

endmodule
