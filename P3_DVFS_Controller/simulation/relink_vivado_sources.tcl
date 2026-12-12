# ---------------------------------------------------------------------------
# Re-point the Vivado project at the Git working copy of the P3 sources.
#
# Problem this solves: modules created with Add Sources -> Create File live
# under dvfs.srcs/, which the root .gitignore excludes. Their committed copies
# are therefore hand-maintained duplicates that drift silently. Two legacy
# files (p3_dvfs_controller.v, p3_dvfs_tb.v) were also referenced from a
# different checkout of the repository.
#
# After running this, every P3 RTL file and testbench in the project is the
# file in this Git worktree, so Vivado edits the Git working copy directly and
# there is only one copy of each file.
#
# HOW TO RUN
#   1. Open the dvfs project in Vivado.
#   2. Tcl Console:  source C:/Users/anand/sruthi/GPU_DVFS_P3/P3_DVFS_Controller/simulation/relink_vivado_sources.tcl
#   3. Re-run the behavioral simulations.
#   4. Only once they pass, delete the orphaned files this script prints.
#
# WHAT IT DOES NOT DO
#   - Nothing is deleted from disk. remove_files only drops the project's
#     reference; the old file stays where it was until you remove it by hand.
#   - P1-owned sources (p1_*.v, tb_p1_*.v) are never touched. The project keeps
#     referencing them from the P1 checkout. In particular the copy of
#     P1_PLL/rtl/p1_pll_transition_cost.v on the P3 branch is NOT added to the
#     project, because that would define the module twice.
#
# TOPS
#   Once the final top module and its testbench exist in the worktree, the
#   synthesis top is set to p3_dvfs_top and the simulation top to
#   tb_p3_dvfs_top. If either file is missing, the old tops are kept.
#
# The script is safe to run repeatedly: files already referenced from this
# worktree are reported as ALREADY and left alone.
# ---------------------------------------------------------------------------

# Locate the P3 block from this script's own position (.../simulation/..),
# falling back to the known path when the script is pasted into the console.
set repo [file normalize [file join [file dirname [info script]] ..]]
if {![file isdirectory "$repo/rtl"] || ![file isdirectory "$repo/tb"]} {
    set repo "C:/Users/anand/sruthi/GPU_DVFS_P3/P3_DVFS_Controller"
}
if {![file isdirectory "$repo/rtl"] || ![file isdirectory "$repo/tb"]} {
    error "Repo worktree not found at $repo - check the path before continuing."
}
puts "P3 worktree block: $repo"

# Remember the tops so they can be restored after the relink.
set saved_top(sources_1) [get_property top [get_filesets sources_1]]
set saved_top(sim_1)     [get_property top [get_filesets sim_1]]

# Every P3 source in the worktree: {path fileset}
# rtl/*.v belongs to sources_1, tb/*.v belongs to sim_1.
set targets {}
foreach f [lsort [glob -nocomplain -directory "$repo/rtl" *.v]] {
    lappend targets [list [file normalize $f] sources_1]
}
foreach f [lsort [glob -nocomplain -directory "$repo/tb" *.v]] {
    lappend targets [list [file normalize $f] sim_1]
}

set orphans {}
set other_checkout {}
set n_added 0
set n_already 0

foreach t $targets {
    lassign $t newpath fileset
    set name [file tail $newpath]
    set already 0

    # Drop every existing reference to a file of this name that is not the
    # worktree copy, whichever fileset it sits in.
    # File objects become invalid once removed, so take their paths as plain
    # strings first and only then remove by path.
    foreach fs {sources_1 sim_1} {
        set rawpaths {}
        foreach old [get_files -quiet -of_objects [get_filesets $fs] *$name] {
            lappend rawpaths [get_property NAME $old]
        }
        foreach rawpath [lsort -unique $rawpaths] {
            set oldpath [file normalize $rawpath]
            if {[file tail $oldpath] ne $name} { continue }
            if {[string equal -nocase $oldpath $newpath]} {
                set already 1
                continue
            }
            # A sources_1 file is also visible through sim_1; skip it if an
            # earlier pass already dropped the reference.
            if {[llength [get_files -quiet -of_objects [get_filesets $fs] $rawpath]] == 0} { continue }
            remove_files -fileset [get_filesets $fs] $rawpath
            puts "REMOVED $name reference -> $oldpath"
            if {[string match -nocase "*.srcs/*" $oldpath]} {
                lappend orphans $oldpath
            } else {
                lappend other_checkout $oldpath
            }
        }
    }

    if {$already} {
        puts "ALREADY $name - already referenced from the worktree"
        incr n_already
        continue
    }

    add_files -norecurse -fileset [get_filesets $fileset] $newpath
    puts "ADDED   $name <- $newpath"
    incr n_added
}

