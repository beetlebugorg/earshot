# SPDX-License-Identifier: AGPL-3.0-or-later
#! The first run: two steps, with a row at the top that shows the state
#! of each one (done, current, or still to do).
#!
#!   1 Models       one page for the choice and the download: a row for
#!                  each model with its size, its license, the speed, the
#!                  accuracy, and the languages, and a Download button. A
#!                  download shows its bar, the bytes, the speed, and the
#!                  time left in its row; Cancel keeps the part file, and
#!                  the next Download goes on from its end. A model in the
#!                  cache has Use, and the current model a check. Continue
#!                  is on when the current model is in the cache.
#!   2 Microphone   the live bars of wave.tcl, and a check that turns
#!                  green when the level of a voice comes in. A muted
#!                  input (only zeros) gives the hint of the privacy
#!                  setting of the system.
#!
#! setup::show MODE opens the flow: first (both steps) or add (the models
#! only, from the model menu of the main screen). At the end it calls
#! app::finishSetup with the name of the model.
#!
#! fetch blocks until the files are in the cache, so its -progress
#! command runs `update`: the window draws the bar and takes the click
#! of Cancel during the download. The numbers of the progress are labels
#! of their own with a fixed width and a monospace font, so the line does
#! not move as the digits change.

namespace eval setup {
    variable mode first
    variable steps {pick mic}
    variable current pick
    variable model ""        ;# the current model: in the cache, or ""
    variable filter all
    variable search ""
    variable busy ""         ;# the model of the download that runs, or ""
    variable cancel 0
    variable heard 0         ;# blocks with the level of a voice
    variable blocks 0
    variable got             ;# per file: bytes in the cache
    variable started 0
    variable rows            ;# per model: the row that shows it
    variable errors          ;# per model: the error of its last download
    variable labels {pick Models mic Microphone}
}

proc setup::build {w} {
    variable search
    frame $w
    ztk::class $w add page

    label $w.title -text "Set up dictation"
    ztk::class $w.title add title
    label $w.sub -text "Speech to text that runs on this computer. Nothing you say leaves it."
    ztk::class $w.sub add subtitle
    frame $w.steps
    ztk::class $w.steps add steps
    frame $w.body
    ztk::class $w.body add body
    frame $w.foot
    ztk::class $w.foot add foot
    button $w.foot.back -text "Back" -command [namespace code back]
    button $w.foot.next -text "Continue" -default active -command [namespace code next]
    ztk::class $w.foot.next add primary
    label $w.foot.note -text ""
    ztk::class $w.foot.note add note
    pack $w.foot.next -side right
    pack $w.foot.back -side right -padx {0 8}
    pack $w.foot.note -side left

    grid $w.title -sticky w -padx 32 -pady {28 0}
    grid $w.sub -sticky w -padx 32 -pady {4 16}
    grid $w.steps -sticky ew -padx 32 -pady {0 16}
    grid $w.body -sticky nsew -padx 32
    grid $w.foot -sticky ew -padx 32 -pady {16 24}
    grid columnconfigure $w 0 -weight 1
    grid rowconfigure $w 3 -weight 1

    # Step 1: the models, their downloads, and the choice.
    set p [frame $w.body.pick]
    frame $p.bar
    entry $p.bar.search -textvariable [namespace current]::search
    ztk::class $p.bar.search add search
    pack $p.bar.search -side left -fill x -expand 1
    foreach {key text} {all All downloaded Downloaded small Small} {
        button $p.bar.$key -text $text -command [list [namespace current]::setFilter $key]
        ztk::class $p.bar.$key add chip
        pack $p.bar.$key -side left -padx {8 0}
    }
    # The list scrolls: a canvas shows the frame of the rows as a window
    # item, and the scrollbar shows when the rows are taller than it. The
    # frame is a child of the canvas, so the canvas clips it.
    canvas $p.view -highlightthickness 0 -borderwidth 0 -yscrollincrement 20 \
        -yscrollcommand [list [namespace current]::scrolled $p]
    ztk::class $p.view add cards-view
    ttk::scrollbar $p.sb -orient vertical -command [list $p.view yview]
    frame $p.view.list
    ztk::class $p.view.list add cards
    $p.view create window 0 0 -window $p.view.list -anchor nw -tags rows
    bind $p.view.list <Configure> [list [namespace current]::fit $p]
    bind $p.view <Configure> [list [namespace current]::fit $p]
    bind ModelList <MouseWheel> [list [namespace current]::wheel $p %D]
    bindtags $p.view [linsert [bindtags $p.view] 0 ModelList]
    label $p.where -anchor w -justify left
    ztk::class $p.where add card-meta
    pack $p.bar -fill x -pady {0 12}
    pack $p.where -side bottom -fill x -pady {4 0}
    pack $p.view -side left -fill both -expand 1
    trace add variable search write [list apply {args { setup::cards }}]

    # Step 2: the microphone.
    set m [frame $w.body.mic]
    ztk::class $m add card
    label $m.head -text "Check the microphone" -anchor w
    ztk::class $m.head add card-title
    frame $m.row
    label $m.row.l -text "Input"
    ztk::class $m.row.l add card-meta
    ttk::combobox $m.row.input -state readonly -width 28 -textvariable ::app::conf(device)
    bind $m.row.input <<ComboboxSelected>> [namespace code listen]
    pack $m.row.l -side left
    pack $m.row.input -side left -padx {8 0}
    wave::create $m.wave
    label $m.check -anchor w -justify left
    ztk::class $m.check add check
    grid $m.head -sticky ew -padx 20 -pady {18 8}
    grid $m.row -sticky w -padx 20 -pady {0 12}
    grid $m.wave -sticky ew -padx 20
    grid $m.check -sticky ew -padx 20 -pady {12 20}
    grid columnconfigure $m 0 -weight 1
    # The width of the card sets the wrap of its text. The binding is on
    # the card, not on the label: a label that sets its own wrap from its
    # own width would change its size and loop.
    bind $m <Configure> [list [namespace current]::wrap $m.check %w]
    return $w
}

