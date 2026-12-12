
`timescale 1ns / 1ps

// Persistence counter.
// A workload class is trusted only after it has been seen
// PERSIST_THRESHOLD times in a row. This filters out short spikes.
// Only samples with class_valid = 1 are counted. A gap without valid
// samples neither counts nor breaks the streak.

module p3_persistence_counter #(
    parameter integer PERSIST_THRESHOLD = 3 // valid samples needed in a row
)(
    input wire clk,
    input wire rst_n,
    input wire class_valid,          // workload_class is a new valid sample
    input wire [1:0] workload_class, // 00 IDLE, 01 COMPUTE, 10 MEMORY, 11 MIXED

    output reg [1:0] stable_class, //stores the last workload class that reached the persistence threshol
    output reg stable_valid //becomes 1 when a class has persisted long enough
);

//stable_valid returns to 0 as soon as a different valid class arrives. It goes high again only after the new class has persisted

    // Calculate counter width
    localparam integer COUNT_WIDTH =
        (PERSIST_THRESHOLD > 1) ?
        $clog2(PERSIST_THRESHOLD + 1) : 1;

    // Count consecutive matching valid epochs
    reg [COUNT_WIDTH-1:0] persist_count;

    // Store classification of current streak
    reg [1:0] last_class;

    // Indicates whether a previous class exists
    reg have_last_class;

    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin
            // Nothing is stable after reset
            persist_count   <= 0;
            last_class      <= 2'b00;
            have_last_class <= 1'b0;
            stable_class    <= 2'b00;
            stable_valid    <= 1'b0;
        end

        else if (class_valid) begin

         
            // First valid class or class changed
           if (!have_last_class || workload_class != last_class) begin

                last_class      <= workload_class;
                have_last_class <= 1'b1;
                persist_count   <= 1;

                // Handle threshold = 1
                if (PERSIST_THRESHOLD == 1) begin
                    stable_class <= workload_class;
                    stable_valid <= 1'b1;
                end

                // Old stable class is no longer trusted
                else begin
                    stable_valid <= 1'b0;
                end
            end

            // Same class: increment counter
            else if (persist_count < PERSIST_THRESHOLD) begin

                persist_count <= persist_count + 1'b1;

                // Check if threshold is reached
                if (persist_count == PERSIST_THRESHOLD - 1) begin
                    stable_class <= workload_class;
                    stable_valid <= 1'b1;
                end
            end

            // At threshold: counter holds its value

        end
    end

endmodule