# Use the final P3 top and its testbench when both exist in the worktree,
# otherwise restore the tops exactly as they were.
if {[file exists "$repo/rtl/p3_dvfs_top.v"] && [file exists "$repo/tb/tb_p3_dvfs_top.v"]} {
    set saved_top(sources_1) p3_dvfs_top
    set saved_top(sim_1)     tb_p3_dvfs_top
}
foreach fs {sources_1 sim_1} {
    if {$saved_top($fs) ne ""} {
        set_property top $saved_top($fs) [get_filesets $fs]
    }
}
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

puts "\n--- Tops ---"
puts "  sources_1: [get_property top [get_filesets sources_1]]"
puts "  sim_1    : [get_property top [get_filesets sim_1]]"

puts "\n--- Current P3 source references ---"
set stray 0
foreach f [lsort [get_files -quiet *p3_*.v]] {
    set p [file normalize $f]
    if {[string match -nocase "$repo/*" $p]} {
        puts "  ok     $p"
    } elseif {[string match "tb_p1_*" [file tail $p]]} {
        puts "  P1     $p   (P1-owned testbench, left untouched)"
    } else {
        puts "  STRAY  $p"
        incr stray
    }
}

puts "\n--- P1 source references (left untouched) ---"
foreach f [lsort [get_files -quiet *p1_*.v]] { puts "  [file normalize $f]" }

# Duplicate-module check across every Verilog file in the project.
puts "\n--- Duplicate module check ---"
array unset defs
foreach f [get_files -quiet *.v] {
    set p [file normalize $f]
    if {![file exists $p]} { puts "  MISSING ON DISK: $p"; continue }
    # Vivado rescans sources in the background after a relink and can hold a
    # file briefly, so retry a few times before giving up.
    set ok 0
    for {set try 0} {$try < 10 && !$ok} {incr try} {
        if {[catch {
            set fh [open $p r]
            set text [read $fh]
            close $fh
        } msg]} {
            catch {close $fh}
            after 300
        } else {
            set ok 1
        }
    }
    if {!$ok} {
        puts "  COULD NOT READ $p: $msg"
        continue
    }
    foreach {whole mod} [regexp -all -inline -line {^\s*module\s+([A-Za-z_][A-Za-z0-9_$]*)} $text] {
        lappend defs($mod) $p
    }
}
set dups 0
foreach mod [lsort [array names defs]] {
    set files [lsort -unique $defs($mod)]
    if {[llength $files] > 1} {
        incr dups
        puts "  DUPLICATE module $mod:"
        foreach p $files { puts "    $p" }
    }
}
if {$dups == 0} {
    puts "  none - [array size defs] modules, each defined once"
}

if {[llength $orphans]} {
    puts "\n--- Orphaned copies under dvfs.srcs (no longer referenced) ---"
    puts "Delete these ONLY after the simulations pass:"
    foreach o $orphans { puts "  $o" }
} else {
    puts "\nNo orphaned copies under dvfs.srcs."
}

if {[llength $other_checkout]} {
    puts "\n--- No longer referenced, owned by another checkout (do NOT delete) ---"
    foreach o $other_checkout { puts "  $o" }
}

puts "\nSummary: $n_added added, $n_already already linked, $stray stray P3 references, $dups duplicate modules."
