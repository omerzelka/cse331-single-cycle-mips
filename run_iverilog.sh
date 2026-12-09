#!/bin/sh
# Icarus Verilog alternative to run_all.do. From this folder:  sh run_iverilog.sh
mkdir -p build
for t in tb_add tb_addu tb_sub tb_subu tb_and tb_or tb_xor tb_nor tb_slt tb_sltu tb_sll tb_srl tb_jr tb_beq tb_bne tb_invalid; do
    iverilog -g2001 -o build/$t src/*.v tb/$t.v && vvp -n build/$t | grep -E "SUMMARY|FAIL "
done
