`timescale 1ns / 1ps

// Self-checking testbench for the persistence counter.
// The main DUT uses a threshold of 3 valid samples.

module tb_p3_persistence_counter;

    reg clk;
    reg rst_n;
    reg class_valid;
    reg [1:0] workload_class;

    wire [1:0] stable_class;
    wire stable_valid;

    wire [1:0] stable_class_t1;
    wire stable_valid_t1;

    // Names used by the tests for two of the workload class codes.
    // 00 is the IDLE class and 10 is the MEMORY class.
    localparam LOW  = 2'b00;
    localparam HIGH = 2'b10;

    integer errors;
    integer c;

    // Instantiate Design Under Test
    p3_persistence_counter #(
        .PERSIST_THRESHOLD(3)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .class_valid(class_valid),
        .workload_class(workload_class),
        .stable_class(stable_class),
        .stable_valid(stable_valid)
    );

    // Second copy with threshold = 1
    p3_persistence_counter #(
        .PERSIST_THRESHOLD(1)
    ) dut_t1 (
        .clk(clk),
        .rst_n(rst_n),
        .class_valid(class_valid),
        .workload_class(workload_class),
        .stable_class(stable_class_t1),
        .stable_valid(stable_valid_t1)
    );

    // Clock period = 10 ns
    initial clk = 0;
    always #5 clk = ~clk;

    // Send one valid workload classification
    task send_class;
        input [1:0] new_class;
        begin
            @(negedge clk);
            workload_class = new_class;
            class_valid = 1;

            @(negedge clk);
            class_valid = 0;
        end
    endtask

    // Check stable outputs
    task check_output;
        input [1:0] expected_class;
        input expected_valid;
        begin
            #1;
            if (stable_class !== expected_class ||
                stable_valid !== expected_valid) begin

                $display("FAIL: expected class=%b valid=%b, got class=%b valid=%b",
                    expected_class, expected_valid,
                    stable_class, stable_valid);

                errors = errors + 1;
            end
            else begin
                $display("PASS: class=%b valid=%b",
                    stable_class, stable_valid);
            end
        end
    endtask

    initial begin
        errors = 0;
        rst_n = 0;
        class_valid = 0;
        workload_class = LOW;

        repeat (2) @(negedge clk);
        check_output(LOW, 0);

        rst_n = 1;

        // TEST 1: Three consecutive HIGH epochs
        $display("TEST 1: Stable HIGH");
        send_class(HIGH);
        check_output(LOW, 0);

        send_class(HIGH);
        check_output(LOW, 0);

        send_class(HIGH);
        check_output(HIGH, 1);

        // TEST 2: Change to LOW
        // stable_valid drops until LOW has persisted
        $display("TEST 2: Change to LOW");
        send_class(LOW);
        check_output(HIGH, 0);

        send_class(LOW);
        check_output(HIGH, 0);

        send_class(LOW);
        check_output(LOW, 1);

        // TEST 3: Reset
        $display("TEST 3: Reset");
        @(negedge clk);
        rst_n = 0;
        check_output(LOW, 0);

        rst_n = 1;

        // TEST 4: Counter saturation
        $display("TEST 4: Saturation");
        repeat (5) send_class(HIGH);
        check_output(HIGH, 1);

        if (dut.persist_count !== 3)
            errors = errors + 1;
       // TEST 5: Interrupted HIGH sequence
$display("TEST 5: Interrupted HIGH sequence");

// Start with a clean state
@(negedge clk);
rst_n = 0;
@(negedge clk);
rst_n = 1;

// Two HIGH epochs: not enough
send_class(HIGH);
check_output(LOW, 0);

send_class(HIGH);
check_output(LOW, 0);

// LOW interrupts the HIGH streak
send_class(LOW);
check_output(LOW, 0);

// HIGH streak must restart from 1
send_class(HIGH);
check_output(LOW, 0);

send_class(HIGH);
check_output(LOW, 0);


// TEST 6: MIXED class interrupts the streak
$display("TEST 6: MIXED class interrupts the streak");

// Reset before test
@(negedge clk);
rst_n = 0;
@(negedge clk);
rst_n = 1;

// Two HIGH epochs
send_class(HIGH);
send_class(HIGH);
check_output(LOW, 0);

// MIXED (11) is a valid class and interrupts the HIGH streak
send_class(2'b11);
check_output(LOW, 0);

// HIGH must start counting again
send_class(HIGH);
check_output(LOW, 0);

send_class(HIGH);
check_output(LOW, 0);

send_class(HIGH);
check_output(HIGH, 1);


// TEST 7: No counting when class_valid = 0
$display("TEST 7: class_valid gating");

// Reset
@(negedge clk);
rst_n = 0;
@(negedge clk);
rst_n = 1;

// First valid HIGH epoch
send_class(HIGH);
check_output(LOW, 0);

// Hold class_valid LOW for 5 clock cycles
repeat (5) @(negedge clk);

// Counter must remain at 1
if (dut.persist_count !== 1) begin
    $display("FAIL: Counter changed without class_valid");
    errors = errors + 1;
end
else begin
    $display("PASS: Counter held at 1");
end

// Second valid HIGH epoch
send_class(HIGH);
check_output(LOW, 0);

// Third valid HIGH epoch
send_class(HIGH);
check_output(HIGH, 1);


// Third consecutive HIGH is accepted
send_class(HIGH);
check_output(HIGH, 1);


// TEST 8: One different sample cancels the stable class
$display("TEST 8: Stale stable class");

// HIGH is stable from Test 7
send_class(LOW);
check_output(HIGH, 0);

// HIGH returns but must persist again
send_class(HIGH);
check_output(HIGH, 0);

send_class(HIGH);
check_output(HIGH, 0);

send_class(HIGH);
check_output(HIGH, 1);


// TEST 9: Gap in class_valid keeps the stable result
$display("TEST 9: Gap in class_valid");

// workload_class changes while class_valid = 0
@(negedge clk);
workload_class = LOW;

repeat (5) @(negedge clk);
check_output(HIGH, 1);

if (dut.persist_count !== 3) begin
    $display("FAIL: Counter changed during gap");
    errors = errors + 1;
end
else begin
    $display("PASS: Counter held during gap");
end


// TEST 10: MIXED reaches the threshold
$display("TEST 10: MIXED class");

send_class(2'b11);
check_output(HIGH, 0);

send_class(2'b11);
check_output(HIGH, 0);

send_class(2'b11);
check_output(2'b11, 1);


// TEST 11: Threshold = 1
$display("TEST 11: Threshold = 1");

@(negedge clk);
rst_n = 0;
@(negedge clk);
rst_n = 1;

if (stable_valid_t1 !== 0) begin
    $display("FAIL: Threshold 1 valid after reset");
    errors = errors + 1;
end
else begin
    $display("PASS: Threshold 1 not valid after reset");
end

send_class(HIGH);
#1;

if (stable_class_t1 !== HIGH || stable_valid_t1 !== 1) begin
    $display("FAIL: Threshold 1 first sample");
    errors = errors + 1;
end
else begin
    $display("PASS: Threshold 1 first sample");
end

send_class(LOW);
#1;

if (stable_class_t1 !== LOW || stable_valid_t1 !== 1) begin
    $display("FAIL: Threshold 1 class change");
    errors = errors + 1;
end
else begin
    $display("PASS: Threshold 1 class change");
end

// TEST 12: Every workload class needs exactly three samples
$display("TEST 12: All four classes at the threshold");

for (c = 0; c < 4; c = c + 1) begin

    @(negedge clk);
    rst_n = 0;
    @(negedge clk);
    rst_n = 1;

    send_class(c);
    send_class(c);
    #1;

    if (stable_valid !== 0) begin
        $display("FAIL: class %0d valid after 2 samples", c);
        errors = errors + 1;
    end
    else begin
        $display("PASS: class %0d not valid after 2 samples", c);
    end

    send_class(c);
    #1;

    if (stable_valid !== 1 || stable_class !== c) begin
        $display("FAIL: class %0d not stable after 3 samples", c);
        errors = errors + 1;
    end
    else begin
        $display("PASS: class %0d stable after 3 samples", c);
    end

end

// TEST 13: Alternating classes never become stable
$display("TEST 13: Alternating classes");

@(negedge clk);
rst_n = 0;
@(negedge clk);
rst_n = 1;

repeat (4) begin
    send_class(2'b01);
    send_class(2'b01);
    send_class(2'b11);
    send_class(2'b11);
end

#1;

if (stable_valid !== 0) begin
    $display("FAIL: alternating classes became stable");
    errors = errors + 1;
end
else begin
    $display("PASS: alternating classes never stable");
end

        if (errors == 0)
            $display("ALL TESTS PASSED");
        else
            $display("TESTS FAILED: %0d errors", errors);

        $finish;
    end

endmodule
