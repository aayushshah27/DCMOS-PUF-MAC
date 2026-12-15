# vivado -mode batch -source scripts/build.tcl -tclargs lab cro
# Choose lab/demo and cro/ro. Requires PYNQ-Z2 part xc7z020clg400-1.
set mode [lindex $argv 0]
set arch [lindex $argv 1]
if {$mode ni {lab demo} || $arch ni {ro cro}} {error "Arguments: lab|demo cro|ro"}
set root [file normalize [file join [file dirname [info script]] ..]]
set out [file join $root build ${mode}_${arch}]
file mkdir $out
create_project -force puf $out -part xc7z020clg400-1
set_property target_language Verilog [current_project]
foreach f {puf_oscillator.v puf_bank.v puf_edge_counter.v puf_core.v} {
    read_verilog [file join $root rtl $f]
}
read_verilog [file join $root rtl puf_${mode}.v]
read_xdc [file join $root constraints pynq_z2_${mode}.xdc]
if {$mode eq "lab"} {
    create_ip -name vio -vendor xilinx.com -library ip -module_name puf_vio
    set_property -dict [list CONFIG.C_NUM_PROBE_IN {8} CONFIG.C_NUM_PROBE_OUT {3} \
        CONFIG.C_PROBE_IN0_WIDTH {8} CONFIG.C_PROBE_IN1_WIDTH {8} \
        CONFIG.C_PROBE_IN2_WIDTH {8} CONFIG.C_PROBE_IN3_WIDTH {1} \
        CONFIG.C_PROBE_IN4_WIDTH {1} CONFIG.C_PROBE_IN5_WIDTH {8} \
        CONFIG.C_PROBE_IN6_WIDTH {192} CONFIG.C_PROBE_IN7_WIDTH {192} \
        CONFIG.C_PROBE_OUT0_WIDTH {1} CONFIG.C_PROBE_OUT0_INIT_VAL {0x1} \
        CONFIG.C_PROBE_OUT1_WIDTH {1} CONFIG.C_PROBE_OUT1_INIT_VAL {0x0} \
        CONFIG.C_PROBE_OUT2_WIDTH {8} CONFIG.C_PROBE_OUT2_INIT_VAL {0x00}] [get_ips puf_vio]
    generate_target all [get_ips puf_vio]
    synth_ip [get_ips puf_vio]
}
set cro [expr {$arch eq "cro" ? 1 : 0}]
synth_design -top puf_${mode} -part xc7z020clg400-1 -flatten_hierarchy none -generic CRO=$cro
source [file join $root constraints puf_physical.tcl]
report_utilization -hierarchical -file [file join $out utilization_synth.rpt]
write_checkpoint -force [file join $out synthesized.dcp]
opt_design
place_design
phys_opt_design
route_design
report_utilization -hierarchical -file [file join $out utilization_impl.rpt]
report_timing_summary -report_unconstrained -file [file join $out timing.rpt]
report_cdc -file [file join $out cdc.rpt]
report_drc -file [file join $out drc.rpt]
check_timing -verbose -file [file join $out check_timing.rpt]
# Baseline estimate only: no measured RO activity/voltage/temp supplied yet.
report_power -file [file join $out power_UNCALIBRATED.rpt]
write_checkpoint -force [file join $out implemented.dcp]
if {$mode eq "lab"} {write_debug_probes -force [file join $out puf.ltx]}
# Do not emit a bitstream automatically with negative timed path slack.
set bad [get_timing_paths -quiet -slack_lesser_than 0 -max_paths 1]
if {[llength $bad]} {error "Timing failed. Review timing.rpt; do not waive the failure."}
write_bitstream -force [file join $out puf.bit]
puts "Build complete: $out. Inspect all timing/CDC/DRC and physical ring structure before use."
