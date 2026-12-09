# SPDX-License-Identifier: AGPL-3.0-or-later
# Checks app/main.tcl in ztk --headless with a WAV file in
# place of the microphone. main.tcl sources this file with `-test`;
# tests/run-tests.sh runs it with whisper-tiny in a cache of its
# own. The checks follow a user: the search and the chips of the model
# page, a click on a model of the cache, the progress line, the
# microphone check, then the key of Dictate, the live text of the WAV
# file, the bars (at about 60 fps in a window), Copy, and Clear. Pictures of the steps
# go to the folder of the option -shots of main.tcl when it is given. The file prints
# one line for each check and exits with 1 when a check fails.

set ::failed 0
fconfigure stdout -buffering line
proc ok {name cond} {
    set v [uplevel 1 [list expr $cond]]
    puts "[expr {$v ? "ok" : "FAIL"}]: $name"
    if {!$v} { set ::failed 1 }
}
proc done {} {
    audio::stop
    puts "earshot.tcl: [expr {$::failed ? "failed" : "done"}]"
    exit $::failed
}
proc at {w} {
    list [expr {[winfo rootx $w] - [winfo rootx .] + [winfo width $w] / 2}] \
        [expr {[winfo rooty $w] - [winfo rooty .] + [winfo height $w] / 2}]
}
proc click {w} {
    lassign [at $w] x y
    ztk::inject . motion $x $y
    ztk::inject . press 1 $x $y
    ztk::inject . release 1 $x $y
    update
}
# Waits up to MS for the expression COND, with the event loop running.
proc waitFor {cond ms} {
    set end [expr {[clock milliseconds] + $ms}]
    while {![uplevel #0 [list expr $cond]] && [clock milliseconds] < $end} {
        after 20 {set ::tick 1}
        vwait ::tick
    }
    uplevel #0 [list expr $cond]
}
proc shot {name} {
    if {[opt -shots] eq ""} return
    set f [open [file join [opt -shots] $name.png] wb]
    puts -nonewline $f [binary decode base64 [ztk::snapshot .]]
    close $f
}
proc cards {} { llength [winfo children .setup.body.pick.view.list] }
proc search {text} { set ::setup::search $text; update }

# The model step.
update
ok "the first run starts at the model step" {[winfo ismapped .setup.body.pick] && $::setup::current eq "pick"}
ok "the catalog has four cards" {[cards] == 4}
search "base"
ok "the search keeps the matching card" {[cards] == 1 && [.setup.body.pick.view.list.c0.title cget -text] eq "Whisper Base"}
search "no such model"
ok "a search with no match says so" {[winfo exists .setup.body.pick.view.list.none]}
search ""
click .setup.body.pick.bar.downloaded
ok "the chip Downloaded keeps the models of the cache" {[cards] == [llength [glob -nocomplain -types d -directory [ztcl::speech cache] *]]}
click .setup.body.pick.bar.small
ok "the chip Small keeps the models under 400 MB" {[cards] == 2}
click .setup.body.pick.bar.all
ok "the chip All gives the four cards back" {[cards] == 4}
set tiny ""
set other ""
foreach c [winfo children .setup.body.pick.view.list] {
    if {[$c.title cget -text] eq "Whisper Tiny"} { set tiny $c }
    if {$other eq "" && ![winfo exists $c.act.state] && ![winfo exists $c.act.use]} { set other $c }
}
click $tiny.note
ok "a click on a model of the cache makes it current" {$::setup::model eq "whisper-tiny"}
ok "the current model has a check" {[$tiny.act.state cget -text] eq "✓ Current"}
ok "Continue is on with a current model" {[.setup.foot.next cget -state] eq "normal"}
if {$other ne ""} {
    ok "a model out of the cache has a Download button" {[$other.act.get cget -text] eq "Download"}
    click $other.note
    ok "a click on a model out of the cache leaves the current one" {$::setup::model eq "whisper-tiny"}
}
# The numbers of the progress keep their place as the digits change.
setup::progressText $tiny 1000000 154000000 1100000 "9 s left"
update
set w0 [winfo reqwidth $tiny.prog.line.done]
set x0 [winfo reqwidth $tiny.prog.line]
setup::progressText $tiny 88000000 154000000 38800000 "45 s left"
update
ok "the progress line keeps its width as the digits change" {[winfo reqwidth $tiny.prog.line.done] == $w0 && [winfo reqwidth $tiny.prog.line] == $x0}
if {$other ne ""} {
    # A row during a download: the bar, the numbers, and Cancel.
    foreach n [array names ::setup::rows] { if {$::setup::rows($n) eq $other} { set ::setup::busy $n } }
    setup::rowsAll
    setup::nextState
    $other.prog.bar configure -value 380
    setup::progressText $other 368000000 969000000 38800000 "15 s left"
    update
    ok "a row that downloads shows its bar and Cancel" {[winfo ismapped $other.prog.bar] && [winfo exists $other.act.stop]}
    ok "Continue waits for the download" {[.setup.foot.next cget -state] eq "disabled"}
    update
    shot setup-download
    ok "the list scrolls when its rows are taller than the page" {[winfo ismapped .setup.body.pick.sb]}
    lassign [at .setup.body.pick.view] x y
    event generate .setup.body.pick.view <MouseWheel> -delta -120 -x 10 -y 10
    update
    ok "the wheel scrolls the list" {[lindex [.setup.body.pick.view yview] 0] > 0}
    .setup.body.pick.view yview moveto 0
    set ::setup::busy ""
    setup::rowsAll
    setup::nextState
}
shot setup-model
click .setup.foot.next
ok "the step row marks the model step done" {[.setup.steps.s0.dot cget -text] eq "✓"}

# The microphone step, with the WAV file.
ok "the microphone step follows" {$::setup::current eq "mic"}
ok "the check hears the voice of the WAV file" [waitFor {$::setup::heard >= 10} 8000]
ok "the check turns green" {[string match "✓*" [.setup.body.mic.check cget -text]]}
ok "the bars move with the voice" {[tcl::mathfunc::max {*}$::wave::heights(.setup.body.mic.wave)] > 8}
shot setup-mic
click .setup.foot.next

# The main screen.
ok "the main screen follows the setup" {[winfo ismapped .main] && $::app::model ne ""}
ok "the settings keep the model and the end of the setup" {$::app::conf(model) eq "whisper-tiny" && $::app::conf(setup) == 1 &&
    [file exists [file join $::app::confDir settings.txt]]}
ok "the model menu lists the model of the cache" {[.main.head.model.m entrycget 0 -label] eq "Whisper Tiny"}
ok "the languages come from the model" {[llength [.main.head.lang cget -values]] > 50}
ok "Copy waits for text" {[.main.foot.copy cget -state] eq "disabled"}

set mods [expr {[tk windowingsystem] eq "aqua" ? 8 : 4}]
focus -force .main.doc.text
ztk::inject . key d -state $mods
update
ok "the key starts the dictation" {$::dictate::state eq "listening" && [.main.live.row.go cget -text] eq "Stop"}
set f0 [wave::frames .main.live.wave]
set t0 [clock milliseconds]
ok "the final text of the WAV file comes in" [waitFor {[string match -nocase "*brown fox*" [dictate::content]]} 60000]
set fps [expr {1000.0 * ([wave::frames .main.live.wave] - $f0) / max(1, [clock milliseconds] - $t0)}]
puts "   bars: [format %.0f $fps] frames a second"
# A headless ztk runs the timers with no wait, so the rate is the
# 60 fps of the timer only in a window. Headless, each bar must draw.
set bars [expr {([clock milliseconds] - $t0) / 40}]
if {$fps > 200} {
    ok "the bars draw a frame for each new bar" {[wave::frames .main.live.wave] - $f0 >= $bars}
} else {
    ok "the bars draw at about 60 frames a second" {$fps > 45 && $fps < 70}
}
shot main-live
ztk::inject . key d -state $mods
update
ok "the key stops the dictation" {$::dictate::state eq "idle" && [.main.live.row.go cget -text] eq "Dictate"}
set text [dictate::content]
puts "   text: $text"
ok "the text has the words of the WAV file" {[string match -nocase "*quick brown fox*lazy dog*" $text]}
ok "no partial text stays after the stop" {[.main.doc.text tag ranges partial] eq ""}
ok "the count of words follows the text" {[.main.foot.count cget -text] eq "[llength $text] words"}
click .main.foot.copy
ok "Copy puts the text on the clipboard" {[clipboard get] eq $text}
shot main-done
click .main.foot.clear
ok "Clear empties the text" {[dictate::content] eq "" && [winfo ismapped .main.doc.empty]}
done
