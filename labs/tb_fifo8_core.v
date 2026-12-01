
`timescale 1ns/1ps

module tb_fifo8_core;

    reg clk;
    reg rst_n;
    reg [7:0] din;
    reg wr_en, rd_en, clear_err;

    wire [7:0] dout;
    wire full, empty, valid, err, almost_full;

    fifo8_core #(
        .WIDTH(8),
        .DEPTH(4)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .din(din),
        .wr_en(wr_en),
        .rd_en(rd_en),
        .clear_err(clear_err),
        .dout(dout),
        .full(full),
        .empty(empty),
        .valid(valid),
        .err(err),
        .almost_full(almost_full)
    );

    always #5 clk = ~clk;

    task tick;
        input wr;
        input rd;
        input clr;
        input [7:0] data;
        begin
            @(negedge clk);
            wr_en = wr;
            rd_en = rd;
            clear_err = clr;
            din = data;
            @(posedge clk);
            #1;
        end
    endtask

    task check_read;
        input [7:0] expected;
        begin
            tick(0, 1, 0, 0);
            if (valid !== 1 || dout !== expected)
                $fatal(1, "Read mismatch: expected %h, got %h",
                       expected, dout);
        end
    endtask

    initial begin
        $dumpfile("evidence/fifo8_core.vcd");
        $dumpvars(0, tb_fifo8_core);

        clk = 0;
        rst_n = 0;
        din = 0;
        wr_en = 0;
        rd_en = 0;
        clear_err = 0;

        #12;
        rst_n = 1;
        #1;

        if (!empty || full || err)
            $fatal(1, "Reset check failed");

        tick(1,0,0,8'h80);
        tick(1,0,0,8'hFF);
        tick(1,0,0,8'h55);

        if (!almost_full)
            $fatal(1, "Almost-full check failed");

        tick(1,0,0,8'hAA);

        if (!full)
            $fatal(1, "Full check failed");

        tick(1,0,0,8'h11);

        if (!err || !full)
            $fatal(1, "Overflow check failed");

        tick(0,0,1,0);

        if (err)
            $fatal(1, "Clear-error check failed");

        tick(1,1,0,8'h33);

        if (!full)
            $fatal(1, "Simultaneous full check failed");

        if (dout !== 8'h80)
            $fatal(1, "Full simultaneous read failed");

        check_read(8'hFF);
        check_read(8'h55);
        check_read(8'hAA);
        check_read(8'h33);

        if (!empty)
            $fatal(1, "Empty check failed");

        tick(0,1,0,0);

        if (!err || !empty)
            $fatal(1, "Underflow check failed");

        tick(0,0,1,0);
        tick(1,1,0,8'h77);

        if (!err)
            $fatal(1, "Empty simultaneous error check failed");

        check_read(8'h77);

        if (!empty)
            $fatal(1, "Final empty check failed");

        $display("PASS: FIFO tests");
        $finish;
    end

endmodule
