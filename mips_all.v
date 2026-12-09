`timescale 1ns/1ps
// CSE331 Assignment 2 - Single-Cycle MIPS Datapath: all design modules and testbenches in one file.
// Design: full_adder, adder32, alu, regfile, instr_mem, control_unit, mips_datapath
// Testbenches: tb_add ... tb_bne (15) + tb_invalid. Programs/registers are mock values written by each testbench.

// ============================================================================
// src/full_adder.v
// ============================================================================
// full_adder: 1-bit full adder (from PS3).
module full_adder (
	input a, b, cin,
	output s, cout
);

assign s = a ^ b ^ cin;
assign cout = (a & b) | (cin & (a ^ b));

endmodule

// ============================================================================
// src/adder32.v
// ============================================================================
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

// ============================================================================
// src/alu.v
// ============================================================================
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

// ============================================================================
// src/regfile.v
// ============================================================================
// regfile: 32 x 32-bit register file, two asynchronous read ports and one write port on the rising edge; $0 is always zero.
module regfile #(
    parameter WIDTH = 32,   // register width
    parameter AW    = 5     // address width (2^AW registers)
) (
    input              clk,
    input              we,      // write enable: write wd into register wa on the rising edge
    input  [AW-1:0]    ra1,     // read address 1 (rs)
    input  [AW-1:0]    ra2,     // read address 2 (rt)
    input  [AW-1:0]    wa,      // write address (rd)
    input  [WIDTH-1:0] wd,      // write data
    output [WIDTH-1:0] rd1,     // data of register ra1
    output [WIDTH-1:0] rd2      // data of register ra2
);

    reg [WIDTH-1:0] regs [0:(1<<AW)-1];

    // Asynchronous reads; register 0 always reads as zero.
    assign rd1 = (ra1 == {AW{1'b0}}) ? {WIDTH{1'b0}} : regs[ra1];
    assign rd2 = (ra2 == {AW{1'b0}}) ? {WIDTH{1'b0}} : regs[ra2];

    // Synchronous write; writes to register 0 are ignored.
    always @(posedge clk) begin
        if (we && (wa != {AW{1'b0}}))
            regs[wa] <= wd;
    end

endmodule

// ============================================================================
// src/instr_mem.v
// ============================================================================
// instr_mem: read-only, word-addressed instruction memory of 1024 words; unused words are 0 (sll $0, $0, 0 = no-op).
module instr_mem #(
    parameter WIDTH = 32,   // word width
    parameter AW    = 10    // word-address width (2^AW = 1024 words)
) (
    input  [31:0]      addr,    // byte address from the PC
    output [WIDTH-1:0] instr    // instruction word at that address
);

    reg [WIDTH-1:0] mem [0:(1<<AW)-1];

    // Zero every word (the one initialization loop the assignment allows);
    // the testbench then writes the program words directly.
    integer i;
    initial begin
        for (i = 0; i < (1<<AW); i = i + 1)
            mem[i] = {WIDTH{1'b0}};
    end

    // Word addressing: drop the two byte-offset bits of the PC.
    assign instr = mem[addr[AW+1:2]];

endmodule

// ============================================================================
// src/control_unit.v
// ============================================================================
// control_unit: decodes opcode/funct into the datapath control signals and the ALU operation.
module control_unit (
    input      [5:0] opcode,     // instr[31:26]
    input      [5:0] funct,      // instr[5:0]
    output reg       reg_write,  // 1: write the ALU result into rd on the rising edge
    output reg       shift_op,   // 1: ALU input a = {27'b0, shamt} (sll/srl); 0: a = rs
    output reg       branch_eq,  // 1: beq - take the branch when the ALU zero flag is 1
    output reg       branch_ne,  // 1: bne - take the branch when the ALU zero flag is 0
    output reg       jump_reg,   // 1: jr  - next PC = rs
    output reg [3:0] alu_ctrl    // ALU operation select (see alu.v)
);

    // Opcodes
    localparam OP_RTYPE = 6'b000000;
    localparam OP_BEQ   = 6'b000100;
    localparam OP_BNE   = 6'b000101;

    // R-type funct codes
    localparam F_SLL  = 6'b000000;
    localparam F_SRL  = 6'b000010;
    localparam F_JR   = 6'b001000;
    localparam F_ADD  = 6'b100000;
    localparam F_ADDU = 6'b100001;
    localparam F_SUB  = 6'b100010;
    localparam F_SUBU = 6'b100011;
    localparam F_AND  = 6'b100100;
    localparam F_OR   = 6'b100101;
    localparam F_XOR  = 6'b100110;
    localparam F_NOR  = 6'b100111;
    localparam F_SLT  = 6'b101010;
    localparam F_SLTU = 6'b101011;

    // ALU operations
    localparam ALU_AND  = 4'b0000;
    localparam ALU_OR   = 4'b0001;
    localparam ALU_ADD  = 4'b0010;
    localparam ALU_XOR  = 4'b0011;
    localparam ALU_NOR  = 4'b0100;
    localparam ALU_SUB  = 4'b0110;
    localparam ALU_SLT  = 4'b0111;
    localparam ALU_SLTU = 4'b1000;
    localparam ALU_SLL  = 4'b1001;
    localparam ALU_SRL  = 4'b1010;

    always @(*) begin
        // Defaults: change no state, PC advances by 4.
        // Any opcode/funct not listed below keeps these values.
        reg_write = 1'b0;
        shift_op  = 1'b0;
        branch_eq = 1'b0;
        branch_ne = 1'b0;
        jump_reg  = 1'b0;
        alu_ctrl  = ALU_ADD;

        case (opcode)
            OP_RTYPE: begin
                case (funct)
                    F_ADD, F_ADDU: begin reg_write = 1'b1; alu_ctrl = ALU_ADD;  end
                    F_SUB, F_SUBU: begin reg_write = 1'b1; alu_ctrl = ALU_SUB;  end
                    F_AND:         begin reg_write = 1'b1; alu_ctrl = ALU_AND;  end
                    F_OR:          begin reg_write = 1'b1; alu_ctrl = ALU_OR;   end
                    F_XOR:         begin reg_write = 1'b1; alu_ctrl = ALU_XOR;  end
                    F_NOR:         begin reg_write = 1'b1; alu_ctrl = ALU_NOR;  end
                    F_SLT:         begin reg_write = 1'b1; alu_ctrl = ALU_SLT;  end
                    F_SLTU:        begin reg_write = 1'b1; alu_ctrl = ALU_SLTU; end
                    F_SLL:         begin reg_write = 1'b1; alu_ctrl = ALU_SLL; shift_op = 1'b1; end
                    F_SRL:         begin reg_write = 1'b1; alu_ctrl = ALU_SRL; shift_op = 1'b1; end
                    F_JR:          begin jump_reg  = 1'b1; end   // R-type but writes no register
                    default:       begin end                     // unknown funct: no-op
                endcase
            end
            OP_BEQ:  begin branch_eq = 1'b1; alu_ctrl = ALU_SUB; end
            OP_BNE:  begin branch_ne = 1'b1; alu_ctrl = ALU_SUB; end
            default: begin end                                   // unknown opcode: no-op
        endcase
    end

endmodule

// ============================================================================
// src/mips_datapath.v
// ============================================================================
// mips_datapath: 32-bit single-cycle MIPS datapath for 12 R-type ALU instructions, jr, beq and bne.
module mips_datapath #(
    parameter WIDTH = 32
) (
    input              clk,
    input              reset,          // active-high asynchronous reset: PC <= 0
    output reg [WIDTH-1:0] pc,         // current program counter
    output [WIDTH-1:0] instr,          // instruction being executed
    output [WIDTH-1:0] alu_result,     // ALU output
    output [WIDTH-1:0] wb_data,        // value written back to the register file
    output             reg_write,      // register-file write enable (0 while in reset)
    output             branch_taken,   // 1 when beq/bne decides to branch
    output [WIDTH-1:0] next_pc         // PC value loaded on the next rising edge
);

    // ---------------- instruction fields ----------------
    wire [5:0] opcode = instr[31:26];
    wire [4:0] rs     = instr[25:21];
    wire [4:0] rt     = instr[20:16];
    wire [4:0] rd     = instr[15:11];
    wire [4:0] shamt  = instr[10:6];
    wire [5:0] funct  = instr[5:0];
    wire [15:0] imm   = instr[15:0];

    // ---------------- control signals ----------------
    wire       ctrl_reg_write;  // instruction writes rd
    wire       shift_op;        // ALU a input = shamt instead of rs
    wire       branch_eq;       // instruction is beq
    wire       branch_ne;       // instruction is bne
    wire       jump_reg;        // instruction is jr
    wire [3:0] alu_ctrl;        // ALU operation
    wire       alu_zero;        // ALU result == 0

    wire [WIDTH-1:0] rs_data, rt_data;

    // ---------------- fetch ----------------
    instr_mem imem (
        .addr  (pc),
        .instr (instr)
    );

    // ---------------- decode ----------------
    control_unit ctrl (
        .opcode    (opcode),
        .funct     (funct),
        .reg_write (ctrl_reg_write),
        .shift_op  (shift_op),
        .branch_eq (branch_eq),
        .branch_ne (branch_ne),
        .jump_reg  (jump_reg),
        .alu_ctrl  (alu_ctrl)
    );

    // No register writes while reset is held, so the instruction at address 0
    // runs exactly once, after reset is released.
    assign reg_write = ctrl_reg_write & ~reset;

    regfile rf (
        .clk (clk),
        .we  (reg_write),
        .ra1 (rs),
        .ra2 (rt),
        .wa  (rd),
        .wd  (wb_data),
        .rd1 (rs_data),
        .rd2 (rt_data)
    );

    // ---------------- execute ----------------
    wire [WIDTH-1:0] alu_a = shift_op ? {{(WIDTH-5){1'b0}}, shamt} : rs_data;

    alu alu (
        .a        (alu_a),
        .b        (rt_data),
        .alu_ctrl (alu_ctrl),
        .result   (alu_result),
        .zero     (alu_zero)
    );

    // ---------------- write-back ----------------
    // No data memory: the written value is always the ALU result.
    assign wb_data = alu_result;

    // ---------------- next PC ----------------
    wire [WIDTH-1:0] pc_plus4      = pc + 32'd4;
    wire [WIDTH-1:0] imm_ext       = {{(WIDTH-16){imm[15]}}, imm};      // sign extension
    wire [WIDTH-1:0] branch_target = pc_plus4 + {imm_ext[WIDTH-3:0], 2'b00};

    assign branch_taken = (branch_eq & alu_zero) | (branch_ne & ~alu_zero);

    assign next_pc = jump_reg     ? rs_data       :   // jr: full 32-bit rs (no alignment)
                     branch_taken ? branch_target :   // beq/bne taken
                                    pc_plus4;         // everything else

    always @(posedge clk or posedge reset) begin
        if (reset)
            pc <= {WIDTH{1'b0}};
        else
            pc <= next_pc;
    end

endmodule

// ============================================================================
// tb/tb_add.v
// ============================================================================
// tb_add: add rd, rs, rt.
module tb_add;
    reg clk = 0, reset = 1;
    wire [31:0] pc, instr, alu_result, wb_data, next_pc;
    wire reg_write, branch_taken;
    integer pass = 0, fail = 0;

    mips_datapath dut (.clk(clk), .reset(reset), .pc(pc), .instr(instr), .alu_result(alu_result),
                       .wb_data(wb_data), .reg_write(reg_write), .branch_taken(branch_taken), .next_pc(next_pc));
    always #5 clk = ~clk;

    initial begin
        #1;  // after instr_mem zeroes itself at t = 0
        // mock program
        dut.imem.mem[0] = 32'h00008020;  // 0x000: add $s0, $zero, $zero
        dut.imem.mem[1] = 32'h01098820;  // 0x004: add $s1, $t0, $t1
        dut.imem.mem[2] = 32'h014B9020;  // 0x008: add $s2, $t2, $t3
        dut.imem.mem[3] = 32'h018D9820;  // 0x00C: add $s3, $t4, $t5
        dut.imem.mem[4] = 32'h014AA020;  // 0x010: add $s4, $t2, $t2
        dut.imem.mem[5] = 32'h01094020;  // 0x014: add $t0, $t0, $t1
        dut.imem.mem[6] = 32'h01090020;  // 0x018: add $zero, $t0, $t1
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'h00000005;  // $t0
        dut.rf.regs[9] = 32'h00000007;  // $t1
        dut.rf.regs[10] = 32'hFFFFFFFD;  // $t2 = -3
        dut.rf.regs[11] = 32'h0000000A;  // $t3
        dut.rf.regs[12] = 32'h7FFFFFFF;  // $t4
        dut.rf.regs[13] = 32'h00000001;  // $t5

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) add 0 + 0
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h00000004) begin
            pass = pass + 1; $display("PASS add 0 + 0");
        end else begin
            fail = fail + 1; $display("FAIL add 0 + 0: alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 00000004)", alu_result, reg_write, next_pc);
        end

        // 2) add pos + pos (5 + 7)
        @(negedge clk);
        if (alu_result === 32'h0000000C && reg_write === 1'b1 && next_pc === 32'h00000008) begin
            pass = pass + 1; $display("PASS add pos + pos (5 + 7)");
        end else begin
            fail = fail + 1; $display("FAIL add pos + pos (5 + 7): alu_result=%h reg_write=%b next_pc=%h (expected 0000000C 1 00000008)", alu_result, reg_write, next_pc);
        end

        // 3) add neg + pos (-3 + 10)
        @(negedge clk);
        if (alu_result === 32'h00000007 && reg_write === 1'b1 && next_pc === 32'h0000000C) begin
            pass = pass + 1; $display("PASS add neg + pos (-3 + 10)");
        end else begin
            fail = fail + 1; $display("FAIL add neg + pos (-3 + 10): alu_result=%h reg_write=%b next_pc=%h (expected 00000007 1 0000000C)", alu_result, reg_write, next_pc);
        end

        // 4) add 0x7FFFFFFF + 1 wraps
        @(negedge clk);
        if (alu_result === 32'h80000000 && reg_write === 1'b1 && next_pc === 32'h00000010) begin
            pass = pass + 1; $display("PASS add 0x7FFFFFFF + 1 wraps");
        end else begin
            fail = fail + 1; $display("FAIL add 0x7FFFFFFF + 1 wraps: alu_result=%h reg_write=%b next_pc=%h (expected 80000000 1 00000010)", alu_result, reg_write, next_pc);
        end

        // 5) add neg + neg (-3 + -3)
        @(negedge clk);
        if (alu_result === 32'hFFFFFFFA && reg_write === 1'b1 && next_pc === 32'h00000014) begin
            pass = pass + 1; $display("PASS add neg + neg (-3 + -3)");
        end else begin
            fail = fail + 1; $display("FAIL add neg + neg (-3 + -3): alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFFA 1 00000014)", alu_result, reg_write, next_pc);
        end

        // 6) add rd = rs ($t0 = $t0 + $t1)
        @(negedge clk);
        if (alu_result === 32'h0000000C && reg_write === 1'b1 && next_pc === 32'h00000018) begin
            pass = pass + 1; $display("PASS add rd = rs ($t0 = $t0 + $t1)");
        end else begin
            fail = fail + 1; $display("FAIL add rd = rs ($t0 = $t0 + $t1): alu_result=%h reg_write=%b next_pc=%h (expected 0000000C 1 00000018)", alu_result, reg_write, next_pc);
        end

        // 7) add write to $0 ignored
        @(negedge clk);
        if (alu_result === 32'h00000013 && reg_write === 1'b1 && next_pc === 32'h0000001C) begin
            pass = pass + 1; $display("PASS add write to $0 ignored");
        end else begin
            fail = fail + 1; $display("FAIL add write to $0 ignored: alu_result=%h reg_write=%b next_pc=%h (expected 00000013 1 0000001C)", alu_result, reg_write, next_pc);
        end
        @(posedge clk); #1;
        if (dut.rf.regs[0] === 32'h0) begin
            pass = pass + 1; $display("PASS $0 is still 0");
        end else begin
            fail = fail + 1; $display("FAIL $0: actual %h (expected 00000000)", dut.rf.regs[0]);
        end

        $display("SUMMARY tb_add: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule

// ============================================================================
// tb/tb_addu.v
// ============================================================================
// tb_addu: addu rd, rs, rt.
module tb_addu;
    reg clk = 0, reset = 1;
    wire [31:0] pc, instr, alu_result, wb_data, next_pc;
    wire reg_write, branch_taken;
    integer pass = 0, fail = 0;

    mips_datapath dut (.clk(clk), .reset(reset), .pc(pc), .instr(instr), .alu_result(alu_result),
                       .wb_data(wb_data), .reg_write(reg_write), .branch_taken(branch_taken), .next_pc(next_pc));
    always #5 clk = ~clk;

    initial begin
        #1;  // after instr_mem zeroes itself at t = 0
        // mock program
        dut.imem.mem[0] = 32'h00008021;  // 0x000: addu $s0, $zero, $zero
        dut.imem.mem[1] = 32'h01098821;  // 0x004: addu $s1, $t0, $t1
        dut.imem.mem[2] = 32'h014B9021;  // 0x008: addu $s2, $t2, $t3
        dut.imem.mem[3] = 32'h018D9821;  // 0x00C: addu $s3, $t4, $t5
        dut.imem.mem[4] = 32'h014AA021;  // 0x010: addu $s4, $t2, $t2
        dut.imem.mem[5] = 32'h01094021;  // 0x014: addu $t0, $t0, $t1
        dut.imem.mem[6] = 32'h01090021;  // 0x018: addu $zero, $t0, $t1
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'h00000005;  // $t0
        dut.rf.regs[9] = 32'h00000007;  // $t1
        dut.rf.regs[10] = 32'hFFFFFFFD;  // $t2 = -3
        dut.rf.regs[11] = 32'h0000000A;  // $t3
        dut.rf.regs[12] = 32'h7FFFFFFF;  // $t4
        dut.rf.regs[13] = 32'h00000001;  // $t5

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) addu 0 + 0
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h00000004) begin
            pass = pass + 1; $display("PASS addu 0 + 0");
        end else begin
            fail = fail + 1; $display("FAIL addu 0 + 0: alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 00000004)", alu_result, reg_write, next_pc);
        end

        // 2) addu pos + pos (5 + 7)
        @(negedge clk);
        if (alu_result === 32'h0000000C && reg_write === 1'b1 && next_pc === 32'h00000008) begin
            pass = pass + 1; $display("PASS addu pos + pos (5 + 7)");
        end else begin
            fail = fail + 1; $display("FAIL addu pos + pos (5 + 7): alu_result=%h reg_write=%b next_pc=%h (expected 0000000C 1 00000008)", alu_result, reg_write, next_pc);
        end

        // 3) addu neg + pos (-3 + 10)
        @(negedge clk);
        if (alu_result === 32'h00000007 && reg_write === 1'b1 && next_pc === 32'h0000000C) begin
            pass = pass + 1; $display("PASS addu neg + pos (-3 + 10)");
        end else begin
            fail = fail + 1; $display("FAIL addu neg + pos (-3 + 10): alu_result=%h reg_write=%b next_pc=%h (expected 00000007 1 0000000C)", alu_result, reg_write, next_pc);
        end

        // 4) addu 0x7FFFFFFF + 1 wraps
        @(negedge clk);
        if (alu_result === 32'h80000000 && reg_write === 1'b1 && next_pc === 32'h00000010) begin
            pass = pass + 1; $display("PASS addu 0x7FFFFFFF + 1 wraps");
        end else begin
            fail = fail + 1; $display("FAIL addu 0x7FFFFFFF + 1 wraps: alu_result=%h reg_write=%b next_pc=%h (expected 80000000 1 00000010)", alu_result, reg_write, next_pc);
        end

        // 5) addu neg + neg (-3 + -3)
        @(negedge clk);
        if (alu_result === 32'hFFFFFFFA && reg_write === 1'b1 && next_pc === 32'h00000014) begin
            pass = pass + 1; $display("PASS addu neg + neg (-3 + -3)");
        end else begin
            fail = fail + 1; $display("FAIL addu neg + neg (-3 + -3): alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFFA 1 00000014)", alu_result, reg_write, next_pc);
        end

        // 6) addu rd = rs ($t0 = $t0 + $t1)
        @(negedge clk);
        if (alu_result === 32'h0000000C && reg_write === 1'b1 && next_pc === 32'h00000018) begin
            pass = pass + 1; $display("PASS addu rd = rs ($t0 = $t0 + $t1)");
        end else begin
            fail = fail + 1; $display("FAIL addu rd = rs ($t0 = $t0 + $t1): alu_result=%h reg_write=%b next_pc=%h (expected 0000000C 1 00000018)", alu_result, reg_write, next_pc);
        end

        // 7) addu write to $0 ignored
        @(negedge clk);
        if (alu_result === 32'h00000013 && reg_write === 1'b1 && next_pc === 32'h0000001C) begin
            pass = pass + 1; $display("PASS addu write to $0 ignored");
        end else begin
            fail = fail + 1; $display("FAIL addu write to $0 ignored: alu_result=%h reg_write=%b next_pc=%h (expected 00000013 1 0000001C)", alu_result, reg_write, next_pc);
        end
        @(posedge clk); #1;
        if (dut.rf.regs[0] === 32'h0) begin
            pass = pass + 1; $display("PASS $0 is still 0");
        end else begin
            fail = fail + 1; $display("FAIL $0: actual %h (expected 00000000)", dut.rf.regs[0]);
        end

        $display("SUMMARY tb_addu: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule

// ============================================================================
// tb/tb_sub.v
// ============================================================================
// tb_sub: sub rd, rs, rt.
module tb_sub;
    reg clk = 0, reset = 1;
    wire [31:0] pc, instr, alu_result, wb_data, next_pc;
    wire reg_write, branch_taken;
    integer pass = 0, fail = 0;

    mips_datapath dut (.clk(clk), .reset(reset), .pc(pc), .instr(instr), .alu_result(alu_result),
                       .wb_data(wb_data), .reg_write(reg_write), .branch_taken(branch_taken), .next_pc(next_pc));
    always #5 clk = ~clk;

    initial begin
        #1;  // after instr_mem zeroes itself at t = 0
        // mock program
        dut.imem.mem[0] = 32'h01098022;  // 0x000: sub $s0, $t0, $t1
        dut.imem.mem[1] = 32'h014B8822;  // 0x004: sub $s1, $t2, $t3
        dut.imem.mem[2] = 32'h018D9022;  // 0x008: sub $s2, $t4, $t5
        dut.imem.mem[3] = 32'h016A9822;  // 0x00C: sub $s3, $t3, $t2
        dut.imem.mem[4] = 32'h000DA022;  // 0x010: sub $s4, $zero, $t5
        dut.imem.mem[5] = 32'h016A0022;  // 0x014: sub $zero, $t3, $t2
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'h00000005;  // $t0
        dut.rf.regs[9] = 32'h00000005;  // $t1
        dut.rf.regs[10] = 32'h00000003;  // $t2
        dut.rf.regs[11] = 32'h0000000A;  // $t3
        dut.rf.regs[12] = 32'h80000000;  // $t4
        dut.rf.regs[13] = 32'h00000001;  // $t5

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) sub equal operands (5 - 5)
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h00000004) begin
            pass = pass + 1; $display("PASS sub equal operands (5 - 5)");
        end else begin
            fail = fail + 1; $display("FAIL sub equal operands (5 - 5): alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 00000004)", alu_result, reg_write, next_pc);
        end

        // 2) sub below zero (3 - 10)
        @(negedge clk);
        if (alu_result === 32'hFFFFFFF9 && reg_write === 1'b1 && next_pc === 32'h00000008) begin
            pass = pass + 1; $display("PASS sub below zero (3 - 10)");
        end else begin
            fail = fail + 1; $display("FAIL sub below zero (3 - 10): alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFF9 1 00000008)", alu_result, reg_write, next_pc);
        end

        // 3) sub 0x80000000 - 1 wraps
        @(negedge clk);
        if (alu_result === 32'h7FFFFFFF && reg_write === 1'b1 && next_pc === 32'h0000000C) begin
            pass = pass + 1; $display("PASS sub 0x80000000 - 1 wraps");
        end else begin
            fail = fail + 1; $display("FAIL sub 0x80000000 - 1 wraps: alu_result=%h reg_write=%b next_pc=%h (expected 7FFFFFFF 1 0000000C)", alu_result, reg_write, next_pc);
        end

        // 4) sub positive result (10 - 3)
        @(negedge clk);
        if (alu_result === 32'h00000007 && reg_write === 1'b1 && next_pc === 32'h00000010) begin
            pass = pass + 1; $display("PASS sub positive result (10 - 3)");
        end else begin
            fail = fail + 1; $display("FAIL sub positive result (10 - 3): alu_result=%h reg_write=%b next_pc=%h (expected 00000007 1 00000010)", alu_result, reg_write, next_pc);
        end

        // 5) sub 0 - 1
        @(negedge clk);
        if (alu_result === 32'hFFFFFFFF && reg_write === 1'b1 && next_pc === 32'h00000014) begin
            pass = pass + 1; $display("PASS sub 0 - 1");
        end else begin
            fail = fail + 1; $display("FAIL sub 0 - 1: alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFFF 1 00000014)", alu_result, reg_write, next_pc);
        end

        // 6) sub write to $0 ignored
        @(negedge clk);
        if (alu_result === 32'h00000007 && reg_write === 1'b1 && next_pc === 32'h00000018) begin
            pass = pass + 1; $display("PASS sub write to $0 ignored");
        end else begin
            fail = fail + 1; $display("FAIL sub write to $0 ignored: alu_result=%h reg_write=%b next_pc=%h (expected 00000007 1 00000018)", alu_result, reg_write, next_pc);
        end
        @(posedge clk); #1;
        if (dut.rf.regs[0] === 32'h0) begin
            pass = pass + 1; $display("PASS $0 is still 0");
        end else begin
            fail = fail + 1; $display("FAIL $0: actual %h (expected 00000000)", dut.rf.regs[0]);
        end

        $display("SUMMARY tb_sub: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule

// ============================================================================
// tb/tb_subu.v
// ============================================================================
// tb_subu: subu rd, rs, rt.
module tb_subu;
    reg clk = 0, reset = 1;
    wire [31:0] pc, instr, alu_result, wb_data, next_pc;
    wire reg_write, branch_taken;
    integer pass = 0, fail = 0;

    mips_datapath dut (.clk(clk), .reset(reset), .pc(pc), .instr(instr), .alu_result(alu_result),
                       .wb_data(wb_data), .reg_write(reg_write), .branch_taken(branch_taken), .next_pc(next_pc));
    always #5 clk = ~clk;

    initial begin
        #1;  // after instr_mem zeroes itself at t = 0
        // mock program
        dut.imem.mem[0] = 32'h01098023;  // 0x000: subu $s0, $t0, $t1
        dut.imem.mem[1] = 32'h014B8823;  // 0x004: subu $s1, $t2, $t3
        dut.imem.mem[2] = 32'h018D9023;  // 0x008: subu $s2, $t4, $t5
        dut.imem.mem[3] = 32'h016A9823;  // 0x00C: subu $s3, $t3, $t2
        dut.imem.mem[4] = 32'h000DA023;  // 0x010: subu $s4, $zero, $t5
        dut.imem.mem[5] = 32'h016A0023;  // 0x014: subu $zero, $t3, $t2
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'h00000005;  // $t0
        dut.rf.regs[9] = 32'h00000005;  // $t1
        dut.rf.regs[10] = 32'h00000003;  // $t2
        dut.rf.regs[11] = 32'h0000000A;  // $t3
        dut.rf.regs[12] = 32'h80000000;  // $t4
        dut.rf.regs[13] = 32'h00000001;  // $t5

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) subu equal operands (5 - 5)
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h00000004) begin
            pass = pass + 1; $display("PASS subu equal operands (5 - 5)");
        end else begin
            fail = fail + 1; $display("FAIL subu equal operands (5 - 5): alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 00000004)", alu_result, reg_write, next_pc);
        end

        // 2) subu below zero (3 - 10)
        @(negedge clk);
        if (alu_result === 32'hFFFFFFF9 && reg_write === 1'b1 && next_pc === 32'h00000008) begin
            pass = pass + 1; $display("PASS subu below zero (3 - 10)");
        end else begin
            fail = fail + 1; $display("FAIL subu below zero (3 - 10): alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFF9 1 00000008)", alu_result, reg_write, next_pc);
        end

        // 3) subu 0x80000000 - 1 wraps
        @(negedge clk);
        if (alu_result === 32'h7FFFFFFF && reg_write === 1'b1 && next_pc === 32'h0000000C) begin
            pass = pass + 1; $display("PASS subu 0x80000000 - 1 wraps");
        end else begin
            fail = fail + 1; $display("FAIL subu 0x80000000 - 1 wraps: alu_result=%h reg_write=%b next_pc=%h (expected 7FFFFFFF 1 0000000C)", alu_result, reg_write, next_pc);
        end

        // 4) subu positive result (10 - 3)
        @(negedge clk);
        if (alu_result === 32'h00000007 && reg_write === 1'b1 && next_pc === 32'h00000010) begin
            pass = pass + 1; $display("PASS subu positive result (10 - 3)");
        end else begin
            fail = fail + 1; $display("FAIL subu positive result (10 - 3): alu_result=%h reg_write=%b next_pc=%h (expected 00000007 1 00000010)", alu_result, reg_write, next_pc);
        end

        // 5) subu 0 - 1
        @(negedge clk);
        if (alu_result === 32'hFFFFFFFF && reg_write === 1'b1 && next_pc === 32'h00000014) begin
            pass = pass + 1; $display("PASS subu 0 - 1");
        end else begin
            fail = fail + 1; $display("FAIL subu 0 - 1: alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFFF 1 00000014)", alu_result, reg_write, next_pc);
        end

        // 6) subu write to $0 ignored
        @(negedge clk);
        if (alu_result === 32'h00000007 && reg_write === 1'b1 && next_pc === 32'h00000018) begin
            pass = pass + 1; $display("PASS subu write to $0 ignored");
        end else begin
            fail = fail + 1; $display("FAIL subu write to $0 ignored: alu_result=%h reg_write=%b next_pc=%h (expected 00000007 1 00000018)", alu_result, reg_write, next_pc);
        end
        @(posedge clk); #1;
        if (dut.rf.regs[0] === 32'h0) begin
            pass = pass + 1; $display("PASS $0 is still 0");
        end else begin
            fail = fail + 1; $display("FAIL $0: actual %h (expected 00000000)", dut.rf.regs[0]);
        end

        $display("SUMMARY tb_subu: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule

// ============================================================================
// tb/tb_and.v
// ============================================================================
// tb_and: and rd, rs, rt.
module tb_and;
    reg clk = 0, reset = 1;
    wire [31:0] pc, instr, alu_result, wb_data, next_pc;
    wire reg_write, branch_taken;
    integer pass = 0, fail = 0;

    mips_datapath dut (.clk(clk), .reset(reset), .pc(pc), .instr(instr), .alu_result(alu_result),
                       .wb_data(wb_data), .reg_write(reg_write), .branch_taken(branch_taken), .next_pc(next_pc));
    always #5 clk = ~clk;

    initial begin
        #1;  // after instr_mem zeroes itself at t = 0
        // mock program
        dut.imem.mem[0] = 32'h01088024;  // 0x000: and $s0, $t0, $t0
        dut.imem.mem[1] = 32'h01298824;  // 0x004: and $s1, $t1, $t1
        dut.imem.mem[2] = 32'h01099024;  // 0x008: and $s2, $t0, $t1
        dut.imem.mem[3] = 32'h014B9824;  // 0x00C: and $s3, $t2, $t3
        dut.imem.mem[4] = 32'h0149A024;  // 0x010: and $s4, $t2, $t1
        dut.imem.mem[5] = 32'h0168A824;  // 0x014: and $s5, $t3, $t0
        dut.imem.mem[6] = 32'h012A0024;  // 0x018: and $zero, $t1, $t2
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'h00000000;  // $t0
        dut.rf.regs[9] = 32'hFFFFFFFF;  // $t1 = -1
        dut.rf.regs[10] = 32'hAAAAAAAA;  // $t2
        dut.rf.regs[11] = 32'h55555555;  // $t3

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) and all zeros (0, 0)
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h00000004) begin
            pass = pass + 1; $display("PASS and all zeros (0, 0)");
        end else begin
            fail = fail + 1; $display("FAIL and all zeros (0, 0): alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 00000004)", alu_result, reg_write, next_pc);
        end

        // 2) and all ones (F.., F..)
        @(negedge clk);
        if (alu_result === 32'hFFFFFFFF && reg_write === 1'b1 && next_pc === 32'h00000008) begin
            pass = pass + 1; $display("PASS and all ones (F.., F..)");
        end else begin
            fail = fail + 1; $display("FAIL and all ones (F.., F..): alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFFF 1 00000008)", alu_result, reg_write, next_pc);
        end

        // 3) and zeros, ones
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h0000000C) begin
            pass = pass + 1; $display("PASS and zeros, ones");
        end else begin
            fail = fail + 1; $display("FAIL and zeros, ones: alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 0000000C)", alu_result, reg_write, next_pc);
        end

        // 4) and 0xAAAAAAAA, 0x55555555
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h00000010) begin
            pass = pass + 1; $display("PASS and 0xAAAAAAAA, 0x55555555");
        end else begin
            fail = fail + 1; $display("FAIL and 0xAAAAAAAA, 0x55555555: alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 00000010)", alu_result, reg_write, next_pc);
        end

        // 5) and 0xAAAAAAAA, 0xFFFFFFFF
        @(negedge clk);
        if (alu_result === 32'hAAAAAAAA && reg_write === 1'b1 && next_pc === 32'h00000014) begin
            pass = pass + 1; $display("PASS and 0xAAAAAAAA, 0xFFFFFFFF");
        end else begin
            fail = fail + 1; $display("FAIL and 0xAAAAAAAA, 0xFFFFFFFF: alu_result=%h reg_write=%b next_pc=%h (expected AAAAAAAA 1 00000014)", alu_result, reg_write, next_pc);
        end

        // 6) and 0x55555555, 0x00000000
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h00000018) begin
            pass = pass + 1; $display("PASS and 0x55555555, 0x00000000");
        end else begin
            fail = fail + 1; $display("FAIL and 0x55555555, 0x00000000: alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 00000018)", alu_result, reg_write, next_pc);
        end

        // 7) and write to $0 ignored
        @(negedge clk);
        if (alu_result === 32'hAAAAAAAA && reg_write === 1'b1 && next_pc === 32'h0000001C) begin
            pass = pass + 1; $display("PASS and write to $0 ignored");
        end else begin
            fail = fail + 1; $display("FAIL and write to $0 ignored: alu_result=%h reg_write=%b next_pc=%h (expected AAAAAAAA 1 0000001C)", alu_result, reg_write, next_pc);
        end
        @(posedge clk); #1;
        if (dut.rf.regs[0] === 32'h0) begin
            pass = pass + 1; $display("PASS $0 is still 0");
        end else begin
            fail = fail + 1; $display("FAIL $0: actual %h (expected 00000000)", dut.rf.regs[0]);
        end

        $display("SUMMARY tb_and: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule

// ============================================================================
// tb/tb_or.v
// ============================================================================
// tb_or: or rd, rs, rt.
module tb_or;
    reg clk = 0, reset = 1;
    wire [31:0] pc, instr, alu_result, wb_data, next_pc;
    wire reg_write, branch_taken;
    integer pass = 0, fail = 0;

    mips_datapath dut (.clk(clk), .reset(reset), .pc(pc), .instr(instr), .alu_result(alu_result),
                       .wb_data(wb_data), .reg_write(reg_write), .branch_taken(branch_taken), .next_pc(next_pc));
    always #5 clk = ~clk;

    initial begin
        #1;  // after instr_mem zeroes itself at t = 0
        // mock program
        dut.imem.mem[0] = 32'h01088025;  // 0x000: or $s0, $t0, $t0
        dut.imem.mem[1] = 32'h01298825;  // 0x004: or $s1, $t1, $t1
        dut.imem.mem[2] = 32'h01099025;  // 0x008: or $s2, $t0, $t1
        dut.imem.mem[3] = 32'h014B9825;  // 0x00C: or $s3, $t2, $t3
        dut.imem.mem[4] = 32'h0149A025;  // 0x010: or $s4, $t2, $t1
        dut.imem.mem[5] = 32'h0168A825;  // 0x014: or $s5, $t3, $t0
        dut.imem.mem[6] = 32'h012A0025;  // 0x018: or $zero, $t1, $t2
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'h00000000;  // $t0
        dut.rf.regs[9] = 32'hFFFFFFFF;  // $t1 = -1
        dut.rf.regs[10] = 32'hAAAAAAAA;  // $t2
        dut.rf.regs[11] = 32'h55555555;  // $t3

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) or all zeros (0, 0)
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h00000004) begin
            pass = pass + 1; $display("PASS or all zeros (0, 0)");
        end else begin
            fail = fail + 1; $display("FAIL or all zeros (0, 0): alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 00000004)", alu_result, reg_write, next_pc);
        end

        // 2) or all ones (F.., F..)
        @(negedge clk);
        if (alu_result === 32'hFFFFFFFF && reg_write === 1'b1 && next_pc === 32'h00000008) begin
            pass = pass + 1; $display("PASS or all ones (F.., F..)");
        end else begin
            fail = fail + 1; $display("FAIL or all ones (F.., F..): alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFFF 1 00000008)", alu_result, reg_write, next_pc);
        end

        // 3) or zeros, ones
        @(negedge clk);
        if (alu_result === 32'hFFFFFFFF && reg_write === 1'b1 && next_pc === 32'h0000000C) begin
            pass = pass + 1; $display("PASS or zeros, ones");
        end else begin
            fail = fail + 1; $display("FAIL or zeros, ones: alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFFF 1 0000000C)", alu_result, reg_write, next_pc);
        end

        // 4) or 0xAAAAAAAA, 0x55555555
        @(negedge clk);
        if (alu_result === 32'hFFFFFFFF && reg_write === 1'b1 && next_pc === 32'h00000010) begin
            pass = pass + 1; $display("PASS or 0xAAAAAAAA, 0x55555555");
        end else begin
            fail = fail + 1; $display("FAIL or 0xAAAAAAAA, 0x55555555: alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFFF 1 00000010)", alu_result, reg_write, next_pc);
        end

        // 5) or 0xAAAAAAAA, 0xFFFFFFFF
        @(negedge clk);
        if (alu_result === 32'hFFFFFFFF && reg_write === 1'b1 && next_pc === 32'h00000014) begin
            pass = pass + 1; $display("PASS or 0xAAAAAAAA, 0xFFFFFFFF");
        end else begin
            fail = fail + 1; $display("FAIL or 0xAAAAAAAA, 0xFFFFFFFF: alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFFF 1 00000014)", alu_result, reg_write, next_pc);
        end

        // 6) or 0x55555555, 0x00000000
        @(negedge clk);
        if (alu_result === 32'h55555555 && reg_write === 1'b1 && next_pc === 32'h00000018) begin
            pass = pass + 1; $display("PASS or 0x55555555, 0x00000000");
        end else begin
            fail = fail + 1; $display("FAIL or 0x55555555, 0x00000000: alu_result=%h reg_write=%b next_pc=%h (expected 55555555 1 00000018)", alu_result, reg_write, next_pc);
        end

        // 7) or write to $0 ignored
        @(negedge clk);
        if (alu_result === 32'hFFFFFFFF && reg_write === 1'b1 && next_pc === 32'h0000001C) begin
            pass = pass + 1; $display("PASS or write to $0 ignored");
        end else begin
            fail = fail + 1; $display("FAIL or write to $0 ignored: alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFFF 1 0000001C)", alu_result, reg_write, next_pc);
        end
        @(posedge clk); #1;
        if (dut.rf.regs[0] === 32'h0) begin
            pass = pass + 1; $display("PASS $0 is still 0");
        end else begin
            fail = fail + 1; $display("FAIL $0: actual %h (expected 00000000)", dut.rf.regs[0]);
        end

        $display("SUMMARY tb_or: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule

// ============================================================================
// tb/tb_xor.v
// ============================================================================
// tb_xor: xor rd, rs, rt.
module tb_xor;
    reg clk = 0, reset = 1;
    wire [31:0] pc, instr, alu_result, wb_data, next_pc;
    wire reg_write, branch_taken;
    integer pass = 0, fail = 0;

    mips_datapath dut (.clk(clk), .reset(reset), .pc(pc), .instr(instr), .alu_result(alu_result),
                       .wb_data(wb_data), .reg_write(reg_write), .branch_taken(branch_taken), .next_pc(next_pc));
    always #5 clk = ~clk;

    initial begin
        #1;  // after instr_mem zeroes itself at t = 0
        // mock program
        dut.imem.mem[0] = 32'h01088026;  // 0x000: xor $s0, $t0, $t0
        dut.imem.mem[1] = 32'h01298826;  // 0x004: xor $s1, $t1, $t1
        dut.imem.mem[2] = 32'h01099026;  // 0x008: xor $s2, $t0, $t1
        dut.imem.mem[3] = 32'h014B9826;  // 0x00C: xor $s3, $t2, $t3
        dut.imem.mem[4] = 32'h0149A026;  // 0x010: xor $s4, $t2, $t1
        dut.imem.mem[5] = 32'h0168A826;  // 0x014: xor $s5, $t3, $t0
        dut.imem.mem[6] = 32'h012A0026;  // 0x018: xor $zero, $t1, $t2
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'h00000000;  // $t0
        dut.rf.regs[9] = 32'hFFFFFFFF;  // $t1 = -1
        dut.rf.regs[10] = 32'hAAAAAAAA;  // $t2
        dut.rf.regs[11] = 32'h55555555;  // $t3

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) xor all zeros (0, 0)
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h00000004) begin
            pass = pass + 1; $display("PASS xor all zeros (0, 0)");
        end else begin
            fail = fail + 1; $display("FAIL xor all zeros (0, 0): alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 00000004)", alu_result, reg_write, next_pc);
        end

        // 2) xor all ones (F.., F..)
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h00000008) begin
            pass = pass + 1; $display("PASS xor all ones (F.., F..)");
        end else begin
            fail = fail + 1; $display("FAIL xor all ones (F.., F..): alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 00000008)", alu_result, reg_write, next_pc);
        end

        // 3) xor zeros, ones
        @(negedge clk);
        if (alu_result === 32'hFFFFFFFF && reg_write === 1'b1 && next_pc === 32'h0000000C) begin
            pass = pass + 1; $display("PASS xor zeros, ones");
        end else begin
            fail = fail + 1; $display("FAIL xor zeros, ones: alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFFF 1 0000000C)", alu_result, reg_write, next_pc);
        end

        // 4) xor 0xAAAAAAAA, 0x55555555
        @(negedge clk);
        if (alu_result === 32'hFFFFFFFF && reg_write === 1'b1 && next_pc === 32'h00000010) begin
            pass = pass + 1; $display("PASS xor 0xAAAAAAAA, 0x55555555");
        end else begin
            fail = fail + 1; $display("FAIL xor 0xAAAAAAAA, 0x55555555: alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFFF 1 00000010)", alu_result, reg_write, next_pc);
        end

        // 5) xor 0xAAAAAAAA, 0xFFFFFFFF
        @(negedge clk);
        if (alu_result === 32'h55555555 && reg_write === 1'b1 && next_pc === 32'h00000014) begin
            pass = pass + 1; $display("PASS xor 0xAAAAAAAA, 0xFFFFFFFF");
        end else begin
            fail = fail + 1; $display("FAIL xor 0xAAAAAAAA, 0xFFFFFFFF: alu_result=%h reg_write=%b next_pc=%h (expected 55555555 1 00000014)", alu_result, reg_write, next_pc);
        end

        // 6) xor 0x55555555, 0x00000000
        @(negedge clk);
        if (alu_result === 32'h55555555 && reg_write === 1'b1 && next_pc === 32'h00000018) begin
            pass = pass + 1; $display("PASS xor 0x55555555, 0x00000000");
        end else begin
            fail = fail + 1; $display("FAIL xor 0x55555555, 0x00000000: alu_result=%h reg_write=%b next_pc=%h (expected 55555555 1 00000018)", alu_result, reg_write, next_pc);
        end

        // 7) xor write to $0 ignored
        @(negedge clk);
        if (alu_result === 32'h55555555 && reg_write === 1'b1 && next_pc === 32'h0000001C) begin
            pass = pass + 1; $display("PASS xor write to $0 ignored");
        end else begin
            fail = fail + 1; $display("FAIL xor write to $0 ignored: alu_result=%h reg_write=%b next_pc=%h (expected 55555555 1 0000001C)", alu_result, reg_write, next_pc);
        end
        @(posedge clk); #1;
        if (dut.rf.regs[0] === 32'h0) begin
            pass = pass + 1; $display("PASS $0 is still 0");
        end else begin
            fail = fail + 1; $display("FAIL $0: actual %h (expected 00000000)", dut.rf.regs[0]);
        end

        $display("SUMMARY tb_xor: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule

// ============================================================================
// tb/tb_nor.v
// ============================================================================
// tb_nor: nor rd, rs, rt.
module tb_nor;
    reg clk = 0, reset = 1;
    wire [31:0] pc, instr, alu_result, wb_data, next_pc;
    wire reg_write, branch_taken;
    integer pass = 0, fail = 0;

    mips_datapath dut (.clk(clk), .reset(reset), .pc(pc), .instr(instr), .alu_result(alu_result),
                       .wb_data(wb_data), .reg_write(reg_write), .branch_taken(branch_taken), .next_pc(next_pc));
    always #5 clk = ~clk;

    initial begin
        #1;  // after instr_mem zeroes itself at t = 0
        // mock program
        dut.imem.mem[0] = 32'h01088027;  // 0x000: nor $s0, $t0, $t0
        dut.imem.mem[1] = 32'h01298827;  // 0x004: nor $s1, $t1, $t1
        dut.imem.mem[2] = 32'h014B9027;  // 0x008: nor $s2, $t2, $t3
        dut.imem.mem[3] = 32'h01489827;  // 0x00C: nor $s3, $t2, $t0
        dut.imem.mem[4] = 32'h0168A027;  // 0x010: nor $s4, $t3, $t0
        dut.imem.mem[5] = 32'h01080027;  // 0x014: nor $zero, $t0, $t0
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'h00000000;  // $t0
        dut.rf.regs[9] = 32'hFFFFFFFF;  // $t1 = -1
        dut.rf.regs[10] = 32'hAAAAAAAA;  // $t2
        dut.rf.regs[11] = 32'h55555555;  // $t3

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) nor 0, 0 gives 0xFFFFFFFF
        @(negedge clk);
        if (alu_result === 32'hFFFFFFFF && reg_write === 1'b1 && next_pc === 32'h00000004) begin
            pass = pass + 1; $display("PASS nor 0, 0 gives 0xFFFFFFFF");
        end else begin
            fail = fail + 1; $display("FAIL nor 0, 0 gives 0xFFFFFFFF: alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFFF 1 00000004)", alu_result, reg_write, next_pc);
        end

        // 2) nor all ones gives 0
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h00000008) begin
            pass = pass + 1; $display("PASS nor all ones gives 0");
        end else begin
            fail = fail + 1; $display("FAIL nor all ones gives 0: alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 00000008)", alu_result, reg_write, next_pc);
        end

        // 3) nor 0xAAAAAAAA, 0x55555555
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h0000000C) begin
            pass = pass + 1; $display("PASS nor 0xAAAAAAAA, 0x55555555");
        end else begin
            fail = fail + 1; $display("FAIL nor 0xAAAAAAAA, 0x55555555: alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 0000000C)", alu_result, reg_write, next_pc);
        end

        // 4) nor 0xAAAAAAAA, 0
        @(negedge clk);
        if (alu_result === 32'h55555555 && reg_write === 1'b1 && next_pc === 32'h00000010) begin
            pass = pass + 1; $display("PASS nor 0xAAAAAAAA, 0");
        end else begin
            fail = fail + 1; $display("FAIL nor 0xAAAAAAAA, 0: alu_result=%h reg_write=%b next_pc=%h (expected 55555555 1 00000010)", alu_result, reg_write, next_pc);
        end

        // 5) nor 0x55555555, 0
        @(negedge clk);
        if (alu_result === 32'hAAAAAAAA && reg_write === 1'b1 && next_pc === 32'h00000014) begin
            pass = pass + 1; $display("PASS nor 0x55555555, 0");
        end else begin
            fail = fail + 1; $display("FAIL nor 0x55555555, 0: alu_result=%h reg_write=%b next_pc=%h (expected AAAAAAAA 1 00000014)", alu_result, reg_write, next_pc);
        end

        // 6) nor write to $0 ignored
        @(negedge clk);
        if (alu_result === 32'hFFFFFFFF && reg_write === 1'b1 && next_pc === 32'h00000018) begin
            pass = pass + 1; $display("PASS nor write to $0 ignored");
        end else begin
            fail = fail + 1; $display("FAIL nor write to $0 ignored: alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFFF 1 00000018)", alu_result, reg_write, next_pc);
        end
        @(posedge clk); #1;
        if (dut.rf.regs[0] === 32'h0) begin
            pass = pass + 1; $display("PASS $0 is still 0");
        end else begin
            fail = fail + 1; $display("FAIL $0: actual %h (expected 00000000)", dut.rf.regs[0]);
        end

        $display("SUMMARY tb_nor: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule

// ============================================================================
// tb/tb_slt.v
// ============================================================================
// tb_slt: slt rd, rs, rt.
module tb_slt;
    reg clk = 0, reset = 1;
    wire [31:0] pc, instr, alu_result, wb_data, next_pc;
    wire reg_write, branch_taken;
    integer pass = 0, fail = 0;

    mips_datapath dut (.clk(clk), .reset(reset), .pc(pc), .instr(instr), .alu_result(alu_result),
                       .wb_data(wb_data), .reg_write(reg_write), .branch_taken(branch_taken), .next_pc(next_pc));
    always #5 clk = ~clk;

    initial begin
        #1;  // after instr_mem zeroes itself at t = 0
        // mock program
        dut.imem.mem[0] = 32'h0109802A;  // 0x000: slt $s0, $t0, $t1
        dut.imem.mem[1] = 32'h0128882A;  // 0x004: slt $s1, $t1, $t0
        dut.imem.mem[2] = 32'h0129902A;  // 0x008: slt $s2, $t1, $t1
        dut.imem.mem[3] = 32'h014B982A;  // 0x00C: slt $s3, $t2, $t3
        dut.imem.mem[4] = 32'h016AA02A;  // 0x010: slt $s4, $t3, $t2
        dut.imem.mem[5] = 32'h0109002A;  // 0x014: slt $zero, $t0, $t1
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'hFFFFFFFF;  // $t0 = -1
        dut.rf.regs[9] = 32'h00000001;  // $t1
        dut.rf.regs[10] = 32'h80000000;  // $t2
        dut.rf.regs[11] = 32'h7FFFFFFF;  // $t3

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) slt -1 < 1 gives 1
        @(negedge clk);
        if (alu_result === 32'h00000001 && reg_write === 1'b1 && next_pc === 32'h00000004) begin
            pass = pass + 1; $display("PASS slt -1 < 1 gives 1");
        end else begin
            fail = fail + 1; $display("FAIL slt -1 < 1 gives 1: alu_result=%h reg_write=%b next_pc=%h (expected 00000001 1 00000004)", alu_result, reg_write, next_pc);
        end

        // 2) slt 1 < -1 gives 0
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h00000008) begin
            pass = pass + 1; $display("PASS slt 1 < -1 gives 0");
        end else begin
            fail = fail + 1; $display("FAIL slt 1 < -1 gives 0: alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 00000008)", alu_result, reg_write, next_pc);
        end

        // 3) slt equal (1, 1) gives 0
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h0000000C) begin
            pass = pass + 1; $display("PASS slt equal (1, 1) gives 0");
        end else begin
            fail = fail + 1; $display("FAIL slt equal (1, 1) gives 0: alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 0000000C)", alu_result, reg_write, next_pc);
        end

        // 4) slt 0x80000000 < 0x7FFFFFFF gives 1
        @(negedge clk);
        if (alu_result === 32'h00000001 && reg_write === 1'b1 && next_pc === 32'h00000010) begin
            pass = pass + 1; $display("PASS slt 0x80000000 < 0x7FFFFFFF gives 1");
        end else begin
            fail = fail + 1; $display("FAIL slt 0x80000000 < 0x7FFFFFFF gives 1: alu_result=%h reg_write=%b next_pc=%h (expected 00000001 1 00000010)", alu_result, reg_write, next_pc);
        end

        // 5) slt 0x7FFFFFFF < 0x80000000 gives 0
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h00000014) begin
            pass = pass + 1; $display("PASS slt 0x7FFFFFFF < 0x80000000 gives 0");
        end else begin
            fail = fail + 1; $display("FAIL slt 0x7FFFFFFF < 0x80000000 gives 0: alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 00000014)", alu_result, reg_write, next_pc);
        end

        // 6) slt write to $0 ignored
        @(negedge clk);
        if (alu_result === 32'h00000001 && reg_write === 1'b1 && next_pc === 32'h00000018) begin
            pass = pass + 1; $display("PASS slt write to $0 ignored");
        end else begin
            fail = fail + 1; $display("FAIL slt write to $0 ignored: alu_result=%h reg_write=%b next_pc=%h (expected 00000001 1 00000018)", alu_result, reg_write, next_pc);
        end
        @(posedge clk); #1;
        if (dut.rf.regs[0] === 32'h0) begin
            pass = pass + 1; $display("PASS $0 is still 0");
        end else begin
            fail = fail + 1; $display("FAIL $0: actual %h (expected 00000000)", dut.rf.regs[0]);
        end

        $display("SUMMARY tb_slt: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule

// ============================================================================
// tb/tb_sltu.v
// ============================================================================
// tb_sltu: sltu rd, rs, rt.
module tb_sltu;
    reg clk = 0, reset = 1;
    wire [31:0] pc, instr, alu_result, wb_data, next_pc;
    wire reg_write, branch_taken;
    integer pass = 0, fail = 0;

    mips_datapath dut (.clk(clk), .reset(reset), .pc(pc), .instr(instr), .alu_result(alu_result),
                       .wb_data(wb_data), .reg_write(reg_write), .branch_taken(branch_taken), .next_pc(next_pc));
    always #5 clk = ~clk;

    initial begin
        #1;  // after instr_mem zeroes itself at t = 0
        // mock program
        dut.imem.mem[0] = 32'h0109802B;  // 0x000: sltu $s0, $t0, $t1
        dut.imem.mem[1] = 32'h0128882B;  // 0x004: sltu $s1, $t1, $t0
        dut.imem.mem[2] = 32'h0129902B;  // 0x008: sltu $s2, $t1, $t1
        dut.imem.mem[3] = 32'h014B982B;  // 0x00C: sltu $s3, $t2, $t3
        dut.imem.mem[4] = 32'h016AA02B;  // 0x010: sltu $s4, $t3, $t2
        dut.imem.mem[5] = 32'h0128002B;  // 0x014: sltu $zero, $t1, $t0
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'hFFFFFFFF;  // $t0 = -1
        dut.rf.regs[9] = 32'h00000001;  // $t1
        dut.rf.regs[10] = 32'h80000000;  // $t2
        dut.rf.regs[11] = 32'h7FFFFFFF;  // $t3

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) sltu 0xFFFFFFFF < 1 gives 0
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h00000004) begin
            pass = pass + 1; $display("PASS sltu 0xFFFFFFFF < 1 gives 0");
        end else begin
            fail = fail + 1; $display("FAIL sltu 0xFFFFFFFF < 1 gives 0: alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 00000004)", alu_result, reg_write, next_pc);
        end

        // 2) sltu 1 < 0xFFFFFFFF gives 1
        @(negedge clk);
        if (alu_result === 32'h00000001 && reg_write === 1'b1 && next_pc === 32'h00000008) begin
            pass = pass + 1; $display("PASS sltu 1 < 0xFFFFFFFF gives 1");
        end else begin
            fail = fail + 1; $display("FAIL sltu 1 < 0xFFFFFFFF gives 1: alu_result=%h reg_write=%b next_pc=%h (expected 00000001 1 00000008)", alu_result, reg_write, next_pc);
        end

        // 3) sltu equal (1, 1) gives 0
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h0000000C) begin
            pass = pass + 1; $display("PASS sltu equal (1, 1) gives 0");
        end else begin
            fail = fail + 1; $display("FAIL sltu equal (1, 1) gives 0: alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 0000000C)", alu_result, reg_write, next_pc);
        end

        // 4) sltu 0x80000000 < 0x7FFFFFFF gives 0
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h00000010) begin
            pass = pass + 1; $display("PASS sltu 0x80000000 < 0x7FFFFFFF gives 0");
        end else begin
            fail = fail + 1; $display("FAIL sltu 0x80000000 < 0x7FFFFFFF gives 0: alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 00000010)", alu_result, reg_write, next_pc);
        end

        // 5) sltu 0x7FFFFFFF < 0x80000000 gives 1
        @(negedge clk);
        if (alu_result === 32'h00000001 && reg_write === 1'b1 && next_pc === 32'h00000014) begin
            pass = pass + 1; $display("PASS sltu 0x7FFFFFFF < 0x80000000 gives 1");
        end else begin
            fail = fail + 1; $display("FAIL sltu 0x7FFFFFFF < 0x80000000 gives 1: alu_result=%h reg_write=%b next_pc=%h (expected 00000001 1 00000014)", alu_result, reg_write, next_pc);
        end

        // 6) sltu write to $0 ignored
        @(negedge clk);
        if (alu_result === 32'h00000001 && reg_write === 1'b1 && next_pc === 32'h00000018) begin
            pass = pass + 1; $display("PASS sltu write to $0 ignored");
        end else begin
            fail = fail + 1; $display("FAIL sltu write to $0 ignored: alu_result=%h reg_write=%b next_pc=%h (expected 00000001 1 00000018)", alu_result, reg_write, next_pc);
        end
        @(posedge clk); #1;
        if (dut.rf.regs[0] === 32'h0) begin
            pass = pass + 1; $display("PASS $0 is still 0");
        end else begin
            fail = fail + 1; $display("FAIL $0: actual %h (expected 00000000)", dut.rf.regs[0]);
        end

        $display("SUMMARY tb_sltu: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule

// ============================================================================
// tb/tb_sll.v
// ============================================================================
// tb_sll: sll rd, rt, shamt.
module tb_sll;
    reg clk = 0, reset = 1;
    wire [31:0] pc, instr, alu_result, wb_data, next_pc;
    wire reg_write, branch_taken;
    integer pass = 0, fail = 0;

    mips_datapath dut (.clk(clk), .reset(reset), .pc(pc), .instr(instr), .alu_result(alu_result),
                       .wb_data(wb_data), .reg_write(reg_write), .branch_taken(branch_taken), .next_pc(next_pc));
    always #5 clk = ~clk;

    initial begin
        #1;  // after instr_mem zeroes itself at t = 0
        // mock program
        dut.imem.mem[0] = 32'h000A8000;  // 0x000: sll $s0, $t2, 0
        dut.imem.mem[1] = 32'h00088840;  // 0x004: sll $s1, $t0, 1
        dut.imem.mem[2] = 32'h000897C0;  // 0x008: sll $s2, $t0, 31
        dut.imem.mem[3] = 32'h00099840;  // 0x00C: sll $s3, $t1, 1
        dut.imem.mem[4] = 32'h000AA100;  // 0x010: sll $s4, $t2, 4
        dut.imem.mem[5] = 32'h000A0100;  // 0x014: sll $zero, $t2, 4
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'h00000001;  // $t0
        dut.rf.regs[9] = 32'h80000001;  // $t1
        dut.rf.regs[10] = 32'h12345678;  // $t2

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) sll shamt 0
        @(negedge clk);
        if (alu_result === 32'h12345678 && reg_write === 1'b1 && next_pc === 32'h00000004) begin
            pass = pass + 1; $display("PASS sll shamt 0");
        end else begin
            fail = fail + 1; $display("FAIL sll shamt 0: alu_result=%h reg_write=%b next_pc=%h (expected 12345678 1 00000004)", alu_result, reg_write, next_pc);
        end

        // 2) sll shamt 1 (1 << 1)
        @(negedge clk);
        if (alu_result === 32'h00000002 && reg_write === 1'b1 && next_pc === 32'h00000008) begin
            pass = pass + 1; $display("PASS sll shamt 1 (1 << 1)");
        end else begin
            fail = fail + 1; $display("FAIL sll shamt 1 (1 << 1): alu_result=%h reg_write=%b next_pc=%h (expected 00000002 1 00000008)", alu_result, reg_write, next_pc);
        end

        // 3) sll shamt 31 (1 << 31)
        @(negedge clk);
        if (alu_result === 32'h80000000 && reg_write === 1'b1 && next_pc === 32'h0000000C) begin
            pass = pass + 1; $display("PASS sll shamt 31 (1 << 31)");
        end else begin
            fail = fail + 1; $display("FAIL sll shamt 31 (1 << 31): alu_result=%h reg_write=%b next_pc=%h (expected 80000000 1 0000000C)", alu_result, reg_write, next_pc);
        end

        // 4) sll top bit shifted out
        @(negedge clk);
        if (alu_result === 32'h00000002 && reg_write === 1'b1 && next_pc === 32'h00000010) begin
            pass = pass + 1; $display("PASS sll top bit shifted out");
        end else begin
            fail = fail + 1; $display("FAIL sll top bit shifted out: alu_result=%h reg_write=%b next_pc=%h (expected 00000002 1 00000010)", alu_result, reg_write, next_pc);
        end

        // 5) sll 0x12345678 << 4
        @(negedge clk);
        if (alu_result === 32'h23456780 && reg_write === 1'b1 && next_pc === 32'h00000014) begin
            pass = pass + 1; $display("PASS sll 0x12345678 << 4");
        end else begin
            fail = fail + 1; $display("FAIL sll 0x12345678 << 4: alu_result=%h reg_write=%b next_pc=%h (expected 23456780 1 00000014)", alu_result, reg_write, next_pc);
        end

        // 6) sll write to $0 ignored
        @(negedge clk);
        if (alu_result === 32'h23456780 && reg_write === 1'b1 && next_pc === 32'h00000018) begin
            pass = pass + 1; $display("PASS sll write to $0 ignored");
        end else begin
            fail = fail + 1; $display("FAIL sll write to $0 ignored: alu_result=%h reg_write=%b next_pc=%h (expected 23456780 1 00000018)", alu_result, reg_write, next_pc);
        end
        @(posedge clk); #1;
        if (dut.rf.regs[0] === 32'h0) begin
            pass = pass + 1; $display("PASS $0 is still 0");
        end else begin
            fail = fail + 1; $display("FAIL $0: actual %h (expected 00000000)", dut.rf.regs[0]);
        end

        $display("SUMMARY tb_sll: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule

// ============================================================================
// tb/tb_srl.v
// ============================================================================
// tb_srl: srl rd, rt, shamt.
module tb_srl;
    reg clk = 0, reset = 1;
    wire [31:0] pc, instr, alu_result, wb_data, next_pc;
    wire reg_write, branch_taken;
    integer pass = 0, fail = 0;

    mips_datapath dut (.clk(clk), .reset(reset), .pc(pc), .instr(instr), .alu_result(alu_result),
                       .wb_data(wb_data), .reg_write(reg_write), .branch_taken(branch_taken), .next_pc(next_pc));
    always #5 clk = ~clk;

    initial begin
        #1;  // after instr_mem zeroes itself at t = 0
        // mock program
        dut.imem.mem[0] = 32'h000A8002;  // 0x000: srl $s0, $t2, 0
        dut.imem.mem[1] = 32'h00088842;  // 0x004: srl $s1, $t0, 1
        dut.imem.mem[2] = 32'h000897C2;  // 0x008: srl $s2, $t0, 31
        dut.imem.mem[3] = 32'h00099842;  // 0x00C: srl $s3, $t1, 1
        dut.imem.mem[4] = 32'h0009A7C2;  // 0x010: srl $s4, $t1, 31
        dut.imem.mem[5] = 32'h000AA902;  // 0x014: srl $s5, $t2, 4
        dut.imem.mem[6] = 32'h00090042;  // 0x018: srl $zero, $t1, 1
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'h80000000;  // $t0
        dut.rf.regs[9] = 32'hFFFFFFFF;  // $t1 = -1
        dut.rf.regs[10] = 32'h12345678;  // $t2

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) srl shamt 0
        @(negedge clk);
        if (alu_result === 32'h12345678 && reg_write === 1'b1 && next_pc === 32'h00000004) begin
            pass = pass + 1; $display("PASS srl shamt 0");
        end else begin
            fail = fail + 1; $display("FAIL srl shamt 0: alu_result=%h reg_write=%b next_pc=%h (expected 12345678 1 00000004)", alu_result, reg_write, next_pc);
        end

        // 2) srl shamt 1 inserts zero (0x8..)
        @(negedge clk);
        if (alu_result === 32'h40000000 && reg_write === 1'b1 && next_pc === 32'h00000008) begin
            pass = pass + 1; $display("PASS srl shamt 1 inserts zero (0x8..)");
        end else begin
            fail = fail + 1; $display("FAIL srl shamt 1 inserts zero (0x8..): alu_result=%h reg_write=%b next_pc=%h (expected 40000000 1 00000008)", alu_result, reg_write, next_pc);
        end

        // 3) srl shamt 31 (0x80000000)
        @(negedge clk);
        if (alu_result === 32'h00000001 && reg_write === 1'b1 && next_pc === 32'h0000000C) begin
            pass = pass + 1; $display("PASS srl shamt 31 (0x80000000)");
        end else begin
            fail = fail + 1; $display("FAIL srl shamt 31 (0x80000000): alu_result=%h reg_write=%b next_pc=%h (expected 00000001 1 0000000C)", alu_result, reg_write, next_pc);
        end

        // 4) srl 0xFFFFFFFF >> 1 inserts zero
        @(negedge clk);
        if (alu_result === 32'h7FFFFFFF && reg_write === 1'b1 && next_pc === 32'h00000010) begin
            pass = pass + 1; $display("PASS srl 0xFFFFFFFF >> 1 inserts zero");
        end else begin
            fail = fail + 1; $display("FAIL srl 0xFFFFFFFF >> 1 inserts zero: alu_result=%h reg_write=%b next_pc=%h (expected 7FFFFFFF 1 00000010)", alu_result, reg_write, next_pc);
        end

        // 5) srl 0xFFFFFFFF >> 31
        @(negedge clk);
        if (alu_result === 32'h00000001 && reg_write === 1'b1 && next_pc === 32'h00000014) begin
            pass = pass + 1; $display("PASS srl 0xFFFFFFFF >> 31");
        end else begin
            fail = fail + 1; $display("FAIL srl 0xFFFFFFFF >> 31: alu_result=%h reg_write=%b next_pc=%h (expected 00000001 1 00000014)", alu_result, reg_write, next_pc);
        end

        // 6) srl 0x12345678 >> 4
        @(negedge clk);
        if (alu_result === 32'h01234567 && reg_write === 1'b1 && next_pc === 32'h00000018) begin
            pass = pass + 1; $display("PASS srl 0x12345678 >> 4");
        end else begin
            fail = fail + 1; $display("FAIL srl 0x12345678 >> 4: alu_result=%h reg_write=%b next_pc=%h (expected 01234567 1 00000018)", alu_result, reg_write, next_pc);
        end

        // 7) srl write to $0 ignored
        @(negedge clk);
        if (alu_result === 32'h7FFFFFFF && reg_write === 1'b1 && next_pc === 32'h0000001C) begin
            pass = pass + 1; $display("PASS srl write to $0 ignored");
        end else begin
            fail = fail + 1; $display("FAIL srl write to $0 ignored: alu_result=%h reg_write=%b next_pc=%h (expected 7FFFFFFF 1 0000001C)", alu_result, reg_write, next_pc);
        end
        @(posedge clk); #1;
        if (dut.rf.regs[0] === 32'h0) begin
            pass = pass + 1; $display("PASS $0 is still 0");
        end else begin
            fail = fail + 1; $display("FAIL $0: actual %h (expected 00000000)", dut.rf.regs[0]);
        end

        $display("SUMMARY tb_srl: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule

// ============================================================================
// tb/tb_jr.v
// ============================================================================
// tb_jr: jr rs.
module tb_jr;
    reg clk = 0, reset = 1;
    wire [31:0] pc, instr, alu_result, wb_data, next_pc;
    wire reg_write, branch_taken;
    integer pass = 0, fail = 0;

    mips_datapath dut (.clk(clk), .reset(reset), .pc(pc), .instr(instr), .alu_result(alu_result),
                       .wb_data(wb_data), .reg_write(reg_write), .branch_taken(branch_taken), .next_pc(next_pc));
    always #5 clk = ~clk;

    initial begin
        #1;  // after instr_mem zeroes itself at t = 0
        // mock program
        dut.imem.mem[0] = 32'h01000008;  // 0x000: jr $t0
        dut.imem.mem[8] = 32'h016C8020;  // 0x020: add $s0, $t3, $t4
        dut.imem.mem[9] = 32'h01200008;  // 0x024: jr $t1
        dut.imem.mem[16] = 32'h01400008;  // 0x040: jr $t2
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'h00000022;  // $t0
        dut.rf.regs[9] = 32'h00000040;  // $t1
        dut.rf.regs[10] = 32'h00000003;  // $t2
        dut.rf.regs[11] = 32'h00000011;  // $t3
        dut.rf.regs[12] = 32'h00000022;  // $t4

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) jr to 0x22 (not a multiple of 4)
        @(negedge clk);
        if (reg_write === 1'b0 && next_pc === 32'h00000022) begin
            pass = pass + 1; $display("PASS jr to 0x22 (not a multiple of 4)");
        end else begin
            fail = fail + 1; $display("FAIL jr to 0x22 (not a multiple of 4): reg_write=%b next_pc=%h (expected 0 00000022)", reg_write, next_pc);
        end

        // 2) add runs at unaligned PC 0x22
        @(negedge clk);
        if (alu_result === 32'h00000033 && reg_write === 1'b1 && next_pc === 32'h00000026) begin
            pass = pass + 1; $display("PASS add runs at unaligned PC 0x22");
        end else begin
            fail = fail + 1; $display("FAIL add runs at unaligned PC 0x22: alu_result=%h reg_write=%b next_pc=%h (expected 00000033 1 00000026)", alu_result, reg_write, next_pc);
        end

        // 3) jr to aligned 0x40
        @(negedge clk);
        if (reg_write === 1'b0 && next_pc === 32'h00000040) begin
            pass = pass + 1; $display("PASS jr to aligned 0x40");
        end else begin
            fail = fail + 1; $display("FAIL jr to aligned 0x40: reg_write=%b next_pc=%h (expected 0 00000040)", reg_write, next_pc);
        end

        // 4) jr backward to 0x03 (not mult. of 4)
        @(negedge clk);
        if (reg_write === 1'b0 && next_pc === 32'h00000003) begin
            pass = pass + 1; $display("PASS jr backward to 0x03 (not mult. of 4)");
        end else begin
            fail = fail + 1; $display("FAIL jr backward to 0x03 (not mult. of 4): reg_write=%b next_pc=%h (expected 0 00000003)", reg_write, next_pc);
        end

        // 5) jr executed from unaligned PC 0x03
        @(negedge clk);
        if (reg_write === 1'b0 && next_pc === 32'h00000022) begin
            pass = pass + 1; $display("PASS jr executed from unaligned PC 0x03");
        end else begin
            fail = fail + 1; $display("FAIL jr executed from unaligned PC 0x03: reg_write=%b next_pc=%h (expected 0 00000022)", reg_write, next_pc);
        end

        $display("SUMMARY tb_jr: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule

// ============================================================================
// tb/tb_beq.v
// ============================================================================
// tb_beq: beq rs, rt, offset.
module tb_beq;
    reg clk = 0, reset = 1;
    wire [31:0] pc, instr, alu_result, wb_data, next_pc;
    wire reg_write, branch_taken;
    integer pass = 0, fail = 0;

    mips_datapath dut (.clk(clk), .reset(reset), .pc(pc), .instr(instr), .alu_result(alu_result),
                       .wb_data(wb_data), .reg_write(reg_write), .branch_taken(branch_taken), .next_pc(next_pc));
    always #5 clk = ~clk;

    initial begin
        #1;  // after instr_mem zeroes itself at t = 0
        // mock program
        dut.imem.mem[0] = 32'h11090003;  // 0x000: beq $t0, $t1, 3
        dut.imem.mem[3] = 32'h1000000A;  // 0x00C: beq $zero, $zero, 10
        dut.imem.mem[4] = 32'h110A0005;  // 0x010: beq $t0, $t2, 5
        dut.imem.mem[5] = 32'h11090000;  // 0x014: beq $t0, $t1, 0
        dut.imem.mem[6] = 32'h116BFFFC;  // 0x018: beq $t3, $t3, -4
        dut.imem.mem[14] = 32'h1148FFF2;  // 0x038: beq $t2, $t0, -14
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'h00000011;  // $t0
        dut.rf.regs[9] = 32'h00000011;  // $t1
        dut.rf.regs[10] = 32'h00000022;  // $t2
        dut.rf.regs[11] = 32'hFFFFFFFF;  // $t3 = -1

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) beq taken, forward offset +3
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b0 && branch_taken === 1'b1 && next_pc === 32'h00000010) begin
            pass = pass + 1; $display("PASS beq taken, forward offset +3");
        end else begin
            fail = fail + 1; $display("FAIL beq taken, forward offset +3: alu_result=%h reg_write=%b branch_taken=%b next_pc=%h (expected 00000000 0 1 00000010)", alu_result, reg_write, branch_taken, next_pc);
        end

        // 2) beq not taken (0x11 vs 0x22)
        @(negedge clk);
        if (alu_result === 32'hFFFFFFEF && reg_write === 1'b0 && branch_taken === 1'b0 && next_pc === 32'h00000014) begin
            pass = pass + 1; $display("PASS beq not taken (0x11 vs 0x22)");
        end else begin
            fail = fail + 1; $display("FAIL beq not taken (0x11 vs 0x22): alu_result=%h reg_write=%b branch_taken=%b next_pc=%h (expected FFFFFFEF 0 0 00000014)", alu_result, reg_write, branch_taken, next_pc);
        end

        // 3) beq taken, offset 0
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b0 && branch_taken === 1'b1 && next_pc === 32'h00000018) begin
            pass = pass + 1; $display("PASS beq taken, offset 0");
        end else begin
            fail = fail + 1; $display("FAIL beq taken, offset 0: alu_result=%h reg_write=%b branch_taken=%b next_pc=%h (expected 00000000 0 1 00000018)", alu_result, reg_write, branch_taken, next_pc);
        end

        // 4) beq taken, backward offset -4
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b0 && branch_taken === 1'b1 && next_pc === 32'h0000000C) begin
            pass = pass + 1; $display("PASS beq taken, backward offset -4");
        end else begin
            fail = fail + 1; $display("FAIL beq taken, backward offset -4: alu_result=%h reg_write=%b branch_taken=%b next_pc=%h (expected 00000000 0 1 0000000C)", alu_result, reg_write, branch_taken, next_pc);
        end

        // 5) beq $zero,$zero taken, offset +10
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b0 && branch_taken === 1'b1 && next_pc === 32'h00000038) begin
            pass = pass + 1; $display("PASS beq $zero,$zero taken, offset +10");
        end else begin
            fail = fail + 1; $display("FAIL beq $zero,$zero taken, offset +10: alu_result=%h reg_write=%b branch_taken=%b next_pc=%h (expected 00000000 0 1 00000038)", alu_result, reg_write, branch_taken, next_pc);
        end

        // 6) beq not taken, backward offset -14
        @(negedge clk);
        if (alu_result === 32'h00000011 && reg_write === 1'b0 && branch_taken === 1'b0 && next_pc === 32'h0000003C) begin
            pass = pass + 1; $display("PASS beq not taken, backward offset -14");
        end else begin
            fail = fail + 1; $display("FAIL beq not taken, backward offset -14: alu_result=%h reg_write=%b branch_taken=%b next_pc=%h (expected 00000011 0 0 0000003C)", alu_result, reg_write, branch_taken, next_pc);
        end

        $display("SUMMARY tb_beq: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule

// ============================================================================
// tb/tb_bne.v
// ============================================================================
// tb_bne: bne rs, rt, offset.
module tb_bne;
    reg clk = 0, reset = 1;
    wire [31:0] pc, instr, alu_result, wb_data, next_pc;
    wire reg_write, branch_taken;
    integer pass = 0, fail = 0;

    mips_datapath dut (.clk(clk), .reset(reset), .pc(pc), .instr(instr), .alu_result(alu_result),
                       .wb_data(wb_data), .reg_write(reg_write), .branch_taken(branch_taken), .next_pc(next_pc));
    always #5 clk = ~clk;

    initial begin
        #1;  // after instr_mem zeroes itself at t = 0
        // mock program
        dut.imem.mem[0] = 32'h150A0003;  // 0x000: bne $t0, $t2, 3
        dut.imem.mem[3] = 32'h140A0008;  // 0x00C: bne $zero, $t2, 8
        dut.imem.mem[4] = 32'h15090005;  // 0x010: bne $t0, $t1, 5
        dut.imem.mem[5] = 32'h1568FFFD;  // 0x014: bne $t3, $t0, -3
        dut.imem.mem[12] = 32'h1509FFF4;  // 0x030: bne $t0, $t1, -12
        dut.imem.mem[13] = 32'h1560FFF3;  // 0x034: bne $t3, $zero, -13
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'h00000011;  // $t0
        dut.rf.regs[9] = 32'h00000011;  // $t1
        dut.rf.regs[10] = 32'h00000022;  // $t2
        dut.rf.regs[11] = 32'hFFFFFFFF;  // $t3 = -1

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) bne taken, forward offset +3
        @(negedge clk);
        if (alu_result === 32'hFFFFFFEF && reg_write === 1'b0 && branch_taken === 1'b1 && next_pc === 32'h00000010) begin
            pass = pass + 1; $display("PASS bne taken, forward offset +3");
        end else begin
            fail = fail + 1; $display("FAIL bne taken, forward offset +3: alu_result=%h reg_write=%b branch_taken=%b next_pc=%h (expected FFFFFFEF 0 1 00000010)", alu_result, reg_write, branch_taken, next_pc);
        end

        // 2) bne not taken (equal operands)
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b0 && branch_taken === 1'b0 && next_pc === 32'h00000014) begin
            pass = pass + 1; $display("PASS bne not taken (equal operands)");
        end else begin
            fail = fail + 1; $display("FAIL bne not taken (equal operands): alu_result=%h reg_write=%b branch_taken=%b next_pc=%h (expected 00000000 0 0 00000014)", alu_result, reg_write, branch_taken, next_pc);
        end

        // 3) bne taken, backward offset -3
        @(negedge clk);
        if (alu_result === 32'hFFFFFFEE && reg_write === 1'b0 && branch_taken === 1'b1 && next_pc === 32'h0000000C) begin
            pass = pass + 1; $display("PASS bne taken, backward offset -3");
        end else begin
            fail = fail + 1; $display("FAIL bne taken, backward offset -3: alu_result=%h reg_write=%b branch_taken=%b next_pc=%h (expected FFFFFFEE 0 1 0000000C)", alu_result, reg_write, branch_taken, next_pc);
        end

        // 4) bne taken, $zero vs 0x22, offset +8
        @(negedge clk);
        if (alu_result === 32'hFFFFFFDE && reg_write === 1'b0 && branch_taken === 1'b1 && next_pc === 32'h00000030) begin
            pass = pass + 1; $display("PASS bne taken, $zero vs 0x22, offset +8");
        end else begin
            fail = fail + 1; $display("FAIL bne taken, $zero vs 0x22, offset +8: alu_result=%h reg_write=%b branch_taken=%b next_pc=%h (expected FFFFFFDE 0 1 00000030)", alu_result, reg_write, branch_taken, next_pc);
        end

        // 5) bne not taken, backward offset -12
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b0 && branch_taken === 1'b0 && next_pc === 32'h00000034) begin
            pass = pass + 1; $display("PASS bne not taken, backward offset -12");
        end else begin
            fail = fail + 1; $display("FAIL bne not taken, backward offset -12: alu_result=%h reg_write=%b branch_taken=%b next_pc=%h (expected 00000000 0 0 00000034)", alu_result, reg_write, branch_taken, next_pc);
        end

        // 6) bne taken, backward offset -13
        @(negedge clk);
        if (alu_result === 32'hFFFFFFFF && reg_write === 1'b0 && branch_taken === 1'b1 && next_pc === 32'h00000004) begin
            pass = pass + 1; $display("PASS bne taken, backward offset -13");
        end else begin
            fail = fail + 1; $display("FAIL bne taken, backward offset -13: alu_result=%h reg_write=%b branch_taken=%b next_pc=%h (expected FFFFFFFF 0 1 00000004)", alu_result, reg_write, branch_taken, next_pc);
        end

        $display("SUMMARY tb_bne: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule

// ============================================================================
// tb/tb_invalid.v
// ============================================================================
// tb_invalid: unsupported opcodes/functs and the all-zero no-op.
module tb_invalid;
    reg clk = 0, reset = 1;
    wire [31:0] pc, instr, alu_result, wb_data, next_pc;
    wire reg_write, branch_taken;
    integer pass = 0, fail = 0;

    mips_datapath dut (.clk(clk), .reset(reset), .pc(pc), .instr(instr), .alu_result(alu_result),
                       .wb_data(wb_data), .reg_write(reg_write), .branch_taken(branch_taken), .next_pc(next_pc));
    always #5 clk = ~clk;

    initial begin
        #1;  // after instr_mem zeroes itself at t = 0
        // mock program
        dut.imem.mem[1] = 32'h21280005;  // 0x004: .word 21280005
        dut.imem.mem[2] = 32'h8D280004;  // 0x008: .word 8D280004
        dut.imem.mem[3] = 32'h0109003F;  // 0x00C: .word 0109003F
        dut.imem.mem[4] = 32'h08000000;  // 0x010: .word 08000000
        dut.imem.mem[5] = 32'h01095018;  // 0x014: .word 01095018
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'h00000005;  // $t0
        dut.rf.regs[9] = 32'h00000007;  // $t1

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) word 0 = sll $0,$0,0 (no-op)
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h00000004) begin
            pass = pass + 1; $display("PASS word 0 = sll $0,$0,0 (no-op)");
        end else begin
            fail = fail + 1; $display("FAIL word 0 = sll $0,$0,0 (no-op): alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 00000004)", alu_result, reg_write, next_pc);
        end
        @(posedge clk); #1;
        if (dut.rf.regs[0] === 32'h0) begin
            pass = pass + 1; $display("PASS $0 is still 0");
        end else begin
            fail = fail + 1; $display("FAIL $0: actual %h (expected 00000000)", dut.rf.regs[0]);
        end

        // 2) addi (I-type, unsupported)
        @(negedge clk);
        if (reg_write === 1'b0 && next_pc === 32'h00000008) begin
            pass = pass + 1; $display("PASS addi (I-type, unsupported)");
        end else begin
            fail = fail + 1; $display("FAIL addi (I-type, unsupported): reg_write=%b next_pc=%h (expected 0 00000008)", reg_write, next_pc);
        end

        // 3) lw (unsupported)
        @(negedge clk);
        if (reg_write === 1'b0 && next_pc === 32'h0000000C) begin
            pass = pass + 1; $display("PASS lw (unsupported)");
        end else begin
            fail = fail + 1; $display("FAIL lw (unsupported): reg_write=%b next_pc=%h (expected 0 0000000C)", reg_write, next_pc);
        end

        // 4) R-type, unknown funct 0x3F
        @(negedge clk);
        if (reg_write === 1'b0 && next_pc === 32'h00000010) begin
            pass = pass + 1; $display("PASS R-type, unknown funct 0x3F");
        end else begin
            fail = fail + 1; $display("FAIL R-type, unknown funct 0x3F: reg_write=%b next_pc=%h (expected 0 00000010)", reg_write, next_pc);
        end

        // 5) j 0 (unsupported, must not jump)
        @(negedge clk);
        if (reg_write === 1'b0 && next_pc === 32'h00000014) begin
            pass = pass + 1; $display("PASS j 0 (unsupported, must not jump)");
        end else begin
            fail = fail + 1; $display("FAIL j 0 (unsupported, must not jump): reg_write=%b next_pc=%h (expected 0 00000014)", reg_write, next_pc);
        end

        // 6) mult (unsupported funct 0x18)
        @(negedge clk);
        if (reg_write === 1'b0 && next_pc === 32'h00000018) begin
            pass = pass + 1; $display("PASS mult (unsupported funct 0x18)");
        end else begin
            fail = fail + 1; $display("FAIL mult (unsupported funct 0x18): reg_write=%b next_pc=%h (expected 0 00000018)", reg_write, next_pc);
        end

        $display("SUMMARY tb_invalid: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule
