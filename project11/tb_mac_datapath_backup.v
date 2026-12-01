
`timescale 1ns/1ps

module tb_mac_datapath;

    reg clk = 0;
    reg rst_n = 0;
    reg clear = 0;
    reg start = 0;

    reg signed [3:0] operand_a = 0;
    reg signed [3:0] operand_b = 0;
    reg [1:0] rounding_mode = 0;

    wire signed [15:0] accumulator;
    wire signed [7:0] residual;
    wire signed [15:0] baseline_accumulator;

    wire done;
    wire saturated;
    wire error;

    integer i;

    mac_datapath #(
        .ACC_WIDTH(16),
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

    task automatic apply_op(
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

        if (!done)
            $fatal(1, "FAIL: done was not asserted");

        @(negedge clk);
        start = 0;
    end
    endtask

    task automatic reset_dut;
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

    initial begin

        $dumpfile("project11/mac_tb.vcd");
        $dumpvars(0, tb_mac_datapath);

        $display("Starting Project 11 MAC tests");

        reset_dut();

        // Test signed positive multiplication
        apply_op(4'sd3, 4'sd2, 2'b00);

        if (accumulator !== 16'sd4)
            $fatal(1, "FAIL: positive multiplication");

        // Test negative multiplication
        reset_dut();
        apply_op(-4'sd3, 4'sd2, 2'b00);

        if (accumulator !== -16'sd4)
            $fatal(1, "FAIL: negative multiplication");

        // Test INT4 minimum value
        reset_dut();
        apply_op(-4'sd8, -4'sd8, 2'b00);

        if (accumulator !== 16'sd64)
            $fatal(1, "FAIL: INT4 minimum operands");

        // Test truncation and residual feedback
        reset_dut();

        apply_op(4'sd3, 4'sd1, 2'b00);

        if (accumulator !== 16'sd0)
            $fatal(1, "FAIL: first truncation");

        if (residual !== 8'sd3)
            $fatal(1, "FAIL: first residual");

        apply_op(4'sd3, 4'sd1, 2'b00);

        if (accumulator !== 16'sd4)
            $fatal(1, "FAIL: residual feedback");

        if (residual !== 8'sd2)
            $fatal(1, "FAIL: second residual");

        if (baseline_accumulator !== 16'sd0)
            $fatal(1, "FAIL: independent baseline");

        // Test round-to-nearest
        reset_dut();

        apply_op(4'sd3, 4'sd1, 2'b01);

        if (accumulator !== 16'sd4)
            $fatal(1, "FAIL: nearest rounding");

        if (residual !== -8'sd1)
            $fatal(1, "FAIL: nearest residual");

        // Test negative rounding
        reset_dut();

        apply_op(-4'sd3, 4'sd1, 2'b01);

        if (accumulator !== -16'sd4)
            $fatal(1, "FAIL: negative nearest rounding");

        if (residual !== 8'sd1)
            $fatal(1, "FAIL: negative residual");

        // Test stochastic rounding
        reset_dut();

        for (i = 0; i < 20; i = i + 1) begin
            apply_op(4'sd3, 4'sd1, 2'b10);

            if (residual < -3 || residual > 3)
                $fatal(1, "FAIL: stochastic residual range");
        end

        // Test invalid rounding mode
        @(negedge clk);
        rounding_mode = 2'b11;
        start = 1;

        @(posedge clk);
        #1;

        if (!error)
            $fatal(1, "FAIL: invalid rounding mode");

        @(negedge clk);
        start = 0;

        // Test clear
        @(negedge clk);
        clear = 1;

        @(posedge clk);
        #1;

        if (accumulator !== 0 || residual !== 0)
            $fatal(1, "FAIL: clear operation");

        @(negedge clk);
        clear = 0;

        // Test accumulator saturation
        rounding_mode = 2'b00;

        for (i = 0; i < 700; i = i + 1)
            apply_op(-4'sd8, -4'sd8, 2'b00);

        if (accumulator !== 16'sh7FFF)
            $fatal(1, "FAIL: positive saturation");

        if (!saturated)
            $fatal(1, "FAIL: saturation flag");

        $display("--------------------------------");
        $display("ALL PROJECT 11 MAC TESTS PASSED");
        $display("--------------------------------");

        $finish;
    end

endmodule
