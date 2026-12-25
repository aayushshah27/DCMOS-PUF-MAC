set lab [file dirname [file normalize [info script]]]
if {[current_project -quiet] ne "phase_lab"} {error "Expected phase_lab"}
foreach {fs path} {sources_1 rtl/phase_control.sv sources_1 rtl/phase_lab.sv constrs_1 ref.xdc sim_1 tb/tb_phase.sv} {
    if {![llength [get_files -quiet $lab/$path]]} {add_files -fileset $fs $lab/$path}
}
set_property top phase_lab [get_filesets sources_1]
set_property top tb_phase [get_filesets sim_1]
set_property xsim.simulate.runtime 0ns [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
puts "Testing MMCM and dummy delay chain. Watch PSDONE, steps and measured_ps."
launch_simulation -mode behavioral
catch {remove_wave -of_objects [current_wave_config] [get_waves *]}
foreach sig {ref100 reset locked request up dut/psen dut/psdone busy done fault steps main_clk shadow_clk launch_q sample_q measured_ps check_sample disagree} {
    catch {add_wave -radix signed /tb_phase/$sig}
}
run all
catch {wave zoom full}
puts "Finished XSim run. See phase.csv and PHASE_LAB_PASS in simulate.log."
