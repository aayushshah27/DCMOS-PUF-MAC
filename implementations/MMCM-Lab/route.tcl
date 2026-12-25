# Standalone implementation in a fresh visible Vivado session.
# Internal paths only. No bitstream or board-level IO assumptions.
set lab [file dirname [file normalize [info script]]]
cd $lab
set out $lab/route
file mkdir $out
set_param general.maxThreads 4
read_verilog -sv [list $lab/rtl/phase_control.sv $lab/rtl/phase_lab.sv]
read_xdc $lab/ref.xdc
synth_design -top phase_lab -part xc7z020clg400-1 -flatten_hierarchy none
report_utilization -file $out/synth.rpt
opt_design
place_design
route_design
report_route_status -file $out/routing.rpt
report_clocks -file $out/clocks.rpt
report_utilization -file $out/resources.rpt
report_timing_summary -delay_type min_max -report_unconstrained -max_paths 5 -file $out/summary.rpt
write_checkpoint -force $out/lab_routed.dcp
set stages [get_cells -hier -filter {REF_NAME == LUT1 && NAME =~ *stage*}]
puts "Physical chain LUT count: [llength $stages]"
set src [get_cells -hier -filter {NAME =~ *launch_q_reg* && REF_NAME =~ FD*}]
set dst [get_cells -hier -filter {NAME =~ *sample_q_reg* && REF_NAME =~ FD*}]
puts "Chain registers $src to $dst"
foreach mode {max min} {
    report_timing -from $src -to $dst -delay_type $mode -path_type full_clock_expanded -file $out/chain_$mode.rpt
}
report_property -all [get_cells mmcm] -file $out/mmcm.rpt
if {[llength $stages]!=24} {error "Check chain preservation"}
puts "LAB_ROUTED (internal timing only)"
report_timing_summary -delay_type min_max -name Lab_timing
report_timing -from $src -to $dst -delay_type max -path_type full_clock_expanded -name Chain_setup
