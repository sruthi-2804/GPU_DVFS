
`timescale 1ns / 1ps

module tb_p3_persistence_candidate_top;

    reg clk;
    reg rst_n;
    reg class_valid;
    reg [1:0] workload_class;
    reg [1:0] current_level;

    wire [1:0] stable_class;
    wire stable_valid;
    wire [1:0] candidate_state;
    wire transition_needed;
    wire candidate_approved;

    integer tests = 0;
    integer errors = 0;

    p3_persistence_candidate_top #(
        .PERSIST_THRESHOLD(3)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .class_valid(class_valid),
        .workload_class(workload_class),
        .current_level(current_level),
        .stable_class(stable_class),
        .stable_valid(stable_valid),
        .candidate_state(candidate_state),
        .transition_needed(transition_needed),
        .candidate_approved(candidate_approved)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    task send_class;
        input [1:0] new_class;
        begin
            @(negedge clk);
            workload_class = new_class;
            class_valid = 1'b1;

            @(negedge clk);
            class_valid = 1'b0;
        end
    endtask

    task check;
        input [1:0] expected_class;
        input expected_valid;
        input [1:0] expected_candidate;
        input expected_approval;
        begin
            #1;
            tests = tests + 1;

            if (stable_class !== expected_class ||
                stable_valid !== expected_valid ||
                candidate_state !== expected_candidate ||
                candidate_approved !== expected_approval) begin

                errors = errors + 1;
                $display("FAIL TEST %0d at %0t", tests, $time);
            end
            else begin
                $display("PASS TEST %0d", tests);
            end
        end
    endtask

    initial begin
        rst_n = 0;
        class_valid = 0;
        workload_class = 0;
        current_level = 2'b00;

        #12;
        rst_n = 1;

        // COMPUTE: three valid epochs
        send_class(2'b01);
        check(2'b00, 0, 2'b00, 0);

        send_class(2'b01);
        check(2'b00, 0, 2'b00, 0);

        send_class(2'b01);
        check(2'b01, 1, 2'b10, 1);

        // Current GPU reaches HIGH
        current_level = 2'b10;
        check(2'b01, 1, 2'b10, 0);

        // IDLE: old stable class is no longer valid
        send_class(2'b00);
        check(2'b01, 0, 2'b10, 0);

        send_class(2'b00);
        check(2'b01, 0, 2'b10, 0);

        send_class(2'b00);
        check(2'b00, 1, 2'b00, 1);

        // MIXED must also reach persistence threshold
        // Old IDLE class must not approve a change meanwhile
        send_class(2'b11);
        check(2'b00, 0, 2'b00, 0);

        send_class(2'b11);
        check(2'b00, 0, 2'b00, 0);

        send_class(2'b11);
        check(2'b11, 1, 2'b01, 1);
        
        // Reset before edge-case tests
@(negedge clk);
rst_n = 0;
class_valid = 0;
current_level = 2'b00;

@(negedge clk);
rst_n = 1;

// COMPUTE appears only twice
send_class(2'b01);
send_class(2'b01);
check(2'b00, 0, 2'b00, 0);

// MEMORY replaces COMPUTE
send_class(2'b10);
check(2'b00, 0, 2'b00, 0);

send_class(2'b10);
check(2'b00, 0, 2'b00, 0);

send_class(2'b10);
check(2'b10, 1, 2'b01, 1);

// One COMPUTE sample removes the approval
send_class(2'b01);
check(2'b10, 0, 2'b01, 0);

// MEMORY returns and must persist again
send_class(2'b10);
check(2'b10, 0, 2'b01, 0);

send_class(2'b10);
check(2'b10, 0, 2'b01, 0);

send_class(2'b10);
check(2'b10, 1, 2'b01, 1);

// Reset must clear approval
@(negedge clk);
rst_n = 0;
#1;
check(2'b00, 0, 2'b00, 0);

@(negedge clk);
rst_n = 1;

        $display("------------------------------");
        $display("TOTAL TESTS = %0d", tests);
        $display("ERRORS = %0d", errors);

        if (errors == 0)
            $display("ALL TESTS PASSED");
        else
            $display("TESTS FAILED");

        $finish;
    end

endmodule
