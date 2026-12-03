`default_nettype none

// Signed INT8 multiply with a signed INT32 accumulator.
module mac_unit (
    input  wire signed [7:0]  a,
    input  wire signed [7:0]  b,
    input  wire signed [31:0] acc_in,
    output wire signed [31:0] acc_out
);
    wire signed [15:0] product;
    assign product = a * b;
    assign acc_out = acc_in + {{16{product[15]}}, product};
endmodule

`default_nettype wire
