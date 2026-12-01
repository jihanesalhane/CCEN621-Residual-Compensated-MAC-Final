
`default_nettype none

module mac_top #(
    parameter ACC_WIDTH = 16,
    parameter RES_WIDTH = 8,
    parameter SHIFT = 2
)(
    input wire clk,
    input wire rst_n,

    input wire request,
    input wire clear,

    input wire signed [3:0] operand_a,
    input wire signed [3:0] operand_b,

    input wire [1:0] rounding_mode,

    output wire signed [ACC_WIDTH-1:0] accumulator,
    output wire signed [RES_WIDTH-1:0] residual,

    output wire signed [ACC_WIDTH-1:0] baseline_accumulator,

    output wire busy,
    output wire done,
    output wire error,
    output wire saturated
);

    wire datapath_start;
    wire datapath_clear;
    wire datapath_done;
    wire datapath_error;

    // Controller
    mac_controller controller (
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

    // Arithmetic datapath
    mac_datapath #(
        .ACC_WIDTH(ACC_WIDTH),
        .RES_WIDTH(RES_WIDTH),
        .SHIFT(SHIFT)
    ) datapath (
        .clk(clk),
        .rst_n(rst_n),
        .clear(datapath_clear),
        .start(datapath_start),
        .operand_a(operand_a),
        .operand_b(operand_b),
        .rounding_mode(rounding_mode),
        .accumulator(accumulator),
        .residual(residual),
        .baseline_accumulator(baseline_accumulator),
        .done(datapath_done),
        .saturated(saturated),
        .error(datapath_error)
    );

endmodule

`default_nettype wire
