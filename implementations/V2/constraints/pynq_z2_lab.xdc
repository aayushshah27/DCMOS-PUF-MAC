set_property -dict {PACKAGE_PIN H16 IOSTANDARD LVCMOS33} [get_ports clk]
create_clock -name refclk -period 8.000 [get_ports clk]
foreach pin {R14 P14 N16 M14} idx {0 1 2 3} {
    set_property -dict [list PACKAGE_PIN $pin IOSTANDARD LVCMOS33] [get_ports led\[$idx\]]
}
