`timescale 1ns/1ps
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
