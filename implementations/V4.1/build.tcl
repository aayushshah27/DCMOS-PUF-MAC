set here [file dirname [file normalize [info script]]]
cd $here
set_param board.repoPaths [list $here/boards]
open_project design/control.xpr
set bd [get_files system.bd]
open_bd_design $bd
validate_bd_design
save_bd_design
generate_target all $bd
add_files [glob $here/rtl/*.v $here/rtl/*.sv]
set_property top pynq_mac [current_fileset]
set_property STEPS.SYNTH_DESIGN.ARGS.FLATTEN_HIERARCHY none [get_runs synth_1]
set_property STEPS.SYNTH_DESIGN.ARGS.MAX_DSP 0 [get_runs synth_1]
update_compile_order -fileset sources_1
launch_runs impl_1 -to_step route_design -jobs 2
wait_on_run impl_1
puts "ROUTE_STATUS [get_property STATUS [get_runs impl_1]]"
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {error "Check runme.log"}
open_run impl_1
source $here/export.tcl
close_project
