set_property PACKAGE_PIN H16 [get_ports clk125]
set_property IOSTANDARD LVCMOS33 [get_ports *]
create_clock -name ref125 -period 8.000 [get_ports clk125]
# Bench interface budgets relative to a phase-aligned external 50 MHz source.
create_clock -name bench50 -period 20.000
set_input_delay -clock bench50 -min 3.0 [get_ports {word[*] rst_in}]
set_input_delay -clock bench50 -max 6.0 [get_ports {word[*] rst_in}]
set_output_delay -clock bench50 -min -0.5 [get_ports mismatch]
set_output_delay -clock bench50 -max 1.0 [get_ports mismatch]
