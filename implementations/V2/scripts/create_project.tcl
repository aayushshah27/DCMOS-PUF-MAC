# Creates the managed Vivado project from SOURCES ONLY (no generated files are shipped).
#   GUI:   Tools > Run Tcl Script... > scripts/create_project.tcl
#   Batch: vivado -mode batch -source scripts/create_project.tcl
# Project is created in build/demo_cro/ (git-ignored, safe to delete any time).
set root [file normalize [file join [file dirname [info script]] ..]]
set proj_dir [file join $root build demo_cro]
create_project -force puf $proj_dir -part xc7z020clg400-1
set_property target_language Verilog [current_project]

# --- design sources (demo build; puf_lab.v needs a VIO IP, use build.tcl lab) ---
add_files -fileset sources_1 -norecurse [list \
    [file join $root rtl puf_oscillator.v] [file join $root rtl puf_bank.v] \
    [file join $root rtl puf_edge_counter.v] [file join $root rtl puf_core.v] \
    [file join $root rtl puf_demo.v]]
set_property top puf_demo [get_filesets sources_1]
set_property generic {CRO=1} [get_filesets sources_1]

# --- constraints ---
add_files -fileset constrs_1 -norecurse [file join $root constraints pynq_z2_demo.xdc]
set_property target_constrs_file [file join $root constraints pynq_z2_demo.xdc] [current_fileset -constrset]
# PUF loop/clock constraints: implementation only, after the pin XDC
set pc [file join $root constraints puf_physical.tcl]
add_files -fileset constrs_1 -norecurse $pc
set f [get_files -of_objects [get_filesets constrs_1] $pc]
set_property USED_IN_SYNTHESIS false $f
set_property USED_IN_SIMULATION false $f
set_property USED_IN_IMPLEMENTATION true $f
set_property PROCESSING_ORDER LATE $f

# --- simulation: counter testbench (RTL only, no primitive stubs) ---
add_files -fileset sim_1 -norecurse [list \
    [file join $root rtl puf_edge_counter.v] [file join $root sim tb_counter.sv]]
set_property top tb_counter [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {all} -objects [get_filesets sim_1]

puts "INFO: project created at $proj_dir"
