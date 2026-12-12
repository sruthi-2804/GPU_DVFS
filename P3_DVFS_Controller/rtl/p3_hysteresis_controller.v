`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 06.11.2026 11:54:59
// Design Name: 
// Module Name: p3_hysteresis_controller
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


// Utilization hysteresis controller.
// Recommends an operating level from the GPU utilization.
// The thresholds for going up are higher than the thresholds for going
// down, so a utilization near one threshold does not flip the level
// back and forth. Purely combinational.
//
//   from LOW    : >= 85 -> HIGH, >= 40 -> MEDIUM
//   from MEDIUM : >= 75 -> HIGH, <= 25 -> LOW
//   from HIGH   : <= 15 -> LOW,  <= 55 -> MEDIUM
//
// In the final top the policy only uses the direction of this
// recommendation (up, down or stay), not the exact level.

module p3_hysteresis_controller (
    input wire [7:0] gpu_utilization, // percent, 0 to 100
    input wire utilization_valid,     // gpu_utilization can be trusted
    input wire [1:0] current_level,   // level the GPU is running at now

    output reg [1:0] recommended_level
);
    localparam LOW    = 2'b00;
    localparam MEDIUM = 2'b01;
    localparam HIGH   = 2'b10;
    
 always @(*) begin
    // Default: stay at the current level.
    // This also covers invalid utilization and the invalid level 2'b11.
    recommended_level = current_level;

    if (utilization_valid) begin

        // CASE 1: GPU is currently LOW
        if (current_level == LOW) begin

            if (gpu_utilization >= 8'd85)
                recommended_level = HIGH;

            else if (gpu_utilization >= 8'd40)
                recommended_level = MEDIUM;

            else
                recommended_level = LOW;

        end

        // CASE 2: GPU is currently MEDIUM
        else if (current_level == MEDIUM) begin

            if (gpu_utilization >= 8'd75)
                recommended_level = HIGH;

            else if (gpu_utilization <= 8'd25)
                recommended_level = LOW;

            else
                recommended_level = MEDIUM;

        end
        
        // CASE 3: GPU is currently HIGH
else if (current_level == HIGH) begin

    if (gpu_utilization <= 8'd15)
        recommended_level = LOW;

    else if (gpu_utilization <= 8'd55)
        recommended_level = MEDIUM;

    else
        recommended_level = HIGH;

end

    end
end

endmodule
