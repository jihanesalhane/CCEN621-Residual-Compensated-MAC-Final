
`timescale 1ns/1ps

module tb_mac_tt_wrapper;

    reg [7:0] ui_in = 0;
    reg [7:0] uio_in = 0;

    wire [7:0] uo_out;
    wire [7:0] uio_out;
    wire [7:0] uio_oe;

    reg ena = 1;
    reg clk = 0;
    reg rst_n = 0;

    mac_tt_wrapper dut (
        .ui_in(ui_in),
        .uio_in(uio_in),
        .uo_out(uo_out),
        .uio_out(uio_out),
        .uio_oe(uio_oe),
        .ena(ena),
        .clk(clk),
        .rst_n(rst_n)
    );

    always #5 clk = ~clk;

    task automatic send_packet(
        input [2:0] opcode,
        input [1:0] mode,
        input [2:0] flags,
        input [7:0] data
    );
    begin
        @(negedge clk);
        ui_in = {opcode, mode, flags};
        uio_in = data;

        @(negedge clk);
        ui_in = 0;
        uio_in = 0;
    end
    endtask

    initial begin

        $dumpfile("project11/mac_tt_wrapper.vcd");
        $dumpvars(0, tb_mac_tt_wrapper);

        $display("Starting professor-protocol wrapper tests");

        repeat (2) @(posedge clk);

        @(negedge clk);
        rst_n = 1;

        // Load A=3, B=2
        send_packet(3'b001, 2'b00, 3'b100, 8'h32);

        // Execute with truncation
        send_packet(3'b010, 2'b00, 3'b101, 8'h00);

        wait(dut.mac.done == 1'b1);
        @(negedge clk);
        #1;

        if (!uo_out[4])
            $fatal(1, "Ready status failed");

        $display("PASS: MAC execution and status");

        // Request accumulator byte 0
        send_packet(3'b011, 2'b00, 3'b100, 8'h00);

        @(posedge clk);
        #1;

        if (uio_oe !== 8'hFF)
            $fatal(1, "Readback output enable failed");

        if (uio_out !== 8'd4)
            $fatal(1, "Accumulator readback failed: %0d", uio_out);

        $display("PASS: Accumulator readback = %0d", uio_out);

        // Request residual
        send_packet(3'b100, 2'b00, 3'b100, 8'h00);

        @(posedge clk);
        #1;

        if (uio_oe !== 8'hFF)
            $fatal(1, "Residual output enable failed");

        if (uio_out !== 8'd2)
            $fatal(1, "Residual readback failed: %0d", uio_out);

        $display("PASS: Residual readback = %0d", uio_out);

        // Clear
        send_packet(3'b101, 2'b00, 3'b100, 8'h00);

        repeat (2) @(posedge clk);
        #1;

        // Request accumulator again
        send_packet(3'b011, 2'b00, 3'b100, 8'h00);

        @(posedge clk);
        #1;

        if (uio_out !== 0)
            $fatal(1, "Accumulator clear failed");

        $display("PASS: MAC clear");

        $display("----------------------------------------");
        $display("ALL PROFESSOR-PROTOCOL WRAPPER TESTS PASSED");
        $display("----------------------------------------");

        $finish;

    end

    initial begin
        #100000;
        $fatal(1, "Wrapper verification timeout");
    end

endmodule
