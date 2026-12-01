
`timescale 1ns/1ps

module tb_mac_32x8;

    reg clk = 0;
    reg rst_n = 0;
    reg clear = 0;
    reg start = 0;

    reg signed [3:0] operand_a = 0;
    reg signed [3:0] operand_b = 0;
    reg [1:0] rounding_mode = 0;

    wire signed [31:0] accumulator;
    wire signed [7:0] residual;
    wire signed [31:0] baseline_accumulator;

    wire done, saturated, error;

    integer timeout_count;

    mac_datapath #(
        .ACC_WIDTH(32),
        .RES_WIDTH(8),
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

    task reset_dut;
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

    task operate(
        input signed [3:0] a,
        input signed [3:0] b,
        input [1:0] mode
    );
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

        while (done !== 1'b1 && timeout_count < 5) begin
            @(posedge clk);
            #1;
            timeout_count = timeout_count + 1;
        end

        if (done !== 1'b1)
            $fatal(1, "32/8 pipeline timeout");

        if (error)
            $fatal(1, "Unexpected MAC error");

        @(negedge clk);
    end
    endtask

    initial begin

        // Positive multiplication
        reset_dut();
        operate(4'sd3, 4'sd2, 2'b00);

        if (accumulator !== 32'sd4)
            $fatal(1, "Positive multiplication failed");

        // Negative multiplication
        reset_dut();
        operate(-4'sd3, 4'sd2, 2'b00);

        if (accumulator !== -32'sd4)
            $fatal(1, "Negative multiplication failed");

        // Minimum INT4 operands
        reset_dut();
        operate(-4'sd8, -4'sd8, 2'b00);

        if (accumulator !== 32'sd64)
            $fatal(1, "INT4 minimum test failed");

        // Nearest rounding
        reset_dut();
        operate(4'sd3, 4'sd1, 2'b01);

        if (accumulator !== 32'sd4 || residual !== -8'sd1)
            $fatal(1, "Nearest rounding failed");

        // Stochastic rounding
        reset_dut();
        operate(4'sd3, 4'sd1, 2'b10);

        if (accumulator !== 32'sd4 || residual !== -8'sd1)
            $fatal(1, "Stochastic rounding failed");

        // Positive saturation: directed boundary test
        reset_dut();

        @(negedge clk);
        dut.accumulator = 32'sh7fffffef;
        dut.residual = 0;

        operate(4'sd7, 4'sd7, 2'b00);

        if (accumulator !== 32'sh7fffffff)
            $fatal(1, "Positive saturation value failed");

        if (saturated !== 1'b1)
            $fatal(1, "Positive saturation flag failed");

        // Negative saturation: directed boundary test
        reset_dut();

        @(negedge clk);
        dut.accumulator = 32'sh80000010;
        dut.residual = 0;

        operate(-4'sd8, 4'sd7, 2'b00);

        if (accumulator !== 32'sh80000000)
            $fatal(1, "Negative saturation value failed");

        if (saturated !== 1'b1)
            $fatal(1, "Negative saturation flag failed");

        $display("--------------------------------");
        $display("ALL 32/8 DATAPATH TESTS PASSED");
        $display("--------------------------------");

        $finish;
    end

endmodule
