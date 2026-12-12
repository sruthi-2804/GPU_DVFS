`timescale 1ns / 1ps

module p3_switching_detector #(
    parameter WINDOW_SIZE = 16,
    parameter SWITCH_THRESHOLD = 3
)(
    input wire clk,
    input wire rst_n,
    input wire transition_done,

    output wire frequent_switching
);

    // Store transition events from the last WINDOW_SIZE cycles
    reg [WINDOW_SIZE-1:0] transition_history;

    // Number of bits required to count from 0 to WINDOW_SIZE
    localparam COUNT_WIDTH = $clog2(WINDOW_SIZE + 1);

    reg [COUNT_WIDTH-1:0] transition_count;

    integer i;

    // STEP 1: Update transition history
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            transition_history <= 0;
        end
        else begin
            transition_history <=
                (transition_history << 1) | transition_done;
        end
    end

    // STEP 2: Count transitions in the rolling window; the transition_history[i] takes the indices where the transtion occured (the outputs are 0s&1s only so helps with the cont)
    always @(*) begin
        transition_count = 0;

        for (i = 0; i < WINDOW_SIZE; i = i + 1) begin
            transition_count =
                transition_count + transition_history[i];
        end
    end

    // STEP 3: Detect frequent switching
    assign frequent_switching =
        (transition_count >= SWITCH_THRESHOLD);

endmodule