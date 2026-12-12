
`timescale 1ns / 1ps

module p3_break_even_comparator (

    input wire [15:0] current_power,
    input wire [15:0] candidate_power,
    input wire [15:0] predicted_duration,
    input wire [31:0] transition_cost,

    output reg [15:0] power_saved,
    output reg [31:0] energy_saved,
    output reg transition_worthy

);

    always @(*) begin

        // Step 1: Calculate power savings
        // Guard against unsigned underflow

        if (current_power > candidate_power)
            power_saved = current_power - candidate_power;
        else
            power_saved = 16'd0;


        // Step 2: Calculate total energy savings

        energy_saved = power_saved * predicted_duration;


        // Step 3: Compare energy savings
        // against transition energy cost

        if (energy_saved > transition_cost)
            transition_worthy = 1'b1;
        else
            transition_worthy = 1'b0;

    end

endmodule
