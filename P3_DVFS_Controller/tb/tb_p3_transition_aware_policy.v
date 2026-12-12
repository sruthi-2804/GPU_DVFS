`timescale 1ns / 1ps


// Self-checking testbench for the transition-aware policy.
// Tests 1 to 18 are the original directed tests.
// Tests 19 onwards check direction arbitration, the downshift-only
// conditions and the urgent request.
// The last part compares every input combination with a simple model.

module tb_p3_transition_aware_policy;

localparam LOW     = 2'b00;
localparam MEDIUM  = 2'b01;
localparam HIGH    = 2'b10;
localparam INVALID = 2'b11;

reg [1:0] current_level;
reg [1:0] candidate_state;

// Level recommended by the utilization hysteresis controller
reg [1:0] recommended_level;
reg utilization_valid;

reg candidate_valid;
reg persistence_ok;
reg residency_ok;

reg cost_valid;
reg transition_worthy;
reg performance_ok;
reg urgent_change;
reg fsm_busy;

wire hysteresis_ok;
wire urgent_upshift;

wire transition_approved;
wire [1:0] requested_level;

integer passed;
integer failed;

// Used by the full truth-table check

integer i;
integer table_errors;

reg exp_states_valid;
reg exp_up;
reg exp_down;
reg exp_hyst;
reg exp_common;
reg exp_approved;
reg exp_urgent;
reg [1:0] exp_level;

p3_transition_aware_policy DUT (

.current_level(current_level),
.candidate_state(candidate_state),

.recommended_level(recommended_level),
.utilization_valid(utilization_valid),

.candidate_valid(candidate_valid),
.persistence_ok(persistence_ok),
.residency_ok(residency_ok),

.cost_valid(cost_valid),
.transition_worthy(transition_worthy),
.performance_ok(performance_ok),

.urgent_change(urgent_change),
.fsm_busy(fsm_busy),

.hysteresis_ok(hysteresis_ok),
.urgent_upshift(urgent_upshift),

.transition_approved(transition_approved),
.requested_level(requested_level)

);

// Set all conditions to satisfied
// Default case is a HIGH to LOW downshift that utilization agrees with

task set_defaults;

begin

current_level = HIGH;
candidate_state = LOW;

recommended_level = LOW;
utilization_valid = 1;

candidate_valid = 1;
persistence_ok = 1;
residency_ok = 1;

cost_valid = 1;
transition_worthy = 1;
performance_ok = 1;
urgent_change = 0;
fsm_busy = 0;

end

endtask

// Set up an upshift that utilization agrees with

task set_upshift;

input [1:0] from_level;
input [1:0] to_level;

begin

set_defaults;

current_level = from_level;
candidate_state = to_level;
recommended_level = to_level;

end

endtask

// Check the qualified urgent output

task check_urgent;

input expected_urgent;

begin

#10;

if (urgent_upshift === expected_urgent) begin

passed = passed + 1;

$display(
"PASS: Test=%0d Urgent=%0b",
passed + failed,
urgent_upshift
);

end

else begin

failed = failed + 1;

$display(
"FAIL: Test=%0d Urgent=%0b Expected=%0b",
passed + failed,
urgent_upshift,
expected_urgent
);

end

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

set_upshift(LOW, HIGH);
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
// Utilization recommends staying at HIGH

set_defaults;
recommended_level = HIGH;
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
// Downshift is blocked when the candidate is too slow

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

set_upshift(MEDIUM, HIGH);
transition_worthy = 0;
check_case(1, HIGH);

// Test 15: HIGH to MEDIUM downshift

set_defaults;
candidate_state = MEDIUM;
recommended_level = MEDIUM;
check_case(1, MEDIUM);

// Test 16: Upshift blocked by residency

set_upshift(LOW, HIGH);
residency_ok = 0;
check_case(0, LOW);

// Test 17: Upshift blocked by busy FSM

set_upshift(LOW, HIGH);
fsm_busy = 1;
check_case(0, LOW);

// Test 18: Multiple failed conditions

set_defaults;
persistence_ok = 0;
recommended_level = HIGH;
residency_ok = 0;
transition_worthy = 0;
check_case(0, HIGH);

// Test 19: Same direction, different level (upshift)
// LOW now, workload wants HIGH, utilization says MEDIUM.
// Both want to go up, so the upshift to HIGH is allowed.

set_upshift(LOW, HIGH);
recommended_level = MEDIUM;
check_case(1, HIGH);

// Test 20: Same direction, different level (downshift)
// HIGH now, workload wants LOW, utilization says MEDIUM

set_defaults;
recommended_level = MEDIUM;
check_case(1, LOW);

// Test 21: Workload wants MEDIUM, utilization says LOW

set_defaults;
candidate_state = MEDIUM;
recommended_level = LOW;
check_case(1, MEDIUM);

// Test 22: Opposite direction rejects an upshift
// MEDIUM now, workload wants HIGH, utilization says LOW

set_upshift(MEDIUM, HIGH);
recommended_level = LOW;
check_case(0, MEDIUM);

// Test 23: Opposite direction rejects a downshift
// MEDIUM now, workload wants LOW, utilization says HIGH

set_defaults;
current_level = MEDIUM;
candidate_state = LOW;
recommended_level = HIGH;
check_case(0, MEDIUM);

// Test 24: Utilization recommends staying, upshift rejected

set_upshift(LOW, MEDIUM);
recommended_level = LOW;
check_case(0, LOW);

// Test 25: Utilization information is not valid

set_defaults;
utilization_valid = 0;
check_case(0, HIGH);

// Test 26: Upshift also needs valid utilization

set_upshift(LOW, HIGH);
utilization_valid = 0;
check_case(0, LOW);

// Test 27: Invalid recommended level

set_defaults;
recommended_level = INVALID;
check_case(0, HIGH);

// Test 28: Upshift is not blocked by performance_ok = 0

set_upshift(LOW, HIGH);
performance_ok = 0;
check_case(1, HIGH);

// Test 29: Upshift with performance_ok = 0 and no energy saving

set_upshift(LOW, MEDIUM);
performance_ok = 0;
transition_worthy = 0;
check_case(1, MEDIUM);

// Test 30: Upshift still needs a valid transition cost

set_upshift(LOW, HIGH);
cost_valid = 0;
check_case(0, LOW);

// Test 31: Downshift needs both energy and performance

set_defaults;
transition_worthy = 0;
performance_ok = 0;
check_case(0, HIGH);

// Test 32: Urgent request is qualified for a good upshift

set_upshift(LOW, HIGH);
urgent_change = 1;
check_urgent(1);

// Test 33: Urgent request does not depend on residency
// It still has to wait for the SHORT residency in the timer

residency_ok = 0;
check_urgent(1);

// Test 34: ...and the upshift is not approved until residency is done

check_case(0, LOW);

// Test 35: Urgent request is ignored for a downshift

set_defaults;
urgent_change = 1;
check_urgent(0);

// Test 36: Urgent request ignored without persistence

set_upshift(LOW, HIGH);
urgent_change = 1;
persistence_ok = 0;
check_urgent(0);

// Test 37: Urgent request ignored when utilization disagrees

set_upshift(LOW, HIGH);
urgent_change = 1;
recommended_level = LOW;
check_urgent(0);

// Test 38: Urgent request ignored without valid utilization

set_upshift(LOW, HIGH);
urgent_change = 1;
utilization_valid = 0;
check_urgent(0);

// Test 39: Urgent request ignored without a valid candidate

set_upshift(LOW, HIGH);
urgent_change = 1;
candidate_valid = 0;
check_urgent(0);

// Test 40: No urgent output when urgent_change is 0

set_upshift(LOW, HIGH);
check_urgent(0);

// Full truth table
// Try every combination of the 15 input bits and compare the outputs
// with the rules written out again below.

table_errors = 0;

for (i = 0; i < 32768; i = i + 1) begin

{current_level, candidate_state, recommended_level,
 utilization_valid, candidate_valid, persistence_ok,
 residency_ok, cost_valid, transition_worthy,
 performance_ok, urgent_change, fsm_busy} = i;

#1;

// Expected result

exp_states_valid =
    (current_level != INVALID) &&
    (candidate_state != INVALID) &&
    (recommended_level != INVALID);

exp_up   = (candidate_state > current_level);
exp_down = (candidate_state < current_level);

exp_hyst = 0;

if (utilization_valid && exp_states_valid) begin
    if (exp_up && recommended_level > current_level)
        exp_hyst = 1;
    if (exp_down && recommended_level < current_level)
        exp_hyst = 1;
end

exp_common =
    exp_states_valid && candidate_valid && persistence_ok &&
    exp_hyst && residency_ok && cost_valid && !fsm_busy;

exp_approved = 0;

if (exp_common && exp_up)
    exp_approved = 1;

if (exp_common && exp_down && transition_worthy && performance_ok)
    exp_approved = 1;

if (exp_approved)
    exp_level = candidate_state;
else
    exp_level = current_level;

exp_urgent =
    urgent_change && candidate_valid && persistence_ok &&
    exp_up && exp_hyst;

if (transition_approved !== exp_approved ||
    requested_level !== exp_level ||
    hysteresis_ok !== exp_hyst ||
    urgent_upshift !== exp_urgent) begin

    table_errors = table_errors + 1;

    if (table_errors <= 10)
        $display("FAIL: Truth table mismatch at input %0d", i);

end

end

if (table_errors == 0) begin
    passed = passed + 1;
    $display("PASS: Truth table, 32768 input combinations checked");
end
else begin
    failed = failed + 1;
    $display("FAIL: Truth table, %0d mismatches", table_errors);
end

$display("--------------------------------");
$display("TOTAL PASSED = %0d", passed);
$display("TOTAL FAILED = %0d", failed);
$display("--------------------------------");

$finish;

end

endmodule