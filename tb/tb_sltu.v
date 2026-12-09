`timescale 1ns/1ps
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
