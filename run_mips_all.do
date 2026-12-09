# QuestaSim: run every testbench from the single file mips_all.v.  From this folder:  vsim -c -do run_mips_all.do
# (one testbench in the GUI:  vlib work; vlog mips_all.v; vsim -voptargs=+acc work.tb_add; run -all)
if {[file exists work]} { vdel -lib work -all }
vlib work
vlog -work work mips_all.v
foreach t {tb_add tb_addu tb_sub tb_subu tb_and tb_or tb_xor tb_nor tb_slt tb_sltu tb_sll tb_srl tb_jr tb_beq tb_bne tb_invalid} {
    vsim -onfinish stop -voptargs=+acc work.$t
    run -all
    quit -sim
}
quit -f
