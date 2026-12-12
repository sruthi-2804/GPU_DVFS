
`timescale 1ns / 1ps

module tb_p3_residency_hysteresis_gate;

    reg clk;
    reg rst_n;
    reg epoch_done;

    reg [1:0] current_level;
    reg [1:0] candidate_state;
    reg candidate_valid;

    reg [15:0] min_residency;

    wire residency_ok;
    wire hysteresis_ok;
    wire transition_approved;

    wire [15:0] residency_count;
    wire [15:0] hysteresis_count;

    integer tests;
    integer errors;

    // Instantiate DUT
    p3_residency_hysteresis_gate #(
        .RESIDENCY_WIDTH(16),
        .HYST_THRESHOLD(3)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .epoch_done(epoch_done),
        .current_level(current_level),
        .candidate_state(candidate_state),
        .candidate_valid(candidate_valid),
        .min_residency(min_residency),
        .residency_ok(residency_ok),
        .hysteresis_ok(hysteresis_ok),
        .transition_approved(transition_approved),
        .residency_count(residency_count),
        .hysteresis_count(hysteresis_count)
    );

    // Clock generation: 10 ns period
    initial clk = 0;
    always #5 clk = ~clk;

    // Generate one valid epoch pulse
    task send_epoch;
        begin
            @(negedge clk);
            epoch_done = 1'b1;

            @(negedge clk);
            epoch_done = 1'b0;

            #1;
        end
    endtask

    // Check expected outputs
    task check;
        input expected_residency_ok;
        input expected_hysteresis_ok;
        input expected_approval;

        begin
            #1;
            tests = tests + 1;

            if (residency_ok !== expected_residency_ok ||
                hysteresis_ok !== expected_hysteresis_ok ||
                transition_approved !== expected_approval) begin

                errors = errors + 1;

                $display("FAIL TEST %0d", tests);
                $display("Residency=%0d Hysteresis=%0d Approval=%b",
                         residency_count,
                         hysteresis_count,
                         transition_approved);
            end
            else begin
                $display("PASS TEST %0d", tests);
            end
        end
    endtask

    initial begin

        tests = 0;
        errors = 0;

        rst_n = 0;
        epoch_done = 0;

        current_level = 2'b00;
        candidate_state = 2'b10;
        candidate_valid = 1;

        min_residency = 4;

        #12;
        rst_n = 1;

        // TEST 1: Initial conditions
        check(0, 0, 0);

        // TEST 2: First epoch
        send_epoch();
        check(0, 0, 0);

        // TEST 3: Second epoch
        send_epoch();
        check(0, 0, 0);

        // TEST 4: Hysteresis threshold reached
        send_epoch();
        check(0, 1, 0);

        // TEST 5: Residency threshold reached
        send_epoch();
        check(1, 1, 1);

        // TEST 6: Candidate equals current level
        @(negedge clk);
        candidate_state = 2'b00;
        check(1, 1, 0);

        // TEST 7: Clear hysteresis
        send_epoch();
        check(1, 0, 0);

        // TEST 8: New MEDIUM candidate, epoch 1
        @(negedge clk);
        candidate_state = 2'b01;
        send_epoch();
        check(1, 0, 0);

        // TEST 9: New MEDIUM candidate, epoch 2
        send_epoch();
        check(1, 0, 0);

        // TEST 10: New candidate reaches threshold
        send_epoch();
        check(1, 1, 1);

        // TEST 11: GPU changes to MEDIUM
        @(negedge clk);
        current_level = 2'b01;

        @(posedge clk);
        #1;
        check(0, 0, 0);

        // TEST 12: Invalid candidate
        @(negedge clk);
        candidate_state = 2'b11;
        candidate_valid = 1;
        check(0, 0, 0);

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
