`timescale 1ns/1ps
// full_adder: 1-bit full adder (from PS3).
module full_adder (
	input a, b, cin,
	output s, cout
);

assign s = a ^ b ^ cin;
assign cout = (a & b) | (cin & (a ^ b));

endmodule
