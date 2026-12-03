`default_nettype none

module compute_core #(
    parameter integer INPUTS = 16,
    parameter integer HIDDEN = 8,
    parameter integer CLASSES = 4
) (
    input  wire clk,
    input  wire rst_n,
    input  wire start,
    input  wire [31:0] hidden_multiplier,
    input  wire [5:0] hidden_shift,
    input  wire [INPUTS*8-1:0] input_flat,
    input  wire [INPUTS*HIDDEN*8-1:0] w1_flat,
    input  wire [HIDDEN*32-1:0] b1_flat,
    input  wire [HIDDEN*CLASSES*8-1:0] w2_flat,
    input  wire [CLASSES*32-1:0] b2_flat,
    output reg busy,
    output reg done,
    output reg [1:0] predicted_label,
    output wire [CLASSES*32-1:0] logits_flat
);
    localparam [3:0] S_IDLE = 4'd0;
    localparam [3:0] S_H_ACC = 4'd1;
    localparam [3:0] S_H_BIAS = 4'd2;
    localparam [3:0] S_H_MULTIPLY = 4'd3;
    localparam [3:0] S_H_WRITE = 4'd4;
    localparam [3:0] S_O_ACC = 4'd5;
    localparam [3:0] S_O_FINISH = 4'd6;
    localparam [3:0] S_ARG_INIT = 4'd7;
    localparam [3:0] S_ARG_SCAN = 4'd8;

    reg [3:0] state;
    integer input_index;
    integer hidden_index;
    integer output_index;
    integer arg_index;
    reg signed [31:0] accumulator;
    reg signed [31:0] requant_value;
    reg signed [31:0] requant_scaled;
    reg signed [31:0] hidden_mem [0:HIDDEN-1];
    reg signed [31:0] logits_mem [0:CLASSES-1];
    reg signed [31:0] best_value;
    reg [1:0] best_label;
    integer i;

    wire signed [7:0] current_input = $signed(input_flat[input_index*8 +: 8]);
    // Export layout is w1[input][hidden], row-major.
    wire signed [7:0] current_w1 = $signed(w1_flat[(input_index*HIDDEN + hidden_index)*8 +: 8]);
    wire signed [31:0] current_hidden_word = hidden_mem[hidden_index];
    wire signed [7:0] current_hidden = current_hidden_word[7:0];
    // Export layout is w2[hidden][class], row-major.
    wire signed [7:0] current_w2 = $signed(w2_flat[(hidden_index*CLASSES + output_index)*8 +: 8]);
    wire signed [31:0] current_b1 = $signed(b1_flat[hidden_index*32 +: 32]);
    wire signed [31:0] current_b2 = $signed(b2_flat[output_index*32 +: 32]);

    wire signed [31:0] mac_value;
    mac_unit mac (
        .a(current_input),
        .b(current_w1),
        .acc_in(accumulator),
        .acc_out(mac_value)
    );

    wire signed [31:0] output_mac_value;
    mac_unit output_mac (
        .a(current_hidden),
        .b(current_w2),
        .acc_in(accumulator),
        .acc_out(output_mac_value)
    );

    function signed [31:0] requantize_q31;
        input signed [31:0] value;
        input [31:0] multiplier;
        input [5:0] shift;
        reg signed [63:0] magnitude;
        reg signed [63:0] rounded;
        begin
            magnitude = {{32{value[31]}}, value};
            if (value < 0)
                magnitude = -magnitude;
            magnitude = magnitude * multiplier;
            rounded = (magnitude + (64'sd1 <<< (shift - 1))) >>> shift;
            if (value < 0)
                requantize_q31 = -rounded[31:0];
            else
                requantize_q31 = rounded[31:0];
        end
    endfunction

    generate
        genvar g;
        for (g = 0; g < CLASSES; g = g + 1)
            assign logits_flat[g*32 +: 32] = logits_mem[g];
    endgenerate

    always @(posedge clk) begin
        if (!rst_n) begin
            state <= S_IDLE;
            busy <= 1'b0;
            done <= 1'b0;
            predicted_label <= 2'd0;
            input_index <= 0;
            hidden_index <= 0;
            output_index <= 0;
            arg_index <= 0;
            accumulator <= 32'sd0;
            requant_value <= 32'sd0;
            requant_scaled <= 32'sd0;
            best_value <= 32'sd0;
            best_label <= 2'd0;
            for (i = 0; i < HIDDEN; i = i + 1)
                hidden_mem[i] <= 32'sd0;
            for (i = 0; i < CLASSES; i = i + 1)
                logits_mem[i] <= 32'sd0;
        end else begin
            done <= 1'b0;
            case (state)
                S_IDLE: begin
                    busy <= 1'b0;
                    if (start) begin
                        busy <= 1'b1;
                        input_index <= 0;
                        hidden_index <= 0;
                        accumulator <= 32'sd0;
                        state <= S_H_ACC;
                    end
                end

                S_H_ACC: begin
                    accumulator <= mac_value;
                    if (input_index == INPUTS-1) begin
                        state <= S_H_BIAS;
                    end else begin
                        input_index <= input_index + 1'b1;
                    end
                end

                // Pipeline the hidden-layer post-processing. This separates
                // the bias add, 32x32 requantization and memory write/decode
                // paths so the ASIC timing path is not a single long cycle.
                S_H_BIAS: begin
                    requant_value <= accumulator + current_b1;
                    state <= S_H_MULTIPLY;
                end

                S_H_MULTIPLY: begin
                    requant_scaled <= requantize_q31(
                        requant_value, hidden_multiplier, hidden_shift);
                    state <= S_H_WRITE;
                end

                S_H_WRITE: begin
                    if (requant_scaled < 0)
                        hidden_mem[hidden_index] <= 32'sd0;
                    else if (requant_scaled > 127)
                        hidden_mem[hidden_index] <= 32'sd127;
                    else
                        hidden_mem[hidden_index] <= requant_scaled;

                    input_index <= 0;
                    accumulator <= 32'sd0;
                    if (hidden_index == HIDDEN-1) begin
                        output_index <= 0;
                        hidden_index <= 0;
                        state <= S_O_ACC;
                    end else begin
                        hidden_index <= hidden_index + 1'b1;
                        state <= S_H_ACC;
                    end
                end

                S_O_ACC: begin
                    accumulator <= output_mac_value;
                    if (hidden_index == HIDDEN-1) begin
                        state <= S_O_FINISH;
                    end else begin
                        hidden_index <= hidden_index + 1'b1;
                    end
                end

                S_O_FINISH: begin
                    logits_mem[output_index] <= accumulator + current_b2;
                    accumulator <= 32'sd0;
                    hidden_index <= 0;
                    if (output_index == CLASSES-1) begin
                        state <= S_ARG_INIT;
                    end else begin
                        output_index <= output_index + 1'b1;
                        state <= S_O_ACC;
                    end
                end

                S_ARG_INIT: begin
                    best_value <= logits_mem[0];
                    best_label <= 2'd0;
                    arg_index <= 1;
                    state <= S_ARG_SCAN;
                end

                S_ARG_SCAN: begin
                    if (logits_mem[arg_index] > best_value) begin
                        best_value <= logits_mem[arg_index];
                        best_label <= arg_index[1:0];
                    end
                    if (arg_index == CLASSES-1) begin
                        predicted_label <= (logits_mem[arg_index] > best_value)
                            ? arg_index[1:0] : best_label;
                        done <= 1'b1;
                        busy <= 1'b0;
                        state <= S_IDLE;
                    end else begin
                        arg_index <= arg_index + 1'b1;
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end
endmodule

`default_nettype wire
