# Run ONCE in the Vivado Tcl console with the managed project open:
#   open_project <...>/build/demo_cro/puf.xpr
#   source <...>/scripts/apply_puf_constraints.tcl
# Option A (default): add puf_physical.tcl to constrs_1 as an implementation-only
#                     unmanaged constraints file.
# Option B (fallback): set ::puf_use_prehook 1 before sourcing to attach it as an
#                      opt_design pre-hook instead. Use A OR B, never both.
set root [file normalize [file join [get_property DIRECTORY [current_project]] .. ..]]
set tclc [file join $root constraints puf_physical.tcl]
if {![file exists $tclc]} {error "missing $tclc"}

if {![info exists ::puf_use_prehook]} {set ::puf_use_prehook 0}

if {!$::puf_use_prehook} {
    # drop a previous attachment if re-run
    foreach f [get_files -quiet -of_objects [get_filesets constrs_1] *puf_physical.tcl] {remove_files -fileset constrs_1 $f}
    add_files -fileset constrs_1 -norecurse $tclc
    set f [get_files -of_objects [get_filesets constrs_1] $tclc]
    set_property USED_IN_SYNTHESIS false $f
    set_property USED_IN_SIMULATION false $f
    set_property USED_IN_IMPLEMENTATION true $f
    set_property PROCESSING_ORDER LATE $f
    report_property $f
} else {
    set_property STEPS.OPT_DESIGN.TCL.PRE $tclc [get_runs impl_1]
}

# Fresh implementation; synth_1 is not affected (file is implementation-only).
reset_run impl_1
puts "INFO: constraints attached. Next: launch_runs impl_1 -to_step route_design -jobs 8 ; wait_on_run impl_1 ; source verify_puf_impl.tcl"
