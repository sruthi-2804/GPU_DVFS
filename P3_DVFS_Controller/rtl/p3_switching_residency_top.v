
`timescale 1ns / 1ps

module p3_switching_residency_top (
    input wire clk,
    input wire rst_n,
    input wire epoch_done,
    input wire transition_done,
    input wire urgent_change,

    output wire frequent_switching,
    output wire residency_done
);
 
    // Switching Detector
    p3_switching_detector #(
        .WINDOW_SIZE(16),
        .SWITCH_THRESHOLD(3)
    ) u_switching_detector (
        .clk(clk),
        .rst_n(rst_n),
        .epoch_done(epoch_done),
        .transition_done(transition_done),
        .frequent_switching(frequent_switching)
    );


    // Adaptive Residency Controller
    p3_adaptive_residency #(
        .SHORT_CYCLES(2),
        .NORMAL_CYCLES(4),
        .LONG_CYCLES(8),
        .COUNT_WIDTH(4)
    ) u_adaptive_residency (
        .clk(clk),
        .rst_n(rst_n),
        .epoch_done(epoch_done),
        .transition_done(transition_done),
        .urgent_change(urgent_change),
        .frequent_switching(frequent_switching),
        .residency_done(residency_done)
    );

endmodule
