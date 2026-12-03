`default_nettype none

module top_coprocessor #(
    parameter integer INPUTS = 16,
    parameter integer HIDDEN = 8,
    parameter integer CLASSES = 4,
    parameter [31:0] HIDDEN_MULTIPLIER = 32'd4052819,
    parameter [5:0] HIDDEN_SHIFT = 6'd31
) (
    input  wire clk,
    input  wire rst_n,
    input  wire bus_valid,
    input  wire bus_write,
    input  wire [15:0] bus_addr,
    input  wire [31:0] bus_wdata,
    output wire [31:0] bus_rdata,
    output wire bus_ready,
    output wire irq,
    output wire busy,
    output wire [1:0] predicted_label
);
    wire start_pulse;
    wire input_we, w1_we, b1_we, w2_we, b2_we;
    wire [$clog2(INPUTS)-1:0] input_addr;
    wire [$clog2(INPUTS*HIDDEN)-1:0] w1_addr;
    wire [$clog2(HIDDEN)-1:0] b1_addr;
    wire [$clog2(HIDDEN*CLASSES)-1:0] w2_addr;
    wire [$clog2(CLASSES)-1:0] b2_addr;
    wire [7:0] input_wdata, w1_wdata, w2_wdata;
    wire [31:0] b1_wdata, b2_wdata;
    wire [INPUTS*8-1:0] input_flat;
    wire [INPUTS*HIDDEN*8-1:0] w1_flat;
    wire [HIDDEN*32-1:0] b1_flat;
    wire [HIDDEN*CLASSES*8-1:0] w2_flat;
    wire [CLASSES*32-1:0] b2_flat;
    wire [CLASSES*32-1:0] logits_flat;
    wire done;

    bus_interface #(
        .INPUTS(INPUTS), .HIDDEN(HIDDEN), .CLASSES(CLASSES)
    ) bus (
        .clk(clk), .rst_n(rst_n),
        .bus_valid(bus_valid), .bus_write(bus_write),
        .bus_addr(bus_addr), .bus_wdata(bus_wdata),
        .bus_rdata(bus_rdata), .bus_ready(bus_ready),
        .busy(busy), .done(done), .predicted_label(predicted_label),
        .logits_flat(logits_flat),
        .start_pulse(start_pulse),
        .input_we(input_we), .input_addr(input_addr), .input_wdata(input_wdata),
        .w1_we(w1_we), .w1_addr(w1_addr), .w1_wdata(w1_wdata),
        .b1_we(b1_we), .b1_addr(b1_addr), .b1_wdata(b1_wdata),
        .w2_we(w2_we), .w2_addr(w2_addr), .w2_wdata(w2_wdata),
        .b2_we(b2_we), .b2_addr(b2_addr), .b2_wdata(b2_wdata)
    );

    memory_buffers #(
        .INPUTS(INPUTS), .HIDDEN(HIDDEN), .CLASSES(CLASSES)
    ) memories (
        .clk(clk), .rst_n(rst_n),
        .input_we(input_we), .input_addr(input_addr), .input_wdata(input_wdata),
        .w1_we(w1_we), .w1_addr(w1_addr), .w1_wdata(w1_wdata),
        .b1_we(b1_we), .b1_addr(b1_addr), .b1_wdata(b1_wdata),
        .w2_we(w2_we), .w2_addr(w2_addr), .w2_wdata(w2_wdata),
        .b2_we(b2_we), .b2_addr(b2_addr), .b2_wdata(b2_wdata),
        .input_flat(input_flat), .w1_flat(w1_flat), .b1_flat(b1_flat),
        .w2_flat(w2_flat), .b2_flat(b2_flat)
    );

    compute_core #(
        .INPUTS(INPUTS), .HIDDEN(HIDDEN), .CLASSES(CLASSES)
    ) core (
        .clk(clk), .rst_n(rst_n), .start(start_pulse),
        .hidden_multiplier(HIDDEN_MULTIPLIER), .hidden_shift(HIDDEN_SHIFT),
        .input_flat(input_flat), .w1_flat(w1_flat), .b1_flat(b1_flat),
        .w2_flat(w2_flat), .b2_flat(b2_flat),
        .busy(busy), .done(done), .predicted_label(predicted_label),
        .logits_flat(logits_flat)
    );

    assign irq = done;
endmodule

`default_nettype wire
