`timescale 1ns/1ps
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
