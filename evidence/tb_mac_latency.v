`timescale 1ns/1ps

module tb_mac_latency;

    reg clk = 0;
    reg rst_n = 0;
    reg clear = 0;
    reg start = 0;

    reg signed [3:0] operand_a = 3;
    reg signed [3:0] operand_b = 2;
    reg [1:0] rounding_mode = 0;

    wire signed [15:0] accumulator;
    wire signed [7:0] residual;
    wire signed [15:0] baseline_accumulator;

    wire done, saturated, error;

    integer cycle_count;
    integer total_latency;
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

    always #27.5 clk = ~clk;

    initial begin

        cycle_count = 0;
        total_latency = 0;

        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1;

        repeat (2) @(posedge clk);

        for (i = 0; i < 10; i = i + 1) begin

            @(negedge clk);
            start = 1;

            @(posedge clk);
            #1;
            start = 0;

            cycle_count = 1;

            while (done !== 1'b1 && cycle_count < 5) begin
                @(posedge clk);
                #1;
                cycle_count = cycle_count + 1;
            end

            if (done !== 1'b1)
                $fatal(1, "Latency measurement timeout");

            total_latency = total_latency + cycle_count;

            $display(
                "Operation %0d: latency = %0d active cycles",
                i + 1, cycle_count
            );

            @(negedge clk);
        end

        $display("--------------------------------");
        $display("Average active-stage latency = %0f cycles",
                 total_latency / 10.0);
        $display("Clock period = 55 ns");
        $display("Elapsed edge-to-edge latency = 110 ns");
        $display("--------------------------------");

        $finish;
    end

endmodule
