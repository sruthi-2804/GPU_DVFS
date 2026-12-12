`timescale 1ns / 1ps

module tb_p3_switching_residency_top;

    reg clk;
    reg rst_n;
    reg epoch_done;
    reg transition_done;
    reg urgent_change;

    wire frequent_switching;
    wire residency_done;

    integer tests;
    integer errors;

    // Instantiate integration wrapper
    p3_switching_residency_top uut (
        .clk(clk),
        .rst_n(rst_n),
        .epoch_done(epoch_done),
        .transition_done(transition_done),
        .urgent_change(urgent_change),
        .frequent_switching(frequent_switching),
        .residency_done(residency_done)
    );

    // Clock: 10 ns period
    initial clk = 0;
    always #5 clk = ~clk;

    // Check both outputs
    task check_outputs;
        input expected_switching;
        input expected_residency;
        begin
            #1;
            tests = tests + 1;

            if ((frequent_switching !== expected_switching) ||
                (residency_done !== expected_residency)) begin

                errors = errors + 1;

                $display(
                    "FAIL check %0d: switching=%b expected=%b, residency=%b expected=%b",
                    tests,
                    frequent_switching, expected_switching,
                    residency_done, expected_residency
                );
            end
            else begin
                $display("PASS check %0d", tests);
            end
        end
    endtask

    // Generate one completed-transition pulse
    task send_transition;
        begin
            @(negedge clk);
            transition_done = 1;

            @(negedge clk);
            transition_done = 0;
        end
    endtask

    // Generate one epoch pulse
    task send_epoch;
        begin
            @(negedge clk);
            epoch_done = 1;

            @(negedge clk);
            epoch_done = 0;
        end
    endtask

    // Wait for n rising clock edges
    task wait_cycles;
        input integer n;
        integer j;
        begin
            for (j = 0; j < n; j = j + 1)
                @(posedge clk);
            @(negedge clk);
        end
    endtask

    // Apply a clean reset
    task reset_dut;
        begin
            @(negedge clk);
            rst_n = 0;
            transition_done = 0;
            urgent_change = 0;

            @(negedge clk);
            rst_n = 1;
        end
    endtask

    initial begin
        rst_n = 0;
        transition_done = 0;
        urgent_change = 0;
        tests = 0;
        errors = 0;

        // Tests 1 to 9 use one epoch per clock cycle
        epoch_done = 1;

        // TEST 1: Reset
        $display("TEST 1: Reset");

        #12;
        check_outputs(0, 1);
        rst_n = 1;

        // TEST 2: Normal residency selected
        $display("TEST 2: Normal residency");

        send_transition();
        check_outputs(0, 0);

        wait_cycles(3);
        check_outputs(0, 0);

        wait_cycles(1);
        check_outputs(0, 1);

        // TEST 3: Urgent residency selected
        $display("TEST 3: Urgent residency");

        reset_dut();
        urgent_change = 1;

        send_transition();
        check_outputs(0, 0);

        wait_cycles(1);
        check_outputs(0, 0);

        wait_cycles(1);
        check_outputs(0, 1);

        // TEST 4: Switching threshold reached
        $display("TEST 4: Frequent switching detection");

        reset_dut();

        send_transition();
        send_transition();
        send_transition();

        check_outputs(1, 0);

        // TEST 5: LONG residency selection
        $display("TEST 5: Long residency");

        // Detector is already reporting frequent switching.
        // A subsequent transition latches LONG residency.
        send_transition();
        check_outputs(1, 0);

        wait_cycles(7);
        check_outputs(1, 0);

        wait_cycles(1);
        check_outputs(1, 1);

        // TEST 6: Switching history expires
        $display("TEST 6: Switching history expiry");

        wait_cycles(16);
        check_outputs(0, 1);

        // TEST 7: NORMAL residency after recovery
        $display("TEST 7: Normal residency recovery");

        urgent_change = 0;
        send_transition();
        check_outputs(0, 0);

        wait_cycles(4);
        check_outputs(0, 1);

        // TEST 8: Reset both modules
        $display("TEST 8: Reset both modules");

        reset_dut();
        check_outputs(0, 1);

        // TEST 9: Third transition already gets LONG residency
        $display("TEST 9: LONG applied to the third transition");

        send_transition();
        send_transition();
        send_transition();

        // NORMAL would already be done after 5 epochs
        wait_cycles(5);
        check_outputs(1, 0);

        wait_cycles(2);
        check_outputs(1, 0);

        // LONG = 8 epochs
        wait_cycles(1);
        check_outputs(1, 1);

        // TEST 10: Separate epoch pulses
        $display("TEST 10: Epoch time base");

        epoch_done = 0;
        reset_dut();

        send_transition();
        wait_cycles(10);
        check_outputs(0, 0);

        repeat (3) send_epoch();
        check_outputs(0, 0);

        send_epoch();
        check_outputs(0, 1);

        // Final summary
        $display("--------------------------------");
        $display("TOTAL CHECKS: %0d", tests);
        $display("PASSED: %0d", tests - errors);
        $display("FAILED: %0d", errors);

        if (errors == 0)
            $display("ALL INTEGRATION TESTS PASSED");
        else
            $display("INTEGRATION TESTS FAILED");

        $finish;
    end

endmodule
