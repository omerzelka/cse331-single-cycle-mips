`timescale 1ns/1ps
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
