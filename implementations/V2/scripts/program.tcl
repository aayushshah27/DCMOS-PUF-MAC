# vivado -mode batch -source scripts/program.tcl -tclargs build/lab_cro/puf.bit
if {[llength $argv]!=1} {error "Supply one .bit path"}
set bit [file normalize [lindex $argv 0]]
if {![file exists $bit]} {error "Missing bitstream $bit"}
open_hw_manager
connect_hw_server
open_hw_target
set ds [get_hw_devices -filter {PART =~ xc7z020*}]
if {[llength $ds]!=1} {error "Select exactly one PYNQ-Z2 xc7z020 device; found $ds"}
set d [lindex $ds 0];current_hw_device $d
set_property PROGRAM.FILE $bit $d
set ltx [file rootname $bit].ltx
if {[file exists $ltx]} {set_property PROBES.FILE $ltx $d}
program_hw_devices $d
refresh_hw_device $d
