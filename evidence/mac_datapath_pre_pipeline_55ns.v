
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

    // Parameter-dependent arithmetic width
    localparam WORK_WIDTH =
        ((ACC_WIDTH > RES_WIDTH) ? ACC_WIDTH : RES_WIDTH) + 2;

    // Stochastic rounding generator
    reg [15:0] lfsr;

    // Signed INT4 product
    reg signed [7:0] product;

    // Compensated arithmetic
    reg signed [WORK_WIDTH-1:0] corrected;
    reg [WORK_WIDTH-1:0] magnitude;
    reg [WORK_WIDTH-1:0] quotient;
    reg [WORK_WIDTH-1:0] remainder_value;
    reg [WORK_WIDTH-1:0] rounded;
    reg signed [WORK_WIDTH-1:0] quantized;
    reg signed [WORK_WIDTH-1:0] next_residual;
    reg signed [WORK_WIDTH-1:0] compensated_sum;

    // Conventional baseline arithmetic
    reg [WORK_WIDTH-1:0] baseline_magnitude;
    reg [WORK_WIDTH-1:0] baseline_quotient;
    reg [WORK_WIDTH-1:0] baseline_remainder;
    reg [WORK_WIDTH-1:0] baseline_rounded;
    reg signed [WORK_WIDTH-1:0] baseline_quantized;
    reg signed [WORK_WIDTH-1:0] baseline_sum;

    reg [WORK_WIDTH-1:0] random_value;

    // Combinational arithmetic
    always @* begin

        // Signed INT4 multiplication
        product = $signed(operand_a) * $signed(operand_b);

        // Previous residual feedback
        corrected =
            {{(WORK_WIDTH-8){product[7]}}, product}
            +
            {{(WORK_WIDTH-RES_WIDTH){residual[RES_WIDTH-1]}},
              residual};

        // Magnitude of compensated product
        if (corrected < 0)
            magnitude = -corrected;
        else
            magnitude = corrected;

        // Quantization
        quotient = magnitude >> SHIFT;

        remainder_value =
            magnitude - (quotient << SHIFT);

        rounded = quotient;

        // Random threshold
        random_value =
            lfsr & ((1 << SHIFT) - 1);

        case (rounding_mode)

            // Truncation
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

        // Restore sign and scale
        if (corrected < 0)
            quantized = -$signed(rounded << SHIFT);
        else
            quantized = $signed(rounded << SHIFT);

        // Next residual
        next_residual = corrected - quantized;

        // Compensated accumulator
        compensated_sum =
            {{(WORK_WIDTH-ACC_WIDTH){accumulator[ACC_WIDTH-1]}},
              accumulator}
            + quantized;

        // Conventional baseline: no residual feedback
        if (product < 0)
            baseline_magnitude = -product;
        else
            baseline_magnitude = product;

        baseline_quotient =
            baseline_magnitude >> SHIFT;

        baseline_remainder =
            baseline_magnitude -
            (baseline_quotient << SHIFT);

        baseline_rounded = baseline_quotient;

        case (rounding_mode)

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

        if (product < 0)
            baseline_quantized =
                -$signed(baseline_rounded << SHIFT);
        else
            baseline_quantized =
                $signed(baseline_rounded << SHIFT);

        baseline_sum =
            {{(WORK_WIDTH-ACC_WIDTH){baseline_accumulator[ACC_WIDTH-1]}},
              baseline_accumulator}
            + baseline_quantized;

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

                    // Advance stochastic generator
                    lfsr <= {
                        lfsr[14:0],
                        lfsr[15] ^ lfsr[13] ^
                        lfsr[12] ^ lfsr[10]
                    };

                    // Saturating compensated accumulator
                    if (
                        compensated_sum[WORK_WIDTH-1:ACC_WIDTH]
                        ==
                        {(WORK_WIDTH-ACC_WIDTH){
                            compensated_sum[ACC_WIDTH-1]
                        }}
                    ) begin

                        accumulator <=
                            compensated_sum[ACC_WIDTH-1:0];

                    end else if (compensated_sum[WORK_WIDTH-1]) begin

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

                    // Saturating conventional baseline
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

                    // Saturating signed residual
                    if (
                        next_residual[WORK_WIDTH-1:RES_WIDTH]
                        ==
                        {(WORK_WIDTH-RES_WIDTH){
                            next_residual[RES_WIDTH-1]
                        }}
                    ) begin

                        residual <=
                            next_residual[RES_WIDTH-1:0];

                    end else if (next_residual[WORK_WIDTH-1]) begin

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

                end
            end
        end
    end

endmodule

`default_nettype wire
