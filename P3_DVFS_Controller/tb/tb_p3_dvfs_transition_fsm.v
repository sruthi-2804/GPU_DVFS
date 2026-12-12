`timescale 1ns / 1ps


// Self-checking testbench for the DVFS transition FSM.
// TIMEOUT_CYCLES is set to 4 so that timeouts are quick to test.

module tb_p3_dvfs_transition_fsm;

localparam LOW     = 2'b00;
localparam MEDIUM  = 2'b01;
localparam HIGH    = 2'b10;
localparam INVALID = 2'b11;

reg clk;
reg rst_n;

reg transition_approved;
reg [1:0] requested_level;

reg voltage_done;
reg pll_done;

wire voltage_req;
wire pll_req;

wire [1:0] volt_level;
wire [1:0] pll_freq_sel;

wire [1:0] current_level;
wire [1:0] target_level;

wire fsm_busy;
wire transition_done;
wire timeout_error;

integer passed;
integer failed;

p3_dvfs_transition_fsm #(

.TIMEOUT_CYCLES(4)

) DUT (

.clk(clk),
.rst_n(rst_n),

.transition_approved(transition_approved),
.requested_level(requested_level),

.voltage_done(voltage_done),
.pll_done(pll_done),

.voltage_req(voltage_req),
.pll_req(pll_req),

.volt_level(volt_level),
.pll_freq_sel(pll_freq_sel),

.current_level(current_level),
.target_level(target_level),

.fsm_busy(fsm_busy),
.transition_done(transition_done),
.timeout_error(timeout_error)

);

// Generate 10 ns clock period

initial clk = 0;

always #5 clk = ~clk;

// Advance one clock cycle

task tick;
begin
@(posedge clk);
#1;
end
endtask

// Reset controller

task reset_controller;
begin

rst_n = 0;

transition_approved = 0;
requested_level = LOW;

voltage_done = 0;
pll_done = 0;

tick;

rst_n = 1;

end
endtask

// Request a new operating level

task request_level;

input [1:0] level;

begin

requested_level = level;
transition_approved = 1;

tick;

transition_approved = 0;

end

endtask

// Generate voltage acknowledgement
// The FSM must see voltage_done low before it goes high

task ack_voltage;
begin

tick;

voltage_done = 1;
tick;
voltage_done = 0;

end
endtask

// Generate PLL acknowledgement
// The FSM must see pll_done low before it goes high

task ack_pll;
begin

tick;

pll_done = 1;
tick;
pll_done = 0;

end
endtask

// Self-checking test task

task check;

input condition;
input [8*80-1:0] description;

begin

if (condition === 1'b1) begin

passed = passed + 1;

$display("PASS: %0s", description);

end

else begin

failed = failed + 1;

$display("FAIL: %0s", description);

end

end

endtask

initial begin

passed = 0;
failed = 0;

// Test 1: Reset state

reset_controller;

check(current_level == LOW &&
!fsm_busy &&
!timeout_error &&
!voltage_req &&
!pll_req,
"1: Reset initializes controller to LOW");

// Test 2: Upshift starts with voltage

request_level(HIGH);

check(voltage_req &&
!pll_req &&
fsm_busy,
"2: Upshift requests voltage first");

// Test 3: Wait for voltage acknowledgement

repeat (2) tick;

check(voltage_req &&
!pll_req &&
current_level == LOW,
"3: Wait for voltage completion");

// Test 4: Voltage acknowledgement

ack_voltage;

check(!voltage_req &&
pll_req &&
current_level == LOW,
"4: Voltage done starts PLL request");

// Test 5: Delayed PLL acknowledgement

repeat (2) tick;

check(pll_req &&
current_level == LOW,
"5: Delayed PLL lock does not commit state");

// Test 6: PLL acknowledgement

ack_pll;

check(current_level == LOW &&
fsm_busy &&
!transition_done,
"6: State unchanged before COMMIT");

// Test 7: Successful upshift

tick;

check(current_level == HIGH &&
transition_done &&
!fsm_busy,
"7: Successful upshift commits HIGH");

// Test 8: Completion pulse

tick;

check(!transition_done,
"8: Transition done is one cycle pulse");

// Test 9: Downshift starts with frequency

request_level(LOW);

check(pll_req &&
!voltage_req,
"9: Downshift requests frequency first");

// Test 10: PLL acknowledgement

ack_pll;

check(voltage_req &&
!pll_req &&
current_level == HIGH,
"10: PLL done starts voltage reduction");

// Test 11: Successful downshift

ack_voltage;
tick;

check(current_level == LOW &&
transition_done &&
!fsm_busy,
"11: Successful downshift commits LOW");

// Test 12: Same-state request

request_level(LOW);

check(!fsm_busy &&
!voltage_req &&
!pll_req,
"12: Same-state request ignored");

// Test 13: Invalid requested level

request_level(INVALID);

check(!fsm_busy &&
current_level == LOW,
"13: Invalid level rejected");

// Test 14: Capture target level

request_level(HIGH);

requested_level = MEDIUM;
transition_approved = 1;

tick;

transition_approved = 0;

check(target_level == HIGH &&
voltage_req,
"14: New request cannot overwrite target");

// Test 15: Complete captured transition

ack_voltage;
ack_pll;
tick;

check(current_level == HIGH,
"15: Captured HIGH target committed");

// Test 16: Voltage timeout

reset_controller;

request_level(HIGH);

repeat (4) tick;

check(timeout_error &&
fsm_busy &&
current_level == LOW &&
!voltage_req &&
!pll_req &&
!transition_done,
"16: Voltage acknowledgement timeout");

// Test 17: Error blocks further requests

request_level(MEDIUM);

check(timeout_error &&
fsm_busy &&
current_level == LOW,
"17: Error blocks new transitions");

// Test 18: Reset clears error

reset_controller;

check(!timeout_error &&
!fsm_busy &&
current_level == LOW,
"18: Reset clears timeout error");

// Test 19: PLL timeout

request_level(HIGH);

ack_voltage;

repeat (4) tick;

check(timeout_error &&
current_level == LOW &&
!transition_done,
"19: PLL timeout prevents state commit");

// Test 20: Reset during transition

reset_controller;

request_level(HIGH);

ack_voltage;

reset_controller;

check(current_level == LOW &&
!fsm_busy &&
!pll_req &&
!voltage_req &&
!timeout_error,
"20: Reset during transition");

// Test 21: Intermediate operating level

request_level(MEDIUM);

ack_voltage;
ack_pll;
tick;

check(current_level == MEDIUM &&
transition_done,
"21: LOW to MEDIUM transition");

// Test 22: Downshift voltage timeout

request_level(LOW);

ack_pll;

repeat (4) tick;

check(timeout_error &&
current_level == MEDIUM &&
!transition_done,
"22: Downshift voltage timeout");

// Test 23: Stale voltage acknowledgement

reset_controller;

voltage_done = 1;

request_level(HIGH);

repeat (2) tick;

check(voltage_req &&
!pll_req &&
current_level == LOW,
"23: Stale voltage acknowledgement ignored");

// Test 24: Fresh voltage acknowledgement

voltage_done = 0;
tick;

voltage_done = 1;
tick;
voltage_done = 0;

check(!voltage_req &&
pll_req &&
!timeout_error,
"24: Fresh voltage acknowledgement accepted");

// Test 25: Stale PLL acknowledgement

pll_done = 1;

repeat (2) tick;

check(pll_req &&
current_level == LOW &&
!transition_done &&
!timeout_error,
"25: Stale PLL acknowledgement ignored");

// Test 26: Acknowledgement stuck high

repeat (2) tick;

check(timeout_error &&
current_level == LOW &&
!pll_req &&
!transition_done,
"26: Stuck acknowledgement times out without commit");

pll_done = 0;

// Test 27: Acknowledgement on the last permitted cycle

reset_controller;

request_level(HIGH);

repeat (3) tick;

voltage_done = 1;
tick;
voltage_done = 0;

check(pll_req &&
!voltage_req &&
!timeout_error,
"27: Last-cycle acknowledgement beats timeout");

// Test 28: Acknowledgement after timeout

reset_controller;

request_level(HIGH);

repeat (4) tick;

voltage_done = 1;
repeat (2) tick;
voltage_done = 0;

check(timeout_error &&
fsm_busy &&
current_level == LOW &&
!voltage_req &&
!pll_req,
"28: Late acknowledgement cannot leave ERROR");

// Test 29: Downshift PLL timeout

reset_controller;

request_level(HIGH);

ack_voltage;
ack_pll;
tick;

request_level(LOW);

repeat (4) tick;

check(timeout_error &&
current_level == HIGH &&
!pll_req &&
!voltage_req &&
!transition_done,
"29: Downshift PLL timeout");

// Test 30: Tracking clears between transitions

reset_controller;

request_level(MEDIUM);

ack_voltage;
ack_pll;
tick;

voltage_done = 1;

request_level(HIGH);

repeat (2) tick;

check(voltage_req &&
!pll_req &&
current_level == MEDIUM,
"30: Old acknowledgement not reused by next transition");

// Test 31: Target level outputs

check(volt_level == HIGH &&
pll_freq_sel == HIGH &&
target_level == HIGH,
"31: volt_level and pll_freq_sel show target");

voltage_done = 0;

// Test 32: Stale acknowledgements on downshift

reset_controller;

request_level(HIGH);

ack_voltage;
ack_pll;
tick;

voltage_done = 1;
pll_done = 1;

request_level(LOW);

repeat (2) tick;

check(pll_req &&
!voltage_req &&
current_level == HIGH &&
!transition_done,
"32: Stale acknowledgements ignored on downshift");

voltage_done = 0;
pll_done = 0;

// Test 33: PLL acknowledgement during the voltage step is ignored
// Only the acknowledgement that was asked for may move the FSM on

reset_controller;

request_level(HIGH);

tick;
pll_done = 1;
tick;
pll_done = 0;

check(voltage_req &&
!pll_req &&
!timeout_error &&
current_level == LOW,
"33: PLL acknowledgement ignored during voltage step");

// Test 34: The upshift still completes normally afterwards

ack_voltage;

check(pll_req &&
!voltage_req,
"34: Voltage acknowledgement moves on to the PLL step");

ack_pll;
tick;

check(current_level == HIGH &&
!fsm_busy,
"34: Upshift completes after the wrong acknowledgement");

// Test 35: Voltage acknowledgement during the PLL step of a downshift

request_level(LOW);

tick;
voltage_done = 1;
tick;
voltage_done = 0;

check(pll_req &&
!voltage_req &&
!timeout_error &&
current_level == HIGH,
"35: Voltage acknowledgement ignored during PLL step");

// Test 36: The downshift still completes normally afterwards

ack_pll;
ack_voltage;
tick;

check(current_level == LOW &&
!fsm_busy,
"36: Downshift completes after the wrong acknowledgement");

// Test 37: Request held high does not start a second transition
// The level is already LOW, so the same request is ignored

requested_level = LOW;
transition_approved = 1;

repeat (3) tick;

check(!fsm_busy &&
!voltage_req &&
!pll_req &&
current_level == LOW,
"37: Repeated request for the current level ignored");

transition_approved = 0;

// Final results

$display("--------------------------------");
$display("TOTAL PASSED = %0d", passed);
$display("TOTAL FAILED = %0d", failed);
$display("--------------------------------");

$finish;

end

endmodule