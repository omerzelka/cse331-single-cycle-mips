`timescale 1ns/1ps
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
