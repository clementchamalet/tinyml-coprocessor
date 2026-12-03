`default_nettype none

module memory_buffers #(
    parameter integer INPUTS = 16,
    parameter integer HIDDEN = 8,
    parameter integer CLASSES = 4
) (
    input  wire clk,
    input  wire rst_n,

    input  wire                     input_we,
    input  wire [$clog2(INPUTS)-1:0] input_addr,
    input  wire [7:0]               input_wdata,

    input  wire                     w1_we,
    input  wire [$clog2(INPUTS*HIDDEN)-1:0] w1_addr,
    input  wire [7:0]               w1_wdata,
    input  wire                     b1_we,
    input  wire [$clog2(HIDDEN)-1:0] b1_addr,
    input  wire [31:0]              b1_wdata,

    input  wire                     w2_we,
    input  wire [$clog2(HIDDEN*CLASSES)-1:0] w2_addr,
    input  wire [7:0]               w2_wdata,
    input  wire                     b2_we,
    input  wire [$clog2(CLASSES)-1:0] b2_addr,
    input  wire [31:0]              b2_wdata,

    output wire [INPUTS*8-1:0]      input_flat,
    output wire [INPUTS*HIDDEN*8-1:0] w1_flat,
    output wire [HIDDEN*32-1:0]      b1_flat,
    output wire [HIDDEN*CLASSES*8-1:0] w2_flat,
    output wire [CLASSES*32-1:0]     b2_flat
);
    reg signed [7:0] input_mem [0:INPUTS-1];
    reg signed [7:0] w1_mem [0:INPUTS*HIDDEN-1];
    reg signed [31:0] b1_mem [0:HIDDEN-1];
    reg signed [7:0] w2_mem [0:HIDDEN*CLASSES-1];
    reg signed [31:0] b2_mem [0:CLASSES-1];
    integer i;

    always @(posedge clk) begin
        if (!rst_n) begin
            for (i = 0; i < INPUTS; i = i + 1)
                input_mem[i] <= 8'sd0;
            for (i = 0; i < INPUTS*HIDDEN; i = i + 1)
                w1_mem[i] <= 8'sd0;
            for (i = 0; i < HIDDEN; i = i + 1)
                b1_mem[i] <= 32'sd0;
            for (i = 0; i < HIDDEN*CLASSES; i = i + 1)
                w2_mem[i] <= 8'sd0;
            for (i = 0; i < CLASSES; i = i + 1)
                b2_mem[i] <= 32'sd0;
        end else begin
            if (input_we) input_mem[input_addr] <= input_wdata;
            if (w1_we)    w1_mem[w1_addr] <= w1_wdata;
            if (b1_we)    b1_mem[b1_addr] <= b1_wdata;
            if (w2_we)    w2_mem[w2_addr] <= w2_wdata;
            if (b2_we)    b2_mem[b2_addr] <= b2_wdata;
        end
    end

    genvar g;
    generate
        for (g = 0; g < INPUTS; g = g + 1)
            assign input_flat[g*8 +: 8] = input_mem[g];
        for (g = 0; g < INPUTS*HIDDEN; g = g + 1)
            assign w1_flat[g*8 +: 8] = w1_mem[g];
        for (g = 0; g < HIDDEN; g = g + 1)
            assign b1_flat[g*32 +: 32] = b1_mem[g];
        for (g = 0; g < HIDDEN*CLASSES; g = g + 1)
            assign w2_flat[g*8 +: 8] = w2_mem[g];
        for (g = 0; g < CLASSES; g = g + 1)
            assign b2_flat[g*32 +: 32] = b2_mem[g];
    endgenerate
endmodule

`default_nettype wire
