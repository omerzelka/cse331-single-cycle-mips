# QuestaSim: run every testbench.  From this folder:  vsim -c -do run_all.do
# (one testbench in the GUI:  vlib work; vlog src/*.v tb/tb_add.v; vsim -voptargs=+acc work.tb_add; run -all)
if {[file exists work]} { vdel -lib work -all }
vlib work
vlog -work work src/full_adder.v src/adder32.v src/alu.v src/regfile.v src/instr_mem.v src/control_unit.v src/mips_datapath.v
foreach t {tb_add tb_addu tb_sub tb_subu tb_and tb_or tb_xor tb_nor tb_slt tb_sltu tb_sll tb_srl tb_jr tb_beq tb_bne tb_invalid} {
    vlog -work work tb/$t.v
    vsim -onfinish stop -voptargs=+acc work.$t
    run -all
    quit -sim
}
quit -f
