
`timescale 1ns / 1ps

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

        check_case(120, 80, 8, 200, 40, 320, 1);

        // Test 2: Unprofitable transition

        check_case(120, 80, 2, 200, 40, 80, 0);

        // Test 3: Exactly break-even

        check_case(120, 80, 5, 200, 40, 200, 0);

        // Test 4: No power difference

        check_case(80, 80, 10, 200, 0, 0, 0);

        // Test 5: Candidate consumes more power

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

        $display("TOTAL PASSED = %0d", passed);
        $display("TOTAL FAILED = %0d", failed);
        $finish;

    end

endmodule
