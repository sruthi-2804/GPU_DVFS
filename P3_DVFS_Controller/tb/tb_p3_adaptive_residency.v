
`timescale 1ns / 1ps

// Self-checking testbench for the adaptive residency timer.
// urgent_change here stands for the already qualified urgent upshift.
// Urgency is not stored by the timer, so the tests keep it asserted
// for as long as the SHORT residency should apply.

module tb_p3_adaptive_residency;

    reg clk;
    reg rst_n;
    reg epoch_done;
    reg transition_done;
    reg urgent_change;
    reg frequent_switching;

    wire residency_done;

    integer errors;
    integer tests;

    // Device Under Test
    p3_adaptive_residency dut (
        .clk(clk),
        .rst_n(rst_n),
        .epoch_done(epoch_done),
        .transition_done(transition_done),
        .urgent_change(urgent_change),
        .frequent_switching(frequent_switching),
        .residency_done(residency_done)
    );

    // 10 ns clock period
    initial clk = 0;
    always #5 clk = ~clk;

    // Check expected residency status
    task check_done;
        input expected;
        begin
            tests = tests + 1;
            #1;
            if (residency_done !== expected) begin
                $display("FAIL: Test %0d at %0t, expected=%b, got=%b",
                         tests, $time, expected, residency_done);
                errors = errors + 1;
            end
            else begin
                $display("PASS: Test %0d at %0t", tests, $time);
            end
        end
    endtask

    // Start a completed DVFS transition
    task start_transition;
        input urgent;
        input frequent;
        begin
            @(negedge clk);
            urgent_change = urgent;
            frequent_switching = frequent;
            transition_done = 1;

            @(posedge clk);
            #1;

            @(negedge clk);
            transition_done = 0;
            urgent_change = 0;
            frequent_switching = 0;
        end
    endtask

    // Generate one epoch pulse
    task send_epoch;
        begin
            @(negedge clk);
            epoch_done = 1;

            @(posedge clk);
            #1;

            @(negedge clk);
            epoch_done = 0;
        end
    endtask

    // Wait for a specified number of rising edges
    task wait_cycles;
        input integer n;
        integer i;
        begin
            for (i = 0; i < n; i = i + 1) begin
                @(posedge clk);
                #1;
            end
        end
    endtask

    initial begin
        errors = 0;
        tests = 0;

        rst_n = 0;
        transition_done = 0;
        urgent_change = 0;
        frequent_switching = 0;

        // Tests 1 to 11 use one epoch per clock cycle
        epoch_done = 1;

        // TEST 1: Reset
        #2;
        check_done(1);

        @(negedge clk);
        rst_n = 1;

        // TEST 2: NORMAL residency = 4 cycles
        $display("Testing NORMAL residency");
        start_transition(0, 0);
        check_done(0);

        wait_cycles(3);
        check_done(0);

        wait_cycles(1);
        check_done(1);

        // TEST 3: SHORT residency = 2 cycles
        // The urgent request stays asserted while waiting
        $display("Testing SHORT residency");
        start_transition(0, 0);
        urgent_change = 1;
        check_done(0);

        wait_cycles(1);
        check_done(0);

        wait_cycles(1);
        check_done(1);

        @(negedge clk);
        urgent_change = 0;

        // TEST 4: LONG residency = 8 cycles
        $display("Testing LONG residency");
        start_transition(0, 1);
        check_done(0);

        wait_cycles(7);
        check_done(0);

        wait_cycles(1);
        check_done(1);

        // TEST 5: Urgent upshift has priority over frequent switching
        // LONG was selected, but urgency only needs SHORT
        $display("Testing priority");
        start_transition(0, 1);
        urgent_change = 1;
        check_done(0);

        wait_cycles(1);
        check_done(0);

        wait_cycles(1);
        check_done(1);

        // Without urgency the LONG residency applies again
        @(negedge clk);
        urgent_change = 0;
        check_done(0);

        wait_cycles(5);
        check_done(0);

        wait_cycles(1);
        check_done(1);

        // TEST 6: Counter saturation
        $display("Testing saturation");
        wait_cycles(10);
        check_done(1);

        if (dut.residency_count !== 8) begin
            $display("FAIL: Counter did not saturate at 8");
            errors = errors + 1;
        end
        else begin
            $display("PASS: Counter saturation");
        end

        // TEST 7: New transition restarts residency
        $display("Testing transition restart");
        start_transition(0, 0);
        check_done(0);

        wait_cycles(4);
        check_done(1);
// TEST 8: Reset during active residency
$display("Testing reset during residency");

// Start LONG residency (8 cycles)
start_transition(0, 1);

// Allow only 3 residency cycles to pass
wait_cycles(3);

// Residency should still be blocking
check_done(0);

// Assert active-low reset between clock edges
@(negedge clk);
#1;
rst_n = 0;

// Check asynchronous reset response
#1;
check_done(1);

// Verify internal registers were cleared
if (dut.residency_count !== 0 ||
    dut.residency_limit !== 0) begin
    $display("FAIL: Reset did not clear residency registers");
    errors = errors + 1;
end
else begin
    $display("PASS: Reset cleared residency registers");
end

// Release reset before starting Test 9
@(negedge clk);
rst_n = 1;

// TEST 9: Urgency changes during residency
$display("TEST 9: Urgency changes during residency");

start_transition(0, 0);  // NORMAL = 4 cycles
check_done(0);

wait_cycles(1);

check_done(0);           // Count is 1

@(negedge clk);
urgent_change = 1;       // SHORT applies while urgency is high

wait_cycles(1);          // Count reaches 2
check_done(1);           // SHORT residency satisfied

// Urgency is not stored, so the NORMAL limit is still there
if (dut.residency_limit !== 4) begin
    $display("FAIL: Stored limit was changed by urgency");
    errors = errors + 1;
end
else
    $display("PASS: Stored limit is still NORMAL");

// Urgency disappears before a transition started.
// Count is 2, NORMAL needs 4, so residency blocks again.
@(negedge clk);
urgent_change = 0;
check_done(0);

wait_cycles(2);
check_done(1);


// TEST 10: Back-to-back transition_done pulses
$display("TEST 10: Back-to-back completion pulses");

@(negedge clk);
transition_done = 1;
urgent_change = 0;
frequent_switching = 0;

@(posedge clk);
#1;
check_done(0);

@(negedge clk);
frequent_switching = 1;  // Select LONG for second pulse

@(posedge clk);
#1;

if (dut.residency_count !== 0 ||
    dut.residency_limit !== 8) begin
    $display("FAIL: Consecutive completion handling");
    errors = errors + 1;
end
else
    $display("PASS: Consecutive completion handling");

check_done(0);

@(negedge clk);
transition_done = 0;
frequent_switching = 0;

wait_cycles(1);
check_done(0);

wait_cycles(6);          // Count is 7
check_done(0);

wait_cycles(1);          // Count is 8
check_done(1);


// TEST 11: Residency remains complete after limit
$display("TEST 11: Residency remains complete");

wait_cycles(5);
check_done(1);

if (dut.residency_count !== 8) begin
    $display("FAIL: Counter exceeded LONG limit");
    errors = errors + 1;
end
else
    $display("PASS: LONG counter saturation");

// The remaining tests use separate epoch pulses
@(negedge clk);
epoch_done = 0;

// TEST 12: Residency counts epochs
$display("TEST 12: Residency counts epochs");

start_transition(0, 0);  // NORMAL = 4 epochs
check_done(0);

wait_cycles(10);         // No epoch has ended
check_done(0);

if (dut.residency_count !== 0) begin
    $display("FAIL: Counter moved without epoch_done");
    errors = errors + 1;
end
else
    $display("PASS: Counter waits for epoch_done");

repeat (3) send_epoch();
check_done(0);

send_epoch();
check_done(1);

// TEST 13: Not done in the cycle a transition completes
$display("TEST 13: Completion cycle");

@(negedge clk);
transition_done = 1;
check_done(0);           // Blocked before the clock edge

@(posedge clk);
#1;

@(negedge clk);
transition_done = 0;
check_done(0);

// TEST 14: Urgent request during residency, then removed
$display("TEST 14: Urgent request during residency");

send_epoch();            // Count = 1

@(negedge clk);
urgent_change = 1;
check_done(0);           // SHORT still needs 2 epochs

send_epoch();            // Count = 2
check_done(1);

// The urgent request goes away before any transition started.
// It must not leave a shortened wait behind (for example for a
// later downshift), so NORMAL applies again.
@(negedge clk);
urgent_change = 0;
check_done(0);

repeat (2) send_epoch(); // Count = 4
check_done(1);

// TEST 15: Urgent upshift has priority over frequent switching
$display("TEST 15: Priority during residency");

start_transition(0, 1);  // LONG = 8 epochs
frequent_switching = 1;

repeat (2) send_epoch();
check_done(0);           // LONG without urgency

@(negedge clk);
urgent_change = 1;
check_done(1);           // 2 epochs already passed, SHORT is satisfied

if (dut.residency_limit !== 8) begin
    $display("FAIL: LONG limit was changed");
    errors = errors + 1;
end
else
    $display("PASS: LONG limit kept");

@(negedge clk);
urgent_change = 0;
check_done(0);           // Back to LONG

repeat (5) send_epoch(); // Count = 7
check_done(0);

send_epoch();            // Count = 8
check_done(1);

@(negedge clk);
frequent_switching = 0;

// TEST 16: frequent_switching changing during the residency period
$display("TEST 16: frequent_switching changes during residency");

// NORMAL is chosen when the transition finishes.
// frequent_switching going high later does not stretch it.
start_transition(0, 0);
frequent_switching = 1;

repeat (3) send_epoch();
check_done(0);

send_epoch();
check_done(1);

// LONG is chosen when the transition finishes.
// frequent_switching going low later does not shorten it.
start_transition(0, 1);

repeat (4) send_epoch();
check_done(0);

repeat (4) send_epoch();
check_done(1);

// TEST 17: Urgency after reset cannot make the wait longer
$display("TEST 17: Urgency right after reset");

@(negedge clk);
rst_n = 0;

@(negedge clk);
rst_n = 1;
urgent_change = 1;
check_done(1);           // Nothing to wait for after reset

@(negedge clk);
urgent_change = 0;

// TEST 18: First epoch_done after a transition counts as one epoch
$display("TEST 18: SHORT residency in epochs");

start_transition(0, 0);
urgent_change = 1;

wait_cycles(6);          // Clock cycles alone do not help
check_done(0);

send_epoch();
check_done(0);

send_epoch();
check_done(1);

@(negedge clk);
urgent_change = 0;

        // Final results
        $display("----------------------------");
        $display("Tests completed: %0d", tests);
        $display("Errors: %0d", errors);

        if (errors == 0)
            $display("ALL TESTS PASSED");
        else
            $display("TESTBENCH FAILED");

        $finish;
    end

endmodule
