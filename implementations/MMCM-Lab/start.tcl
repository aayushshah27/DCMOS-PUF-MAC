set lab [file dirname [file normalize [info script]]]
cd $lab
if {[file exists project/phase_lab.xpr]} {
    open_project project/phase_lab.xpr
} else {
    create_project phase_lab project -part xc7z020clg400-1
}
puts "PHASE LAB | Standalone MMCM experiment, separate from V4.1"
proc wait_for_sources {} {
    global lab
    if {![file exists $lab/READY]} {after 2000 wait_for_sources;return}
    if {[current_project -quiet] ne "phase_lab"} {return}
    if {[catch {source $lab/sim.tcl} problem]} {puts "PHASE_LAB_ERROR $problem"}
}
if {[lsearch -exact $argv -live] >= 0} {after 2000 wait_for_sources}
