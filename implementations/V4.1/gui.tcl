set here [file dirname [file normalize [info script]]]
cd $here
set_param board.repoPaths [list $here/boards]
proc display_control {} {
    global here
    set state [get_property STATUS [get_runs impl_1]]
    if {[regexp -nocase {error|fail|cancel} $state]} {puts "ROUTE_FAILED $state";return}
    if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {after 5000 display_control;return}
    puts "GUI_OPENING $state"
    open_run impl_1
    if {[catch {source $::here/export.tcl} problem]} {puts "EXPORT_FAILED $problem"}
    source $::here/tabs.tcl
}
if {[file exists $here/design/control.xpr]} {
    open_project $here/design/control.xpr
} else {
    source $here/platform.tcl
    open_project $here/design/control.xpr
    add_files [glob $here/rtl/*.v $here/rtl/*.sv]
    set_property top pynq_mac [current_fileset]
    set_property STEPS.SYNTH_DESIGN.ARGS.FLATTEN_HIERARCHY none [get_runs synth_1]
    set_property STEPS.SYNTH_DESIGN.ARGS.MAX_DSP 0 [get_runs synth_1]
    update_compile_order -fileset sources_1
    launch_runs impl_1 -to_step route_design -jobs 2
}
open_bd_design [get_files system.bd]
after 4000 display_control
