# Run from an empty build folder containing boards/, rtl/ and the Tcl sources.
set here [file dirname [file normalize [info script]]]
cd $here
set_param board.repoPaths [list $here/boards]
set part xc7z020clg400-1
create_project control ./design -part $part
set board [lindex [get_board_parts -quiet tul.com.tw:pynq-z2:part0:*] end]
if {$board eq ""} {error "Missing TUL PYNQ-Z2 board definition"}
puts "TARGET_BOARD $board"
set_property board_part $board [current_project]
set_property target_language Verilog [current_project]
create_bd_design system
proc ip {n type} {
    set def [lindex [get_ipdefs -all xilinx.com:ip:$type:*] end]
    puts "IP $n $def"
    return [create_bd_cell -type ip -vlnv $def $n]
}
proc link {args} {
    set nodes {}
    foreach arg $args {
        if {[string first "/" $arg]==-1} {lappend nodes [get_bd_ports $arg]} else {lappend nodes [get_bd_pins $arg]}
    }
    connect_bd_net {*}$nodes
}
set ps [ip ps7 processing_system7]
apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 -config {make_external "FIXED_IO, DDR" apply_board_preset "1" Master "Disable" Slave "Disable"} $ps
set_property -dict [list CONFIG.PCW_USE_M_AXI_GP0 {1} CONFIG.PCW_USE_M_AXI_GP1 {0} CONFIG.PCW_EN_CLK0_PORT {1} CONFIG.PCW_EN_RST0_PORT {1} CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {100}] $ps
puts "BOARD_PARAMS crystal=[get_property CONFIG.PCW_CRYSTAL_PERIPHERAL_FREQMHZ $ps] DDR=[get_property CONFIG.PCW_UIPARAM_DDR_PARTNO $ps]"
if {abs([get_property CONFIG.PCW_CRYSTAL_PERIPHERAL_FREQMHZ $ps]-50)>0.1} {error "PS preset not applied"}
set clk [ip clocks clk_wiz]
set_property -dict [list CONFIG.PRIM_SOURCE {No_buffer} CONFIG.PRIM_IN_FREQ {100.000} CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {50.000} CONFIG.CLKOUT2_USED {true} CONFIG.CLKOUT2_REQUESTED_OUT_FREQ {50.000} CONFIG.CLKOUT2_REQUESTED_PHASE {180.000} CONFIG.USE_LOCKED {true} CONFIG.USE_RESET {false}] $clk
set rst [ip reset_ctrl proc_sys_reset]
set bus [ip lite axi_protocol_converter]
set_property -dict [list CONFIG.SI_PROTOCOL {AXI3} CONFIG.MI_PROTOCOL {AXI4LITE}] $bus
set gpio [ip mac_io axi_gpio]
set_property -dict [list CONFIG.C_GPIO_WIDTH 32 CONFIG.C_GPIO2_WIDTH 32 CONFIG.C_IS_DUAL 1 CONFIG.C_ALL_OUTPUTS 1 CONFIG.C_ALL_INPUTS_2 1 CONFIG.C_DOUT_DEFAULT 0x00000000] $gpio
create_bd_port -dir O -from 31 -to 0 command
create_bd_port -dir I -from 31 -to 0 status
create_bd_port -dir O -type clk main_clk
create_bd_port -dir O -type clk shadow_clk
create_bd_port -dir O -from 0 -to 0 -type rst resetn
set_property CONFIG.POLARITY ACTIVE_LOW [get_bd_ports resetn]
link ps7/FCLK_CLK0 clocks/clk_in1
link ps7/FCLK_RESET0_N reset_ctrl/ext_reset_in
link clocks/locked reset_ctrl/dcm_locked
link clocks/clk_out1 main_clk ps7/M_AXI_GP0_ACLK lite/aclk mac_io/s_axi_aclk reset_ctrl/slowest_sync_clk
link clocks/clk_out2 shadow_clk
link reset_ctrl/peripheral_aresetn resetn lite/aresetn mac_io/s_axi_aresetn
link mac_io/gpio_io_o command
link mac_io/gpio2_io_i status
connect_bd_intf_net [get_bd_intf_pins ps7/M_AXI_GP0] [get_bd_intf_pins lite/S_AXI]
connect_bd_intf_net [get_bd_intf_pins lite/M_AXI] [get_bd_intf_pins mac_io/S_AXI]
assign_bd_address -offset 0x41200000 -range 64K -target_address_space [get_bd_addr_spaces ps7/Data] [get_bd_addr_segs mac_io/S_AXI/Reg]
validate_bd_design
save_bd_design
set bd [get_files system.bd]
set_property synth_checkpoint_mode None $bd
generate_target all $bd
set wrapper [make_wrapper -files $bd -top]
puts "WRAPPER $wrapper"
puts "PLATFORM_READY"
close_project
