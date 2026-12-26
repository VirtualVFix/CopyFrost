# CopyFrost: secure clipboard manager for macOS.
# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""The status menu: one alert block for several notices, the setup detail that matches the setup state and a gear that reads as a gear."""

# Eight teeth and a hub, drawn for this page.
GEAR = ('<symbol id="i-gear" viewBox="0 0 24 24"><path d="M10.14 5.05L10.50 2.52L13.50 2.52L13.86 5.05L15.60 5.76'
        'L17.64 4.23L19.77 6.36L18.24 8.40L18.95 10.14L21.48 10.50L21.48 13.50L18.95 13.86L18.24 15.60'
        'L19.77 17.64L17.64 19.77L15.60 18.24L13.86 18.95L13.50 21.48L10.50 21.48L10.14 18.95L8.40 18.24'
        'L6.36 19.77L4.23 17.64L5.76 15.60L5.05 13.86L2.52 13.50L2.52 10.50L5.05 10.14L5.76 8.40L4.23 6.36'
        'L6.36 4.23L8.40 5.76Z" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linejoin="round"/>'
        '<circle cx="12" cy="12" r="3" fill="none" stroke="currentColor" stroke-width="1.6"/></symbol>')


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    start = source.index('<symbol id="i-gear"')
    old = source[start:source.index('</symbol>', start) + len('</symbol>')]
    if source.count(old) != 2:
        raise ValueError("Check the gear sprites")
    source = source.replace(old, GEAR)

    edit("compact?'Choose your filters and layout.':'Your earlier choices are ready to review.',",
         "S.setup==='skipped'?'Your earlier choices are ready to review.':'Choose your filters and layout.',")

    edit("function restoredMenu(){", """function menuAlerts(){
 return `<div class="menu-alerts"><i><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M8.3 3h7.4L21 8.3v7.4L15.7 21H8.3L3 15.7V8.3zM9 9l6 6M15 9l-6 6" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round" stroke-linecap="round"/></svg></i>
 <div><span><strong>Couldn’t save to history</strong>${btn('Review all'+icon('chevron-r'),'feature','alerts-review','link')}</span><small>3 unresolved alerts · 2 need attention · 1 advisory</small></div></div>`
}
function alertsMenuExample(){
 if(!matchedScene('menu'))return false;
 S.alertsMenu=true;render();setHash('feature-alerts-menu');return true
}
function restoredMenu(){""")
    edit("${pauseAlert()}", "${pauseAlert()}${S.alertsMenu&&!S.locked?menuAlerts():''}")
    edit("if(id.startsWith('feature-')&&approved.entries.has(id.slice(8)))",
         "if(id==='feature-alerts-menu'&&alertsMenuExample())return;\n if(id.startsWith('feature-')&&approved.entries.has(id.slice(8)))")
    return source
