# Get the current design, add it to the schematic, and fill it.
array set info [simcontrol info]
set scope [lindex [split $info(Design) ":."] 1]

# Attempt to select it.
select set -type scope $scope

# Check if something is selected.
if {[select get -type scope] == ""} {
    # Nothing selected. Try selecting ":" scope for VHDL.
    set scope ":"
    select set -type scope $scope
    if {[select get -type scope] == ""} {
    error "Unable to extract top level scope from design."
    }
}

# Add the selected scope to the schematic
schematic add -selected

# Fill the scope
schematic invoke Edit>FillModules
