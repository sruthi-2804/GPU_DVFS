
`timescale 1ns / 1ps

// Self-checking testbench for the break-even comparator.
// Units: power in mW, duration in us, energy and cost in nJ.
// All numbers are made-up test values, not measurements.

module tb_p3_break_even_comparator;

    reg [15:0] current_power;
    reg [15:0] candidate_power;
    reg [15:0] predicted_duration;
    reg [31:0] transition_cost;

    wire [15:0] power_saved;
    wire [31:0] energy_saved;
    wire transition_worthy;

    integer passed;
    integer failed;

    // Instantiate the Design Under Test

    p3_break_even_comparator DUT (

        .current_power(current_power),
        .candidate_power(candidate_power),
        .predicted_duration(predicted_duration),
        .transition_cost(transition_cost),

        .power_saved(power_saved),
        .energy_saved(energy_saved),
        .transition_worthy(transition_worthy)

    );

    // Reusable test task
    // Inputs: current power, candidate power, duration, cost
    // then the expected power saved, energy saved and decision

    task check_case;

        input [15:0] cp;
        input [15:0] np;
        input [15:0] duration;
        input [31:0] cost;

        input [15:0] expected_power;
        input [31:0] expected_energy;
        input expected_decision;

        begin

            current_power = cp;
            candidate_power = np;
            predicted_duration = duration;
            transition_cost = cost;

            #10;

            if ((power_saved === expected_power) &&
                (energy_saved === expected_energy) &&
                (transition_worthy === expected_decision)) begin

                passed = passed + 1;

                $display("PASS: Power=%0d Energy=%0d Decision=%0b",
                    power_saved,
                    energy_saved,
                    transition_worthy);

            end

            else begin

                failed = failed + 1;

                $display("FAIL: Power=%0d Energy=%0d Decision=%0b",
                    power_saved,
                    energy_saved,
                    transition_worthy);

                $display("Expected: Power=%0d Energy=%0d Decision=%0b",
                    expected_power,
                    expected_energy,
                    expected_decision);

            end

        end

    endtask

    initial begin

        passed = 0;
        failed = 0;

        // Test 1: Beneficial transition
        // 40 mW x 8 us = 320 nJ > 200 nJ

        check_case(120, 80, 8, 200, 40, 320, 1);

        // Test 2: Unprofitable transition

        check_case(120, 80, 2, 200, 40, 80, 0);

        // Test 3: Exactly break-even
        // 200 nJ saved = 200 nJ cost, not strictly greater

        check_case(120, 80, 5, 200, 40, 200, 0);

        // Test 4: No power difference

        check_case(80, 80, 10, 200, 0, 0, 0);

        // Test 5: Candidate consumes more power
        // Power saved must be 0 and not wrap around

        check_case(60, 100, 10, 200, 0, 0, 0);

        // Test 6: Zero predicted duration

        check_case(120, 80, 0, 200, 40, 0, 0);

        // Test 7: Zero transition cost

        check_case(120, 80, 5, 0, 40, 200, 1);

        // Test 8: Maximum multiplication result

        check_case(16'd65535, 16'd0, 16'd65535,
                   32'd100, 16'd65535,
                   32'd4294836225, 1);

        // Test 9: Just above break-even

        check_case(120, 80, 5, 199, 40, 200, 1);

        // Test 10: Just below break-even

        check_case(120, 80, 5, 201, 40, 200, 0);

        // Test 11: Short workload phase
        // 30 mW x 5 us = 150 nJ < 360 nJ

        check_case(100, 70, 5, 360, 30, 150, 0);

        // Test 12: Long workload phase, same transition
        // 30 mW x 200 us = 6000 nJ > 360 nJ

        check_case(100, 70, 200, 360, 30, 6000, 1);

        // Test 13: Same saving, different (asymmetric) costs
        // 60 mW x 12 us = 720 nJ

        check_case(100, 40, 12, 720, 60, 720, 0);
        check_case(100, 40, 12, 719, 60, 720, 1);
        check_case(100, 40, 12, 900, 60, 720, 0);

        // Test 14: Largest energy against a cost one below it

        check_case(16'd65535, 16'd0, 16'd65535,
                   32'd4294836224, 16'd65535,
                   32'd4294836225, 1);

        // Test 15: Largest energy against an equal cost

        check_case(16'd65535, 16'd0, 16'd65535,
                   32'd4294836225, 16'd65535,
                   32'd4294836225, 0);

        // Test 16: Largest possible cost is never beaten

        check_case(16'd65535, 16'd0, 16'd65535,
                   32'hFFFFFFFF, 16'd65535,
                   32'd4294836225, 0);

        // Test 17: Zero duration and zero cost
        // 0 nJ is not greater than 0 nJ

        check_case(120, 80, 0, 0, 40, 0, 0);

        // Test 18: Smallest possible saving
        // 1 mW x 1 us = 1 nJ > 0 nJ

        check_case(71, 70, 1, 0, 1, 1, 1);

        $display("TOTAL PASSED = %0d", passed);
        $display("TOTAL FAILED = %0d", failed);
        $finish;

    end

endmodule