# The frame of the rows takes the width of the canvas, and the scroll
# region its height.
proc setup::fit {p} {
    set h [winfo reqheight $p.view.list]
    $p.view itemconfigure rows -width [winfo width $p.view] -height $h
    $p.view configure -scrollregion [list 0 0 [winfo width $p.view] $h]
}

# The scrollbar shows only when the rows are taller than the canvas.
proc setup::scrolled {p first last} {
    $p.sb set $first $last
    set need [expr {$first > 0.0 || $last < 1.0}]
    if {$need && ![winfo ismapped $p.sb]} {
        pack $p.sb -side right -fill y -padx {8 0} -before $p.view
    } elseif {!$need && [winfo ismapped $p.sb]} {
        pack forget $p.sb
    }
}

# The wheel and the trackpad: a notch of a wheel is 120, a step of a
# trackpad a few units.
proc setup::wheel {p delta} {
    if {abs($delta) >= 120} { set delta [expr {$delta / 120}] }
    if {$delta == 0} return
    $p.view yview scroll [expr {-$delta}] units
}

proc setup::wrap {label width} {
    set px [expr {$width - 40}]
    if {$px > 100 && $px != [$label cget -wraplength]} { $label configure -wraplength $px }
}

proc setup::show {how} {
    variable mode $how
    variable steps
    variable model
    set steps [expr {$how eq "first" ? {pick mic} : {pick}}]
    set model $::app::conf(model)
    if {$model eq "" || [models::get $model] eq "" || ![models::cached $model]} {
        set model ""
        foreach m [models::all] {
            if {[dict get $m cached]} { set model [dict get $m name]; break }
        }
    }
    go pick
}

# The row of the steps: a number (or a check) and a name for each one.
proc setup::stepper {} {
    variable steps
    variable current
    variable labels
    set w .setup.steps
    foreach c [winfo children $w] { destroy $c }
    set at [lsearch $steps $current]
    set i 0
    foreach s $steps {
        set state [expr {$i < $at ? "done" : ($i == $at ? "current" : "todo")}]
        set f [frame $w.s$i]
        ztk::class $f add step $state
        label $f.dot -text [expr {$state eq "done" ? "✓" : $i + 1}] -width 2
        ztk::class $f.dot add step-dot
        label $f.name -text [dict get $labels $s]
        ztk::class $f.name add step-name
        pack $f.dot $f.name -side left -padx {0 8}
        pack $f -side left
        if {$i < [llength $steps] - 1} {
            frame $w.r$i -height 1 -width 40
            ztk::class $w.r$i add step-rule
            pack $w.r$i -side left -padx {4 12} -fill x -expand 1
        }
        incr i
    }
}

