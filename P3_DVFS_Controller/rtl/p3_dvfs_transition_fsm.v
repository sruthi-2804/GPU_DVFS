
`timescale 1ns / 1ps

// DVFS transition FSM.
// Carries out an approved change of operating level in a safe order
// and is the only owner of current_level.
//
//   Upshift   : raise the voltage first, then raise the frequency
//   Downshift : lower the frequency first, then lower the voltage
//
// This keeps the voltage high enough for the frequency at all times.
// current_level changes only after both steps were acknowledged.

module p3_dvfs_transition_fsm #(

    // Clock cycles to wait for each acknowledgement before giving up.
    // Must be at least 2: one cycle to see done low, one to see it high.

    parameter TIMEOUT_CYCLES = 16

)(

    input wire clk,
    input wire rst_n,

    // Inputs from transition-aware policy

    input wire transition_approved,
    input wire [1:0] requested_level,

    // Acknowledgements from external interfaces

    input wire voltage_done,
    input wire pll_done,

    // Transition control outputs

    output reg voltage_req,
    output reg pll_req,

    // Target level for the voltage regulator and the PLL

    output reg [1:0] volt_level,
    output reg [1:0] pll_freq_sel,

    // Operating levels

    output reg [1:0] current_level,
    output reg [1:0] target_level,

    // Status outputs

    output wire fsm_busy,
    output reg transition_done,
    output wire timeout_error

);

    // GPU operating levels

    localparam LOW    = 2'b00;
    localparam MEDIUM = 2'b01;
    localparam HIGH   = 2'b10;


    // Internal FSM states

    localparam IDLE           = 3'd0;   // waiting for an approved transition
    localparam UP_VOLTAGE     = 3'd1;   // upshift step 1: voltage request
    localparam UP_FREQUENCY   = 3'd2;   // upshift step 2: PLL request
    localparam DOWN_FREQUENCY = 3'd3;   // downshift step 1: PLL request
    localparam DOWN_VOLTAGE   = 3'd4;   // downshift step 2: voltage request
    localparam COMMIT         = 3'd5;   // update current_level
    localparam ERROR          = 3'd6;   // acknowledgement timed out


    reg [2:0] state;

    // Cycles spent waiting for the current acknowledgement

    reg [31:0] timeout_count;

    // Track that each request has seen done = 0
    // A done signal that was already high when the request started is
    // left over from before and must not be accepted

    reg volt_seen_busy;
    reg pll_seen_busy;


    // FSM status signals
    // Busy from the approval until the commit, and also in ERROR

    assign fsm_busy = (state != IDLE);

    assign timeout_error = (state == ERROR);


    // Combinational request generation

    always @(*) begin

        voltage_req = 1'b0;
        pll_req = 1'b0;

        volt_level = target_level;
        pll_freq_sel = target_level;

        case (state)

            UP_VOLTAGE:
                voltage_req = 1'b1;

            UP_FREQUENCY:
                pll_req = 1'b1;

            DOWN_FREQUENCY:
                pll_req = 1'b1;

            DOWN_VOLTAGE:
                voltage_req = 1'b1;

            default: begin
                voltage_req = 1'b0;
                pll_req = 1'b0;
            end

        endcase

    end


    // Sequential FSM logic

    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            // Logical reset only: clears the controller registers.
            // It does not move the real voltage or PLL back to LOW.

            state <= IDLE;

            current_level <= LOW;
            target_level <= LOW;

            timeout_count <= 32'd0;
            transition_done <= 1'b0;

            volt_seen_busy <= 1'b0;
            pll_seen_busy <= 1'b0;

        end

        else begin

            // Completion pulse is normally zero

            transition_done <= 1'b0;


            // Remember acknowledgement went low during the request

            if (state == UP_VOLTAGE || state == DOWN_VOLTAGE) begin
                if (!voltage_done)
                    volt_seen_busy <= 1'b1;
            end
            else begin
                volt_seen_busy <= 1'b0;
            end

            if (state == UP_FREQUENCY || state == DOWN_FREQUENCY) begin
                if (!pll_done)
                    pll_seen_busy <= 1'b1;
            end
            else begin
                pll_seen_busy <= 1'b0;
            end


            case (state)

                // --------------------------
                // IDLE
                // --------------------------

                IDLE: begin

                    timeout_count <= 32'd0;

                    // Start only for valid levels and a real change.
                    // Approvals are looked at only here, so a new request
                    // cannot change the target while a transition is running.

                    if (transition_approved &&
                        current_level <= HIGH &&
                        requested_level <= HIGH &&
                        requested_level != current_level) begin

                        // Capture requested level

                        target_level <= requested_level;

                        if (requested_level > current_level)
                            state <= UP_VOLTAGE;

                        else
                            state <= DOWN_FREQUENCY;

                    end

                end


                // --------------------------
                // UPSHIFT: VOLTAGE FIRST
                // --------------------------

                UP_VOLTAGE: begin

                    // Accept only a fresh acknowledgement

                    if (volt_seen_busy && voltage_done) begin

                        timeout_count <= 32'd0;
                        state <= UP_FREQUENCY;

                    end

                    else if (timeout_count >=
                             TIMEOUT_CYCLES - 1) begin

                        state <= ERROR;

                    end

                    else begin

                        timeout_count <=
                            timeout_count + 1'b1;

                    end

                end


                // --------------------------
                // UPSHIFT: FREQUENCY SECOND
                // --------------------------

                UP_FREQUENCY: begin

                    // Accept only a fresh acknowledgement

                    if (pll_seen_busy && pll_done) begin

                        timeout_count <= 32'd0;
                        state <= COMMIT;

                    end

                    else if (timeout_count >=
                             TIMEOUT_CYCLES - 1) begin

                        state <= ERROR;

                    end

                    else begin

                        timeout_count <=
                            timeout_count + 1'b1;

                    end

                end


                // --------------------------
                // DOWNSHIFT: FREQUENCY FIRST
                // --------------------------

                DOWN_FREQUENCY: begin

                    // Accept only a fresh acknowledgement

                    if (pll_seen_busy && pll_done) begin

                        timeout_count <= 32'd0;
                        state <= DOWN_VOLTAGE;

                    end

                    else if (timeout_count >=
                             TIMEOUT_CYCLES - 1) begin

                        state <= ERROR;

                    end

                    else begin

                        timeout_count <=
                            timeout_count + 1'b1;

                    end

                end


                // --------------------------
                // DOWNSHIFT: VOLTAGE SECOND
                // --------------------------

                DOWN_VOLTAGE: begin

                    // Accept only a fresh acknowledgement

                    if (volt_seen_busy && voltage_done) begin

                        timeout_count <= 32'd0;
                        state <= COMMIT;

                    end

                    else if (timeout_count >=
                             TIMEOUT_CYCLES - 1) begin

                        state <= ERROR;

                    end

                    else begin

                        timeout_count <=
                            timeout_count + 1'b1;

                    end

                end


                // --------------------------
                // SUCCESSFUL TRANSITION
                // --------------------------

                COMMIT: begin

                    // Both steps were acknowledged, so the new level is real now

                    current_level <= target_level;

                    transition_done <= 1'b1;

                    timeout_count <= 32'd0;

                    state <= IDLE;

                end


                // --------------------------
                // ERROR HANDLING
                // --------------------------

                ERROR: begin

                    // Do not commit target level.
                    // Block further transitions.
                    // Wait for coordinated reset.

                    state <= ERROR;

                end


                // --------------------------
                // INVALID FSM STATE
                // --------------------------

                default: begin

                    state <= ERROR;

                end

            endcase

        end

    end

endmodule
