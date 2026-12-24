# SPDX-License-Identifier: GPL-3.0-or-later
"""Preserve Settings identity and effective recording protection on setup replay."""


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    # The embedded preferences controller is keyed by the outer settings object.
    # Replacing it on Finish resets unrelated choices such as ignored sources,
    # non-secret expiration periods, per-format limits and menu animation filters.
    edit(" S.prefs=clone(c);S.setup='done';",
         """ const previousRecording=prefs().recording;
 Object.assign(S.prefs,clone(c));S.setup='done';""")
    edit(" S.masked=c.recording===1;S.mode=c.layout;", """ if(c.recording!==previousRecording)S.masked=initialMask(c.recording);
 S.mode=c.layout;""")
    # Skip discards only the staged first-run options. The live settings already
    # have the correct defaults, appearance, symbol, pause and protection state.
    start = source.index(" const previousAppearance=prefs().appearance", source.index("function skipSetup()"))
    end = source.index("go('history',true);", start)
    edit(source[start:end], " resetSelection();S.mode=prefs().layout;")
    edit("function startSetup(first=false){", """function initialMask(mode){
 return mode===1||mode===2&&!!S.detected
}
function startSetup(first=false){""")
    edit("if(type==='layout'&&c.recording===1){S.masked=true;S.chip='all'}",
         "if(type==='layout'&&initialMask(c.recording)){S.masked=true;S.chip='all'}")
    edit("if(c===prefs()){S.masked=c.recording===1;S.revealed=false;",
         "if(c===prefs()){S.masked=initialMask(c.recording);S.revealed=false;")
    # On a policy change in Security, derive protection from the current
    # detection signal. Do not lose a deliberate temporary override on replay.
    edit("c.recording=['exclude','always','combined'][p.recording];c.maskRecords=S.masked;",
         """c.recording=['exclude','always','combined'][p.recording];c.maskRecords=S.masked;
 state.detected=!!S.detected;state.recordMask=S.masked;""")
    edit("S.masked=p.recording!==0&&!!c.maskRecords;",
         "S.masked=p.recording!==0&&(p.recording===2&&S.detected?!!state.recordMask:!!c.maskRecords);")
    return source
