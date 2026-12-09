`timescale 1ns/1ps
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