proc setup::go {step} {
    variable current $step
    variable mode
    set b .setup.body
    foreach c [winfo children $b] { pack forget $c }
    # The model list takes the height; the microphone card keeps the
    # height of its content.
    if {$step eq "pick"} { pack $b.$step -fill both -expand 1 } else { pack $b.$step -fill x -anchor n }
    audio::stop
    wave::live $b.mic.wave 0
    stepper
    .setup.foot.back configure -text [expr {$step eq "pick" ? "Cancel" : "Back"}]
    if {$step eq "pick" && $mode eq "first"} { pack forget .setup.foot.back } else { pack .setup.foot.back -side right -padx {0 8} -after .setup.foot.next }
    .setup.foot.note configure -text ""
    switch -- $step {
        pick { cards }
        mic { listen }
    }
    nextState
}

proc setup::nextState {} {
    variable current
    variable model
    variable busy
    variable heard
    variable steps
    set last [expr {$current eq [lindex $steps end]}]
    set ok [switch -- $current {
        pick { expr {$busy eq "" && $model ne "" && [models::cached $model]} }
        mic { expr {1} }
    }]
    set text [expr {$last ? "Start dictating" : "Continue"}]
    if {$current eq "mic" && $heard < 10} { set text "Skip the check" }
    .setup.foot.next configure -text $text -state [expr {$ok ? "normal" : "disabled"}]
    .setup.foot.back configure -state [expr {$busy ne "" ? "disabled" : "normal"}]
    if {$current eq "pick"} {
        .setup.foot.note configure -text [expr {$model eq "" && $busy eq "" ? "Download a model to go on." : ""}]
    }
}

proc setup::next {} {
    variable current
    variable steps
    variable model
    if {[.setup.foot.next cget -state] eq "disabled"} return
    set i [lsearch $steps $current]
    if {$i == [llength $steps] - 1} {
        audio::stop
        app::finishSetup $model
        return
    }
    go [lindex $steps $i+1]
}

proc setup::back {} {
    variable current
    variable steps
    variable mode
    set i [lsearch $steps $current]
    if {$i == 0} {
        if {$mode eq "add"} { app::showMain }
        return
    }
    go [lindex $steps $i-1]
}

proc setup::setFilter {key} {
    variable filter $key
    cards
}

