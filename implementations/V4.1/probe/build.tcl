set root [file dirname [file normalize [info script]]]
set n [lindex $argv 0]
set phase [lindex $argv 1]
if {![string is integer -strict $n] || $n < 1 || $n > 100 || ![string is integer -strict $phase] || $phase <= 0 || $phase >= 360} {
    error "Supply lane count and shadow phase in degrees"
}
set dir $root/n${n}_p${phase}
file mkdir $dir
cd $dir
create_project v4 project -part xc7z020clg400-1
add_files [list $root/probe.v $root/../rtl/mac_puf_array_v4.v $root/../rtl/mac_puf_top_v4.v]
add_files -fileset constrs_1 $root/control.xdc
set_property top probe [current_fileset]
set_property generic [list N=$n PHASE=$phase.0] [current_fileset]
set_property STEPS.SYNTH_DESIGN.ARGS.FLATTEN_HIERARCHY none [get_runs synth_1]
set_property STEPS.SYNTH_DESIGN.ARGS.MAX_DSP 0 [get_runs synth_1]
launch_runs impl_1 -to_step route_design -jobs 2
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {error "Implementation failed"}
open_run synth_1
write_verilog -mode funcsim synthesized.v
report_utilization -file synthesis.rpt
close_design
open_run impl_1
report_utilization -hierarchical -file hierarchy.rpt
report_utilization -file resources.rpt
report_route_status -file routing.rpt
report_clocks -file clocks.rpt
report_clock_utilization -file clock_tree.rpt
report_clock_interaction -file interactions.rpt
report_timing_summary -delay_type min_max -max_paths 5 -report_unconstrained -file timing.rpt
report_design_analysis -congestion -file congestion.rpt
write_verilog -mode timesim -sdf_anno false net.v
write_sdf -process_corner slow net.sdf
set main [get_clocks -of_objects [get_pins mmcm/CLKOUT0]]
set shadow [get_clocks -of_objects [get_pins mmcm/CLKOUT1]]
foreach {a b} {main main main shadow shadow main shadow shadow} {
    foreach mode {max min} {
        report_timing -from [set $a] -to [set $b] -delay_type $mode -max_paths 5 -path_type full_clock_expanded -file ${a}_${b}_$mode.rpt
    }
}
report_power -file power.rpt
close_project
