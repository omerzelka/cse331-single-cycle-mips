`timescale 1ns/1ps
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
