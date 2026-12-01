
`timescale 1ns/1ps

module tb_mac_tt_wrapper_32x8;

    reg [7:0] ui_in = 0;
    reg [7:0] uio_in = 0;

    wire [7:0] uo_out;
    wire [7:0] uio_out;
    wire [7:0] uio_oe;

    reg ena = 1;
    reg clk = 0;
    reg rst_n = 0;

    mac_tt_wrapper #(
        .ACC_WIDTH(32),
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

    task automatic execute_mac;
    begin
        send_packet(3'b010, 2'b00, 3'b101, 8'h00);

        wait(dut.mac.done == 1'b1);
        @(negedge clk);
        #1;
    end
    endtask

    task automatic check_byte(
        input [1:0] index,
        input [7:0] expected
    );
    begin
        send_packet(3'b011, 2'b00, 3'b100, {6'b0,index});

        @(posedge clk);
        #1;

        if (uio_oe !== 8'hFF)
            $fatal(1, "Readback OE failed at byte %0d", index);

        if (uio_out !== expected)
            $fatal(1,
                "Byte %0d mismatch: expected %h got %h",
                index, expected, uio_out);

        $display("PASS: ACC byte %0d = %02h",
                 index, uio_out);
    end
    endtask

    initial begin

        $dumpfile("project11/mac_tt_wrapper_32x8.vcd");
        $dumpvars(0, tb_mac_tt_wrapper_32x8);

        repeat (2) @(posedge clk);

        @(negedge clk);
        rst_n = 1;

        // Load A=7, B=7
        send_packet(3'b001, 2'b00, 3'b100, 8'h77);

        // Six executions produce accumulator 292 (0x00000124)
        repeat (6)
            execute_mac();

        // Check all four accumulator bytes
        check_byte(2'd0, 8'h24);
        check_byte(2'd1, 8'h01);
        check_byte(2'd2, 8'h00);
        check_byte(2'd3, 8'h00);

        // Check residual readback
        send_packet(3'b100, 2'b00, 3'b100, 8'h00);

        @(posedge clk);
        #1;

        if (uio_out !== 8'd2)
            $fatal(1, "Residual readback failed");

        $display("PASS: Residual readback");

        // Clear accumulator
        send_packet(3'b101, 2'b00, 3'b100, 8'h00);

        repeat (2) @(posedge clk);

        check_byte(2'd0, 8'h00);
        check_byte(2'd1, 8'h00);
        check_byte(2'd2, 8'h00);
        check_byte(2'd3, 8'h00);

        $display("--------------------------------------");
        $display("ALL 32/8 WRAPPER TESTS PASSED");
        $display("--------------------------------------");

        $finish;
    end

    initial begin
        #100000;
        $fatal(1, "Wrapper test timeout");
    end

endmodule
