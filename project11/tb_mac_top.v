
`timescale 1ns/1ps

module tb_mac_top;

    reg clk = 0;
    reg rst_n = 0;
    reg request = 0;
    reg clear = 0;

    reg signed [3:0] operand_a = 0;
    reg signed [3:0] operand_b = 0;
    reg [1:0] rounding_mode = 0;

    wire signed [15:0] accumulator;
    wire signed [7:0] residual;
    wire signed [15:0] baseline_accumulator;

    wire busy, done, error, saturated;

    mac_top #(
        .ACC_WIDTH(16),
        .RES_WIDTH(8),
        .SHIFT(2)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .request(request),
        .clear(clear),
        .operand_a(operand_a),
        .operand_b(operand_b),
        .rounding_mode(rounding_mode),
        .accumulator(accumulator),
        .residual(residual),
        .baseline_accumulator(baseline_accumulator),
        .busy(busy),
        .done(done),
        .error(error),
        .saturated(saturated)
    );

    always #5 clk = ~clk;

    task automatic execute(
        input signed [3:0] a,
        input signed [3:0] b,
        input [1:0] mode
    );
    begin
        @(negedge clk);
        operand_a = a;
        operand_b = b;
        rounding_mode = mode;
        request = 1;

        @(negedge clk);
        request = 0;

    wait(done == 1 || error == 1);
        @(posedge clk);
        #1;
    end
    endtask

    initial begin

        $dumpfile("project11/mac_top.vcd");
        $dumpvars(0, tb_mac_top);

        $display("Starting integrated MAC tests");

        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1;

        // Positive multiplication
        execute(4'sd3, 4'sd2, 2'b00);

        if (accumulator !== 16'sd4)
            $fatal(1, "Integrated positive multiplication failed");

        // Negative multiplication with residual feedback
        execute(-4'sd3, 4'sd2, 2'b00);

        if (accumulator !== 16'sd0)
            $fatal(1, "Integrated residual feedback failed");

        // Check residual
        if (residual !== 8'sd0)
            $fatal(1, "Integrated residual value failed");

        // Check clear
        @(negedge clk);
        clear = 1;

        @(negedge clk);
        clear = 0;

        repeat (2) @(posedge clk);
        #1;

        if (accumulator !== 0 || residual !== 0)
            $fatal(1, "Integrated clear failed");

        // Check invalid rounding mode
        execute(4'sd2, 4'sd2, 2'b11);

        if (!error)
            $fatal(1, "Integrated error reporting failed");

        $display("--------------------------------");
        $display("ALL INTEGRATED MAC TESTS PASSED");
        $display("--------------------------------");

        $finish;
    end

    initial begin
        #100000;
        $fatal(1, "Integrated MAC test timeout");
    end

endmodule
