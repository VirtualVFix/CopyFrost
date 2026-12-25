# SPDX-License-Identifier: GPL-3.0-or-later
"""Offer the Logs page only in builds that include it. The app keeps its log either way."""


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    edit("const debugBadge=", "const settingShown=id=>!['telemetry','logs'].includes(id)||studioEnabled(id);\nconst debugBadge=")
    edit("settingTabs.filter(([id])=>id!=='telemetry'||studioEnabled('telemetry'))", "settingTabs.filter(([id])=>settingShown(id))")
    edit("settingTerms.filter(entry=>(entry[0]!=='telemetry'||studioEnabled('telemetry'))&&", "settingTerms.filter(entry=>settingShown(entry[0])&&")
    edit("if(tab==='telemetry'&&!studioEnabled('telemetry'))continue;", "if(!settingShown(tab))continue;")
    edit("if(key==='logs')return inheritedControls('logs');", "if(key==='logs')return studioEnabled('logs')?inheritedControls('logs'):'';")
    edit("if(page==='telemetry'&&!studioEnabled('telemetry'))page='settings';", "if(!settingShown(page))page='settings';")
    edit("if(!debugReview&&S.page==='telemetry'){go('settings');break}", "if(!settingShown(S.page)){go('settings');break}")
    edit("if(!studioEnabled('telemetry')&&state.tab==='telemetry')state.tab='general';", "if(!settingShown(state.tab))state.tab='general';")
    edit("permissions:settingsPermissions,logs:settingsLogs};", "permissions:settingsPermissions};\n    if(studioEnabled('logs'))sections.logs=settingsLogs;")
    edit("<header><h2>Logs</h2>", "<header><h2>Logs ${creationBadge()}</h2>")
    edit("#swift-review .cr-timeline header p {", "#swift-review .cr-timeline header h2 {display:flex;align-items:center;gap:8px}\n#swift-review .cr-timeline header p {")
    # Nothing may point at a page the build leaves out.
    edit("btn('View log','settings','logs','cr-button cr-small')+mini('Dismiss'",
         "(studioEnabled('logs')?btn('View log','settings','logs','cr-button cr-small'):'')+mini('Dismiss'")
    edit("empty('check','All caught up','Past actions are available in Logs.')",
         "empty('check','All caught up',studioEnabled('logs')?'Past actions are available in Logs.':'New problems will appear here.')")
    edit("${mini('View in Logs','alert-logs')}", "${studioEnabled('logs')?mini('View in Logs','alert-logs'):''}")
    return source
