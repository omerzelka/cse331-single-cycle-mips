`timescale 1ns/1ps
// alu: 32-bit ALU of the datapath (PS3 alu32 style); add/sub/slt/sltu use the adder32 ripple-carry adder.
module alu (
	input [31:0] a, b,
	input [3:0] alu_ctrl,
	output reg [31:0] result,
	output zero
);

wire [31:0] adder_s;
wire adder_cout;
wire overflow;
reg [31:0] adder_b;
reg adder_cin;

adder32 adder (
	.a(a),
	.b(adder_b),
	.cin(adder_cin),
	.s(adder_s),
	.cout(adder_cout)
);

assign overflow =
	(a[31] == adder_b[31]) &&
	(adder_s[31] != a[31]);

always @ (*) begin
	result = 32'd0;
	adder_b = b;
	adder_cin = 1'b0;

	case (alu_ctrl)
		4'b0000: result = a & b;
		4'b0001: result = a | b;
		4'b0010: begin
			result = adder_s;
			adder_b = b;
			adder_cin = 1'b0;
		end
		4'b0011: result = a ^ b;
		4'b0100: result = ~(a | b);
		4'b0110: begin
			result = adder_s;
			adder_b = ~b;
			adder_cin = 1'b1;
		end
		4'b0111: begin
			result = {
				{31{1'b0}},
				overflow ^ adder_s[31]
			};
			adder_b = ~b;
			adder_cin = 1'b1;
		end
		4'b1000: begin
			result = {
				{31{1'b0}},
				~adder_cout
			};
			adder_b = ~b;
			adder_cin = 1'b1;
		end
		4'b1001: result = b << a[4:0];
		4'b1010: result = b >> a[4:0];
		default: begin
			result = 32'd0;
			adder_b = b;
			adder_cin = 1'b0;
		end
	endcase
end

assign zero = (result == 32'd0);

endmodule
