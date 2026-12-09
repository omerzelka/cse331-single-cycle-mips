`timescale 1ns/1ps
// control_unit: decodes opcode/funct into the datapath control signals and the ALU operation.
module control_unit (
    input      [5:0] opcode,     // instr[31:26]
    input      [5:0] funct,      // instr[5:0]
    output reg       reg_write,  // 1: write the ALU result into rd on the rising edge
    output reg       shift_op,   // 1: ALU input a = {27'b0, shamt} (sll/srl); 0: a = rs
    output reg       branch_eq,  // 1: beq - take the branch when the ALU zero flag is 1
    output reg       branch_ne,  // 1: bne - take the branch when the ALU zero flag is 0
    output reg       jump_reg,   // 1: jr  - next PC = rs
    output reg [3:0] alu_ctrl    // ALU operation select (see alu.v)
);

    // Opcodes
    localparam OP_RTYPE = 6'b000000;
    localparam OP_BEQ   = 6'b000100;
    localparam OP_BNE   = 6'b000101;

    // R-type funct codes
    localparam F_SLL  = 6'b000000;
    localparam F_SRL  = 6'b000010;
    localparam F_JR   = 6'b001000;
    localparam F_ADD  = 6'b100000;
    localparam F_ADDU = 6'b100001;
    localparam F_SUB  = 6'b100010;
    localparam F_SUBU = 6'b100011;
    localparam F_AND  = 6'b100100;
    localparam F_OR   = 6'b100101;
    localparam F_XOR  = 6'b100110;
    localparam F_NOR  = 6'b100111;
    localparam F_SLT  = 6'b101010;
    localparam F_SLTU = 6'b101011;

    // ALU operations
    localparam ALU_AND  = 4'b0000;
    localparam ALU_OR   = 4'b0001;
    localparam ALU_ADD  = 4'b0010;
    localparam ALU_XOR  = 4'b0011;
    localparam ALU_NOR  = 4'b0100;
    localparam ALU_SUB  = 4'b0110;
    localparam ALU_SLT  = 4'b0111;
    localparam ALU_SLTU = 4'b1000;
    localparam ALU_SLL  = 4'b1001;
    localparam ALU_SRL  = 4'b1010;

    always @(*) begin
        // Defaults: change no state, PC advances by 4.
        // Any opcode/funct not listed below keeps these values.
        reg_write = 1'b0;
        shift_op  = 1'b0;
        branch_eq = 1'b0;
        branch_ne = 1'b0;
        jump_reg  = 1'b0;
        alu_ctrl  = ALU_ADD;

        case (opcode)
            OP_RTYPE: begin
                case (funct)
                    F_ADD, F_ADDU: begin reg_write = 1'b1; alu_ctrl = ALU_ADD;  end
                    F_SUB, F_SUBU: begin reg_write = 1'b1; alu_ctrl = ALU_SUB;  end
                    F_AND:         begin reg_write = 1'b1; alu_ctrl = ALU_AND;  end
                    F_OR:          begin reg_write = 1'b1; alu_ctrl = ALU_OR;   end
                    F_XOR:         begin reg_write = 1'b1; alu_ctrl = ALU_XOR;  end
                    F_NOR:         begin reg_write = 1'b1; alu_ctrl = ALU_NOR;  end
                    F_SLT:         begin reg_write = 1'b1; alu_ctrl = ALU_SLT;  end
                    F_SLTU:        begin reg_write = 1'b1; alu_ctrl = ALU_SLTU; end
                    F_SLL:         begin reg_write = 1'b1; alu_ctrl = ALU_SLL; shift_op = 1'b1; end
                    F_SRL:         begin reg_write = 1'b1; alu_ctrl = ALU_SRL; shift_op = 1'b1; end
                    F_JR:          begin jump_reg  = 1'b1; end   // R-type but writes no register
                    default:       begin end                     // unknown funct: no-op
                endcase
            end
            OP_BEQ:  begin branch_eq = 1'b1; alu_ctrl = ALU_SUB; end
            OP_BNE:  begin branch_ne = 1'b1; alu_ctrl = ALU_SUB; end
            default: begin end                                   // unknown opcode: no-op
        endcase
    end

endmodule
