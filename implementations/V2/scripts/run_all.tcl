# One command, whole flow, with gates:
#   vivado -mode batch -source scripts/run_all.tcl
# create project -> simulate -> synth -> implement(route) -> verify -> bitstream
# Stops (error) at the first failure; never forces a bitstream.
set root [file normalize [file join [file dirname [info script]] ..]]
set sdir [file join $root scripts]
set proj_dir [file join $root build demo_cro]
set jobs 8

source [file join $sdir create_project.tcl]

# 1. simulation
launch_simulation
run all
set slog [file join $proj_dir puf.sim sim_1 behav xsim simulate.log]
set fh [open $slog r]; set txt [read $fh]; close $fh
if {![string match "*PASS: edge counter, wrap flag, reset*" $txt]} {error "Simulation did not report PASS (see $slog)"}
close_sim
puts "PASS: simulation"

# 2. synthesis
launch_runs synth_1 -jobs $jobs
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {error "Synthesis failed"}

# 3. implementation up to routing
launch_runs impl_1 -to_step route_design -jobs $jobs
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {error "Implementation failed"}

# 4. verification gates + reports (build/demo_cro/verify/)
set fail 0
source [file join $sdir verify_puf_impl.tcl]
if {$fail} {error "Verification gates failed; read build/demo_cro/verify/*.rpt. No bitstream generated."}
close_design

# 5. bitstream
launch_runs impl_1 -to_step write_bitstream -jobs $jobs
wait_on_run impl_1
set bit [file join $proj_dir puf.runs impl_1 puf_demo.bit]
if {![file exists $bit]} {error "write_bitstream failed"}
puts "DONE: $bit  (still READ the verify reports before trusting it)"
