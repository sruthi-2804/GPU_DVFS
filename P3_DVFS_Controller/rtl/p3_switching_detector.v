`timescale 1ns / 1ps

// Switching detector.
// Counts how many DVFS transitions finished recently and reports
// frequent switching when there were SWITCH_THRESHOLD or more.
//
// Time is measured in workload epochs, not clock cycles.
// The count covers the current epoch plus the last WINDOW_SIZE finished
// epochs. With the LONG residency of 8 epochs, transitions that keep
// coming every 8 epochs stay inside this window (epochs 0, 8 and 16),
// so the controller stays in LONG residency while the workload keeps
// toggling.
//
// Only one transition per epoch is recorded. In the final top this is
// exact, because the residency timer keeps transitions at least
// 2 epochs apart.

module p3_switching_detector #(
    parameter WINDOW_SIZE = 16,     // finished epochs remembered
    parameter SWITCH_THRESHOLD = 3  // transitions that count as frequent
)(
    input wire clk,
    input wire rst_n,
    input wire epoch_done,      // one pulse per workload epoch
    input wire transition_done, // one pulse when the FSM commits a new level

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
            // Forget all earlier transitions
            transition_history <= 0;
            transition_pending <= 1'b0;
        end
        else if (epoch_done) begin
            // Epoch ended: shift the history by one epoch and record
            // whether this epoch had a transition
            transition_history <=
                (transition_history << 1) | transition_seen;
            transition_pending <= 1'b0;
        end
        else if (transition_done) begin
            // Hold the event until the epoch ends
            transition_pending <= 1'b1;
        end
    end

    // STEP 2: Count transitions in the rolling window
    // Each bit of transition_history is 0 or 1, so adding the bits
    // gives the number of epochs that had a transition.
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