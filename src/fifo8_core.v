
module fifo8_core #(
    parameter WIDTH = 8,
    parameter DEPTH = 4
)(
    input wire clk,
    input wire rst_n,
    input wire [WIDTH-1:0] din,
    input wire wr_en,
    input wire rd_en,
    input wire clear_err,

    output reg [WIDTH-1:0] dout,
    output wire full,
    output wire empty,
    output reg valid,
    output reg err,
    output wire almost_full
);

    localparam PTR_W = (DEPTH <= 1) ? 1 : $clog2(DEPTH);
    localparam CNT_W = $clog2(DEPTH + 1);

    reg [WIDTH-1:0] mem [0:DEPTH-1];
    reg [PTR_W-1:0] wr_ptr, rd_ptr;
    reg [CNT_W-1:0] count;

    wire do_read;
    wire do_write;

    assign full = (count == DEPTH);
    assign empty = (count == 0);
    assign almost_full = (count >= DEPTH-1);

    assign do_read = rd_en && !empty;
    assign do_write = wr_en && (!full || do_read);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= 0;
            rd_ptr <= 0;
            count <= 0;
            dout <= 0;
            valid <= 0;
            err <= 0;
        end else begin

            valid <= do_read;

            if (do_read) begin
                dout <= mem[rd_ptr];
                if (rd_ptr == DEPTH-1)
                    rd_ptr <= 0;
                else
                    rd_ptr <= rd_ptr + 1'b1;
            end

            if (do_write) begin
                mem[wr_ptr] <= din;
                if (wr_ptr == DEPTH-1)
                    wr_ptr <= 0;
                else
                    wr_ptr <= wr_ptr + 1'b1;
            end

            if (do_write && !do_read)
                count <= count + 1'b1;
            else if (do_read && !do_write)
                count <= count - 1'b1;

            if (clear_err)
                err <= 0;
            else if ((wr_en && full && !do_read) ||
                     (rd_en && empty))
                err <= 1;
        end
    end

endmodule
