`timescale 1ns / 1ps

module p3_switching_detector #(
    parameter WINDOW_SIZE = 16,
    parameter SWITCH_THRESHOLD = 3
)(
    input wire clk,
    input wire rst_n,
    input wire epoch_done,
    input wire transition_done,

    output wire frequent_switching
);

    // Store transition events from the last WINDOW_SIZE epochs
    // One bit per epoch
    reg [WINDOW_SIZE-1:0] transition_history;

    // A transition finished in the current epoch
    reg transition_pending;

    wire transition_seen;

    assign transition_seen = transition_pending | transition_done;

    // Number of bits required to count from 0 to WINDOW_SIZE + 1
    // (the history bits plus the current epoch)
    localparam COUNT_WIDTH = $clog2(WINDOW_SIZE + 2);

    reg [COUNT_WIDTH-1:0] transition_count;

    integer i;

    // STEP 1: Update transition history once per epoch
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            transition_history <= 0;
            transition_pending <= 1'b0;
        end
        else if (epoch_done) begin
            transition_history <=
                (transition_history << 1) | transition_seen;
            transition_pending <= 1'b0;
        end
        else if (transition_done) begin
            // Hold the event until the epoch ends
            transition_pending <= 1'b1;
        end
    end

    // STEP 2: Count transitions in the rolling window; the transition_history[i] takes the indices where the transtion occured (the outputs are 0s&1s only so helps with the cont)
    // The current epoch is included so the newest transition counts immediately
    always @(*) begin
        transition_count = transition_seen;

        for (i = 0; i < WINDOW_SIZE; i = i + 1) begin
            transition_count =
                transition_count + transition_history[i];
        end
    end

    // STEP 3: Detect frequent switching
    assign frequent_switching =
        (transition_count >= SWITCH_THRESHOLD);

endmodule