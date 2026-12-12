
`timescale 1ns / 1ps

// Candidate selector.
// Maps the workload class to the operating level it should run at.
// Purely combinational.
//
// Workload class: 00 IDLE, 01 COMPUTE, 10 MEMORY, 11 MIXED (all valid)

module p3_candidate_selector (
    input wire [1:0] workload_class, // class to map (the stable class in the final top)
    input wire [1:0] current_state,  // level the GPU is running at now

    output reg [1:0] candidate_state, // level this workload wants
    output wire transition_needed     // candidate is different from the current level
);

    // GPU voltage/frequency operating states
    // 2'b11 is not a valid operating state and is never selected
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
