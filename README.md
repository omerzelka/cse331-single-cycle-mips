# Single-Cycle MIPS Datapath (Verilog)

A 32-bit single-cycle MIPS datapath written in Verilog-2001 for **CSE 331 – Computer Organization (Assignment 2)**.
It runs 15 instructions in one clock cycle each. Every instruction has its own self-checking testbench.

| Group | Instructions |
|---|---|
| Arithmetic | `add`, `addu`, `sub`, `subu` |
| Logic | `and`, `or`, `xor`, `nor` |
| Compare | `slt`, `sltu` |
| Shift | `sll`, `srl` |
| Control flow | `jr`, `beq`, `bne` |

## Block diagram

```
          +-----------+   instr   +--------------+
   PC --->| instr_mem |---------->| control_unit |--- reg_write, shift_op,
   ^      +-----------+    |      +--------------+    branch_eq/ne, jump_reg, alu_ctrl
   |                       |
   |                       | rs, rt, rd       +---------+  a   +-----+
   |                       +----------------->| regfile |----->|     |
   |                                          |         |  b   | ALU |---> alu_result ---+
   |            shamt (sll/srl) --- mux ----->|         |----->|     |---> zero           |
   |                                          +---------+      +-----+                    |
   |                                               ^                                      |
   |                                               +---------- wb_data (= alu_result) ----+
   |
   +--- next_pc = jr ? rs : (branch taken ? PC+4 + (imm << 2) : PC+4)
```

## ALU

The ALU is built the same way as the PS3 `alu32` example. Add, subtract and both compares go through one
**32-bit ripple-carry adder** (`adder32`, made of 32 `full_adder` cells). There is no behavioral `+`, `-` or `<`.

| `alu_ctrl` | Operation | Adder input `b` | `cin` | Result |
|---|---|---|---|---|
| `0000` | AND | – | – | `a & b` |
| `0001` | OR | – | – | `a \| b` |
| `0010` | ADD | `b` | 0 | sum |
| `0011` | XOR | – | – | `a ^ b` |
| `0100` | NOR | – | – | `~(a \| b)` |
| `0110` | SUB | `~b` | 1 | `a + ~b + 1` |
| `0111` | SLT | `~b` | 1 | `overflow ^ sum[31]` |
| `1000` | SLTU | `~b` | 1 | `~cout` (a borrow means `a < b`) |
| `1001` | SLL | – | – | `b << a[4:0]` |
| `1010` | SRL | – | – | `b >> a[4:0]` |

`zero` is 1 when the result is 0. `beq`/`bne` subtract `rs - rt` and use `zero` to decide.

## Project layout

```
src/
  mips_datapath.v   top level: PC, next-PC logic, wiring
  control_unit.v    opcode/funct -> control signals + alu_ctrl
  regfile.v         32 x 32-bit, 2 async reads, write on rising edge, $0 = 0
  instr_mem.v       1024-word read-only instruction memory (PC[11:2])
  alu.v             ALU (PS3 alu32 style)
  adder32.v         32-bit ripple-carry adder
  full_adder.v      1-bit full adder
tb/
  tb_<instr>.v      one self-checking testbench per instruction (15)
  tb_invalid.v      extra: unknown opcodes/functs only advance the PC
mips_all.v          every module and testbench in one file (for a single vlog)
mem/                .mem program/register images (the testbenches no longer read them)
run_all.do          QuestaSim script (src/ + tb/)
run_mips_all.do     QuestaSim script (mips_all.v)
run_iverilog.sh     Icarus Verilog script
```

## How the testbenches work

Each testbench:
1. writes a small mock program into `dut.imem.mem` and mock values into `dut.rf.regs`,
2. holds reset for two cycles,
3. on every falling edge checks `alu_result`, `reg_write`, `next_pc` (and `branch_taken` for branches) with one `if/else`,
4. after a write to `$0`, checks that `$0` is still 0,
5. prints `PASS`/`FAIL` for each check and ends with a `SUMMARY` line.

The test cases cover sign and overflow edges, for example `0x7FFFFFFF + 1`, `slt 0x80000000 < 0x7FFFFFFF`,
`sltu` with values above 2³¹, shifts by 0 and 31, and taken/not-taken branches with negative offsets.

## Running

QuestaSim (from this folder):
```sh
vsim -c -do run_all.do        # separate source files
vsim -c -do run_mips_all.do   # single file
```

Icarus Verilog:
```sh
sh run_iverilog.sh
```

Expected output (Icarus):
```
SUMMARY tb_add: 8 PASS, 0 FAIL
SUMMARY tb_addu: 8 PASS, 0 FAIL
...
SUMMARY tb_invalid: 7 PASS, 0 FAIL
```

## Design notes

- `add`/`sub` do not trap on overflow, so they behave like `addu`/`subu`.
- `jr` loads the full 32-bit `rs` into the PC (no alignment). It is R-type but `reg_write = 0`.
- Branch target = `PC + 4 + (sign_extend(offset) << 2)`.
- Unknown opcodes/functs keep every control signal at its default (no write, no branch), so the PC simply moves to `PC + 4`.
- Register writes are off while `reset` is high, so the instruction at address 0 runs exactly once.
