`timescale 1ns/1ps
// instr_mem: read-only, word-addressed instruction memory of 1024 words; unused words are 0 (sll $0, $0, 0 = no-op).
module instr_mem #(
    parameter WIDTH = 32,   // word width
    parameter AW    = 10    // word-address width (2^AW = 1024 words)
) (
    input  [31:0]      addr,    // byte address from the PC
    output [WIDTH-1:0] instr    // instruction word at that address
);

    reg [WIDTH-1:0] mem [0:(1<<AW)-1];

    // Zero every word (the one initialization loop the assignment allows);
    // the testbench then writes the program words directly.
    integer i;
    initial begin
        for (i = 0; i < (1<<AW); i = i + 1)
            mem[i] = {WIDTH{1'b0}};
    end

    // Word addressing: drop the two byte-offset bits of the PC.
    assign instr = mem[addr[AW+1:2]];

endmodule
