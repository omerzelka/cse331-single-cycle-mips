`timescale 1ns/1ps
// adder32: 32-bit ripple-carry adder built from 32 full_adder cells (from PS3).
module adder32 (
	input [31:0] a, b,
	input cin,
	output [31:0] s,
	output cout
);

wire [32:0] carry_chain;
assign carry_chain[0] = cin;
assign cout = carry_chain[32];

genvar i;
generate
for (i = 0; i < 32; i = i + 1) begin : fa_loop
	full_adder fa(
		.a(a[i]),
		.b(b[i]),
		.cin(carry_chain[i]),
		.s(s[i]),
		.cout(carry_chain[i+1])
	);
end
endgenerate

endmodule
