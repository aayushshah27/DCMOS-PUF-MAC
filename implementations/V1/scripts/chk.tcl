
puts "TOTAL PARTS: [llength [get_parts]]"

puts "Z020 MATCHES: [get_parts -quiet *7z020*]"

puts "FAMILIES: [lsort -unique [get_property FAMILY [get_parts]]]"

