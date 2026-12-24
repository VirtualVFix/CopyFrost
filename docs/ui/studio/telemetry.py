# SPDX-License-Identifier: GPL-3.0-or-later
"""Expose the existing local usage pane through the integrated Debug settings."""
def apply(source, replace, styles):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    edit(" ['logs','Logs','list','#868990','events']", """ ['telemetry','Telemetry','chart','#089eaa','debug usage statistics local totals report'],
 ['logs','Logs','list','#868990','events']""")
    edit("const entries=settingTabs.filter(([id,name,sym,t,terms])=>",
         "const entries=settingTabs.filter(([id])=>id!=='telemetry'||studioEnabled('telemetry')).filter(([id,name,sym,t,terms])=>")
    edit("settingTerms.filter(entry=>entry[0]!=='telemetry'&&(hasGlob(term)",
         "settingTerms.filter(entry=>(entry[0]!=='telemetry'||studioEnabled('telemetry'))&&(hasGlob(term)")
    edit("if(key==='logs')return inheritedControls('logs');", """if(key==='logs')return inheritedControls('logs');
 if(key==='telemetry')return studioEnabled('telemetry')?'<div class="page-heading"><h1>Telemetry</h1>'+debugBadge()+'</div>'+inheritedControls('telemetry'):'';""")
    edit("function go(page,keep=false){", """function go(page,keep=false){
 if(page==='telemetry'&&!studioEnabled('telemetry'))page='settings';""")
    edit("debugReview=!debugReview;", """debugReview=!debugReview;
   if(!debugReview&&S.page==='telemetry'){go('settings');break}""")
    edit("   loadShared(state);resetTarget=state.settings;",
         """   loadShared(state);resetTarget=state.settings;
   if(port==='telemetry'){
    state.locked=!!S.locked;
    if(S.usageSample){
     state.usage=telemetryExample();
     if(S.usageSample==='features'||S.usageSample==='unused')state.usage.view='features';
     if(S.usageSample==='unused')state.usage.filter='unused';
     if(S.usageSample==='share')state.popup={type:'usage-report'};
     delete S.usageSample
    }
   }""")
    # Gallery shortcuts and Next/Previous are entry points too.
    edit("const shown=records.filter(([id,,,label,body])=>needle.every",
         "const shown=records.filter(([id])=>sceneAvailable('feature-'+id)).filter(([id,,,label,body])=>needle.every")
    edit("const ids=[...approved.entries.keys()],index=ids.indexOf(id);",
         "const ids=[...approved.entries.keys()].filter(k=>sceneAvailable('feature-'+k)),index=ids.indexOf(id);")
    edit("function goFeature(id){", "function goFeature(id){\n if(!sceneAvailable('feature-'+id))return;")
    edit("if(id&&/^(filter-code|filter-limit|transform-code|feature-(program|program-denied|program-budget|editor-code))$/.test(id))debugReview=true;",
         "if(!sceneAvailable(id))return go('settings');")
    edit("s.debugBuild=id==='settings-telemetry'||id.startsWith('telemetry-');","s.debugBuild=debugReview;")
    edit("Try any of the ${approved.entries.size} interactive examples", "Try any of the ${[...approved.entries.keys()].filter(id=>sceneAvailable('feature-'+id)).length} interactive examples")
    edit("if(state.debugBuild)sections.telemetry=settingsTelemetry;", "if(state.debugBuild&&studioEnabled('telemetry'))sections.telemetry=settingsTelemetry;")
    edit("if(tab==='telemetry'&&!state.debugBuild)continue;", "if(tab==='telemetry'&&!studioEnabled('telemetry'))continue;")
    edit("if(!state.debugBuild&&state.tab==='telemetry')", "if(!studioEnabled('telemetry')&&state.tab==='telemetry')")
    edit("if(!state.debugBuild)return;\n    const u=state.usage;", "if(!studioEnabled('telemetry'))return;\n    const u=state.usage;")
    edit("if(key==='usage'){\n      if(!state.debugBuild)return;", "if(key==='usage'){\n      if(!studioEnabled('telemetry'))return;")
    edit("if(name.startsWith('usage-')&&!s.debugBuild)return;", "if(name.startsWith('usage-')&&!studioEnabled('telemetry'))return;")
    edit('title="Code editing and testing are available only in Debug"', 'title="Debug preview"')
    # Keep the presentation in the same shadow root as General and Capture.
    edit('#swift-review[data-embed=prefs] #cr-page{box-sizing:border-box}',
         '#swift-review[data-embed=prefs] #cr-page{box-sizing:border-box}\n'+styles)
    edit("group('Usage on this Mac '+chip('Debug only','cr-warning'),line(", "group('Usage on this Mac',line(")
    edit("'Debug only. Review each report before sharing.'", "'Review the totals before sharing a single report.'")
    edit('<span class="cr-format-buttons" role="group" aria-label="${label}">',
         '<span class="cr-usage-segments" role="group" aria-label="${label}">')
    edit('<div class="cr-stats-toolbar">${tabs(', '<div class="cr-stats-paper"><div class="cr-stats-toolbar">${tabs(')
    edit('      <div class="cr-stats-paper">\n        <div class="cr-stat-hero">', '        <div class="cr-stat-hero" aria-live="polite">')
    edit("${copies?'':tabs(filters.map(([id,name,n])=>[id,name+' '+n]),u.filter,'usage-filter','Feature use')}",
         """${copies?'':'<div class="cr-usage-filter">'+tabs(filters.map(([id,name,n])=>[id,name+' '+n]),u.filter,'usage-filter','Feature use')+'</div>'}""")
    edit('role="list" aria-label="${copies?', 'role="list" tabindex="0" aria-label="${copies?')
    edit("${u.sample?'Illustrative totals':'Only activity since opt-in'}${gap}${mini('Clear data…','usage-clear')}",
         """${u.sample?'Sample data · '+periods[u.period]:'Only activity since opt-in'}${gap}${btn('Clear data…','usage-clear','','cr-button cr-small cr-danger-text','',reportHasData(report)?'':' disabled')}""")
    edit("u?'Local counts for up to 90 days. Turning this off clears them.'", "u?.sample?'Sample data only. No actual usage is collected.':u?'Local counts for up to 90 days. Turning this off clears them.'")
    edit("s.usage.view=value;render();return;", """s.usage.view=value;render();
      root.querySelector('[data-do=usage-view][aria-pressed=true]')?.focus({preventScroll:true});return;""")
    edit("s.usage.filter=value;render();return;", """s.usage.filter=value;render();
      root.querySelector('[data-do=usage-filter][aria-pressed=true]')?.focus({preventScroll:true});return;""")
    edit("if(choice)state.usage.period=Number(choice);\n      render();return;",
         """if(choice)state.usage.period=Number(choice);
      render();root.querySelector('[data-set=usagePeriod]')?.focus({preventScroll:true});return;""")
    return source
