        
`timescale 1ns / 1ps

module tb_p3_switching_detector;

    reg clk;
    reg rst_n;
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

        // After 11 more cycles, oldest event remains
        // in the 16-cycle history.
        wait_cycles(11);
        check_output(1);

        // One more cycle removes the oldest event.
        wait_cycles(1);
        check_output(0);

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

   
