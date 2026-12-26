# Vivado 2026.1. For a separate implementation comparison only.
set root [file dirname [file normalize [info script]]]
cd $root
if {[file exists design]} {error "Run in a clean extract of the review archive"}
set_param board.repoPaths [list $root/boards]
create_project jan ./design -part xc7z020clg400-1
set_property board_part tul.com.tw:pynq-z2:part0:1.0 [current_project]
set_property target_language Verilog [current_project]
# Disable the original GUI timer. Run the remaining stages synchronously.
proc jan_stage {name} {}
source $root/platform.tcl
add_files [glob $root/rtl/*.v $root/rtl/*.sv]
set_property top pynq_mac [current_fileset]
set_property STEPS.SYNTH_DESIGN.ARGS.FLATTEN_HIERARCHY none [get_runs synth_1]
set_property STEPS.SYNTH_DESIGN.ARGS.MAX_DSP 0 [get_runs synth_1]
set_property STEPS.PHYS_OPT_DESIGN.IS_ENABLED true [get_runs impl_1]
update_compile_order -fileset sources_1
launch_runs impl_1 -to_step route_design -jobs 2
wait_on_run impl_1
if {![string match {*route_design Complete*} [get_property STATUS [get_runs impl_1]]]} {error "Route failed"}
open_run impl_1
report_timing_summary -delay_type min_max -file design/new_timing.rpt
report_route_status -file design/new_route.rpt
report_utilization -file design/new_utilization.rpt
