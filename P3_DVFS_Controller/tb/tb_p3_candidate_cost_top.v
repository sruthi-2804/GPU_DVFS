
`timescale 1ns / 1ps

module tb_p3_candidate_cost_top;

    reg [1:0] workload_class;
    reg [1:0] current_level;

    wire [1:0] candidate_state;
    wire transition_needed;

    wire [31:0] energy_fj;
    wire cost_valid;

    integer tests;
    integer errors;

    // Instantiate the candidate + standalone cost wrapper
    // (default synthetic energies, no P1 file needed)
    p3_candidate_cost_top dut (
        .workload_class(workload_class),
        .current_level(current_level),
        .candidate_state(candidate_state),
        .transition_needed(transition_needed),
        .energy_fj(energy_fj),
        .cost_valid(cost_valid)
    );

    // Reusable test task
    task check_case;
        input [1:0] test_workload;
        input [1:0] test_current;
        input [1:0] expected_candidate;
        input expected_transition;
        input [31:0] expected_energy;
        input expected_valid;

        begin
            workload_class = test_workload;
            current_level = test_current;

            #10;

            tests = tests + 1;
            
            //candidate_state !== expected_candidate	Did P3 recommend the correct operating state?
            //transition_needed !== expected_transition	Did P3 correctly identify whether a transition is needed?
            //energy_fj !== expected_energy	Is the synthetic transition energy (in fJ) correct for this pair of levels?
            //cost_valid !== expected_valid	Is the cost marked valid only for a real transition with a known energy?

            if (candidate_state !== expected_candidate ||
                transition_needed !== expected_transition ||
                energy_fj !== expected_energy ||
                cost_valid !== expected_valid) begin

                errors = errors + 1;

                $display("FAIL TEST %0d", tests);
                $display("Workload=%b Current=%b Candidate=%b",
                         workload_class, current_level, candidate_state);
                $display("Energy=%0d fJ Valid=%b (expected %0d fJ, %b)",
                         energy_fj, cost_valid, expected_energy, expected_valid);
            end
            else begin
                $display("PASS TEST %0d: workload=%b current=%b candidate=%b energy=%0d fJ valid=%b",
                         tests, workload_class, current_level,
                         candidate_state, energy_fj, cost_valid);
            end
        end
    endtask

    initial begin

        tests = 0;
        errors = 0;
        
        //check_case(test_workload, test_current, expected_candidate, expected_transition, expected_energy, expected_valid);
        // Staying at the same level is not a transition, so its energy is 0 and the cost is not valid.

          
        // IDLE -> LOW
        check_case(2'b00, 2'b00, 2'b00, 1'b0,         0, 1'b0);
        check_case(2'b00, 2'b01, 2'b00, 1'b1, 300000000, 1'b1);
        check_case(2'b00, 2'b10, 2'b00, 1'b1, 720000000, 1'b1);

        // COMPUTE -> HIGH
        check_case(2'b01, 2'b00, 2'b10, 1'b1, 900000000, 1'b1);
        check_case(2'b01, 2'b01, 2'b10, 1'b1, 600000000, 1'b1);
        check_case(2'b01, 2'b10, 2'b10, 1'b0,         0, 1'b0);

        // MEMORY -> MEDIUM
        check_case(2'b10, 2'b00, 2'b01, 1'b1, 450000000, 1'b1);
        check_case(2'b10, 2'b01, 2'b01, 1'b0,         0, 1'b0);
        check_case(2'b10, 2'b10, 2'b01, 1'b1, 360000000, 1'b1);

        // MIXED -> MEDIUM
        check_case(2'b11, 2'b00, 2'b01, 1'b1, 450000000, 1'b1);
        check_case(2'b11, 2'b01, 2'b01, 1'b0,         0, 1'b0);
        check_case(2'b11, 2'b10, 2'b01, 1'b1, 360000000, 1'b1);

        // Invalid current operating state
        check_case(2'b01, 2'b11, 2'b10, 1'b1, 0, 1'b0);

        $display("----------------------------------");
        $display("TOTAL TESTS = %0d", tests);
        $display("ERRORS = %0d", errors);

        if (errors == 0)
            $display("ALL TESTS PASSED");
        else
            $display("TESTS FAILED");

        $finish;
    end

endmodule
