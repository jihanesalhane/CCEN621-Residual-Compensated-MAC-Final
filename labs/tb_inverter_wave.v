module tb_inverter_wave;

    reg a;
    wire y;

    inverter dut(.a(a), .y(y));

    initial begin
        $dumpfile("evidence/inverter.vcd");
        $dumpvars(0, tb_inverter_wave);

        a = 0;
        #10;

        a = 1;
        #10;

        $finish;
    end

endmodule
