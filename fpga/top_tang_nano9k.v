`default_nettype none

module top_tang_nano9k (
    input wire clk, input wire rst_n,
    input wire spi_sck, input wire spi_cs_n, input wire spi_mosi,
    output wire spi_miso, output wire irq, output wire [5:0] led
);
    wire bus_valid, bus_write, bus_ready, busy;
    wire core_irq;
    wire [15:0] bus_addr;
    wire [31:0] bus_wdata, bus_rdata;
    wire [1:0] predicted_label;

    spi_mmio_bridge spi (
        .clk(clk), .rst_n(rst_n), .spi_sck(spi_sck), .spi_cs_n(spi_cs_n),
        .spi_mosi(spi_mosi), .spi_miso(spi_miso), .bus_valid(bus_valid),
        .bus_write(bus_write), .bus_addr(bus_addr), .bus_wdata(bus_wdata),
        .bus_rdata(bus_rdata)
    );
    top_tiny_tapeout core (
        .clk(clk), .rst_n(rst_n), .bus_valid(bus_valid), .bus_write(bus_write),
        .bus_addr(bus_addr), .bus_wdata(bus_wdata), .bus_rdata(bus_rdata),
        .bus_ready(bus_ready), .irq(core_irq), .busy(busy),
        .predicted_label(predicted_label)
    );

    // The ASIC core emits a one-clock done pulse. Latch it for the MCU so an
    // interrupt is not missed by a much slower host. A new START clears it.
    reg irq_latched;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) irq_latched <= 1'b0;
        else if (bus_valid && bus_write && (bus_addr == 16'h0000) && bus_wdata[0])
            irq_latched <= 1'b0;
        else if (core_irq)
            irq_latched <= 1'b1;
    end
    assign irq = irq_latched;

    // Tang Nano LEDs are active-low.
    assign led[0] = ~predicted_label[0];
    assign led[1] = ~predicted_label[1];
    assign led[2] = ~busy;
    assign led[3] = ~irq_latched;
    assign led[5:4] = 2'b11;
endmodule

`default_nettype wire
