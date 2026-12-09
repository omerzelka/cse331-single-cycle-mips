`timescale 1ns/1ps
// tb_addu: addu rd, rs, rt.
module tb_addu;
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
        dut.imem.mem[0] = 32'h00008021;  // 0x000: addu $s0, $zero, $zero
        dut.imem.mem[1] = 32'h01098821;  // 0x004: addu $s1, $t0, $t1
        dut.imem.mem[2] = 32'h014B9021;  // 0x008: addu $s2, $t2, $t3
        dut.imem.mem[3] = 32'h018D9821;  // 0x00C: addu $s3, $t4, $t5
        dut.imem.mem[4] = 32'h014AA021;  // 0x010: addu $s4, $t2, $t2
        dut.imem.mem[5] = 32'h01094021;  // 0x014: addu $t0, $t0, $t1
        dut.imem.mem[6] = 32'h01090021;  // 0x018: addu $zero, $t0, $t1
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'h00000005;  // $t0
        dut.rf.regs[9] = 32'h00000007;  // $t1
        dut.rf.regs[10] = 32'hFFFFFFFD;  // $t2 = -3
        dut.rf.regs[11] = 32'h0000000A;  // $t3
        dut.rf.regs[12] = 32'h7FFFFFFF;  // $t4
        dut.rf.regs[13] = 32'h00000001;  // $t5

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) addu 0 + 0
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h00000004) begin
            pass = pass + 1; $display("PASS addu 0 + 0");
        end else begin
            fail = fail + 1; $display("FAIL addu 0 + 0: alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 00000004)", alu_result, reg_write, next_pc);
        end

        // 2) addu pos + pos (5 + 7)
        @(negedge clk);
        if (alu_result === 32'h0000000C && reg_write === 1'b1 && next_pc === 32'h00000008) begin
            pass = pass + 1; $display("PASS addu pos + pos (5 + 7)");
        end else begin
            fail = fail + 1; $display("FAIL addu pos + pos (5 + 7): alu_result=%h reg_write=%b next_pc=%h (expected 0000000C 1 00000008)", alu_result, reg_write, next_pc);
        end

        // 3) addu neg + pos (-3 + 10)
        @(negedge clk);
        if (alu_result === 32'h00000007 && reg_write === 1'b1 && next_pc === 32'h0000000C) begin
            pass = pass + 1; $display("PASS addu neg + pos (-3 + 10)");
        end else begin
            fail = fail + 1; $display("FAIL addu neg + pos (-3 + 10): alu_result=%h reg_write=%b next_pc=%h (expected 00000007 1 0000000C)", alu_result, reg_write, next_pc);
        end

        // 4) addu 0x7FFFFFFF + 1 wraps
        @(negedge clk);
        if (alu_result === 32'h80000000 && reg_write === 1'b1 && next_pc === 32'h00000010) begin
            pass = pass + 1; $display("PASS addu 0x7FFFFFFF + 1 wraps");
        end else begin
            fail = fail + 1; $display("FAIL addu 0x7FFFFFFF + 1 wraps: alu_result=%h reg_write=%b next_pc=%h (expected 80000000 1 00000010)", alu_result, reg_write, next_pc);
        end

        // 5) addu neg + neg (-3 + -3)
        @(negedge clk);
        if (alu_result === 32'hFFFFFFFA && reg_write === 1'b1 && next_pc === 32'h00000014) begin
            pass = pass + 1; $display("PASS addu neg + neg (-3 + -3)");
        end else begin
            fail = fail + 1; $display("FAIL addu neg + neg (-3 + -3): alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFFA 1 00000014)", alu_result, reg_write, next_pc);
        end

        // 6) addu rd = rs ($t0 = $t0 + $t1)
        @(negedge clk);
        if (alu_result === 32'h0000000C && reg_write === 1'b1 && next_pc === 32'h00000018) begin
            pass = pass + 1; $display("PASS addu rd = rs ($t0 = $t0 + $t1)");
        end else begin
            fail = fail + 1; $display("FAIL addu rd = rs ($t0 = $t0 + $t1): alu_result=%h reg_write=%b next_pc=%h (expected 0000000C 1 00000018)", alu_result, reg_write, next_pc);
        end

        // 7) addu write to $0 ignored
        @(negedge clk);
        if (alu_result === 32'h00000013 && reg_write === 1'b1 && next_pc === 32'h0000001C) begin
            pass = pass + 1; $display("PASS addu write to $0 ignored");
        end else begin
            fail = fail + 1; $display("FAIL addu write to $0 ignored: alu_result=%h reg_write=%b next_pc=%h (expected 00000013 1 0000001C)", alu_result, reg_write, next_pc);
        end
        @(posedge clk); #1;
        if (dut.rf.regs[0] === 32'h0) begin
            pass = pass + 1; $display("PASS $0 is still 0");
        end else begin
            fail = fail + 1; $display("FAIL $0: actual %h (expected 00000000)", dut.rf.regs[0]);
        end

        $display("SUMMARY tb_addu: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule
