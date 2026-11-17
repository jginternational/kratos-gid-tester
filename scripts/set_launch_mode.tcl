# Sourced from a .bch to change the Kratos launch mode of the case.
# Set ::tester_launch_mode before sourcing it ("Default", "External python"...).
# "External python" uses GiD's own python executable, which has Kratos installed.
# Restore "Default" at the end of the case: preferences persist between cases.
if {$::tester_launch_mode eq "External python"} {
    Kratos::ManagePreferences SetValue python_path [Kratos::GetDefaultPythonPath]
}
Kratos::ManagePreferences SetValue launch_configuration $::tester_launch_mode
