`timescale 1ns/1ps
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
