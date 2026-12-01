
`timescale 1ns/1ps

module tb_mac_stochastic;

    reg clk = 0;
    reg rst_n = 0;
    reg clear = 0;
    reg start = 0;

    reg signed [3:0] operand_a = 0;
    reg signed [3:0] operand_b = 0;
    reg [1:0] rounding_mode = 2'b10;

    wire signed [15:0] accumulator;
    wire signed [7:0] residual;
    wire signed [15:0] baseline_accumulator;

    wire done, saturated, error;

    reg [15:0] model_lfsr;

    integer model_acc;
    integer model_base;
    integer model_res;
    integer model_corrected;
    integer model_product;
    integer model_quantized;
    integer model_base_quantized;
    integer model_quotient;
    integer model_remainder;
    integer model_threshold;
    integer model_next_res;
    integer model_round;
    integer model_base_round;

    integer i;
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

    function [15:0] next_lfsr(input [15:0] state);
    begin
        next_lfsr = {
            state[14:0],
            state[15] ^ state[13] ^
            state[12] ^ state[10]
        };
    end
    endfunction

    task automatic reset_model;
    begin
        model_acc = 0;
        model_base = 0;
        model_res = 0;
        model_lfsr = 16'hACE1;
        test_count = 0;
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

        reset_model();
    end
    endtask

    task automatic check_stochastic(
        input signed [3:0] a,
        input signed [3:0] b
    );

        integer timeout_count;

    begin

        // Independent reference calculations
        model_product = a * b;
        model_threshold = model_lfsr & 3;
        model_corrected = model_product + model_res;

        // Compensated rounding
        if (model_corrected < 0)
            model_quotient = (-model_corrected) / 4;
        else
            model_quotient = model_corrected / 4;

        if (model_corrected < 0)
            model_remainder =
                (-model_corrected) - model_quotient * 4;
        else
            model_remainder =
                model_corrected - model_quotient * 4;

        model_round = model_quotient;

        if (model_threshold < model_remainder)
            model_round = model_quotient + 1;

        model_quantized = model_round * 4;

        if (model_corrected < 0)
            model_quantized = -model_quantized;

        model_next_res = model_corrected - model_quantized;

        model_acc = model_acc + model_quantized;

        if (model_acc > 32767)
            model_acc = 32767;
        else if (model_acc < -32768)
            model_acc = -32768;

        if (model_next_res > 127)
            model_res = 127;
        else if (model_next_res < -128)
            model_res = -128;
        else
            model_res = model_next_res;

        // Conventional baseline
        if (model_product < 0)
            model_quotient = (-model_product) / 4;
        else
            model_quotient = model_product / 4;

        if (model_product < 0)
            model_remainder =
                (-model_product) - model_quotient * 4;
        else
            model_remainder =
                model_product - model_quotient * 4;

        model_base_round = model_quotient;

        if (model_threshold < model_remainder)
            model_base_round = model_quotient + 1;

        model_base_quantized = model_base_round * 4;

        if (model_product < 0)
            model_base_quantized = -model_base_quantized;

        model_base = model_base + model_base_quantized;

        if (model_base > 32767)
            model_base = 32767;
        else if (model_base < -32768)
            model_base = -32768;

        // Drive pipeline DUT
        @(negedge clk);

        operand_a = a;
        operand_b = b;
        rounding_mode = 2'b10;
        start = 1;

        // Stage 1
        @(posedge clk);
        #1;
        start = 0;

        // Wait for Stage 3
        timeout_count = 0;

        while ((done !== 1'b1) && (timeout_count < 5)) begin
            @(posedge clk);
            #1;
            timeout_count = timeout_count + 1;
        end

        if (done !== 1'b1)
            $fatal(1, "Pipeline timeout at operation %0d",
                   test_count + 1);

        test_count = test_count + 1;

        if (accumulator !== model_acc)
            $fatal(1,
                "ACC mismatch at operation %0d: expected %0d got %0d",
                test_count, model_acc, accumulator);

        if (residual !== model_res)
            $fatal(1,
                "RES mismatch at operation %0d: expected %0d got %0d",
                test_count, model_res, residual);

        if (baseline_accumulator !== model_base)
            $fatal(1,
                "BASE mismatch at operation %0d: expected %0d got %0d",
                test_count, model_base, baseline_accumulator);

        $display(
            "PASS %0d: A=%0d B=%0d THRESHOLD=%0d ACC=%0d RES=%0d",
            test_count, a, b, model_threshold,
            accumulator, residual
        );

        model_lfsr = next_lfsr(model_lfsr);

        @(negedge clk);

    end
    endtask


    initial begin

        $dumpfile("project11/mac_stochastic.vcd");
        $dumpvars(0, tb_mac_stochastic);

        $display("Starting stochastic rounding verification");
        $display("SHIFT=2, ACC_WIDTH=16, RES_WIDTH=8");

        reset_dut();

        // Reproducible mixed signed INT4 sequence
        check_stochastic(4'sd3, 4'sd1);
        check_stochastic(4'sd3, 4'sd1);
        check_stochastic(-4'sd3, 4'sd1);
        check_stochastic(-4'sd3, 4'sd1);
        check_stochastic(4'sd7, 4'sd7);
        check_stochastic(-4'sd8, 4'sd7);
        check_stochastic(4'sd1, -4'sd5);
        check_stochastic(-4'sd2, -4'sd3);
        check_stochastic(4'sd6, 4'sd2);
        check_stochastic(-4'sd7, 4'sd4);
        check_stochastic(4'sd5, -4'sd3);
        check_stochastic(-4'sd8, -4'sd8);
        check_stochastic(4'sd2, 4'sd3);
        check_stochastic(-4'sd4, 4'sd5);
        check_stochastic(4'sd7, -4'sd2);
        check_stochastic(-4'sd1, -4'sd7);
        check_stochastic(4'sd3, 4'sd3);
        check_stochastic(-4'sd6, 4'sd2);
        check_stochastic(4'sd4, -4'sd4);
        check_stochastic(-4'sd5, -4'sd5);
        // Additional 980 deterministic INT4 operations
        for (i = 0; i < 980; i = i + 1) begin
            check_stochastic(
                (i * 7 + 3) % 16,
                (i * 11 + 5) % 16
            );
        end
       $display("----------------------------------------");
       $display("ALL 1000 STOCHASTIC REFERENCE TESTS PASSED");
       $display("----------------------------------------");

        $finish;

    end

    initial begin
        #100000;
        $fatal(1, "Stochastic verification timeout");
    end

endmodule
