`timescale 1ns/1ps

module mac_parameter_case #(
    parameter ACC_WIDTH = 16,
    parameter RES_WIDTH = 4
)(
    output reg finished
);

    reg clk = 0;
    reg rst_n = 0;
    reg clear = 0;
    reg start = 0;

    reg signed [3:0] operand_a = 0;
    reg signed [3:0] operand_b = 0;
    reg [1:0] rounding_mode = 0;

    wire signed [ACC_WIDTH-1:0] accumulator;
    wire signed [RES_WIDTH-1:0] residual;
    wire signed [ACC_WIDTH-1:0] baseline_accumulator;

    wire done, saturated, error;

    integer i;
    reg signed [31:0] max_expected;
    reg signed [31:0] min_expected;

    mac_datapath #(
        .ACC_WIDTH(ACC_WIDTH),
        .RES_WIDTH(RES_WIDTH),
        .SHIFT(2)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .clear(clear),
        .start(start),
        .operand_a(operand_a),
        .operand_b(operand_b),
        .rounding_mode(rounding_mode),
        .accumulator(accumulator),
        .residual(residual),
        .baseline_accumulator(baseline_accumulator),
        .done(done),
        .saturated(saturated),
        .error(error)
    );

    always #5 clk = ~clk;

    task automatic reset_case;
    begin
        @(negedge clk);
        rst_n = 0;
        start = 0;
        clear = 0;

        repeat (2) @(posedge clk);

        @(negedge clk);
        rst_n = 1;

        @(posedge clk);
        #1;
    end
    endtask


    task automatic operate(
        input signed [3:0] a,
        input signed [3:0] b,
        input [1:0] mode
    );

        integer timeout_count;

        begin
            @(negedge clk);

            operand_a = a;
            operand_b = b;
            rounding_mode = mode;
            start = 1;

            @(posedge clk);
            #1;
            start = 0;

            timeout_count = 0;

            while ((done !== 1'b1) && (timeout_count < 5)) begin
                @(posedge clk);
                #1;
                timeout_count = timeout_count + 1;
            end

            if (done !== 1'b1)
                $fatal(1, "MAC pipeline timeout");

            @(negedge clk);
        end
    endtask


    initial begin
        finished = 0;

        reset_case();

        // Positive multiplication
        operate(4'sd3, 4'sd2, 2'b00);

        if (accumulator !== 4)
            $fatal(1, "Positive multiplication failed");

        // Negative multiplication
        reset_case();
        operate(-4'sd3, 4'sd2, 2'b00);

        if (accumulator !== -4)
            $fatal(1, "Negative multiplication failed");

        // INT4 minimum operands
        reset_case();
        operate(-4'sd8, -4'sd8, 2'b00);

        if (accumulator !== 64)
            $fatal(1, "Minimum operand test failed");
        // Zero operand test
        reset_case();
        operate(4'sd0, 4'sd7, 2'b00);

        if (accumulator !== 0 || residual !== 0)
            $fatal(1, "Zero operand test failed");

        // INT4 maximum positive operands
        reset_case();
        operate(4'sd7, 4'sd7, 2'b00);

        if (accumulator !== 48 || residual !== 1)
            $fatal(1, "Maximum operand test failed");
        // Residual feedback
        reset_case();
        operate(4'sd3, 4'sd1, 2'b00);

        if (residual !== 3)
            $fatal(1, "First residual failed");

        operate(4'sd3, 4'sd1, 2'b00);

        if (accumulator !== 4 || residual !== 2)
            $fatal(1, "Residual feedback failed");
        // Positive rounding tie: ties away from zero
        reset_case();
        operate(4'sd1, 4'sd2, 2'b01);

        if (accumulator !== 4 || residual !== -2)
            $fatal(1, "Positive rounding tie failed");

        // Negative rounding tie: ties away from zero
        reset_case();
        operate(-4'sd1, 4'sd2, 2'b01);

        if (accumulator !== -4 || residual !== 2)
            $fatal(1, "Negative rounding tie failed");
        // Round to nearest
        reset_case();
        operate(4'sd3, 4'sd1, 2'b01);

        if (accumulator !== 4 || residual !== -1)
            $fatal(1, "Nearest rounding failed");

        // Negative nearest rounding
        reset_case();
        operate(-4'sd3, 4'sd1, 2'b01);

        if (accumulator !== -4 || residual !== 1)
            $fatal(1, "Negative nearest rounding failed");
        // Reset during an active pipeline operation
        reset_case();

        @(negedge clk);
        operand_a = 4'sd7;
        operand_b = 4'sd7;
        rounding_mode = 2'b00;
        start = 1;

        // Capture product into Stage 1
        @(posedge clk);
        #1;
        start = 0;

        // Assert asynchronous reset while operation is in flight
        #1;
        rst_n = 0;
        #1;

        if (accumulator !== 0 ||
            residual !== 0 ||
            baseline_accumulator !== 0 ||
            done !== 0 ||
            saturated !== 0 ||
            error !== 0)
            $fatal(1, "Reset during operation failed");

        // Hold reset, then release it
        repeat (2) @(posedge clk);

        @(negedge clk);
        rst_n = 1;

        @(posedge clk);
        #1;

        // Verify pipeline can operate again
        operate(4'sd3, 4'sd2, 2'b00);

        if (accumulator !== 4)
            $fatal(1, "Pipeline recovery after reset failed");
        // Stochastic rounding
        reset_case();

        repeat (20) begin
            operate(4'sd3, 4'sd1, 2'b10);

            if (residual < -3 || residual > 3)
                $fatal(1, "Stochastic residual failed");
        end

        // Positive accumulator saturation
        reset_case();

        max_expected = (32'sd1 <<< (ACC_WIDTH-1)) - 1;

        for (i = 0; i < 180000 && !saturated; i = i + 1)
            operate(4'sd7, 4'sd7, 2'b00);

        if (accumulator !== max_expected)
            $fatal(1, "Positive saturation failed ACC=%0d RES=%0d",
                   ACC_WIDTH, RES_WIDTH);

        if (!saturated)
            $fatal(1, "Positive saturation flag failed");

        // Negative accumulator saturation
        reset_case();

        min_expected = -(32'sd1 <<< (ACC_WIDTH-1));

        for (i = 0; i < 180000 && !saturated; i = i + 1)
            operate(-4'sd8, 4'sd7, 2'b00);

        if (accumulator !== min_expected)
            $fatal(1, "Negative saturation failed ACC=%0d RES=%0d",
                   ACC_WIDTH, RES_WIDTH);

        if (!saturated)
            $fatal(1, "Negative saturation flag failed");

        // Report only after every test has passed
        $display("PASS: ACC_WIDTH=%0d RES_WIDTH=%0d",
                 ACC_WIDTH, RES_WIDTH);

        finished = 1;
    end

endmodule


module tb_mac_param;

    wire done_16_4;
    wire done_16_8;
    wire done_24_4;
    wire done_24_8;

    mac_parameter_case #(.ACC_WIDTH(16), .RES_WIDTH(4))
        test_16_4(done_16_4);

    mac_parameter_case #(.ACC_WIDTH(16), .RES_WIDTH(8))
        test_16_8(done_16_8);

    mac_parameter_case #(.ACC_WIDTH(24), .RES_WIDTH(4))
        test_24_4(done_24_4);

    mac_parameter_case #(.ACC_WIDTH(24), .RES_WIDTH(8))
        test_24_8(done_24_8);

    initial begin
        wait(done_16_4 && done_16_8 &&
             done_24_4 && done_24_8);

        $display("------------------------------------");
        $display("ALL FOUR PARAMETER CONFIGURATIONS PASSED");
        $display("------------------------------------");

        $finish;
    end

    initial begin
        #5000000000;
        $fatal(1, "Parameter test timeout");
    end

endmodule
