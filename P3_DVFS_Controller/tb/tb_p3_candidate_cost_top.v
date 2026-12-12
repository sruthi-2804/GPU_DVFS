
`timescale 1ns / 1ps

module tb_p3_candidate_cost_top;

    reg [1:0] workload_class;
    reg [1:0] current_level;

    wire [1:0] candidate_state;
    wire transition_needed;

    wire [31:0] settle_ps;
    wire [15:0] settle_cycles;
    wire [31:0] energy_fj;
    wire cost_valid;

    integer tests;
    integer errors;

    // Instantiate P3 + P1 integration wrapper
    p3_candidate_cost_top dut (
        .workload_class(workload_class),
        .current_level(current_level),
        .candidate_state(candidate_state),
        .transition_needed(transition_needed),
        .settle_ps(settle_ps),
        .settle_cycles(settle_cycles),
        .energy_fj(energy_fj),
        .cost_valid(cost_valid)
    );

    // Reusable test task
    task check_case;
        input [1:0] test_workload;
        input [1:0] test_current;
        input [1:0] expected_candidate;
        input expected_transition;
        input [31:0] expected_ps;
        input [15:0] expected_cycles;
        input expected_valid;

        begin
            workload_class = test_workload;
            current_level = test_current;

            #10;

            tests = tests + 1;
            
            //candidate_state !== expected_candidate	Did P3 recommend the correct operating state?
            //transition_needed !== expected_transition	Did P3 correctly identify whether a transition is needed?
            //settle_ps !== expected_ps	Did P1 return the correct settling time in picoseconds?
            //settle_cycles !== expected_cycles	Did P1 calculate the correct number of reference-clock cycles?
            //energy_fj !== 32'd0	Is the energy output different from the expected zero?
            //cost_valid !== expected_valid	Did P1 correctly identify whether the state pair is valid?

            if (candidate_state !== expected_candidate ||
                transition_needed !== expected_transition ||
                settle_ps !== expected_ps ||
                settle_cycles !== expected_cycles ||
                energy_fj !== 32'd0 ||
                cost_valid !== expected_valid) begin

                errors = errors + 1;

                $display("FAIL TEST %0d", tests);
                $display("Workload=%b Current=%b Candidate=%b",
                         workload_class, current_level, candidate_state);
                $display("Settle_ps=%0d Cycles=%0d Energy=%0d Valid=%b",
                         settle_ps, settle_cycles, energy_fj, cost_valid);
            end
            else begin
                $display("PASS TEST %0d: workload=%b current=%b candidate=%b settle=%0d ps",
                         tests, workload_class, current_level,
                         candidate_state, settle_ps);
            end
        end
    endtask

    initial begin

        tests = 0;
        errors = 0;
        
        //check_case(test_workload, test_current, expected_candidate, expected_transition, expected_ps,expected_cycles, expected_valid);

          
        // IDLE -> LOW
        check_case(2'b00, 2'b00, 2'b00, 1'b0,      0,  0, 1'b1);
        check_case(2'b00, 2'b01, 2'b00, 1'b1,  80000,  8, 1'b1);
        check_case(2'b00, 2'b10, 2'b00, 1'b1, 140000, 14, 1'b1);

        // COMPUTE -> HIGH
        check_case(2'b01, 2'b00, 2'b10, 1'b1, 180000, 18, 1'b1);
        check_case(2'b01, 2'b01, 2'b10, 1'b1, 120000, 12, 1'b1);
        check_case(2'b01, 2'b10, 2'b10, 1'b0,      0,  0, 1'b1);

        // MEMORY -> MEDIUM
        check_case(2'b10, 2'b00, 2'b01, 1'b1, 100000, 10, 1'b1);
        check_case(2'b10, 2'b01, 2'b01, 1'b0,      0,  0, 1'b1);
        check_case(2'b10, 2'b10, 2'b01, 1'b1,  90000,  9, 1'b1);

        // MIXED -> MEDIUM
        check_case(2'b11, 2'b00, 2'b01, 1'b1, 100000, 10, 1'b1);
        check_case(2'b11, 2'b01, 2'b01, 1'b0,      0,  0, 1'b1);
        check_case(2'b11, 2'b10, 2'b01, 1'b1,  90000,  9, 1'b1);

        // Invalid current operating state
        check_case(2'b01, 2'b11, 2'b10, 1'b1, 0, 0, 1'b0);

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
