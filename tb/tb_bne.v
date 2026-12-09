`timescale 1ns/1ps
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
