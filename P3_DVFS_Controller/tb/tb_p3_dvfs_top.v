
`timescale 1ns / 1ps

// Self-checking testbench for the final P3 top module.
//
// Part 1: 30 directed tests, from workload input to committed level.
// Part 2: energy-model checks (unit conversion, asymmetric costs).
// Part 3: randomized workloads with a fixed seed.
//
// A scoreboard runs all the time. It compares the approval decision with
// a simple reference model and checks the request / acknowledgement rules.
//
// The voltage regulator and PLL are small behavioural models in this file.
// All power and energy numbers are SYNTHETIC. Nothing here is measured
// hardware data.

module tb_p3_dvfs_top;

localparam LOW     = 2'b00;
localparam MEDIUM  = 2'b01;
localparam HIGH    = 2'b10;
localparam INVALID = 2'b11;

// Workload classes

localparam IDLE    = 2'b00;
localparam COMPUTE = 2'b01;
localparam MEMORY  = 2'b10;
localparam MIXED   = 2'b11;

// Cycles the FSM waits for an acknowledgement

localparam TIMEOUT = 12;

// Synthetic power in mW

localparam P_LOW    = 40;
localparam P_MEDIUM = 70;
localparam P_HIGH   = 100;

// Synthetic transition energy in nJ (different for every direction)

localparam C_LOW_MED  = 450;
localparam C_LOW_HIGH = 900;
localparam C_MED_LOW  = 300;
localparam C_MED_HIGH = 600;
localparam C_HIGH_LOW = 720;
localparam C_HIGH_MED = 360;

// Number of random epochs in part 3

localparam RANDOM_EPOCHS = 6000;

reg clk;
reg rst_n;

reg [1:0] workload_class;
reg class_valid;

reg [7:0] gpu_utilization;
reg utilization_valid;

reg epoch_done;

reg [15:0] predicted_duration;
reg performance_ok;
reg urgent_change;

reg voltage_done;
reg pll_done;

wire voltage_req;
wire [1:0] volt_level;
wire pll_req;
wire [1:0] pll_freq_sel;

wire [1:0] current_level;
wire fsm_busy;
wire transition_done;
wire timeout_error;

wire [1:0] candidate_state;
wire transition_approved;
wire transition_worthy;
wire frequent_switching;
wire residency_done;

integer passed;
integer failed;
integer test_num;

integer i;
integer seed;
integer r;

// Main DUT. 1 nJ = 1,000,000 fJ.

p3_dvfs_top #(

.PERSIST_THRESHOLD(3),
.TIMEOUT_CYCLES(TIMEOUT),

.POWER_LOW_MW(P_LOW),
.POWER_MEDIUM_MW(P_MEDIUM),
.POWER_HIGH_MW(P_HIGH),

.ENERGY_LOW_MED_FJ(C_LOW_MED * 1000000),
.ENERGY_LOW_HIGH_FJ(C_LOW_HIGH * 1000000),
.ENERGY_MED_LOW_FJ(C_MED_LOW * 1000000),
.ENERGY_MED_HIGH_FJ(C_MED_HIGH * 1000000),
.ENERGY_HIGH_LOW_FJ(C_HIGH_LOW * 1000000),
.ENERGY_HIGH_MED_FJ(C_HIGH_MED * 1000000)

) dut (

.clk(clk),
.rst_n(rst_n),

.workload_class(workload_class),
.class_valid(class_valid),

.gpu_utilization(gpu_utilization),
.utilization_valid(utilization_valid),

.epoch_done(epoch_done),

.predicted_duration(predicted_duration),
.performance_ok(performance_ok),
.urgent_change(urgent_change),

.voltage_done(voltage_done),
.pll_done(pll_done),

.voltage_req(voltage_req),
.volt_level(volt_level),
.pll_req(pll_req),
.pll_freq_sel(pll_freq_sel),

.current_level(current_level),
.fsm_busy(fsm_busy),
.transition_done(transition_done),
.timeout_error(timeout_error),

.candidate_state(candidate_state),
.transition_approved(transition_approved),
.transition_worthy(transition_worthy),
.frequent_switching(frequent_switching),
.residency_done(residency_done)

);

// Second DUT with different energy parameters.
// Used only in part 2 to check the unit conversion and what happens
// with an uncharacterized (zero) energy entry.
//   LOW  -> MED  : 450.999999 nJ (fraction is dropped -> 450)
//   LOW  -> HIGH : 0 = not characterized
//   MED  -> LOW  : 0.999999 nJ (less than 1 nJ -> 0, but still known)
//   HIGH -> LOW  : 2147 nJ
//   HIGH -> MED  : 360.5 nJ (-> 360)
// HIGH power is 71 mW so that HIGH to MEDIUM saves exactly 1 mW.

wire e_voltage_req;
wire e_pll_req;
wire [1:0] e_level;
wire e_approved;
wire e_worthy;

reg e_voltage_done;
reg e_pll_done;
reg e_voltage_req_d;
reg e_pll_req_d;

p3_dvfs_top #(

.PERSIST_THRESHOLD(3),
.TIMEOUT_CYCLES(TIMEOUT),

.POWER_LOW_MW(40),
.POWER_MEDIUM_MW(70),
.POWER_HIGH_MW(71),

.ENERGY_LOW_MED_FJ(450999999),
.ENERGY_LOW_HIGH_FJ(0),
.ENERGY_MED_LOW_FJ(999999),
.ENERGY_MED_HIGH_FJ(600000000),
.ENERGY_HIGH_LOW_FJ(2147000000),
.ENERGY_HIGH_MED_FJ(360500000)

) dut_e (

.clk(clk),
.rst_n(rst_n),

.workload_class(workload_class),
.class_valid(class_valid),

.gpu_utilization(gpu_utilization),
.utilization_valid(utilization_valid),

.epoch_done(epoch_done),

.predicted_duration(predicted_duration),
.performance_ok(performance_ok),
.urgent_change(urgent_change),

.voltage_done(e_voltage_done),
.pll_done(e_pll_done),

.voltage_req(e_voltage_req),
.volt_level(),
.pll_req(e_pll_req),
.pll_freq_sel(),

.current_level(e_level),
.fsm_busy(),
.transition_done(),
.timeout_error(),

.candidate_state(),
.transition_approved(e_approved),
.transition_worthy(e_worthy),
.frequent_switching(),
.residency_done()

);

// Acknowledgements for the second DUT.
// done is low in the first cycle of a request and high after that.

always @(posedge clk) begin
    e_voltage_req_d <= e_voltage_req;
    e_pll_req_d     <= e_pll_req;
    e_voltage_done  <= e_voltage_req && e_voltage_req_d;
    e_pll_done      <= e_pll_req && e_pll_req_d;
end

// Generate 10 ns clock period

initial clk = 0;

always #5 clk = ~clk;


// ------------------------------------------------------------
// Behavioural voltage regulator and PLL models for the main DUT
// ------------------------------------------------------------

// Settings for the models, changed by the tests

integer volt_delay;      // cycles before voltage_done goes high
integer pll_delay;       // cycles before pll_done goes high
reg volt_idle_high;      // voltage_done stays high between requests (stale)
reg pll_idle_high;       // pll_done stays high between requests (stale)
reg volt_no_ack;         // regulator never answers
reg pll_no_ack;          // PLL never answers
reg volt_stuck;          // voltage_done is stuck at 1

integer volt_wait;
integer pll_wait;
reg volt_started;
reg pll_started;

// Voltage regulator model.
// On a new request it first drives done low, waits volt_delay cycles
// and then raises done until the request goes away.
// A request therefore takes volt_delay + 3 clock cycles.

always @(posedge clk) begin

    if (volt_stuck) begin
        voltage_done <= 1'b1;
    end

    else if (!voltage_req) begin
        voltage_done <= volt_idle_high;
        volt_wait    <= 0;
        volt_started <= 1'b0;
    end

    else if (volt_no_ack) begin
        voltage_done <= 1'b0;
    end

    else if (!volt_started) begin
        voltage_done <= 1'b0;
        volt_started <= 1'b1;
    end

    else if (volt_wait >= volt_delay) begin
        voltage_done <= 1'b1;
    end

    else begin
        volt_wait <= volt_wait + 1;
    end

end

// PLL model, same behaviour as the voltage model

always @(posedge clk) begin

    if (!pll_req) begin
        pll_done    <= pll_idle_high;
        pll_wait    <= 0;
        pll_started <= 1'b0;
    end

    else if (pll_no_ack) begin
        pll_done <= 1'b0;
    end

    else if (!pll_started) begin
        pll_done    <= 1'b0;
        pll_started <= 1'b1;
    end

    else if (pll_wait >= pll_delay) begin
        pll_done <= 1'b1;
    end

    else begin
        pll_wait <= pll_wait + 1;
    end

end


// ------------------------------------------------------------
// Reference model of the approval decision
// ------------------------------------------------------------
// Written again in plain behavioural code from the P3 rules.
// It uses the DUT's current_level, fsm_busy and transition_done,
// which are checked separately by the protocol checks below.

// Reference persistence: same class seen 3 valid samples in a row

integer ref_count;
reg ref_have_last;
reg [1:0] ref_last_class;
reg [1:0] ref_stable_class;
reg ref_stable_valid;

// Reference residency and switching history

integer ref_epochs;       // epochs since the last commit, stops at 8
integer ref_base_limit;   // 0 after reset, 4 = NORMAL, 8 = LONG
integer epoch_idx;        // number of epochs so far
integer commit_e1;        // epoch of the latest commit
integer commit_e2;        // epoch of the commit before that
integer commit_n;         // commits since reset

// A commit now would be the third inside the switching window
// (the current epoch plus the 16 epochs before it)

wire ref_frequent;

assign ref_frequent =
    (commit_n >= 2) && ((epoch_idx - commit_e2) <= 16);

reg [1:0] ref_candidate;
reg ref_fresh;
reg ref_up;
reg ref_down;
reg ref_util_up;
reg ref_util_down;
reg ref_hyst;
reg ref_urgent;
integer ref_limit;
reg ref_res_ok;
integer ref_p_cur;
integer ref_p_cand;
integer ref_cost;
integer ref_saved;
reg ref_worthy;
reg ref_common;
reg ref_approve;

always @(posedge clk or negedge rst_n) begin

    if (!rst_n) begin

        ref_count        <= 0;
        ref_have_last    <= 1'b0;
        ref_last_class   <= 2'b00;
        ref_stable_class <= 2'b00;
        ref_stable_valid <= 1'b0;

        ref_epochs     <= 0;
        ref_base_limit <= 0;
        epoch_idx      <= 0;
        commit_e1      <= 0;
        commit_e2      <= 0;
        commit_n       <= 0;

    end

    else begin

        // Persistence

        if (class_valid) begin

            if (!ref_have_last || workload_class != ref_last_class) begin
                ref_last_class   <= workload_class;
                ref_have_last    <= 1'b1;
                ref_count        <= 1;
                ref_stable_valid <= 1'b0;
            end

            else if (ref_count < 3) begin
                ref_count <= ref_count + 1;

                if (ref_count == 2) begin
                    ref_stable_class <= workload_class;
                    ref_stable_valid <= 1'b1;
                end
            end

        end

        // Residency: restart at every commit, LONG if switching is frequent

        if (transition_done) begin

            ref_epochs <= 0;

            if (ref_frequent)
                ref_base_limit <= 8;
            else
                ref_base_limit <= 4;

            commit_e2 <= commit_e1;
            commit_e1 <= epoch_idx;
            commit_n  <= commit_n + 1;

        end

        else if (epoch_done && ref_epochs < 8) begin
            ref_epochs <= ref_epochs + 1;
        end

        if (epoch_done)
            epoch_idx <= epoch_idx + 1;

    end

end

always @(*) begin

    // Candidate level from the stable class

    case (ref_stable_class)
        IDLE:    ref_candidate = LOW;
        COMPUTE: ref_candidate = HIGH;
        MEMORY:  ref_candidate = MEDIUM;
        default: ref_candidate = MEDIUM;   // MIXED
    endcase

    // The stable class is stale if a different class is arriving now

    ref_fresh = ref_stable_valid &&
                !(class_valid && workload_class != ref_stable_class);

    ref_up   = (ref_candidate > current_level);
    ref_down = (ref_candidate < current_level);

    // Direction recommended by the utilization thresholds

    ref_util_up   = 0;
    ref_util_down = 0;

    if (utilization_valid) begin
        if (current_level == LOW    && gpu_utilization >= 40) ref_util_up   = 1;
        if (current_level == MEDIUM && gpu_utilization >= 75) ref_util_up   = 1;
        if (current_level == MEDIUM && gpu_utilization <= 25) ref_util_down = 1;
        if (current_level == HIGH   && gpu_utilization <= 55) ref_util_down = 1;
    end

    ref_hyst = (ref_up && ref_util_up) || (ref_down && ref_util_down);

    // Urgency only counts for a fresh, agreed upshift

    ref_urgent = urgent_change && ref_fresh && ref_up && ref_hyst;

    ref_limit = ref_base_limit;

    if (ref_urgent && ref_base_limit > 2)
        ref_limit = 2;

    ref_res_ok = (ref_epochs >= ref_limit) && !transition_done;

    // Energy saved (nJ) = power saved (mW) x duration (us)

    case (current_level)
        LOW:     ref_p_cur = P_LOW;
        MEDIUM:  ref_p_cur = P_MEDIUM;
        default: ref_p_cur = P_HIGH;
    endcase

    case (ref_candidate)
        LOW:     ref_p_cand = P_LOW;
        MEDIUM:  ref_p_cand = P_MEDIUM;
        default: ref_p_cand = P_HIGH;
    endcase

    case ({current_level, ref_candidate})
        {LOW, MEDIUM}:  ref_cost = C_LOW_MED;
        {LOW, HIGH}:    ref_cost = C_LOW_HIGH;
        {MEDIUM, LOW}:  ref_cost = C_MED_LOW;
        {MEDIUM, HIGH}: ref_cost = C_MED_HIGH;
        {HIGH, LOW}:    ref_cost = C_HIGH_LOW;
        {HIGH, MEDIUM}: ref_cost = C_HIGH_MED;
        default:        ref_cost = 0;
    endcase

    if (ref_p_cur > ref_p_cand)
        ref_saved = (ref_p_cur - ref_p_cand) * predicted_duration;
    else
        ref_saved = 0;

    ref_worthy = (ref_saved > ref_cost);

    // Final decision

    ref_common = ref_fresh && ref_hyst && ref_res_ok &&
                 !fsm_busy && (current_level != INVALID);

    ref_approve = 0;

    if (ref_common && ref_up)
        ref_approve = 1;

    if (ref_common && ref_down && ref_worthy && performance_ok)
        ref_approve = 1;

end


// ------------------------------------------------------------
// Scoreboard and metrics
// ------------------------------------------------------------

reg sb_enable;           // switched off only while a state is forced
integer sb_errors;
integer sb_checks;

reg approved_seen;       // sticky: an approval happened since it was cleared

// Information about the transition in progress

reg in_transition;
reg [1:0] tr_from;
reg [1:0] tr_target;
reg tr_up;
reg volt_phase_ok;       // voltage request ended with a fresh acknowledgement
reg pll_phase_ok;        // PLL request ended with a fresh acknowledgement
integer first_req;       // 1 = voltage was requested first, 2 = PLL first
integer lat_count;

// Values from the previous clock cycle

reg voltage_req_d;
reg pll_req_d;
reg voltage_done_d;
reg pll_done_d;
reg fsm_busy_d;
reg approved_d;
reg timeout_d;
reg [1:0] level_d;

// Per request: did done go low, and how long was the request

reg volt_low_seen;
reg pll_low_seen;
integer volt_cycles;
integer pll_cycles;

// Metrics

integer m_approved;
integer m_completed;
integer m_upshifts;
integer m_downshifts;
integer m_timeouts;
integer m_energy_only;   // epochs where only the energy check blocked a downshift
integer m_perf_only;     // epochs where only performance_ok blocked a downshift
integer m_energy_perf;   // epochs where both blocked it
integer m_lat_total;
integer m_lat_min;
integer m_lat_max;
integer last_latency;
integer epochs_since;    // epochs since the last commit (not limited)
integer m_res_count;
integer m_res_total;
integer m_res_min;
integer m_res_max;
integer last_residency;

task sb_error;
    input [8*48-1:0] message;
    begin
        sb_errors = sb_errors + 1;
        if (sb_errors <= 20)
            $display("FAIL: Scoreboard: %0s (time %0t)", message, $time);
    end
endtask

task clear_metrics;
    begin
        m_approved    = 0;
        m_completed   = 0;
        m_upshifts    = 0;
        m_downshifts  = 0;
        m_timeouts    = 0;
        m_energy_only = 0;
        m_perf_only   = 0;
        m_energy_perf = 0;
        m_lat_total   = 0;
        m_lat_min     = 1000000;
        m_lat_max     = 0;
        m_res_count   = 0;
        m_res_total   = 0;
        m_res_min     = 1000000;
        m_res_max     = 0;
    end
endtask

always @(posedge clk or negedge rst_n) begin

    if (!rst_n) begin

        in_transition  <= 1'b0;
        volt_phase_ok  <= 1'b0;
        pll_phase_ok   <= 1'b0;
        first_req      <= 0;
        lat_count      <= 0;

        voltage_req_d  <= 1'b0;
        pll_req_d      <= 1'b0;
        voltage_done_d <= 1'b0;
        pll_done_d     <= 1'b0;
        fsm_busy_d     <= 1'b0;
        approved_d     <= 1'b0;
        timeout_d      <= 1'b0;
        level_d        <= LOW;

        volt_low_seen  <= 1'b0;
        pll_low_seen   <= 1'b0;
        volt_cycles    <= 0;
        pll_cycles     <= 0;

        epochs_since   <= 0;

    end

    else if (sb_enable) begin

        sb_checks = sb_checks + 1;

        voltage_req_d  <= voltage_req;
        pll_req_d      <= pll_req;
        voltage_done_d <= voltage_done;
        pll_done_d     <= pll_done;
        fsm_busy_d     <= fsm_busy;
        approved_d     <= transition_approved;
        timeout_d      <= timeout_error;
        level_d        <= current_level;

        // 1. Approval must match the reference model

        if (transition_approved !== ref_approve)
            sb_error("approval differs from reference model");

        if (transition_approved && candidate_state !== ref_candidate)
            sb_error("candidate differs from reference model");

        // 2. Operating level must always be legal

        if (current_level === INVALID)
            sb_error("illegal operating level");

        // 3. Never request voltage and frequency together

        if (voltage_req && pll_req)
            sb_error("voltage and PLL requested together");

        // 4. Requests only while the FSM is busy

        if (!fsm_busy && (voltage_req || pll_req))
            sb_error("request while FSM is idle");

        // 5. The FSM may only start after an approval

        if (fsm_busy && !fsm_busy_d && !approved_d)
            sb_error("transition started without approval");

        // 6. The level may only change together with transition_done

        if (current_level !== level_d && !transition_done)
            sb_error("level changed without a commit");

        // A new transition was approved in this cycle

        if (transition_approved) begin

            approved_seen <= 1'b1;

            in_transition <= 1'b1;
            tr_from       <= current_level;
            tr_target     <= candidate_state;
            tr_up         <= (candidate_state > current_level);
            volt_phase_ok <= 1'b0;
            pll_phase_ok  <= 1'b0;
            first_req     <= 0;
            lat_count     <= 1;

            m_approved = m_approved + 1;

            // Residency actually waited before this transition

            if (commit_n > 0) begin
                last_residency = epochs_since;
                m_res_count = m_res_count + 1;
                m_res_total = m_res_total + epochs_since;
                if (epochs_since < m_res_min) m_res_min = epochs_since;
                if (epochs_since > m_res_max) m_res_max = epochs_since;
            end

        end

        else if (in_transition) begin
            lat_count <= lat_count + 1;
        end

        // 7. The target must not change while the FSM is busy

        if (fsm_busy && !timeout_error && in_transition) begin
            if (volt_level !== tr_target || pll_freq_sel !== tr_target)
                sb_error("target changed while busy");
        end

        // 8. Request order: voltage first going up, PLL first going down

        if (voltage_req && first_req == 0) begin
            first_req <= 1;
            if (!tr_up)
                sb_error("downshift: voltage requested before PLL");
        end

        if (pll_req && first_req == 0) begin
            first_req <= 2;
            if (tr_up)
                sb_error("upshift: PLL requested before voltage");
        end

        // Follow the voltage request

        if (voltage_req) begin
            volt_cycles <= volt_cycles + 1;
            if (!voltage_done)
                volt_low_seen <= 1'b1;
        end
        else begin
            volt_cycles   <= 0;
            volt_low_seen <= 1'b0;
        end

        // Follow the PLL request

        if (pll_req) begin
            pll_cycles <= pll_cycles + 1;
            if (!pll_done)
                pll_low_seen <= 1'b1;
        end
        else begin
            pll_cycles   <= 0;
            pll_low_seen <= 1'b0;
        end

        // 9. A voltage request has just ended

        if (voltage_req_d && !voltage_req) begin

            if (timeout_error) begin
                // Ended by timeout: must have waited exactly TIMEOUT cycles
                if (volt_cycles != TIMEOUT)
                    sb_error("voltage timeout after wrong time");
            end
            else begin
                // Ended normally: done must have been low and then high
                if (!volt_low_seen || !voltage_done_d)
                    sb_error("stale voltage acknowledgement accepted");
                volt_phase_ok <= 1'b1;
            end

        end

        // 10. A PLL request has just ended

        if (pll_req_d && !pll_req) begin

            if (timeout_error) begin
                if (pll_cycles != TIMEOUT)
                    sb_error("PLL timeout after wrong time");
            end
            else begin
                if (!pll_low_seen || !pll_done_d)
                    sb_error("stale PLL acknowledgement accepted");
                pll_phase_ok <= 1'b1;
            end

        end

        // 11. A timeout must not commit anything and must stop requests

        if (timeout_error && !timeout_d) begin
            m_timeouts = m_timeouts + 1;
            in_transition <= 1'b0;
            if (current_level !== tr_from)
                sb_error("level changed after timeout");
        end

        if (timeout_error && (voltage_req || pll_req))
            sb_error("request during timeout error");

        // 12. A transition has just been committed

        if (transition_done) begin

            in_transition <= 1'b0;

            if (!in_transition)
                sb_error("commit without a transition");

            if (current_level !== tr_target)
                sb_error("committed level is not the target");

            if (!volt_phase_ok || !pll_phase_ok)
                sb_error("commit before both acknowledgements");

            if (tr_up && !(current_level > tr_from))
                sb_error("upshift went the wrong way");

            if (!tr_up && !(current_level < tr_from))
                sb_error("downshift went the wrong way");

            if (frequent_switching !== ref_frequent)
                sb_error("frequent_switching differs from reference");

            m_completed = m_completed + 1;

            if (tr_up)
                m_upshifts = m_upshifts + 1;
            else
                m_downshifts = m_downshifts + 1;

            // Latency from approval to commit, in clock cycles

            last_latency = lat_count;
            m_lat_total = m_lat_total + lat_count;
            if (lat_count < m_lat_min) m_lat_min = lat_count;
            if (lat_count > m_lat_max) m_lat_max = lat_count;

            epochs_since <= 0;

        end

        else if (epoch_done) begin
            epochs_since <= epochs_since + 1;
        end

        // Rejected downshifts, counted once per epoch.
        // Only cases where every other condition was satisfied.

        if (epoch_done && ref_common && ref_down) begin

            if (!ref_worthy && performance_ok)
                m_energy_only = m_energy_only + 1;

            if (ref_worthy && !performance_ok)
                m_perf_only = m_perf_only + 1;

            if (!ref_worthy && !performance_ok)
                m_energy_perf = m_energy_perf + 1;

        end

    end

end


// ------------------------------------------------------------
// Tasks
// ------------------------------------------------------------

// Self-checking test task

task check;

input condition;
input [8*56-1:0] name;

begin

if (condition === 1'b1) begin

passed = passed + 1;

$display("PASS: Test %0d: %0s", test_num, name);

end

else begin

failed = failed + 1;

$display("FAIL: Test %0d: %0s (time %0t)", test_num, name, $time);

end

end

endtask

// Wait a number of clock cycles without any epoch

task wait_cycles;
    input integer n;
    begin
        repeat (n) @(negedge clk);
    end
endtask

// Long enough for any transition or timeout to finish

task settle;
    begin
        wait_cycles(40);
    end
endtask

// Reset the controller and put every input back to its default

task reset_dut;
begin

@(negedge clk);

rst_n = 0;

workload_class = IDLE;
class_valid = 0;

gpu_utilization = 8'd0;
utilization_valid = 1;

epoch_done = 0;

predicted_duration = 16'd200;
performance_ok = 1;
urgent_change = 0;

volt_delay = 1;
pll_delay = 1;
volt_idle_high = 0;
pll_idle_high = 0;
volt_no_ack = 0;
pll_no_ack = 0;
volt_stuck = 0;

wait_cycles(2);

rst_n = 1;
approved_seen = 0;

wait_cycles(1);

end
endtask

// One workload epoch with a valid class sample

task epoch;
begin
    @(negedge clk);
    class_valid = 1;
    epoch_done = 1;

    @(negedge clk);
    class_valid = 0;
    epoch_done = 0;

    wait_cycles(2);
end
endtask

// One workload epoch without a class sample (validity gap)

task epoch_no_class;
begin
    @(negedge clk);
    epoch_done = 1;

    @(negedge clk);
    epoch_done = 0;

    wait_cycles(2);
end
endtask

// One class sample that is not the end of an epoch

task class_sample;
begin
    @(negedge clk);
    class_valid = 1;

    @(negedge clk);
    class_valid = 0;
end
endtask

task epochs;
    input integer n;
    begin
        repeat (n) epoch;
    end
endtask

task epochs_no_class;
    input integer n;
    begin
        repeat (n) epoch_no_class;
    end
endtask

// Select a workload and a utilization

task set_workload;
    input [1:0] new_class;
    input [7:0] utilization;
    begin
        @(negedge clk);
        workload_class = new_class;
        gpu_utilization = utilization;
    end
endtask

// Reset, then bring the controller to HIGH with a compute workload

task go_high;
begin
    reset_dut;
    set_workload(COMPUTE, 8'd90);
    epochs(3);
    settle;

    if (current_level !== HIGH)
        $display("FAIL: Test %0d: setup could not reach HIGH", test_num);

    approved_seen = 0;
end
endtask

// Reset, then bring the controller to MEDIUM with a memory workload

task go_medium;
begin
    reset_dut;
    set_workload(MEMORY, 8'd50);
    epochs(3);
    settle;

    if (current_level !== MEDIUM)
        $display("FAIL: Test %0d: setup could not reach MEDIUM", test_num);

    approved_seen = 0;
end
endtask

// Wait until a signal is seen, but not forever

task wait_voltage_req;
    integer n;
    begin
        n = 0;
        while (!voltage_req && n < 60) begin
            @(negedge clk);
            n = n + 1;
        end
    end
endtask

task wait_pll_req;
    integer n;
    begin
        n = 0;
        while (!pll_req && n < 60) begin
            @(negedge clk);
            n = n + 1;
        end
    end
endtask

task wait_transition_done;
    integer n;
    begin
        n = 0;
        while (!transition_done && n < 80) begin
            @(negedge clk);
            n = n + 1;
        end
    end
endtask

task start_test;
    input integer number;
    begin
        test_num = number;
        $display("--- TEST %0d ---", number);
    end
endtask

task print_metrics;
begin
    $display("  Approved transitions          : %0d", m_approved);
    $display("  Completed transitions         : %0d", m_completed);
    $display("  Upshifts                      : %0d", m_upshifts);
    $display("  Downshifts                    : %0d", m_downshifts);
    $display("  Timeout events                : %0d", m_timeouts);
    $display("  Downshift blocked, energy only      : %0d epochs", m_energy_only);
    $display("  Downshift blocked, performance only : %0d epochs", m_perf_only);
    $display("  Downshift blocked, energy and perf  : %0d epochs", m_energy_perf);

    if (m_completed > 0)
        $display("  Latency in clock cycles  min/avg/max : %0d / %0d / %0d",
                 m_lat_min, m_lat_total / m_completed, m_lat_max);

    if (m_res_count > 0)
        $display("  Residency in epochs      min/avg/max : %0d / %0d / %0d",
                 m_res_min, m_res_total / m_res_count, m_res_max);

    $display("  (synthetic power, energy and acknowledgement delays, not hardware measurements)");
end
endtask

// One random epoch for part 3

task random_epoch;
begin

    @(negedge clk);

    // Keep the same class most of the time so it can persist

    if (({$random(seed)} % 5) == 0)
        workload_class = {$random(seed)} % 4;

    // Utilization usually fits the class, sometimes it is random

    if (({$random(seed)} % 4) != 0) begin
        case (workload_class)
            IDLE:    gpu_utilization = 8'd5;
            COMPUTE: gpu_utilization = 8'd90;
            default: gpu_utilization = 8'd50;
        endcase
    end
    else begin
        gpu_utilization = {$random(seed)} % 101;
    end

    utilization_valid = (({$random(seed)} % 10) != 0);

    // Durations around the break-even points and far away from them

    case ({$random(seed)} % 10)
        0:       predicted_duration = 16'd0;
        1:       predicted_duration = 16'd5;
        2:       predicted_duration = 16'd10;
        3:       predicted_duration = 16'd11;
        4:       predicted_duration = 16'd12;
        5:       predicted_duration = 16'd13;
        6:       predicted_duration = 16'd25;
        7:       predicted_duration = 16'd200;
        8:       predicted_duration = 16'd1000;
        default: predicted_duration = 16'd65535;
    endcase

    performance_ok = (({$random(seed)} % 5) != 0);
    urgent_change  = (({$random(seed)} % 4) == 0);

    // Acknowledgement behaviour for the next request

    volt_delay     = {$random(seed)} % 7;
    pll_delay      = {$random(seed)} % 7;
    volt_idle_high = {$random(seed)} % 2;
    pll_idle_high  = {$random(seed)} % 2;

    // Rare faults: missing or stuck acknowledgement

    r = {$random(seed)} % 300;

    if (r == 0) volt_no_ack = 1;
    if (r == 1) pll_no_ack  = 1;
    if (r == 2) volt_stuck  = 1;

    // The epoch pulse. The class sample is missing now and then.

    epoch_done  = 1;
    class_valid = (({$random(seed)} % 8) != 0);

    @(negedge clk);
    epoch_done  = 0;
    class_valid = 0;

    // Random gap, sometimes with an extra class sample in between

    wait_cycles({$random(seed)} % 10);

    if (({$random(seed)} % 6) == 0) begin
        class_valid = 1;
        @(negedge clk);
        class_valid = 0;
    end

end
endtask


// ------------------------------------------------------------
// Test sequence
// ------------------------------------------------------------

integer before;
integer random_timeouts;
integer random_resets;

initial begin

passed = 0;
failed = 0;
test_num = 0;

sb_enable = 1;
sb_errors = 0;
sb_checks = 0;
approved_seen = 0;
last_latency = 0;
last_residency = 0;

clear_metrics;

rst_n = 0;

volt_delay = 1;
pll_delay = 1;
volt_idle_high = 0;
pll_idle_high = 0;
volt_no_ack = 0;
pll_no_ack = 0;
volt_stuck = 0;

$display("=== PART 1: DIRECTED TESTS ===");

// Test 1: Reset and initial LOW state

start_test(1);
reset_dut;

check(current_level === LOW, "level is LOW after reset");
check(!fsm_busy && !timeout_error, "FSM idle, no error");
check(!voltage_req && !pll_req, "no requests after reset");
check(!transition_approved, "nothing approved after reset");

// Test 2: Sustained compute-bound workload
// COMPUTE wants HIGH and 90% utilization agrees

start_test(2);
reset_dut;
set_workload(COMPUTE, 8'd90);

epochs(2);
wait_cycles(5);
check(current_level === LOW && !approved_seen, "2 epochs are not enough");

epochs(1);
settle;
check(current_level === HIGH, "COMPUTE moves LOW to HIGH");
check(m_completed == 1, "one transition completed");

// Test 3: Sustained memory-bound workload
// MEMORY wants MEDIUM

start_test(3);
reset_dut;
set_workload(MEMORY, 8'd50);

epochs(3);
settle;
check(current_level === MEDIUM, "MEMORY moves LOW to MEDIUM");

// Test 4: Mixed workload
// MIXED (class 11) is a valid class and also wants MEDIUM

start_test(4);
reset_dut;
set_workload(MIXED, 8'd50);

epochs(3);
settle;
check(candidate_state === MEDIUM, "MIXED selects MEDIUM");
check(current_level === MEDIUM, "MIXED moves LOW to MEDIUM");

// Test 5: Idle workload
// At LOW nothing happens. At HIGH it causes a downshift to LOW.

start_test(5);
reset_dut;
set_workload(IDLE, 8'd5);

epochs(5);
settle;
check(current_level === LOW && !approved_seen, "IDLE at LOW: no transition");

go_high;
set_workload(IDLE, 8'd5);

epochs(4);
settle;
check(current_level === LOW, "IDLE moves HIGH to LOW");

// Test 6: Transient workload rejected by persistence
// No class ever appears three times in a row

start_test(6);
reset_dut;

set_workload(COMPUTE, 8'd90);
epochs(2);

set_workload(IDLE, 8'd90);
epochs(1);

set_workload(COMPUTE, 8'd90);
epochs(2);

set_workload(MEMORY, 8'd90);
epochs(1);

settle;
check(!approved_seen, "transient workload never approved");
check(current_level === LOW, "level stays LOW");

// Test 7: Stale workload invalidation
// IDLE is stable at HIGH and only the utilization is holding it back.
// In the same cycle that the utilization becomes valid, a COMPUTE
// sample arrives. The old IDLE result must not start a downshift.

start_test(7);
go_high;

set_workload(IDLE, 8'd5);
utilization_valid = 0;
epochs(5);

check(candidate_state === LOW && residency_done, "IDLE stable, residency done");
check(!approved_seen, "blocked while utilization is invalid");

@(negedge clk);
workload_class = COMPUTE;
class_valid = 1;
epoch_done = 1;
utilization_valid = 1;

#1;
check(!transition_approved, "no approval in the cycle the class changes");

@(negedge clk);
class_valid = 0;
epoch_done = 0;

settle;
check(!approved_seen, "stale IDLE never approved");
check(current_level === HIGH, "level stays HIGH");

// Test 8: Same-direction hysteresis approval
// Workload wants HIGH, 50% utilization only recommends MEDIUM.
// Both point upwards, so the upshift to HIGH is allowed.

start_test(8);
reset_dut;
set_workload(COMPUTE, 8'd50);

epochs(3);
settle;
check(current_level === HIGH, "upshift to HIGH with MEDIUM recommendation");

// Test 9: Opposite-direction hysteresis rejection

start_test(9);
go_medium;

// Workload wants HIGH but utilization recommends LOW
set_workload(COMPUTE, 8'd10);
epochs(6);
settle;
check(!approved_seen, "opposite direction rejected");

// Utilization recommends staying at MEDIUM
set_workload(COMPUTE, 8'd50);
epochs(2);
settle;
check(!approved_seen && current_level === MEDIUM, "stay recommendation rejected");

// Utilization now agrees
set_workload(COMPUTE, 8'd80);
settle;
check(current_level === HIGH, "upshift once utilization agrees");

// Test 10: Downshift blocked by insufficient energy savings
// HIGH to MEDIUM saves 30 mW. 30 mW x 5 us = 150 nJ < 360 nJ cost.

start_test(10);
go_high;

predicted_duration = 16'd5;
set_workload(MEMORY, 8'd50);
epochs(6);
settle;

check(!transition_worthy, "150 nJ saved is not worth 360 nJ");
check(!approved_seen && current_level === HIGH, "downshift blocked by energy");
check(m_energy_only > 0, "counted as energy-rejected");

// Test 11: Downshift approved by sufficient energy savings
// Continues from test 10. 30 mW x 13 us = 390 nJ > 360 nJ.

start_test(11);

@(negedge clk);
predicted_duration = 16'd13;

#1;
check(transition_worthy, "390 nJ saved is worth 360 nJ");

settle;
check(current_level === MEDIUM, "downshift HIGH to MEDIUM approved");

// Test 12: Exact break-even equality rejected
// 30 mW x 12 us = 360 nJ, exactly the cost. Must be strictly greater.

start_test(12);
go_high;

predicted_duration = 16'd12;
set_workload(MEMORY, 8'd50);
epochs(6);
settle;

check(dut.energy_saved === 32'd360 && dut.transition_cost === 32'd360,
      "saved = cost = 360 nJ");
check(!transition_worthy, "equality is not worthy");
check(!approved_seen && current_level === HIGH, "downshift rejected at equality");

// Test 13: Downshift blocked by performance requirement

start_test(13);
go_high;

performance_ok = 0;
set_workload(IDLE, 8'd5);
epochs(6);
settle;

check(transition_worthy, "energy saving is large enough");
check(!approved_seen && current_level === HIGH, "downshift blocked by performance");
check(m_perf_only > 0, "counted as performance-rejected");

@(negedge clk);
performance_ok = 1;
settle;
check(current_level === LOW, "downshift once performance is ok");

// Test 14: Upshift allowed despite performance_ok being 0
// Also has no energy saving (duration 0)

start_test(14);
reset_dut;

performance_ok = 0;
predicted_duration = 16'd0;
set_workload(COMPUTE, 8'd90);

epochs(2);
class_sample;
#1;
check(!transition_worthy, "an upshift saves no energy");

settle;
check(current_level === HIGH, "upshift with performance_ok = 0");

// Test 15: Normal residency
// After a commit the controller stays for 4 epochs

start_test(15);
go_high;

set_workload(IDLE, 8'd5);
epochs(3);
wait_cycles(5);

check(candidate_state === LOW && !residency_done, "IDLE stable, residency not done");
check(!approved_seen && current_level === HIGH, "blocked after 3 epochs");

epochs(1);
settle;
check(current_level === LOW, "downshift after 4 epochs");
check(last_residency == 4, "residency was 4 epochs");

// Test 16: Frequent switching and LONG residency
// The third transition inside the window selects 8 epochs

start_test(16);
go_high;                        // transition 1

set_workload(IDLE, 8'd5);
epochs(4);
settle;                         // transition 2
check(current_level === LOW && !frequent_switching, "2 transitions: not frequent");

set_workload(COMPUTE, 8'd90);
epochs(4);
settle;                         // transition 3
check(current_level === HIGH && frequent_switching, "3 transitions: frequent");

approved_seen = 0;
set_workload(IDLE, 8'd5);
epochs(7);
wait_cycles(5);
check(!approved_seen && current_level === HIGH, "blocked after 7 epochs");

epochs(1);
settle;
check(current_level === LOW, "downshift after 8 epochs");
check(last_residency == 8, "residency was 8 epochs");

// Test 17: Qualified urgent upshift and SHORT residency
// The class is sampled three times inside one epoch, so only the
// residency is left to wait for. Urgent needs 2 epochs instead of 4.

start_test(17);
go_medium;

urgent_change = 1;
set_workload(COMPUTE, 8'd90);
repeat (3) class_sample;
wait_cycles(3);

check(candidate_state === HIGH && dut.urgent_upshift, "urgent upshift qualified");
check(!approved_seen, "urgent does not skip residency");

epoch_no_class;
check(!approved_seen && current_level === MEDIUM, "blocked after 1 epoch");

epoch_no_class;
settle;
check(current_level === HIGH, "urgent upshift after 2 epochs");
check(last_residency == 2, "residency was 2 epochs");

// Test 18: Urgency not incorrectly applied to downshifts

start_test(18);
go_high;

urgent_change = 1;
set_workload(IDLE, 8'd5);
repeat (3) class_sample;
wait_cycles(3);

check(candidate_state === LOW && !dut.urgent_upshift, "urgent ignored for downshift");

epochs_no_class(3);
wait_cycles(5);
check(!approved_seen && current_level === HIGH, "downshift still waits 4 epochs");

epoch_no_class;
settle;
check(current_level === LOW && last_residency == 4, "downshift after 4 epochs");

// Test 19: Voltage-first upshift

start_test(19);
reset_dut;
volt_delay = 3;
pll_delay = 3;
set_workload(COMPUTE, 8'd90);
epochs(3);

wait_voltage_req;
check(voltage_req && !pll_req, "voltage requested first");
check(volt_level === HIGH, "voltage target is HIGH");

wait_pll_req;
check(pll_req && !voltage_req, "PLL requested second");
check(pll_freq_sel === HIGH, "PLL target is HIGH");

settle;
check(first_req == 1 && current_level === HIGH, "upshift order voltage then PLL");

// Test 20: Frequency-first downshift

start_test(20);
go_high;
volt_delay = 3;
pll_delay = 3;
set_workload(IDLE, 8'd5);
epochs(4);

wait_pll_req;
check(pll_req && !voltage_req, "PLL requested first");
check(pll_freq_sel === LOW, "PLL target is LOW");

wait_voltage_req;
check(voltage_req && !pll_req, "voltage requested second");

settle;
check(first_req == 2 && current_level === LOW, "downshift order PLL then voltage");

// Test 21: Delayed acknowledgements
// Each request takes delay + 3 cycles, plus 2 cycles for the commit

start_test(21);
reset_dut;
volt_delay = 6;
pll_delay = 8;
set_workload(COMPUTE, 8'd90);
epochs(3);
settle;

check(current_level === HIGH, "transition completes with slow acks");
check(last_latency == 6 + 8 + 8, "latency is 22 clock cycles");

// Test 22: Stale acknowledgements

start_test(22);
reset_dut;

// done is already high before the request. It only counts after it
// has gone low and high again.
volt_idle_high = 1;
pll_idle_high = 1;
wait_cycles(3);
before = sb_errors;

set_workload(COMPUTE, 8'd90);
epochs(3);
settle;

check(current_level === HIGH, "completes after fresh acknowledgements");
check(sb_errors == before, "no stale acknowledgement accepted");
check(last_latency == 1 + 1 + 8, "stale high level did not shorten the wait");

// done is stuck high and never goes low: must end in a timeout
reset_dut;
volt_stuck = 1;
wait_cycles(3);

set_workload(COMPUTE, 8'd90);
epochs(3);
settle;

check(timeout_error, "stuck acknowledgement gives a timeout");
check(current_level === LOW, "level not changed by a stuck acknowledgement");

// Test 23: Missing acknowledgement and timeout

start_test(23);
reset_dut;
pll_no_ack = 1;
before = m_timeouts;

set_workload(COMPUTE, 8'd90);
epochs(3);
settle;

check(timeout_error, "missing PLL acknowledgement gives a timeout");
check(m_timeouts == before + 1, "one timeout event");
check(current_level === LOW, "target was not committed");
check(fsm_busy && !voltage_req && !pll_req, "FSM blocked, requests removed");

// Nothing else is accepted until reset
approved_seen = 0;
set_workload(MEMORY, 8'd50);
epochs(5);
settle;
check(!approved_seen && timeout_error, "no new transition during the error");

reset_dut;
check(!timeout_error && !fsm_busy, "reset clears the error");

// Test 24: Target capture while busy
// The workload changes to MEMORY during the upshift to HIGH

start_test(24);
reset_dut;
volt_delay = 8;
pll_delay = 8;
set_workload(COMPUTE, 8'd90);
epochs(3);

wait_voltage_req;
set_workload(MEMORY, 8'd90);
repeat (3) class_sample;
wait_cycles(1);

check(fsm_busy && candidate_state === MEDIUM, "candidate changed while busy");
check(volt_level === HIGH && pll_freq_sel === HIGH, "captured target is still HIGH");

settle;
check(current_level === HIGH, "original target committed");

// Test 25: No premature current_level update

start_test(25);
reset_dut;
volt_delay = 5;
pll_delay = 5;
set_workload(COMPUTE, 8'd90);
epochs(3);

wait_voltage_req;
check(current_level === LOW, "still LOW during the voltage step");

wait_pll_req;
wait_cycles(4);
check(pll_req && current_level === LOW, "still LOW during the PLL step");

wait_transition_done;
check(transition_done && current_level === HIGH, "HIGH together with transition_done");

// Test 26: No immediate transition after commit before residency
// IDLE becomes stable while the upshift is still running, so a
// downshift is wanted the moment the upshift commits.

start_test(26);
reset_dut;
volt_delay = 8;
pll_delay = 8;
set_workload(COMPUTE, 8'd90);
epochs(3);

wait_voltage_req;
set_workload(IDLE, 8'd5);
repeat (3) class_sample;

wait_transition_done;
check(transition_done && !transition_approved, "no approval in the commit cycle");

approved_seen = 0;
wait_cycles(6);
check(!approved_seen && current_level === HIGH, "no approval right after commit");

epochs_no_class(3);
wait_cycles(5);
check(!approved_seen && current_level === HIGH, "still waiting after 3 epochs");

epoch_no_class;
settle;
check(current_level === LOW, "downshift after the residency");

// Test 27: Back-to-back eligible transitions
// Each one starts as soon as residency allows it.
// The switching becomes frequent, so the later waits are 8 epochs.

start_test(27);
go_high;
before = m_completed;

set_workload(MEMORY, 8'd50);
epochs(4);
settle;
check(current_level === MEDIUM, "HIGH to MEDIUM");

set_workload(IDLE, 8'd5);
epochs(4);
settle;
check(current_level === LOW, "MEDIUM to LOW");

set_workload(MEMORY, 8'd50);
epochs(7);
wait_cycles(5);
check(current_level === LOW, "LONG residency holds LOW for 7 epochs");

epochs(1);
settle;
check(current_level === MEDIUM, "LOW to MEDIUM");

set_workload(COMPUTE, 8'd90);
epochs(8);
settle;
check(current_level === HIGH, "MEDIUM to HIGH");
check(m_completed == before + 4, "four more transitions completed");

// Test 28: Reset during a transition

start_test(28);
reset_dut;
volt_delay = 8;
pll_delay = 8;
set_workload(COMPUTE, 8'd90);
epochs(3);

wait_voltage_req;
wait_cycles(3);
check(fsm_busy && voltage_req, "transition in progress");

@(negedge clk);
rst_n = 0;
#1;
check(current_level === LOW && !fsm_busy, "reset returns to LOW and idle");
check(!voltage_req && !pll_req, "reset removes the requests");

wait_cycles(2);
rst_n = 1;

// The controller must work normally again
volt_delay = 1;
pll_delay = 1;
epochs(3);
settle;
check(current_level === HIGH, "normal transition after the reset");

// Test 29: Invalid operating state
// current_level cannot become 11 by itself, so it is forced here.
// The policy must not approve anything from an invalid level.
// (The policy and FSM unit tests cover the other invalid encodings.)

start_test(29);
reset_dut;
set_workload(COMPUTE, 8'd90);
epochs(2);

@(negedge clk);
sb_enable = 0;
force dut.u_fsm.current_level = INVALID;

epochs(3);
settle;
check(!transition_approved && !fsm_busy, "no approval from an invalid level");
check(!voltage_req && !pll_req, "no requests from an invalid level");
check(!dut.cost_valid, "no valid cost for an invalid level");

release dut.u_fsm.current_level;
reset_dut;
sb_enable = 1;

// Test 30: Workload validity gaps
// Epochs without a class sample do not count and do not break the streak

start_test(30);
reset_dut;
set_workload(COMPUTE, 8'd90);

epoch;
epochs_no_class(2);
epoch;
epochs_no_class(3);
wait_cycles(5);
check(!approved_seen && current_level === LOW, "2 valid samples with gaps: no transition");

epoch;
settle;
check(current_level === HIGH, "third valid sample starts the upshift");

// A gap in the utilization also blocks the decision
go_high;
utilization_valid = 0;
set_workload(IDLE, 8'd5);
epochs(6);
settle;
check(!approved_seen && current_level === HIGH, "no decision without valid utilization");

@(negedge clk);
utilization_valid = 1;
settle;
check(current_level === LOW, "decision once utilization is valid");

$display("Directed test metrics:");
print_metrics;


$display("=== PART 2: ENERGY MODEL ===");

// Test 31: Uncharacterized energy is not a free transition
// The second DUT has no LOW to HIGH energy (0 fJ).

start_test(31);
reset_dut;
utilization_valid = 0;
set_workload(COMPUTE, 8'd90);
epochs(3);
wait_cycles(3);

check(dut.transition_cost === 32'd900 && dut.cost_valid, "LOW to HIGH costs 900 nJ");
check(dut_e.table_valid && dut_e.energy_fj === 32'd0, "second DUT: energy entry is 0");
check(!dut_e.cost_valid, "second DUT: cost marked as unknown");

@(negedge clk);
utilization_valid = 1;
settle;

check(current_level === HIGH, "known cost: upshift happens");
check(e_level === LOW && !e_approved, "unknown cost: upshift blocked");

// Test 32: Unit conversion, LOW to MEDIUM
// 450,999,999 fJ becomes 450 nJ. Cost differs from LOW to HIGH.

start_test(32);
reset_dut;
utilization_valid = 0;
set_workload(MEMORY, 8'd50);
epochs(3);
wait_cycles(3);

check(dut.transition_cost === 32'd450, "LOW to MEDIUM costs 450 nJ");
check(dut_e.transition_cost === 32'd450, "450.999999 nJ is used as 450 nJ");

@(negedge clk);
utilization_valid = 1;
settle;
check(current_level === MEDIUM && e_level === MEDIUM, "both DUTs at MEDIUM");

// Test 33: MEDIUM to LOW, short and long durations
// Saves 30 mW. Cost 300 nJ (main) and 0.999999 nJ (second DUT).

start_test(33);
utilization_valid = 0;
set_workload(IDLE, 8'd5);
epochs(4);

check(dut.transition_cost === 32'd300, "MEDIUM to LOW costs 300 nJ");
check(dut_e.transition_cost === 32'd0 && dut_e.cost_valid, "under 1 nJ: cost 0 but known");

predicted_duration = 16'd0;
#1;
check(!transition_worthy && !e_worthy, "zero duration is never worthy");

predicted_duration = 16'd1;
#1;
check(!transition_worthy && e_worthy, "30 nJ beats 0.99 nJ but not 300 nJ");

predicted_duration = 16'd10;
#1;
check(!transition_worthy, "300 nJ saved = 300 nJ cost: not worthy");

predicted_duration = 16'd11;
#1;
check(transition_worthy, "330 nJ saved > 300 nJ cost: worthy");

// Test 34: MEDIUM to HIGH, upshift with no energy saving

start_test(34);
set_workload(COMPUTE, 8'd90);
epochs(3);

predicted_duration = 16'd65535;
#1;
check(dut.transition_cost === 32'd600, "MEDIUM to HIGH costs 600 nJ");
check(dut.energy_saved === 32'd0 && !transition_worthy, "upshift saves 0 nJ, no underflow");

@(negedge clk);
utilization_valid = 1;
settle;
check(current_level === HIGH && e_level === HIGH, "upshift happens although not worthy");

// Test 35: HIGH to MEDIUM
// Main DUT: 30 mW saved, cost 360 nJ.
// Second DUT: 1 mW saved, cost 360.5 nJ.

start_test(35);
utilization_valid = 0;
set_workload(MEMORY, 8'd50);
epochs(4);

check(dut.transition_cost === 32'd360 && dut_e.transition_cost === 32'd360,
      "HIGH to MEDIUM costs 360 nJ");

predicted_duration = 16'd360;
#1;
check(dut_e.energy_saved === 32'd360 && !e_worthy, "360 nJ does not beat 360.5 nJ");

predicted_duration = 16'd361;
#1;
check(e_worthy, "361 nJ beats 360.5 nJ");

predicted_duration = 16'd65535;
#1;
check(dut.energy_saved === 32'd1966050 && transition_worthy,
      "longest duration: 30 x 65535 = 1966050 nJ");

// Test 36: HIGH to LOW, different cost from LOW to HIGH

start_test(36);
set_workload(IDLE, 8'd5);
epochs(3);

check(dut.transition_cost === 32'd720, "HIGH to LOW costs 720 nJ (LOW to HIGH was 900)");
check(dut_e.transition_cost === 32'd2147, "second DUT: 2147 nJ");

predicted_duration = 16'd12;
#1;
check(dut.energy_saved === 32'd720 && !transition_worthy, "60 x 12 = 720 nJ: equal, not worthy");

predicted_duration = 16'd13;
#1;
check(transition_worthy, "60 x 13 = 780 nJ: worthy");

predicted_duration = 16'd69;
#1;
check(!e_worthy, "31 x 69 = 2139 nJ < 2147 nJ");

predicted_duration = 16'd70;
#1;
check(e_worthy, "31 x 70 = 2170 nJ > 2147 nJ");


$display("=== PART 3: RANDOMIZED TEST ===");

start_test(37);
reset_dut;
clear_metrics;

seed = 20261212;
before = sb_checks;
random_timeouts = 0;
random_resets = 0;

$display("Random seed = %0d", seed);

for (i = 0; i < RANDOM_EPOCHS; i = i + 1) begin

    random_epoch;

    // A timeout needs a reset before the controller can continue

    if (timeout_error) begin

        random_timeouts = random_timeouts + 1;

        repeat (3) random_epoch;

        if (!timeout_error)
            sb_error("timeout error cleared without reset");

        reset_dut;
        random_resets = random_resets + 1;

    end

    // An extra reset now and then, also in the middle of transitions

    else if (({$random(seed)} % 500) == 0) begin
        reset_dut;
        random_resets = random_resets + 1;
    end

end

settle;

if (timeout_error)
    random_timeouts = random_timeouts + 1;

$display("Random epochs run            : %0d", RANDOM_EPOCHS);
$display("Clock cycles checked         : %0d", sb_checks - before);
$display("Resets during the random run : %0d", random_resets);
$display("Random test metrics:");
print_metrics;

check(m_completed > 100, "random run completed many transitions");
check(m_upshifts > 0 && m_downshifts > 0, "random run had upshifts and downshifts");
check(m_timeouts > 0 && m_timeouts == random_timeouts, "random run had timeouts, all detected");
check(sb_errors == 0, "scoreboard found no errors");

$display("--------------------------------");
$display("TOTAL PASSED = %0d", passed);
$display("TOTAL FAILED = %0d", failed);
$display("SCOREBOARD ERRORS = %0d", sb_errors);
$display("SCOREBOARD CYCLES CHECKED = %0d", sb_checks);
$display("--------------------------------");

$finish;

end

endmodule
