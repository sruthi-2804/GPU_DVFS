
`timescale 1ns / 1ps

// Final standalone top module of the P3 DVFS controller.
//
// Data flow:
//   workload class -> persistence counter -> candidate selector
//   GPU utilization -> hysteresis controller
//   candidate -> transition-cost lookup -> break-even comparator
//   all of the above -> transition-aware policy -> transition FSM
//
// The FSM is the only owner of current_level.
// The policy is the only module that approves a transition.
// Every module is instantiated exactly once.
//
// Workload class encoding : 00 IDLE, 01 COMPUTE, 10 MEMORY, 11 MIXED
// Operating level encoding: 00 LOW,  01 MEDIUM,  10 HIGH,   11 invalid

module p3_dvfs_top #(

    // Valid samples of the same class needed before it is trusted
    parameter PERSIST_THRESHOLD = 3,

    // Clock cycles the FSM waits for each acknowledgement.
    // Must be at least 2, because the FSM first has to see the done signal
    // low and then high. Set it longer than the slowest voltage or PLL
    // settling time.
    parameter TIMEOUT_CYCLES = 16,

    // SYNTHETIC power of each operating level in mW.
    // These are example numbers for standalone testing.
    // They are not measured GPU power.
    parameter POWER_LOW_MW    = 40,
    parameter POWER_MEDIUM_MW = 70,
    parameter POWER_HIGH_MW   = 100,

    // SYNTHETIC transition energy in femtojoules.
    // 1 nJ = 1,000,000 fJ, so 360000000 fJ = 360 nJ.
    // These are example numbers for standalone testing.
    // They will be replaced by the real P1 transition costs when the
    // whole system is integrated.
    // A value of 0 means "not characterized" and blocks that transition.
    parameter ENERGY_LOW_MED_FJ  = 450000000,   // 450 nJ
    parameter ENERGY_LOW_HIGH_FJ = 900000000,   // 900 nJ
    parameter ENERGY_MED_LOW_FJ  = 300000000,   // 300 nJ
    parameter ENERGY_MED_HIGH_FJ = 600000000,   // 600 nJ
    parameter ENERGY_HIGH_LOW_FJ = 720000000,   // 720 nJ
    parameter ENERGY_HIGH_MED_FJ = 360000000    // 360 nJ

)(

    input wire clk,
    input wire rst_n,

    // Workload classification (from P2 later, from the testbench for now)
    input wire [1:0] workload_class,
    input wire class_valid,          // workload_class is a new valid sample

    // GPU utilization in percent, 0 to 100
    input wire [7:0] gpu_utilization,
    input wire utilization_valid,

    // One pulse at the end of every workload epoch.
    // Residency and switching detection both count this pulse.
    // It does not have to be the same as class_valid.
    input wire epoch_done,

    // Standalone inputs, supplied by the testbench for now
    input wire [15:0] predicted_duration, // expected time at the new level, in microseconds
    input wire performance_ok,            // candidate meets the minimum performance (used for downshifts)
    input wire urgent_change,             // workload urgently needs more performance

    // Acknowledgements from the voltage regulator and the PLL
    input wire voltage_done,
    input wire pll_done,

    // Requests to the voltage regulator and the PLL
    output wire voltage_req,
    output wire [1:0] volt_level,
    output wire pll_req,
    output wire [1:0] pll_freq_sel,

    // Controller status
    output wire [1:0] current_level,
    output wire fsm_busy,
    output wire transition_done,     // one pulse when a new level is committed
    output wire timeout_error,       // an acknowledgement never arrived

    // Signals for verification
    output wire [1:0] candidate_state,
    output wire transition_approved,
    output wire transition_worthy,
    output wire frequent_switching,
    output wire residency_done

);

    // Operating levels

    localparam LOW    = 2'b00;
    localparam MEDIUM = 2'b01;
    localparam HIGH   = 2'b10;

    // Transition energy converted from femtojoules to nanojoules.
    // 1 nJ = 1,000,000 fJ.
    // These divisions are done once when the design is built, so no
    // divider circuit is needed. The fraction is dropped.

    localparam COST_LOW_MED_NJ  = ENERGY_LOW_MED_FJ  / 1000000;
    localparam COST_LOW_HIGH_NJ = ENERGY_LOW_HIGH_FJ / 1000000;
    localparam COST_MED_LOW_NJ  = ENERGY_MED_LOW_FJ  / 1000000;
    localparam COST_MED_HIGH_NJ = ENERGY_MED_HIGH_FJ / 1000000;
    localparam COST_HIGH_LOW_NJ = ENERGY_HIGH_LOW_FJ / 1000000;
    localparam COST_HIGH_MED_NJ = ENERGY_HIGH_MED_FJ / 1000000;


    // Persistence
    wire [1:0] stable_class;
    wire stable_valid;
    wire class_changed;
    wire persistence_ok;

    // Hysteresis
    wire [1:0] recommended_level;
    wire hysteresis_ok;

    // Residency
    wire urgent_upshift;

    // Transition cost
    reg [31:0] energy_fj;
    reg table_valid;
    wire cost_valid;
    reg [31:0] transition_cost;

    // Break-even comparator
    reg [15:0] current_power;
    reg [15:0] candidate_power;
    wire [15:0] power_saved;
    wire [31:0] energy_saved;

    // Policy to FSM
    wire [1:0] requested_level;
    wire [1:0] target_level;


    // 1. Persistence counter
    // Accept a workload class only after it has been seen
    // PERSIST_THRESHOLD times in a row

    p3_persistence_counter #(
        .PERSIST_THRESHOLD(PERSIST_THRESHOLD)
    ) u_persistence (
        .clk(clk),
        .rst_n(rst_n),
        .class_valid(class_valid),
        .workload_class(workload_class),
        .stable_class(stable_class),
        .stable_valid(stable_valid)
    );

    // stable_valid drops one clock after a different class arrives.
    // This check also covers that first cycle, so an old stable class
    // can never approve a transition while a new class is being sampled.

    assign class_changed =
        class_valid && (workload_class != stable_class);

    assign persistence_ok = stable_valid && !class_changed;


    // 2. Candidate selector
    // The stable class decides the target level.
    // This is the only candidate_state in the design.
    // transition_needed is not used here because the policy checks it.

    p3_candidate_selector u_candidate (
        .workload_class(stable_class),
        .current_state(current_level),
        .candidate_state(candidate_state),
        .transition_needed()
    );


    // 3. Utilization hysteresis
    // Recommends a level from the GPU utilization.
    // The policy uses it only to confirm the direction.

    p3_hysteresis_controller u_hysteresis (
        .gpu_utilization(gpu_utilization),
        .utilization_valid(utilization_valid),
        .current_level(current_level),
        .recommended_level(recommended_level)
    );


    // 4. Switching detector
    // Reports when transitions are happening too often

    p3_switching_detector #(
        .WINDOW_SIZE(16),
        .SWITCH_THRESHOLD(3)
    ) u_switching_detector (
        .clk(clk),
        .rst_n(rst_n),
        .epoch_done(epoch_done),
        .transition_done(transition_done),
        .frequent_switching(frequent_switching)
    );


    // 5. Adaptive residency
    // SHORT = 2, NORMAL = 4, LONG = 8 epochs.
    // Uses the same epoch_done as the switching detector.

    p3_adaptive_residency #(
        .SHORT_CYCLES(2),
        .NORMAL_CYCLES(4),
        .LONG_CYCLES(8),
        .COUNT_WIDTH(4)
    ) u_adaptive_residency (
        .clk(clk),
        .rst_n(rst_n),
        .epoch_done(epoch_done),
        .transition_done(transition_done),
        .urgent_change(urgent_upshift),
        .frequent_switching(frequent_switching),
        .residency_done(residency_done)
    );


    // 6. Transition-cost lookup
    // Standalone synthetic costs, kept inside P3 so that this design
    // does not need any P1 file.
    // For each pair of levels it gives the energy in fJ and the same
    // cost in nJ, the unit the comparator uses.
    //
    // Dropping the fraction does not change the decision: the saved energy is a whole number of nJ, so "saved > 360.5" and "saved > 360" give the same answer.
    // The parameters are 32-bit integers, so the largest cost is 2147 nJ.
    //
    // table_valid is 0 only when one of the two levels is the invalid
    // code 11.

    always @(*) begin

        table_valid = 1'b1;

        case ({current_level, candidate_state})

            {LOW, MEDIUM}: begin
                energy_fj       = ENERGY_LOW_MED_FJ;
                transition_cost = COST_LOW_MED_NJ;
            end

            {LOW, HIGH}: begin
                energy_fj       = ENERGY_LOW_HIGH_FJ;
                transition_cost = COST_LOW_HIGH_NJ;
            end

            {MEDIUM, LOW}: begin
                energy_fj       = ENERGY_MED_LOW_FJ;
                transition_cost = COST_MED_LOW_NJ;
            end

            {MEDIUM, HIGH}: begin
                energy_fj       = ENERGY_MED_HIGH_FJ;
                transition_cost = COST_MED_HIGH_NJ;
            end

            {HIGH, LOW}: begin
                energy_fj       = ENERGY_HIGH_LOW_FJ;
                transition_cost = COST_HIGH_LOW_NJ;
            end

            {HIGH, MEDIUM}: begin
                energy_fj       = ENERGY_HIGH_MED_FJ;
                transition_cost = COST_HIGH_MED_NJ;
            end

            // Same level on both sides: no transition, so no cost
            {LOW, LOW}, {MEDIUM, MEDIUM}, {HIGH, HIGH}: begin
                energy_fj       = 32'd0;
                transition_cost = 32'd0;
            end

            // Invalid level code on either side
            default: begin
                energy_fj       = 32'd0;
                transition_cost = 32'd0;
                table_valid     = 1'b0;
            end

        endcase
    end

    // An energy of 0 means "not characterized".
    // Do not treat that as a free transition. Mark the cost as unknown.

    assign cost_valid = table_valid && (energy_fj != 32'd0);


    // Synthetic power of the current level, in mW

    always @(*) begin
        case (current_level)
            LOW:     current_power = POWER_LOW_MW;
            MEDIUM:  current_power = POWER_MEDIUM_MW;
            HIGH:    current_power = POWER_HIGH_MW;
            default: current_power = 16'd0;
        endcase
    end

    // Synthetic power of the candidate level, in mW

    always @(*) begin
        case (candidate_state)
            LOW:     candidate_power = POWER_LOW_MW;
            MEDIUM:  candidate_power = POWER_MEDIUM_MW;
            HIGH:    candidate_power = POWER_HIGH_MW;
            default: candidate_power = 16'd0;
        endcase
    end


    // 7. Break-even comparator
    // energy saved (nJ) = power saved (mW) x predicted duration (us)
    // transition_worthy = energy saved > transition cost

    p3_break_even_comparator u_break_even (
        .current_power(current_power),
        .candidate_power(candidate_power),
        .predicted_duration(predicted_duration),
        .transition_cost(transition_cost),
        .power_saved(power_saved),
        .energy_saved(energy_saved),
        .transition_worthy(transition_worthy)
    );


    // 8. Transition-aware policy
    // Final approval. Also qualifies the urgent request.

    p3_transition_aware_policy u_policy (
        .current_level(current_level),
        .candidate_state(candidate_state),
        .recommended_level(recommended_level),
        .utilization_valid(utilization_valid),
        .candidate_valid(stable_valid),
        .persistence_ok(persistence_ok),
        .residency_ok(residency_done),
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


    // 9. Transition FSM
    // Carries out the approved transition and owns current_level

    p3_dvfs_transition_fsm #(
        .TIMEOUT_CYCLES(TIMEOUT_CYCLES)
    ) u_fsm (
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

endmodule
