
`timescale 1ns/1ps

module tb_mac_controller;

    reg clk = 0;
    reg rst_n = 0;
    reg request = 0;
    reg clear = 0;
    reg datapath_done = 0;
    reg datapath_error = 0;

    wire datapath_start;
    wire datapath_clear;
    wire busy;
    wire done;
    wire error;

    mac_controller dut (
        .clk(clk),
        .rst_n(rst_n),
        .request(request),
        .clear(clear),
        .datapath_done(datapath_done),
        .datapath_error(datapath_error),
        .datapath_start(datapath_start),
        .datapath_clear(datapath_clear),
        .busy(busy),
        .done(done),
        .error(error)
    );

    always #5 clk = ~clk;

    initial begin

        $display("Starting MAC controller tests");

        // Reset
        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1;

        // Idle check
        #1;
        if (busy || done || error)
            $fatal(1, "FAIL: Initial idle state");

        // Start operation
        @(negedge clk);
        request = 1;

        @(negedge clk);
        request = 0;

        #1;
        if (!datapath_start || !busy)
            $fatal(1, "FAIL: Execute state");

        // Wait for datapath
        @(negedge clk);
        #1;
        if (datapath_start || !busy)
            $fatal(1, "FAIL: Wait state");

        // Complete operation
        @(negedge clk);
        datapath_done = 1;

        @(negedge clk);
        datapath_done = 0;

        #1;
        if (!done)
            $fatal(1, "FAIL: Done state");

        // Return to idle
        @(negedge clk);
        #1;
        if (busy || done)
            $fatal(1, "FAIL: Return to idle");

        // Error operation
        @(negedge clk);
        request = 1;

        @(negedge clk);
        request = 0;

        repeat (2) @(negedge clk);

        datapath_error = 1;

        @(negedge clk);
        datapath_error = 0;

        #1;
        if (!error)
            $fatal(1, "FAIL: Error state");

        // Clear error
        @(negedge clk);
        clear = 1;

        @(negedge clk);
        clear = 0;

        #1;
        if (error)
            $fatal(1, "FAIL: Error clear");

        $display("--------------------------------");
        $display("ALL MAC CONTROLLER TESTS PASSED");
        $display("--------------------------------");

        $finish;

    end

endmodule
