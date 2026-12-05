
`default_nettype none

module mac_tt_wrapper #(
    parameter ACC_WIDTH = 16,
    parameter RES_WIDTH = 8,
    parameter SHIFT = 2
)(
    input wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input wire ena,
    input wire clk,
    input wire rst_n
);

    localparam CMD_LOAD     = 3'b001;
    localparam CMD_EXEC     = 3'b010;
    localparam CMD_ACC      = 3'b011;
    localparam CMD_RES      = 3'b100;
    localparam CMD_CLEAR    = 3'b101;
    localparam CMD_BASELINE = 3'b110;

    wire [2:0] opcode = ui_in[7:5];
    wire [1:0] mode = ui_in[4:3];
    wire packet_valid = ui_in[2];
    wire packet_start = ui_in[0];

    reg signed [3:0] operand_a;
    reg signed [3:0] operand_b;
    reg [1:0] rounding_mode;

    reg request_reg;
    reg clear_reg;

    reg [7:0] read_data;
    reg read_pending;
    (* keep = "true" *) reg read_active_data;
    (* keep = "true" *) reg read_inactive_oe;

    reg protocol_error;

    wire signed [ACC_WIDTH-1:0] accumulator;
    wire signed [RES_WIDTH-1:0] residual;
    wire signed [ACC_WIDTH-1:0] baseline_accumulator;

    wire busy;
    wire done;
    wire mac_error;
    wire saturated;

    assign uo_out = {
        3'b000,
        !busy,
        saturated,
        (mac_error | protocol_error),
        done,
        busy
    };

    assign uio_oe = read_inactive_oe ? 8'h00 : 8'hFF;
    assign uio_out = read_active_data ? read_data : 8'h00;

    mac_top #(
        .ACC_WIDTH(ACC_WIDTH),
        .RES_WIDTH(RES_WIDTH),
        .SHIFT(SHIFT)
    ) mac (
        .clk(clk),
        .rst_n(rst_n),
        .request(request_reg),
        .clear(clear_reg),
        .operand_a(operand_a),
        .operand_b(operand_b),
        .rounding_mode(rounding_mode),
        .accumulator(accumulator),
        .residual(residual),
        .baseline_accumulator(baseline_accumulator),
        .busy(busy),
        .done(done),
        .error(mac_error),
        .saturated(saturated)
    );

    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            operand_a <= 0;
            operand_b <= 0;
            rounding_mode <= 0;

            request_reg <= 0;
            clear_reg <= 0;

            read_data <= 0;
            read_pending <= 0;
            read_active_data <= 0;
            read_inactive_oe <= 1;

            protocol_error <= 0;

        end else begin

            request_reg <= 0;
            clear_reg <= 0;

            if (read_pending) begin
                read_active_data <= 1;
                read_inactive_oe <= 0;
                read_pending <= 0;
            end

            if (!ena) begin
                read_active_data <= 0;
            read_inactive_oe <= 1;
                read_pending <= 0;
            end

            else if (packet_valid) begin

                read_active_data <= 0;
            read_inactive_oe <= 1;
                read_pending <= 0;

                case (opcode)

                    CMD_LOAD: begin
                        operand_a <= $signed(uio_in[7:4]);
                        operand_b <= $signed(uio_in[3:0]);
                    end

                    CMD_EXEC: begin
                        if (packet_start && !busy) begin
                            rounding_mode <= mode;
                            request_reg <= 1;
                            protocol_error <= 0;
                        end else begin
                            protocol_error <= 1;
                        end
                    end

                    CMD_ACC: begin
                        if (uio_in[1:0] < (ACC_WIDTH+7)/8) begin
                            read_data <=
                                $unsigned(accumulator) >>
                                (8 * uio_in[1:0]);
                            read_pending <= 1;
                        end else begin
                            protocol_error <= 1;
                        end
                    end

                    CMD_BASELINE: begin
                        if (uio_in[1:0] < (ACC_WIDTH+7)/8) begin
                            read_data <=
                                $unsigned(baseline_accumulator) >>
                                (8 * uio_in[1:0]);
                            read_pending <= 1;
                        end else begin
                            protocol_error <= 1;
                        end
                    end

                    CMD_RES: begin
                        read_data <= residual;
                        read_pending <= 1;
                    end

                    CMD_CLEAR: begin
                        clear_reg <= 1;
                        protocol_error <= 0;
                    end

                    default: begin
                        protocol_error <= 1;
                    end

                endcase
            end
        end
    end

endmodule

`default_nettype wire
