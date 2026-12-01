# Run the four unmodified, generated SQLite boundary scripts against a Truss executable.
lassign $argv source_dir bundle image
set source_dir [file normalize $source_dir]
set bundle [file normalize $bundle]
set command [list $bundle/ld-linux-x86-64.so.2 --inhibit-cache --library-path $bundle $bundle/$image]

proc evaluate {operation script} {
    global command
    if {$operation ne "eval"} { error "unexpected db operation $operation" }
    set cells {}
    # The pinned boundary fixtures use semicolons only as statement separators.
    foreach statement [split $script ";"] {
        set sql [string trim $statement]
        if {$sql eq ""} continue
        set bytes [exec -keepnewline {*}$command $sql]
        if {$bytes ne ""} {
            if {[string index $bytes end] ne "\n"} { error "truncated row" }
            lappend cells {*}[lrange [split $bytes "\n"] 0 end-1]
        }
    }
    return $cells
}

proc file_dirname {operation path} {
    if {$operation ne "dirname"} { error "unexpected file operation $operation" }
    return [file dirname $path]
}

set total 0
foreach {number required} {1 1511 2 3021 3 1896 4 54} {
    set name boundary$number.test
    set file [open [file join $source_dir test $name]]
    set script [read $file]
    close $file
    file mkdir $name
    cd $name
    if {[file exists boundary.db]} { error "requires a fresh directory" }
    set child [interp create -safe]
    interp alias $child db {} evaluate
    $child eval {
        proc source path { if {$path ne "./tester.tcl"} { error "unexpected source $path" } }
        proc working_64bit_int {} { return 1 }
        proc ifcapable {cap script} { if {$cap ne "!altertable"} { error "unexpected capability $cap" } }
        proc finish_test {} {}
        proc do_test {name body expected} {
            if {[catch {uplevel 1 $body} result]} { error "$name: $result" }
            if {[list {*}$result] ne [list {*}$expected]} { error "$name: expected <$expected>, got <$result>" }
            incr ::count
        }
        set count 0
    }
    interp alias $child file {} file_dirname
    $child eval [list set argv0 $name]
    $child eval $script
    set count [$child eval {set count}]
    interp delete $child
    if {$count != $required} { error "$name ran $count of $required" }
    incr total $count
    puts "$name passed $count cases"
    cd ..
}
puts "Passed $total SQLite boundary cases"