# The rows of the models that the chips and the search keep.
proc setup::cards {} {
    variable filter
    variable search
    variable rows
    variable busy
    set p .setup.body.pick
    foreach key {all downloaded small} {
        ztk::class $p.bar.$key [expr {$key eq $filter ? "add" : "remove"}] on
    }
    $p.where configure -text "A model downloads once and stays on this computer. A download that stops goes on from there."
    set l $p.view.list
    foreach c [winfo children $l] { destroy $c }
    array unset rows
    set found [models::find $filter $search]
    if {![llength $found]} {
        label $l.none -text "No model matches “[string trim $search]”."
        ztk::class $l.none add empty
        pack $l.none -pady 24
        return
    }
    set i 0
    foreach m $found {
        set name [dict get $m name]
        set c [frame $l.c$i]
        set rows($name) $c
        ztk::class $c add card model
        label $c.title -text [dict get $m title] -anchor w
        ztk::class $c.title add card-title
        frame $c.act
        label $c.note -text [dict get $m note] -anchor w
        ztk::class $c.note add card-note
        set facts [list [models::size [dict get $m bytes]] [dict get $m license]]
        if {[dict get $m speed]} { lappend facts "Speed [models::dots [dict get $m speed]]" "Accuracy [models::dots [dict get $m accuracy]]" }
        lappend facts [dict get $m languages]
        label $c.facts -text [join $facts "  ·  "] -anchor w
        ztk::class $c.facts add card-meta
        # The progress of a download: the bar, then the numbers, each in
        # a label of a fixed width.
        frame $c.prog
        ttk::progressbar $c.prog.bar -maximum 1000
        frame $c.prog.line
        foreach {part width anchor} {done 7 e of 0 w rate 5 e unit 0 w left 9 e} {
            label $c.prog.line.$part -width $width -anchor $anchor -padx 0
            ztk::class $c.prog.line.$part add card-meta
            if {$width} { $c.prog.line.$part configure -font TkFixedFont }
            pack $c.prog.line.$part -side left
        }
        label $c.prog.status -anchor w -justify left
        ztk::class $c.prog.status add status
        grid $c.prog.bar -sticky ew -pady {10 4}
        grid $c.prog.line -sticky w
        grid $c.prog.status -sticky ew
        grid columnconfigure $c.prog 0 -weight 1
        grid $c.title -row 0 -column 0 -sticky ew -padx 16 -pady {12 0}
        grid $c.act -row 0 -column 1 -rowspan 2 -sticky e -padx 16 -pady {12 0}
        grid $c.note -row 1 -column 0 -sticky ew -padx 16 -pady {2 0}
        grid $c.facts -row 2 -column 0 -columnspan 2 -sticky ew -padx 16 -pady {6 12}
        grid columnconfigure $c 0 -weight 1
        foreach part [list $c {*}[winfo children $c] {*}[winfo children $c.prog] {*}[winfo children $c.prog.line]] {
            bindtags $part [linsert [bindtags $part] 0 ModelList]
        }
        foreach part [list $c $c.title $c.note $c.facts] {
            bind $part <Button-1> [list [namespace current]::choose $name]
            bind $part <Double-Button-1> [list [namespace current]::next]
        }
        pack $c -fill x -pady {0 8}
        row $name
        incr i
    }
    $p.view yview moveto 0
    refit
}

# Shows the state of the row of NAME: current, in the cache, to
# download, or downloading.
proc setup::row {name} {
    variable rows
    variable model
    variable busy
    variable errors
    if {![info exists rows($name)] || ![winfo exists $rows($name)]} return
    set c $rows($name)
    set m [models::get $name]
    foreach w [winfo children $c.act] { destroy $w }
    ztk::class $c [expr {$name eq $model ? "add" : "remove"}] selected
    if {$busy eq $name} {
        button $c.act.stop -text "Cancel" -command [list set [namespace current]::cancel 1]
        pack $c.act.stop
        grid $c.prog -row 3 -column 0 -columnspan 2 -sticky ew -padx 16 -pady {0 12}
        $c.prog.status configure -text ""
    } elseif {[dict get $m cached]} {
        if {$name eq $model} {
            label $c.act.state -text "✓ Current"
            ztk::class $c.act.state add card-state
            pack $c.act.state
        } else {
            button $c.act.use -text "Use" -command [list [namespace current]::choose $name]
            pack $c.act.use
        }
        grid forget $c.prog
    } else {
        button $c.act.get -text "Download" -command [list [namespace current]::download $name]
        if {$busy ne ""} { $c.act.get configure -state disabled }
        pack $c.act.get
        if {[info exists errors($name)]} {
            grid $c.prog -row 3 -column 0 -columnspan 2 -sticky ew -padx 16 -pady {0 12}
            grid forget $c.prog.bar $c.prog.line
            $c.prog.status configure -text [lindex $errors($name) 0]
            foreach s {done error} { ztk::class $c.prog.status [expr {$s eq [lindex $errors($name) 1] ? "add" : "remove"}] $s }
        } else {
            grid forget $c.prog
        }
    }
}

proc setup::rowsAll {} {
    variable rows
    foreach name [array names rows] { row $name }
    refit
}

# A row that grows or shrinks changes the height of the list, which no
# <Configure> of the canvas tells: fit it again when the layout is done.
proc setup::refit {} {
    after cancel [namespace code {fit .setup.body.pick}]
    after idle [namespace code {fit .setup.body.pick}]
}

# A click on a row: a model in the cache becomes the current one.
proc setup::choose {name} {
    variable model
    variable busy
    if {$busy ne "" || ![models::cached $name]} return
    set model $name
    rowsAll
    nextState
}

proc setup::download {name} {
    variable model
    variable busy $name
    variable cancel 0
    variable got
    variable errors
    variable rows
    variable started [clock milliseconds]
    array unset got
    unset -nocomplain errors($name)
    rowsAll
    set c $rows($name)
    grid $c.prog.bar $c.prog.line
    $c.prog.bar configure -value 0
    progressText $c 0 [dict get [models::get $name] bytes] 0 ""
    $c.prog.status configure -text "Connecting…"
    nextState
    update
    set total [dict get [models::get $name] bytes]
    try {
        ztcl::speech fetch $name -progress [list [namespace current]::progress $name $total]
    } trap {ZTCL SPEECH OFFLINE} {} {
        set errors($name) {"No network. Connect and try again, or copy the model folder from another computer with ztcl::speech import." error}
    } on error {msg} {
        if {$cancel} {
            set errors($name) {"Stopped. The next Download goes on from here." ""}
        } elseif {[string match *capability* $msg] || [string match *policy* $msg] || [string match *not allowed* $msg]} {
            set errors($name) {"This run of ztk may not download. Start it with --allow audio,mic,socket --net 'allow=huggingface.co:443,*.hf.co:443'." error}
        } else {
            set errors($name) [list $msg error]
        }
    }
    set busy ""
    # A new model in the cache becomes the current one.
    if {[models::cached $name]} { set model $name }
    if {[winfo exists .setup]} {
        rowsAll
        nextState
    }
}

# The numbers of the progress line of the row C.
proc setup::progressText {c done total rate eta} {
    set l $c.prog.line
    $l.done configure -text [models::size $done]
    $l.of configure -text " of [models::size $total]  ·  "
    $l.rate configure -text [format %.1f [expr {$rate / 1e6}]]
    $l.unit configure -text " MB/s  ·  "
    $l.left configure -text $eta
}

proc setup::progress {name total d} {
    variable cancel
    variable got
    variable started
    variable rows
    if {$cancel || ![winfo exists .setup]} { error "cancelled" }
    set got([dict get $d file]) [dict get $d done]
    set done 0
    foreach f [array names got] { incr done $got($f) }
    set secs [expr {max(0.001, ([clock milliseconds] - $started) / 1000.0)}]
    set rate [expr {$done / $secs}]
    set left [expr {$rate > 0 ? int(($total - $done) / $rate) : 0}]
    set eta [expr {$left >= 60 ? "[expr {$left / 60}] min left" : "$left s left"}]
    if {[info exists rows($name)] && [winfo exists $rows($name)]} {
        set c $rows($name)
        $c.prog.bar configure -value [expr {min(1000, 1000 * $done / max(1, $total))}]
        progressText $c $done $total $rate $eta
        $c.prog.status configure -text ""
    }
    update
}

# The microphone check: the bars, and the state of what comes in.
proc setup::listen {} {
    variable heard 0
    variable blocks 0
    set m .setup.body.mic
    $m.row.input configure -values [audio::inputs]
    if {$::app::conf(device) eq ""} { set ::app::conf(device) default }
    check "Say a few words, as you would to dictate." ""
    if {[catch {audio::start [namespace code heard] $::app::conf(device)} msg]} {
        check "The microphone does not open: $msg. Start ztk with --allow audio,mic." error
        return
    }
    wave::live $m.wave 1
}

proc setup::heard {samples level} {
    variable heard
    variable blocks
    set m .setup.body.mic
    if {![winfo exists $m]} { audio::stop; return }
    wave::push $m.wave $level
    incr blocks
    if {$level > 0.35} { incr heard }
    if {$heard == 10} {
        check "✓ The microphone hears you." done
        nextState
    } elseif {$heard < 10 && $blocks == 150 && $::audio::peak == 0.0} {
        check "The microphone gives only silence. On macOS, turn on the app that runs ztk in System Settings › Privacy & Security › Microphone, then open it again." error
    }
}

proc setup::check {text state} {
    set c .setup.body.mic.check
    $c configure -text $text
    foreach s {done error} { ztk::class $c [expr {$s eq $state ? "add" : "remove"}] $s }
}
