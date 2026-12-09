`timescale 1ns/1ps
// tb_nor: nor rd, rs, rt.
module tb_nor;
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
        dut.imem.mem[0] = 32'h01088027;  // 0x000: nor $s0, $t0, $t0
        dut.imem.mem[1] = 32'h01298827;  // 0x004: nor $s1, $t1, $t1
        dut.imem.mem[2] = 32'h014B9027;  // 0x008: nor $s2, $t2, $t3
        dut.imem.mem[3] = 32'h01489827;  // 0x00C: nor $s3, $t2, $t0
        dut.imem.mem[4] = 32'h0168A027;  // 0x010: nor $s4, $t3, $t0
        dut.imem.mem[5] = 32'h01080027;  // 0x014: nor $zero, $t0, $t0
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'h00000000;  // $t0
        dut.rf.regs[9] = 32'hFFFFFFFF;  // $t1 = -1
        dut.rf.regs[10] = 32'hAAAAAAAA;  // $t2
        dut.rf.regs[11] = 32'h55555555;  // $t3

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) nor 0, 0 gives 0xFFFFFFFF
        @(negedge clk);
        if (alu_result === 32'hFFFFFFFF && reg_write === 1'b1 && next_pc === 32'h00000004) begin
            pass = pass + 1; $display("PASS nor 0, 0 gives 0xFFFFFFFF");
        end else begin
            fail = fail + 1; $display("FAIL nor 0, 0 gives 0xFFFFFFFF: alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFFF 1 00000004)", alu_result, reg_write, next_pc);
        end

        // 2) nor all ones gives 0
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h00000008) begin
            pass = pass + 1; $display("PASS nor all ones gives 0");
        end else begin
            fail = fail + 1; $display("FAIL nor all ones gives 0: alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 00000008)", alu_result, reg_write, next_pc);
        end

        // 3) nor 0xAAAAAAAA, 0x55555555
        @(negedge clk);
        if (alu_result === 32'h00000000 && reg_write === 1'b1 && next_pc === 32'h0000000C) begin
            pass = pass + 1; $display("PASS nor 0xAAAAAAAA, 0x55555555");
        end else begin
            fail = fail + 1; $display("FAIL nor 0xAAAAAAAA, 0x55555555: alu_result=%h reg_write=%b next_pc=%h (expected 00000000 1 0000000C)", alu_result, reg_write, next_pc);
        end

        // 4) nor 0xAAAAAAAA, 0
        @(negedge clk);
        if (alu_result === 32'h55555555 && reg_write === 1'b1 && next_pc === 32'h00000010) begin
            pass = pass + 1; $display("PASS nor 0xAAAAAAAA, 0");
        end else begin
            fail = fail + 1; $display("FAIL nor 0xAAAAAAAA, 0: alu_result=%h reg_write=%b next_pc=%h (expected 55555555 1 00000010)", alu_result, reg_write, next_pc);
        end

        // 5) nor 0x55555555, 0
        @(negedge clk);
        if (alu_result === 32'hAAAAAAAA && reg_write === 1'b1 && next_pc === 32'h00000014) begin
            pass = pass + 1; $display("PASS nor 0x55555555, 0");
        end else begin
            fail = fail + 1; $display("FAIL nor 0x55555555, 0: alu_result=%h reg_write=%b next_pc=%h (expected AAAAAAAA 1 00000014)", alu_result, reg_write, next_pc);
        end

        // 6) nor write to $0 ignored
        @(negedge clk);
        if (alu_result === 32'hFFFFFFFF && reg_write === 1'b1 && next_pc === 32'h00000018) begin
            pass = pass + 1; $display("PASS nor write to $0 ignored");
        end else begin
            fail = fail + 1; $display("FAIL nor write to $0 ignored: alu_result=%h reg_write=%b next_pc=%h (expected FFFFFFFF 1 00000018)", alu_result, reg_write, next_pc);
        end
        @(posedge clk); #1;
        if (dut.rf.regs[0] === 32'h0) begin
            pass = pass + 1; $display("PASS $0 is still 0");
        end else begin
            fail = fail + 1; $display("FAIL $0: actual %h (expected 00000000)", dut.rf.regs[0]);
        end

        $display("SUMMARY tb_nor: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule
