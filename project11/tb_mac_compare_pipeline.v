
`timescale 1ns/1ps

module tb_mac_compare;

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

    wire done, saturated, error;

    integer test_count;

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

    task automatic check_operation(
        input signed [3:0] a,
        input signed [3:0] b,
        input [1:0] mode,
        input signed [15:0] expected_acc,
        input signed [7:0] expected_res,
        input signed [15:0] expected_base
    );

        integer timeout_count;

        begin
            @(negedge clk);

            operand_a = a;
            operand_b = b;
            rounding_mode = mode;
            start = 1;

            // Stage 1: capture product
            @(posedge clk);
            #1;
            start = 0;

            // Wait for Stage 3 completion
            timeout_count = 0;

            while ((done !== 1'b1) && (timeout_count < 5)) begin
                @(posedge clk);
                #1;
                timeout_count = timeout_count + 1;
            end

            if (done !== 1'b1)
                $fatal(1, "Operation %0d: pipeline timeout",
                       test_count + 1);

            test_count = test_count + 1;

            if (accumulator !== expected_acc)
                $fatal(1,
                    "Operation %0d: accumulator mismatch. Expected %0d got %0d",
                    test_count, expected_acc, accumulator);

            if (residual !== expected_res)
                $fatal(1,
                    "Operation %0d: residual mismatch. Expected %0d got %0d",
                    test_count, expected_res, residual);

            if (baseline_accumulator !== expected_base)
                $fatal(1,
                    "Operation %0d: baseline mismatch. Expected %0d got %0d",
                    test_count, expected_base, baseline_accumulator);

            $display(
                "PASS operation %0d: A=%0d B=%0d ACC=%0d RES=%0d BASE=%0d",
                test_count, a, b, accumulator, residual,
                baseline_accumulator
            );

            @(negedge clk);
        end
    endtask


    initial begin

        test_count = 0;

        $dumpfile("project11/mac_compare.vcd");
        $dumpvars(0, tb_mac_compare);

        $display("Starting Python reference comparison");
        $display("SHIFT=2, ACC_WIDTH=16, RES_WIDTH=8");

        // TRUNCATION: mode 00
        reset_dut();

        check_operation(
            4'sd3, 4'sd1, 2'b00,
            16'sd0, 8'sd3, 16'sd0
        );

        check_operation(
            4'sd3, 4'sd1, 2'b00,
            16'sd4, 8'sd2, 16'sd0
        );

        check_operation(
            -4'sd3, 4'sd1, 2'b00,
            16'sd4, -8'sd1, 16'sd0
        );

        check_operation(
            -4'sd3, 4'sd1, 2'b00,
            16'sd0, 8'sd0, 16'sd0
        );

        // ROUND TO NEAREST: mode 01
        reset_dut();

        check_operation(
            4'sd3, 4'sd1, 2'b01,
            16'sd4, -8'sd1, 16'sd4
        );

        check_operation(
            4'sd3, 4'sd1, 2'b01,
            16'sd8, -8'sd2, 16'sd8
        );

        check_operation(
            -4'sd3, 4'sd1, 2'b01,
            16'sd4, -8'sd1, 16'sd4
        );

        check_operation(
            -4'sd3, 4'sd1, 2'b01,
            16'sd0, 8'sd0, 16'sd0
        );

        $display("--------------------------------------");
        $display("ALL PYTHON REFERENCE COMPARISON TESTS PASSED");
        $display("--------------------------------------");

        $finish;
    end

endmodule
