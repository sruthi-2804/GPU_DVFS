`timescale 1ns / 1ps


module tb_p3_transition_aware_policy;

localparam LOW     = 2'b00;
localparam MEDIUM  = 2'b01;
localparam HIGH    = 2'b10;
localparam INVALID = 2'b11;

reg [1:0] current_level;
reg [1:0] candidate_state;

reg candidate_valid;
reg persistence_ok;
reg hysteresis_ok;
reg residency_ok;

reg cost_valid;
reg transition_worthy;
reg performance_ok;
reg fsm_busy;

wire transition_approved;
wire [1:0] requested_level;

integer passed;
integer failed;

p3_transition_aware_policy DUT (

.current_level(current_level),
.candidate_state(candidate_state),

.candidate_valid(candidate_valid),
.persistence_ok(persistence_ok),
.hysteresis_ok(hysteresis_ok),
.residency_ok(residency_ok),

.cost_valid(cost_valid),
.transition_worthy(transition_worthy),
.performance_ok(performance_ok),
.fsm_busy(fsm_busy),

.transition_approved(transition_approved),
.requested_level(requested_level)

);

// Set all conditions to satisfied

task set_defaults;

begin

current_level = HIGH;
candidate_state = LOW;

candidate_valid = 1;
persistence_ok = 1;
hysteresis_ok = 1;
residency_ok = 1;

cost_valid = 1;
transition_worthy = 1;
performance_ok = 1;
fsm_busy = 0;

end

endtask

// Self-checking test task

task check_case;

input expected_approval;
input [1:0] expected_level;

begin

#10;

if ((transition_approved ===
expected_approval) &&
(requested_level ===
expected_level)) begin

passed = passed + 1;

$display(
"PASS: Test=%0d Approved=%0b Level=%0d",
passed + failed,
transition_approved,
requested_level
);

end

else begin

failed = failed + 1;

$display(
"FAIL: Test=%0d Approved=%0b Level=%0d",
passed + failed,
transition_approved,
requested_level
);

$display(
"Expected: Approved=%0b Level=%0d",
expected_approval,
expected_level
);

end

end

endtask

initial begin

passed = 0;
failed = 0;

// Test 1: Beneficial downshift

set_defaults;
check_case(1, LOW);

// Test 2: Unprofitable downshift

set_defaults;
transition_worthy = 0;
check_case(0, HIGH);

// Test 3: Upshift despite no energy savings

set_defaults;
current_level = LOW;
candidate_state = HIGH;
transition_worthy = 0;
check_case(1, HIGH);

// Test 4: Same operating state

set_defaults;
candidate_state = HIGH;
check_case(0, HIGH);

// Test 5: Invalid candidate

set_defaults;
candidate_valid = 0;
check_case(0, HIGH);

// Test 6: Persistence not satisfied

set_defaults;
persistence_ok = 0;
check_case(0, HIGH);

// Test 7: Hysteresis not satisfied

set_defaults;
hysteresis_ok = 0;
check_case(0, HIGH);

// Test 8: Residency not satisfied

set_defaults;
residency_ok = 0;
check_case(0, HIGH);

// Test 9: Invalid transition cost

set_defaults;
cost_valid = 0;
check_case(0, HIGH);

// Test 10: Performance constraint failure

set_defaults;
performance_ok = 0;
check_case(0, HIGH);

// Test 11: FSM is busy

set_defaults;
fsm_busy = 1;
check_case(0, HIGH);

// Test 12: Invalid candidate encoding

set_defaults;
candidate_state = INVALID;
check_case(0, HIGH);

// Test 13: Invalid current state

set_defaults;
current_level = INVALID;
check_case(0, INVALID);

// Test 14: MEDIUM to HIGH upshift

set_defaults;
current_level = MEDIUM;
candidate_state = HIGH;
transition_worthy = 0;
check_case(1, HIGH);

// Test 15: HIGH to MEDIUM downshift

set_defaults;
candidate_state = MEDIUM;
check_case(1, MEDIUM);

// Test 16: Upshift blocked by residency

set_defaults;
current_level = LOW;
candidate_state = HIGH;
residency_ok = 0;
check_case(0, LOW);

// Test 17: Upshift blocked by busy FSM

set_defaults;
current_level = LOW;
candidate_state = HIGH;
fsm_busy = 1;
check_case(0, LOW);

// Test 18: Multiple failed conditions

set_defaults;
persistence_ok = 0;
hysteresis_ok = 0;
residency_ok = 0;
transition_worthy = 0;
check_case(0, HIGH);

$display("--------------------------------");
$display("TOTAL PASSED = %0d", passed);
$display("TOTAL FAILED = %0d", failed);
$display("--------------------------------");

$finish;

end

endmodule