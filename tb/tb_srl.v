`timescale 1ns/1ps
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
