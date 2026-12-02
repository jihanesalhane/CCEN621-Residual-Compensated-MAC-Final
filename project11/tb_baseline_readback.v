
`timescale 1ns/1ps

module tb_baseline_readback;

    reg [7:0] ui_in = 0;
    reg [7:0] uio_in = 0;
    wire [7:0] uo_out, uio_out, uio_oe;

    reg ena = 1;
    reg clk = 0;
    reg rst_n = 0;

    mac_tt_wrapper #(
        .ACC_WIDTH(24),
        .RES_WIDTH(8),
        .SHIFT(2)
    ) dut (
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

    task send_packet(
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
        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1;

        // Load A=3, B=2
        send_packet(3'b001, 2'b00, 3'b100, 8'h32);

        // Execute truncation
        send_packet(3'b010, 2'b00, 3'b101, 8'h00);

        wait(dut.mac.done == 1'b1);
        @(negedge clk);

        // Read conventional baseline byte 0
        send_packet(3'b110, 2'b00, 3'b100, 8'h00);

        @(posedge clk);
        #1;

        if (uio_oe !== 8'hFF)
            $fatal(1, "Baseline readback enable failed");

        if (uio_out !== 8'd4)
            $fatal(1, "Baseline expected 4, got %0d", uio_out);

        $display("PASS: Baseline accumulator readback = %0d",
                 uio_out);

        $display("BASELINE READBACK TEST PASSED");
        $finish;
    end

    initial begin
        #100000;
        $fatal(1, "Test timeout");
    end

endmodule
