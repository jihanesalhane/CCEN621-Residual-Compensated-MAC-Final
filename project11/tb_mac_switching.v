`timescale 1ns/1ps

module tb_mac_switching #(
    parameter MODE = 0
);

    reg clk = 0;
    reg rst_n = 0;
    reg clear = 0;
    reg start = 0;

    reg signed [3:0] operand_a = 0;
    reg signed [3:0] operand_b = 0;
    reg [1:0] rounding_mode = MODE;

    wire signed [15:0] accumulator;
    wire signed [7:0] residual;
    wire signed [15:0] baseline_accumulator;

    wire done, saturated, error;

    integer fd;
    integer rc;
    integer a_value, b_value;
    integer operation_count;
    integer timeout_count;
    reg [8*100-1:0] vcd_name;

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
        operation_count = 0;

        if (!$value$plusargs("VCD=%s", vcd_name))
            $fatal(1, "Missing VCD filename");

        $dumpfile(vcd_name);
        $dumpvars(0, tb_mac_switching);

        fd = $fopen("project11/switching_operations.txt", "r");

        if (fd == 0)
            $fatal(1, "Cannot open operation sequence");

        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1;

        while (!$feof(fd)) begin
            rc = $fscanf(fd, "%d %d\n", a_value, b_value);

            if (rc == 2) begin
                @(negedge clk);

                operand_a = a_value;
                operand_b = b_value;
                rounding_mode = MODE;
                start = 1;

                @(posedge clk);
                #1;
                start = 0;

                timeout_count = 0;

                while ((done !== 1'b1) &&
                       (timeout_count < 5)) begin
                    @(posedge clk);
                    #1;
                    timeout_count = timeout_count + 1;
                end

                if (done !== 1'b1)
                    $fatal(1, "Pipeline timeout");

                if (error)
                    $fatal(1, "Unexpected MAC error");

                operation_count = operation_count + 1;

            end else if (rc != -1) begin
                $fatal(1, "Invalid operation file format");
            end
        end

        $fclose(fd);

        $display("MODE=%0d", MODE);
        $display("OPERATIONS=%0d", operation_count);
        $display("FINAL ACC=%0d", accumulator);
        $display("FINAL BASE=%0d", baseline_accumulator);
        $display("FINAL RES=%0d", residual);

        if (operation_count != 1000)
            $fatal(1, "Expected exactly 1000 operations");

        $display("SWITCHING TEST PASSED");
        $finish;
    end

    initial begin
        #500000000;
        $fatal(1, "Switching simulation timeout");
    end

endmodule
