        
`timescale 1ns / 1ps

// Self-checking testbench for the switching detector.
// Tests 1 to 11 hold epoch_done high, so one clock cycle is one epoch.
// The later tests send separate epoch pulses.

module tb_p3_switching_detector;

    reg clk;
    reg rst_n;
    reg epoch_done;
    reg transition_done;

    wire frequent_switching;

    integer tests;
    integer errors;

    // Design Under Test
    p3_switching_detector #(
        .WINDOW_SIZE(16),
        .SWITCH_THRESHOLD(3)
    ) uut (
        .clk(clk),
        .rst_n(rst_n),
        .epoch_done(epoch_done),
        .transition_done(transition_done),
        .frequent_switching(frequent_switching)
    );

    // Clock: 10 ns period
    initial clk = 0;
    always #5 clk = ~clk;

    // Check actual output against expected output
    task check_output;
        input expected;
        begin
            #1;
            tests = tests + 1;

            if (frequent_switching !== expected) begin
                errors = errors + 1;
                $display(
                    "FAIL: Test %0d, time=%0t, expected=%b, got=%b",
                    tests, $time, expected, frequent_switching
                );
            end
            else begin
                $display(
                    "PASS: Test %0d, time=%0t, output=%b",
                    tests, $time, frequent_switching
                );
            end
        end
    endtask

    // Generate one transition_done pulse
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

    // Wait for n clock cycles
    task wait_cycles;
        input integer n;
        integer j;
        begin
            for (j = 0; j < n; j = j + 1)
                @(negedge clk);
        end
    endtask

    initial begin

        rst_n = 0;
        transition_done = 0;
        tests = 0;

        // Tests 1 to 11 use one epoch per clock cycle
        epoch_done = 1;
        errors = 0;

        // TEST 1: Reset
        $display("TEST 1: Reset");

        #12;
        check_output(0);
        rst_n = 1;

        // TEST 2: First transition
        $display("TEST 2: First transition");

        send_transition();
        check_output(0);

        // TEST 3: Second transition
        $display("TEST 3: Second transition");

        send_transition();
        check_output(0);

        // TEST 4: Threshold reached
        $display("TEST 4: Threshold reached");

        send_transition();
        check_output(1);

        // TEST 5: Fourth transition
        $display("TEST 5: Fourth transition");

        send_transition();
        check_output(1);

        // TEST 6: Rolling window expiry
        $display("TEST 6: Rolling window expiry");

        wait_cycles(16);
        check_output(0);

        // TEST 7: Reset clears history
        $display("TEST 7: Reset clears history");

        send_transition();
        send_transition();
        send_transition();
        check_output(1);

        rst_n = 0;
        check_output(0);
        rst_n = 1;

        // TEST 8: Below threshold
        $display("TEST 8: Below threshold");

        send_transition();
        send_transition();
        check_output(0);

        // TEST 9: Threshold after reset
        $display("TEST 9: Threshold after reset");

        send_transition();
        check_output(1);

        // TEST 10: Inactivity
        $display("TEST 10: Inactivity");

        wait_cycles(17);
        check_output(0);

        // TEST 11: Exact rolling-window boundary
        $display("TEST 11: Exact rolling-window boundary");

        // Clear previous transitions
        rst_n = 0;
        check_output(0);
        rst_n = 1;

        // Generate three fresh transitions
        send_transition();
        send_transition();
        send_transition();
        check_output(1);

        // After 11 more epochs, oldest event remains
        // in the 16-epoch history.
        wait_cycles(11);
        check_output(1);

        // One more epoch removes the oldest event.
        wait_cycles(1);
        check_output(0);

        // The remaining tests use separate epoch pulses
        epoch_done = 0;

        // TEST 12: Transition between epochs is not lost
        $display("TEST 12: Transition between epochs");

        rst_n = 0;
        check_output(0);
        rst_n = 1;

        send_transition();
        wait_cycles(5);

        tests = tests + 1;
        if (uut.transition_pending !== 1 ||
            uut.transition_history !== 0) begin
            errors = errors + 1;
            $display("FAIL: Test %0d, transition not held", tests);
        end
        else
            $display("PASS: Test %0d, transition held until epoch", tests);

        send_epoch();

        tests = tests + 1;
        if (uut.transition_pending !== 0 ||
            uut.transition_history !== 1) begin
            errors = errors + 1;
            $display("FAIL: Test %0d, transition not recorded", tests);
        end
        else
            $display("PASS: Test %0d, transition recorded at epoch", tests);

        // TEST 13: Third transition is detected immediately
        $display("TEST 13: Immediate detection");

        send_transition();
        send_epoch();
        check_output(0);

        @(negedge clk);
        transition_done = 1;
        check_output(1);

        @(negedge clk);
        transition_done = 0;
        check_output(1);

        // TEST 14: Clock cycles alone do not expire the window
        $display("TEST 14: Window counts epochs");

        wait_cycles(40);
        check_output(1);

        // Oldest event leaves after 16 epochs
        send_epoch();
        check_output(1);

        repeat (13) send_epoch();
        check_output(1);

        send_epoch();
        check_output(0);

        // TEST 15: Transitions inside one epoch are recorded once
        $display("TEST 15: Several transitions in one epoch");

        rst_n = 0;
        check_output(0);
        rst_n = 1;

        send_transition();
        send_transition();
        send_transition();
        check_output(0);

        send_epoch();
        check_output(0);

        // TEST 16: Transitions 8 epochs apart stay frequent
        // This is the spacing produced by the LONG residency.
        // The window is the current epoch plus 16 finished epochs,
        // so transitions in epochs 0, 8 and 16 are all counted.
        $display("TEST 16: Transitions 8 epochs apart");

        rst_n = 0;
        check_output(0);
        rst_n = 1;

        send_transition();
        repeat (8) send_epoch();
        send_transition();
        repeat (8) send_epoch();
        check_output(0);

        @(negedge clk);
        transition_done = 1;
        check_output(1);

        @(negedge clk);
        transition_done = 0;
        check_output(1);

        // The first transition leaves the window at the next epoch
        send_epoch();
        check_output(0);

        // TEST 17: Transitions 9 epochs apart are not frequent
        $display("TEST 17: Transitions 9 epochs apart");

        rst_n = 0;
        check_output(0);
        rst_n = 1;

        send_transition();
        repeat (9) send_epoch();
        send_transition();
        repeat (8) send_epoch();

        @(negedge clk);
        transition_done = 1;
        check_output(0);

        @(negedge clk);
        transition_done = 0;
        check_output(0);

        // TEST 18: Transition and epoch end in the same cycle
        // The transition belongs to the epoch that is ending
        $display("TEST 18: Transition together with epoch_done");

        rst_n = 0;
        check_output(0);
        rst_n = 1;

        @(negedge clk);
        transition_done = 1;
        epoch_done = 1;

        @(negedge clk);
        transition_done = 0;
        epoch_done = 0;

        tests = tests + 1;
        if (uut.transition_pending !== 0 ||
            uut.transition_history !== 1) begin
            errors = errors + 1;
            $display("FAIL: Test %0d, transition not recorded", tests);
        end
        else
            $display("PASS: Test %0d, transition recorded with the epoch", tests);

        // Final results
        $display("--------------------------------");
        $display("TOTAL CHECKS: %0d", tests);
        $display("PASSED: %0d", tests - errors);
        $display("FAILED: %0d", errors);

        if (errors == 0)
            $display("ALL SWITCHING DETECTOR TESTS PASSED");
        else
            $display("SWITCHING DETECTOR TESTS FAILED");

        $finish;

    end

endmodule

   
