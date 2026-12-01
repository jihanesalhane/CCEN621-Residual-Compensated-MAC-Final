`timescale 1ns / 1ps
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

    localparam WORK_WIDTH =
        ((ACC_WIDTH > RES_WIDTH) ? ACC_WIDTH : RES_WIDTH) + 2;

    localparam IDLE   = 2'b00;
    localparam QUANT  = 2'b01;
    localparam ACCUM  = 2'b10;

    reg [1:0] stage;

    // Stage 1 registers
    reg signed [7:0] product_reg;
    reg [1:0] mode_reg;
    reg [15:0] random_reg;

    reg [15:0] lfsr;

    // Stage 2 registers
    reg signed [WORK_WIDTH-1:0] quantized_reg;
    reg signed [WORK_WIDTH-1:0] baseline_quantized_reg;
    reg signed [WORK_WIDTH-1:0] residual_candidate_reg;

    // Stage 2 combinational arithmetic
    reg signed [WORK_WIDTH-1:0] corrected;
    reg [WORK_WIDTH-1:0] magnitude;
    reg [WORK_WIDTH-1:0] quotient;
    reg [WORK_WIDTH-1:0] remainder_value;
    reg [WORK_WIDTH-1:0] rounded;
    reg signed [WORK_WIDTH-1:0] quantized_comb;

    reg [WORK_WIDTH-1:0] baseline_magnitude;
    reg [WORK_WIDTH-1:0] baseline_quotient;
    reg [WORK_WIDTH-1:0] baseline_remainder;
    reg [WORK_WIDTH-1:0] baseline_rounded;
    reg signed [WORK_WIDTH-1:0] baseline_quantized_comb;

    reg [WORK_WIDTH-1:0] random_value;

    // Stage 3 combinational arithmetic
    reg signed [WORK_WIDTH-1:0] accumulator_sum;
    reg signed [WORK_WIDTH-1:0] baseline_sum;

    always @* begin

        // Stage 2: residual compensation
        corrected =
            $signed(product_reg) + $signed(residual);

        if (corrected < 0)
            magnitude = -corrected;
        else
            magnitude = corrected;

        quotient = magnitude >> SHIFT;

        remainder_value =
            magnitude - (quotient << SHIFT);

        random_value = random_reg;

        rounded = quotient;

        case (mode_reg)

            // Truncate toward zero
            2'b00: begin
                rounded = quotient;
            end

            // Nearest, ties away from zero
            2'b01: begin
                if (remainder_value >= (1 << (SHIFT-1)))
                    rounded = quotient + 1'b1;
            end

            // Stochastic rounding
            2'b10: begin
                if (random_value < remainder_value)
                    rounded = quotient + 1'b1;
            end

            default: begin
                rounded = quotient;
            end

        endcase

        if (corrected < 0)
            quantized_comb = -$signed(rounded << SHIFT);
        else
            quantized_comb = $signed(rounded << SHIFT);

        // Residual equation: R = X - Q
        // Kept explicit in this first pipeline candidate.
        // We will optimize it only after equivalence testing.
        // (The full-width subtractor is intentionally retained here.)
        //
        // Registered in the sequential block below.

        // Conventional baseline: no residual feedback
        if ($signed(product_reg) < 0)
            baseline_magnitude = -$signed(product_reg);
        else
            baseline_magnitude = $signed(product_reg);

        baseline_quotient =
            baseline_magnitude >> SHIFT;

        baseline_remainder =
            baseline_magnitude -
            (baseline_quotient << SHIFT);

        baseline_rounded = baseline_quotient;

        case (mode_reg)

            2'b00: begin
                baseline_rounded = baseline_quotient;
            end

            2'b01: begin
                if (baseline_remainder >= (1 << (SHIFT-1)))
                    baseline_rounded = baseline_quotient + 1'b1;
            end

            2'b10: begin
                if (random_value < baseline_remainder)
                    baseline_rounded = baseline_quotient + 1'b1;
            end

            default: begin
                baseline_rounded = baseline_quotient;
            end

        endcase

        if ($signed(product_reg) < 0)
            baseline_quantized_comb =
                -$signed(baseline_rounded << SHIFT);
        else
            baseline_quantized_comb =
                $signed(baseline_rounded << SHIFT);

        // Stage 3: accumulator additions
        accumulator_sum =
            $signed(accumulator) + quantized_reg;

        baseline_sum =
            $signed(baseline_accumulator) +
            baseline_quantized_reg;

    end

    // Three-stage sequential datapath
    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            stage <= IDLE;

            accumulator <= 0;
            baseline_accumulator <= 0;
            residual <= 0;

            product_reg <= 0;
            mode_reg <= 0;
            random_reg <= 0;

            quantized_reg <= 0;
            baseline_quantized_reg <= 0;
            residual_candidate_reg <= 0;

            done <= 0;
            saturated <= 0;
            error <= 0;

            lfsr <= 16'hACE1;

        end else begin

            done <= 0;
            saturated <= 0;

            if (clear) begin

                stage <= IDLE;

                accumulator <= 0;
                baseline_accumulator <= 0;
                residual <= 0;

                error <= 0;

            end else begin

                case (stage)

                    // Stage 1: multiplication
                    IDLE: begin

                        if (start) begin

                            if (rounding_mode == 2'b11) begin
                                error <= 1;
                            end else begin

                                error <= 0;

                                product_reg <=
                                    $signed(operand_a) *
                                    $signed(operand_b);

                                mode_reg <= rounding_mode;

                                random_reg <=
                                    lfsr & ((16'd1 << SHIFT) - 1'b1);

                                lfsr <= {
                                    lfsr[14:0],
                                    lfsr[15] ^ lfsr[13] ^
                                    lfsr[12] ^ lfsr[10]
                                };

                                stage <= QUANT;

                            end
                        end
                    end

                    // Stage 2: quantization and residual
                    QUANT: begin

                        quantized_reg <= quantized_comb;

                        baseline_quantized_reg <=
                            baseline_quantized_comb;

                        residual_candidate_reg <=
                            corrected - quantized_comb;

                        stage <= ACCUM;

                    end

                    // Stage 3: accumulation and saturation
                    ACCUM: begin

                        // Compensated accumulator saturation
                        if (
                            accumulator_sum[WORK_WIDTH-1:ACC_WIDTH]
                            ==
                            {(WORK_WIDTH-ACC_WIDTH){
                                accumulator_sum[ACC_WIDTH-1]
                            }}
                        ) begin

                            accumulator <=
                                accumulator_sum[ACC_WIDTH-1:0];

                        end else if (accumulator_sum[WORK_WIDTH-1]) begin

                            accumulator <= {
                                1'b1,
                                {(ACC_WIDTH-1){1'b0}}
                            };

                            saturated <= 1;

                        end else begin

                            accumulator <= {
                                1'b0,
                                {(ACC_WIDTH-1){1'b1}}
                            };

                            saturated <= 1;

                        end

                        // Conventional baseline saturation
                        if (
                            baseline_sum[WORK_WIDTH-1:ACC_WIDTH]
                            ==
                            {(WORK_WIDTH-ACC_WIDTH){
                                baseline_sum[ACC_WIDTH-1]
                            }}
                        ) begin

                            baseline_accumulator <=
                                baseline_sum[ACC_WIDTH-1:0];

                        end else if (baseline_sum[WORK_WIDTH-1]) begin

                            baseline_accumulator <= {
                                1'b1,
                                {(ACC_WIDTH-1){1'b0}}
                            };

                        end else begin

                            baseline_accumulator <= {
                                1'b0,
                                {(ACC_WIDTH-1){1'b1}}
                            };

                        end

                        // Signed residual saturation
                        if (
                            residual_candidate_reg[WORK_WIDTH-1:RES_WIDTH]
                            ==
                            {(WORK_WIDTH-RES_WIDTH){
                                residual_candidate_reg[RES_WIDTH-1]
                            }}
                        ) begin

                            residual <=
                                residual_candidate_reg[RES_WIDTH-1:0];

                        end else if (
                            residual_candidate_reg[WORK_WIDTH-1]
                        ) begin

                            residual <= {
                                1'b1,
                                {(RES_WIDTH-1){1'b0}}
                            };

                        end else begin

                            residual <= {
                                1'b0,
                                {(RES_WIDTH-1){1'b1}}
                            };

                        end

                        done <= 1;
                        stage <= IDLE;

                    end

                    default: begin
                        stage <= IDLE;
                    end

                endcase
            end
        end
    end

endmodule

`default_nettype wire
