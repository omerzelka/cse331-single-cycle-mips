`timescale 1ns/1ps
// regfile: 32 x 32-bit register file, two asynchronous read ports and one write port on the rising edge; $0 is always zero.
module regfile #(
    parameter WIDTH = 32,   // register width
    parameter AW    = 5     // address width (2^AW registers)
) (
    input              clk,
    input              we,      // write enable: write wd into register wa on the rising edge
    input  [AW-1:0]    ra1,     // read address 1 (rs)
    input  [AW-1:0]    ra2,     // read address 2 (rt)
    input  [AW-1:0]    wa,      // write address (rd)
    input  [WIDTH-1:0] wd,      // write data
    output [WIDTH-1:0] rd1,     // data of register ra1
    output [WIDTH-1:0] rd2      // data of register ra2
);

    reg [WIDTH-1:0] regs [0:(1<<AW)-1];

    // Asynchronous reads; register 0 always reads as zero.
    assign rd1 = (ra1 == {AW{1'b0}}) ? {WIDTH{1'b0}} : regs[ra1];
    assign rd2 = (ra2 == {AW{1'b0}}) ? {WIDTH{1'b0}} : regs[ra2];

    // Synchronous write; writes to register 0 are ignored.
    always @(posedge clk) begin
        if (we && (wa != {AW{1'b0}}))
            regs[wa] <= wd;
    end

endmodule
