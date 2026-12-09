`timescale 1ns/1ps
// tb_jr: jr rs.
module tb_jr;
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
        dut.imem.mem[0] = 32'h01000008;  // 0x000: jr $t0
        dut.imem.mem[8] = 32'h016C8020;  // 0x020: add $s0, $t3, $t4
        dut.imem.mem[9] = 32'h01200008;  // 0x024: jr $t1
        dut.imem.mem[16] = 32'h01400008;  // 0x040: jr $t2
        // mock register values
        dut.rf.regs[0] = 32'h00000000;  // $zero
        dut.rf.regs[8] = 32'h00000022;  // $t0
        dut.rf.regs[9] = 32'h00000040;  // $t1
        dut.rf.regs[10] = 32'h00000003;  // $t2
        dut.rf.regs[11] = 32'h00000011;  // $t3
        dut.rf.regs[12] = 32'h00000022;  // $t4

        repeat (2) @(posedge clk);  // reset for two cycles
        #1 reset = 0;

        // 1) jr to 0x22 (not a multiple of 4)
        @(negedge clk);
        if (reg_write === 1'b0 && next_pc === 32'h00000022) begin
            pass = pass + 1; $display("PASS jr to 0x22 (not a multiple of 4)");
        end else begin
            fail = fail + 1; $display("FAIL jr to 0x22 (not a multiple of 4): reg_write=%b next_pc=%h (expected 0 00000022)", reg_write, next_pc);
        end

        // 2) add runs at unaligned PC 0x22
        @(negedge clk);
        if (alu_result === 32'h00000033 && reg_write === 1'b1 && next_pc === 32'h00000026) begin
            pass = pass + 1; $display("PASS add runs at unaligned PC 0x22");
        end else begin
            fail = fail + 1; $display("FAIL add runs at unaligned PC 0x22: alu_result=%h reg_write=%b next_pc=%h (expected 00000033 1 00000026)", alu_result, reg_write, next_pc);
        end

        // 3) jr to aligned 0x40
        @(negedge clk);
        if (reg_write === 1'b0 && next_pc === 32'h00000040) begin
            pass = pass + 1; $display("PASS jr to aligned 0x40");
        end else begin
            fail = fail + 1; $display("FAIL jr to aligned 0x40: reg_write=%b next_pc=%h (expected 0 00000040)", reg_write, next_pc);
        end

        // 4) jr backward to 0x03 (not mult. of 4)
        @(negedge clk);
        if (reg_write === 1'b0 && next_pc === 32'h00000003) begin
            pass = pass + 1; $display("PASS jr backward to 0x03 (not mult. of 4)");
        end else begin
            fail = fail + 1; $display("FAIL jr backward to 0x03 (not mult. of 4): reg_write=%b next_pc=%h (expected 0 00000003)", reg_write, next_pc);
        end

        // 5) jr executed from unaligned PC 0x03
        @(negedge clk);
        if (reg_write === 1'b0 && next_pc === 32'h00000022) begin
            pass = pass + 1; $display("PASS jr executed from unaligned PC 0x03");
        end else begin
            fail = fail + 1; $display("FAIL jr executed from unaligned PC 0x03: reg_write=%b next_pc=%h (expected 0 00000022)", reg_write, next_pc);
        end

        $display("SUMMARY tb_jr: %0d PASS, %0d FAIL", pass, fail);
        $finish;
    end
endmodule
