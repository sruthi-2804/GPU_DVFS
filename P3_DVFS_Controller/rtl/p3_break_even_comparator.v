
`timescale 1ns / 1ps

// Break-even energy comparator.
// Decides whether moving to a lower-power level saves more energy than
// the transition itself costs.
//
// Units:
//   power    in mW
//   duration in microseconds
//   energy   in nJ   (1 mW x 1 us = 1 nJ)
//
// Purely combinational.

module p3_break_even_comparator (

    input wire [15:0] current_power,      // power at the current level, mW
    input wire [15:0] candidate_power,    // power at the candidate level, mW
    input wire [15:0] predicted_duration, // expected time at the new level, us
    input wire [31:0] transition_cost,    // energy needed for the transition, nJ

    output reg [15:0] power_saved,        // mW, 0 if the candidate uses more power
    output reg [31:0] energy_saved,       // nJ
    output reg transition_worthy          // 1 when energy_saved > transition_cost

);

    always @(*) begin

        // Step 1: Calculate power savings
        // Guard against unsigned underflow

        if (current_power > candidate_power)
            power_saved = current_power - candidate_power;
        else
            power_saved = 16'd0;


        // Step 2: Calculate total energy savings
        // energy saved (nJ) = power saved (mW) x duration (us)
        // Largest result is 65535 x 65535 = 4294836225, which fits in 32 bits

        energy_saved = power_saved * predicted_duration;


        // Step 3: Compare energy savings
        // against transition energy cost
        // Strictly greater: breaking exactly even is not worth a transition

        if (energy_saved > transition_cost)
            transition_worthy = 1'b1;
        else
            transition_worthy = 1'b0;

    end

endmodule
