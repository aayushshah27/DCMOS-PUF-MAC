# Export the same implemented design without closing or editing the open GUI project.
set here [file dirname [file normalize [info script]]]
cd $here
set_param board.repoPaths [list $here/boards]
open_checkpoint $here/design/control.runs/impl_1/pynq_mac_routed.dcp
source $here/export.tcl
close_design
