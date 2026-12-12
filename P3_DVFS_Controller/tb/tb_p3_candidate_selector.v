
`timescale 1ns / 1ps

// Self-checking testbench for the candidate selector.
// Checks every workload class against every valid current level.

module tb_p3_candidate_selector;

    reg [1:0] workload_class; //Workload classes: idle,compute,memory,mixed
    reg [1:0] current_state; //GPU operating states: low,medium,high

    wire [1:0] candidate_state;
    wire transition_needed;

    integer errors;
    integer tests;

    // Device Under Test
    p3_candidate_selector dut (
        .workload_class(workload_class),
        .current_state(current_state),
        .candidate_state(candidate_state),
        .transition_needed(transition_needed)
    );

    // Reusable test task
    task check_case;
        input [1:0] test_workload;  //test_workload: workload we want to simulate.
        input [1:0] test_current;  //test_current: current GPU state
        input [1:0] expected_candidate;  //expected_candidate: what the selector should recommend
        input expected_transition; //expected_transition: whether the two states should differ

        begin
            workload_class = test_workload;
            current_state = test_current;

            #10;

            tests = tests + 1;  //increments the number of executed tests

            if (candidate_state !== expected_candidate ||
                transition_needed !== expected_transition) begin

                $display("FAIL: workload=%b current=%b candidate=%b transition=%b",
                         workload_class, current_state,
                         candidate_state, transition_needed);

                errors = errors + 1;
            end
            else begin
                $display("PASS: workload=%b current=%b candidate=%b transition=%b",
                         workload_class, current_state,
                         candidate_state, transition_needed);
            end
        end
    endtask

    initial begin
        errors = 0;
        tests = 0;
        
        //check_case(test_workload,test_current,expected_candidate,expected_transition)

        // IDLE workload -> LOW
        check_case(2'b00, 2'b00, 2'b00, 1'b0);
        check_case(2'b00, 2'b01, 2'b00, 1'b1);
        check_case(2'b00, 2'b10, 2'b00, 1'b1);

        // COMPUTE workload -> HIGH
        check_case(2'b01, 2'b00, 2'b10, 1'b1);
        check_case(2'b01, 2'b01, 2'b10, 1'b1);
        check_case(2'b01, 2'b10, 2'b10, 1'b0);

        // MEMORY workload -> MEDIUM
        check_case(2'b10, 2'b00, 2'b01, 1'b1);
        check_case(2'b10, 2'b01, 2'b01, 1'b0);
        check_case(2'b10, 2'b10, 2'b01, 1'b1);

        // MIXED workload -> MEDIUM
        check_case(2'b11, 2'b00, 2'b01, 1'b1);
        check_case(2'b11, 2'b01, 2'b01, 1'b0);
        check_case(2'b11, 2'b10, 2'b01, 1'b1);

        // Invalid current state: 11
        // Current RTL reports a difference, but does
        // not yet provide an invalid-state flag.
        check_case(2'b01, 2'b11, 2'b10, 1'b1);

        $display("--------------------------------");
        $display("TOTAL TESTS = %0d", tests);
        $display("ERRORS = %0d", errors);

        if (errors == 0)
            $display("ALL TESTS PASSED");
        else
            $display("TESTS FAILED");

        $finish;
    end

endmodule
