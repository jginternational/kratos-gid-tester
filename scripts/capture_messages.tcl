# Sourced at the start of each .bch (after loading the kratos problemtype).
# Copies every GiD 'W' message to $::tester_messages_file, so warnings and
# errors that the problemtype only reports with W (e.g. "Problem Writing MDPA
# block") end up in the tester report. The original W is still called.
if {[info commands ::_tester_original_W] eq ""} {
    # W may not be loaded yet (autoloaded on first use)
    if {[info commands ::W] eq ""} {catch {auto_load ::W}}
    if {[info commands ::W] ne ""} {
        rename ::W ::_tester_original_W
    } else {
        proc ::_tester_original_W {args} {}
    }
    proc ::W {args} {
        catch {
            set f [open $::tester_messages_file a]
            puts $f [join $args]
            close $f
        }
        catch {::_tester_original_W {*}$args}
    }
}
