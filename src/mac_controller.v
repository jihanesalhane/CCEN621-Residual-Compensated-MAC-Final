
`default_nettype none

module mac_controller (
    input wire clk,
    input wire rst_n,

    input wire request,
    input wire clear,

    input wire datapath_done,
    input wire datapath_error,

    output reg datapath_start,
    output reg datapath_clear,

    output reg busy,
    output reg done,
    output reg error
);

    localparam IDLE     = 3'b000;
    localparam EXECUTE  = 3'b001;
    localparam WAIT_DP  = 3'b010;
    localparam COMPLETE = 3'b011;
    localparam ERROR_ST = 3'b100;

    reg [2:0] state;
    reg [2:0] next_state;

    // State register
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            state <= IDLE;
        else
            state <= next_state;
    end

    // Next-state logic
    always @* begin

        next_state = state;

        case (state)

            IDLE: begin
                if (request)
                    next_state = EXECUTE;
            end

            EXECUTE: begin
                next_state = WAIT_DP;
            end

            WAIT_DP: begin
                if (datapath_error)
                    next_state = ERROR_ST;
                else if (datapath_done)
                    next_state = COMPLETE;
            end

            COMPLETE: begin
                next_state = IDLE;
            end

            ERROR_ST: begin
                if (clear)
                    next_state = IDLE;
            end

            default: begin
                next_state = IDLE;
            end

        endcase

        if (clear)
            next_state = IDLE;

    end

    // Output logic
    always @* begin

        datapath_start = 0;
        datapath_clear = 0;

        busy = 0;
        done = 0;
        error = 0;

        case (state)

            IDLE: begin
                datapath_clear = clear;
            end

            EXECUTE: begin
                datapath_start = 1;
                busy = 1;
            end

            WAIT_DP: begin
                busy = 1;
            end

            COMPLETE: begin
                done = 1;
            end

            ERROR_ST: begin
                error = 1;
            end

            default: begin
                datapath_clear = 1;
            end

        endcase

        // Ensure clear reaches the datapath in every state
        if (clear) begin
            datapath_clear = 1'b1;
            datapath_start = 1'b0;
        end

    end

endmodule

`default_nettype wire
