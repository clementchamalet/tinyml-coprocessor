`default_nettype none

// Minimal memory-mapped slave. An SPI framing layer can drive the same
// one-cycle request signals in a later integration phase.
module bus_interface #(
    parameter integer INPUTS = 16,
    parameter integer HIDDEN = 8,
    parameter integer CLASSES = 4
) (
    input  wire clk,
    input  wire rst_n,
    input  wire bus_valid,
    input  wire bus_write,
    input  wire [15:0] bus_addr,
    input  wire [31:0] bus_wdata,
    output reg  [31:0] bus_rdata,
    output wire bus_ready,
    input  wire busy,
    input  wire done,
    input  wire [1:0] predicted_label,
    input  wire [CLASSES*32-1:0] logits_flat,

    output wire start_pulse,
    output wire input_we,
    output wire [$clog2(INPUTS)-1:0] input_addr,
    output wire [7:0] input_wdata,
    output wire w1_we,
    output wire [$clog2(INPUTS*HIDDEN)-1:0] w1_addr,
    output wire [7:0] w1_wdata,
    output wire b1_we,
    output wire [$clog2(HIDDEN)-1:0] b1_addr,
    output wire [31:0] b1_wdata,
    output wire w2_we,
    output wire [$clog2(HIDDEN*CLASSES)-1:0] w2_addr,
    output wire [7:0] w2_wdata,
    output wire b2_we,
    output wire [$clog2(CLASSES)-1:0] b2_addr,
    output wire [31:0] b2_wdata
);
    localparam [15:0] CTRL_BASE = 16'h0000;
    localparam [15:0] STATUS_BASE = 16'h0004;
    localparam [15:0] RESULT_BASE = 16'h0008;
    /* verilator lint_off WIDTHTRUNC */
    localparam [15:0] INPUT_BASE = 16'h0100;
    localparam [15:0] INPUT_SIZE = INPUTS;
    localparam [15:0] INPUT_END = INPUT_BASE + INPUT_SIZE;
    localparam [15:0] W1_BASE = 16'h1000;
    localparam [15:0] W1_SIZE = INPUTS*HIDDEN;
    localparam [15:0] W1_END = W1_BASE + W1_SIZE;
    localparam [15:0] B1_BASE = 16'h1100;
    localparam [15:0] B1_SIZE = HIDDEN*4;
    localparam [15:0] B1_END = B1_BASE + B1_SIZE;
    localparam [15:0] W2_BASE = 16'h1200;
    localparam [15:0] W2_SIZE = HIDDEN*CLASSES;
    localparam [15:0] W2_END = W2_BASE + W2_SIZE;
    localparam [15:0] B2_BASE = 16'h1300;
    localparam [15:0] B2_SIZE = CLASSES*4;
    localparam [15:0] B2_END = B2_BASE + B2_SIZE;
    localparam [15:0] LOGITS_BASE = 16'h2000;
    localparam [15:0] LOGITS_SIZE = CLASSES*4;
    localparam [15:0] LOGITS_END = LOGITS_BASE + LOGITS_SIZE;
    /* verilator lint_on WIDTHTRUNC */

    assign bus_ready = bus_valid;
    assign start_pulse = bus_valid && bus_write && (bus_addr == CTRL_BASE) && bus_wdata[0];
    assign input_we = bus_valid && bus_write && (bus_addr >= INPUT_BASE) && (bus_addr < INPUT_END);
    assign input_addr = bus_addr[$clog2(INPUTS)-1:0];
    assign input_wdata = bus_wdata[7:0];
    assign w1_we = bus_valid && bus_write && (bus_addr >= W1_BASE) && (bus_addr < W1_END);
    assign w1_addr = bus_addr[$clog2(INPUTS*HIDDEN)-1:0];
    assign w1_wdata = bus_wdata[7:0];
    assign b1_we = bus_valid && bus_write && (bus_addr >= B1_BASE) && (bus_addr < B1_END) && (bus_addr[1:0] == 2'b00);
    assign b1_addr = bus_addr[$clog2(HIDDEN)+1:2];
    assign b1_wdata = bus_wdata;
    assign w2_we = bus_valid && bus_write && (bus_addr >= W2_BASE) && (bus_addr < W2_END);
    assign w2_addr = bus_addr[$clog2(HIDDEN*CLASSES)-1:0];
    assign w2_wdata = bus_wdata[7:0];
    assign b2_we = bus_valid && bus_write && (bus_addr >= B2_BASE) && (bus_addr < B2_END) && (bus_addr[1:0] == 2'b00);
    assign b2_addr = bus_addr[$clog2(CLASSES)+1:2];
    assign b2_wdata = bus_wdata;

    always @(*) begin
        bus_rdata = 32'd0;
        if (bus_valid && !bus_write) begin
            if (bus_addr == STATUS_BASE)
                bus_rdata = {30'd0, done, busy};
            else if (bus_addr == RESULT_BASE)
                bus_rdata = {30'd0, predicted_label};
            else if ((bus_addr >= LOGITS_BASE) && (bus_addr < LOGITS_END))
                bus_rdata = logits_flat[bus_addr[3:2]*32 +: 32];
        end
    end

    // clk/rst_n are reserved here so the interface can gain an SPI sequencer
    // without changing the external top-level contract.
    wire unused = clk ^ rst_n;
endmodule

`default_nettype wire
