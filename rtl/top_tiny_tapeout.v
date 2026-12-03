`default_nettype none

// Compact ASIC/FPGA integration point selected for a Tiny Tapeout-sized run.
// The full 16->8->4 top remains available as top_coprocessor for regression.
module top_tiny_tapeout (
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
    top_coprocessor #(
        .INPUTS(8),
        .HIDDEN(4),
        .CLASSES(2),
        .HIDDEN_MULTIPLIER(32'd5220720),
        .HIDDEN_SHIFT(6'd31)
    ) core (
        .clk(clk),
        .rst_n(rst_n),
        .bus_valid(bus_valid),
        .bus_write(bus_write),
        .bus_addr(bus_addr),
        .bus_wdata(bus_wdata),
        .bus_rdata(bus_rdata),
        .bus_ready(bus_ready),
        .irq(irq),
        .busy(busy),
        .predicted_label(predicted_label)
    );
endmodule

`default_nettype wire
