
`default_nettype none

module mac_datapath #(
    parameter ACC_WIDTH = 16,
    parameter RES_WIDTH = 8,
    parameter SHIFT = 2
)(
    input wire clk,
    input wire rst_n,
    input wire clear,
    input wire start,

    input wire signed [3:0] operand_a,
    input wire signed [3:0] operand_b,
    input wire [1:0] rounding_mode,

    output reg signed [ACC_WIDTH-1:0] accumulator,
    output reg signed [RES_WIDTH-1:0] residual,
    output reg signed [ACC_WIDTH-1:0] baseline_accumulator,

    output reg done,
    output reg saturated,
    output reg error
);

    // Deterministic pseudo-random generator for stochastic rounding
    reg [15:0] lfsr;

    // Extended signed arithmetic
    reg signed [31:0] product;
    reg signed [31:0] corrected;
    reg signed [31:0] magnitude;
    reg signed [31:0] quotient;
    reg signed [31:0] remainder_value;
    reg signed [31:0] rounded;
    reg signed [31:0] quantized;
    reg signed [31:0] next_residual;

    reg signed [31:0] compensated_sum;
    reg signed [31:0] baseline_quantized;
    reg signed [31:0] baseline_sum;

    reg signed [31:0] acc_max;
    reg signed [31:0] acc_min;
    reg signed [31:0] res_max;
    reg signed [31:0] res_min;

    reg [31:0] random_value;

    // Combinational arithmetic
    always @* begin

        product = $signed(operand_a) * $signed(operand_b);

        // Previous residual compensates the next product
        corrected = product + $signed(residual);

        // Quantize the compensated product using magnitude
        if (corrected < 0)
            magnitude = -corrected;
        else
            magnitude = corrected;

        quotient = magnitude >>> SHIFT;
        remainder_value =
            magnitude - (quotient <<< SHIFT);

        rounded = quotient;

        random_value = lfsr & ((1 << SHIFT) - 1);

        case (rounding_mode)

            // Truncate toward zero
            2'b00: begin
                rounded = quotient;
            end

            // Round to nearest, ties away from zero
            2'b01: begin
                if (remainder_value >= (1 << (SHIFT-1)))
                    rounded = quotient + 1;
            end

            // Stochastic rounding
            2'b10: begin
                if (random_value < remainder_value)
                    rounded = quotient + 1;
            end

            default: begin
                rounded = quotient;
            end

        endcase

        // Restore original sign and binary-point scale
        if (corrected < 0)
            quantized = -(rounded <<< SHIFT);
        else
            quantized = rounded <<< SHIFT;

        // Error retained for the next accumulation step
        next_residual = corrected - quantized;

        // Proposed accumulator
        compensated_sum =
            $signed(accumulator) + quantized;

        // Fair conventional baseline:
        // same rounding policy, no residual feedback
        if (product < 0)
            magnitude = -product;
        else
            magnitude = product;

        quotient = magnitude >>> SHIFT;
        remainder_value =
            magnitude - (quotient <<< SHIFT);

        rounded = quotient;

        case (rounding_mode)

            2'b00: begin
                rounded = quotient;
            end

            2'b01: begin
                if (remainder_value >= (1 << (SHIFT-1)))
                    rounded = quotient + 1;
            end

            2'b10: begin
                if (random_value < remainder_value)
                    rounded = quotient + 1;
            end

            default: begin
                rounded = quotient;
            end

        endcase

        if (product < 0)
            baseline_quantized = -(rounded <<< SHIFT);
        else
            baseline_quantized = rounded <<< SHIFT;

        baseline_sum =
            $signed(baseline_accumulator) +
            baseline_quantized;

        // Signed accumulator limits
        acc_max = (1 << (ACC_WIDTH-1)) - 1;
        acc_min = -(1 << (ACC_WIDTH-1));

        // Signed residual limits
        res_max = (1 << (RES_WIDTH-1)) - 1;
        res_min = -(1 << (RES_WIDTH-1));

    end

    // Sequential state
    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin
            accumulator <= 0;
            baseline_accumulator <= 0;
            residual <= 0;

            done <= 0;
            saturated <= 0;
            error <= 0;

            lfsr <= 16'hACE1;

        end else begin

            done <= 0;
            saturated <= 0;


            if (clear) begin

                accumulator <= 0;
                baseline_accumulator <= 0;
                residual <= 0;

                error <= 0;
                saturated <= 0;

            end else if (start) begin

                if (rounding_mode == 2'b11) begin
                    error <= 1;
                end else begin

                    error <= 0;
                    done <= 1;
                    // Advance stochastic generator only for valid operations
                    lfsr <= {
                    lfsr[14:0],
                    lfsr[15] ^ lfsr[13] ^
                    lfsr[12] ^ lfsr[10]
             };
                    // Saturating compensated accumulator
                    if (compensated_sum > acc_max) begin
                        accumulator <= acc_max;
                        saturated <= 1;
                    end else if (compensated_sum < acc_min) begin
                        accumulator <= acc_min;
                        saturated <= 1;
                    end else begin
                        accumulator <= compensated_sum;
                    end

                    // Saturating conventional baseline
                    if (baseline_sum > acc_max)
                        baseline_accumulator <= acc_max;
                    else if (baseline_sum < acc_min)
                        baseline_accumulator <= acc_min;
                    else
                        baseline_accumulator <= baseline_sum;

                    // Store residual with signed saturation
                    if (next_residual > res_max)
                        residual <= res_max;
                    else if (next_residual < res_min)
                        residual <= res_min;
                    else
                        residual <= next_residual;

                end
            end
        end
    end

endmodule

`default_nettype wire
