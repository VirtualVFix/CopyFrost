# SPDX-License-Identifier: GPL-3.0-or-later
"""Show Settings search the way the app does: results and their sections in the sidebar, the open page on the right."""


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    main(edit)
    pages(edit)
    return source


def main(edit):
    # The name of a set, filter or transform leads to its list. The name itself is never shown as a result.
    edit(" const score=title=>lower(title)===lower(query).trim()?3:", """ const named=[['sets','choose','Activity sets','Activity sets',getSets().map(set=>set.name)],
  ['filters','pin','History filters','History filters',shownNames('filters',()=>true)],
  ['transforms','pins','Pinned transforms','Transforms',shownNames('transforms',it=>!it.custom)],
  ['transforms','mine','My transforms','My transforms',shownNames('transforms',it=>it.custom)]];
 for(const [tab,key,title,group,names] of named){
  if(!matches.some(row=>row[0]===tab&&row[2]===title)&&names.some(name=>searchField(name,query.trim(),true)))matches.push([tab,key,title,group])
 }
 const score=title=>hasGlob(query)?Number(searchField(title,query.trim(),true)):lower(title)===lower(query).trim()?3:""")
    edit("function findSettings(query){",
         "const shownNames=(type,wanted)=>everything(type).filter(it=>wanted(it)&&!hiddenName(type,it)).map(it=>it.name);\n"
         "function findSettings(query){")
    edit("""function sidebarTabs(){
 const q=lower(S.settingsQuery).trim();
 const entries=settingTabs""", """// A section is listed when it holds a result or when its own name or keywords match.
function matchingTabs(){
 const q=lower(S.settingsQuery).trim(),held=new Set(findSettings(S.settingsQuery).map(([id])=>id));
 return settingTabs""")
    edit(".filter(([id,name,sym,t,terms])=>!q||lower(name+' '+terms).includes(q)||(id==='sets'&&getSets().some(s=>lower(s.name).includes(q)))"
         "||(['filters','transforms'].includes(id)&&everything(id).some(it=>!hiddenName(id,it)&&lower(it.name).includes(q))));",
         ".filter(([id,name,sym,t,terms])=>!q||held.has(id)||\n"
         "  (hasGlob(q)?[name,...terms.split(' ')].some(word=>searchField(word,q,true)):lower(name+' '+terms).includes(q)));")
    edit(""" return (q?settingsHits():'')+entries.map(([id,n,s,t])=>btn(tile(s,t,'tiny')+esc(n),'settings-route',id,'side-tab','',attrs('aria-pressed',id===S.page))).join('')||'<p class="note pad">No sections match.</p>'
}""", """}
function sidebarTabs(){
 const entries=matchingTabs(),searching=!!S.settingsQuery.trim(),hits=searching?settingsHits():'';
 // Without a result the arrow keys move through the sections instead.
 const chosen=searching&&!hits?entries[S.searchIndex||0]?.[0]:S.page;
 return hits+entries.map(([id,n,s,t])=>btn(tile(s,t,'tiny')+esc(n),'settings-route',id,'side-tab','',attrs('aria-pressed',id===chosen))).join('')||'<p class="note pad">No sections match.</p>'
}
function searchSettings(text){
 S.settingsQuery=text;S.searchIndex=0;
 $('#sidebar-tabs').innerHTML=sidebarTabs();$('#sidebar-tabs').scrollTop=0;
 $('[data-do=clear-settings-search]').hidden=!text
}
function clearSettingsSearch(){
 const box=$('[data-bind=settings-search]');
 box.value='';searchSettings('');return box
}""")
    edit("${field('Search settings',S.settingsQuery,'settings-search','Search settings')}</label>",
         "${field('Search settings',S.settingsQuery,'settings-search','Search settings')}"
         "${ib('x','clear-settings-search','','Clear search','search-clear',S.settingsQuery?'':' hidden')}</label>")
    edit("case 'settings-search':S.settingsQuery=val;S.searchIndex=0;$('#sidebar-tabs').innerHTML=sidebarTabs();"
         "$('#sidebar-tabs').scrollTop=0;break;", "case 'settings-search':searchSettings(val);break;")
    edit("  case 'setting-result':openSetting(+v);break;",
         "  case 'setting-result':openSetting(+v);break;\n  case 'clear-settings-search':clearSettingsSearch().focus();break;")
    edit("  const hits=$$('.setting-hit');\n",
         "  const results=$$('.setting-hit'),hits=results.length||!target.value.trim()?results:$$('#sidebar-tabs .side-tab');\n")
    edit("if(key==='Enter'&&hits.length){stop();openSetting(S.searchIndex||0);return}",
         "if(key==='Enter'&&hits.length){stop();if(results.length)openSetting(S.searchIndex||0);else hits[S.searchIndex||0].click();return}")
    edit("if(key==='Escape'){stop();S.settingsQuery='';target.value='';$('#sidebar-tabs').innerHTML=sidebarTabs();return}",
         "if(key==='Escape'){stop();clearSettingsSearch();$('#sidebar-tabs .side-tab[aria-pressed=true]')?.focus({preventScroll:true});return}")

    # Both search examples use the words of the native pictures, so the pairs show the same results.
    edit("function cleanupExample(id){", """function settingsSearchExample(text,id){
 go('settings');
 const box=$('#stage [data-bind=settings-search]');
 box.value=text;box.dispatchEvent(new Event('input',{bubbles:true}));setHash(id)
}
function cleanupExample(id){""")
    edit("""  go('settings');
  const field=$('#stage [data-bind=settings-search]');
  field.value=desktopSample?'space p*':'Text*';field.dispatchEvent(new Event('input',{bubbles:true}));
  setHash(id);return
""", "  settingsSearchExample(desktopSample?'space p*':'*lock*',id);return\n")
    edit("for example Text*. No extra", "for example *lock*. No extra")
    edit(" if(id==='clear'){cleanupOpen();reviewUnpinned();return}",
         " if(id==='clear'){cleanupOpen();reviewUnpinned();return}\n"
         " if(id==='search-options')return settingsSearchExample('lock','feature-search-options');")
    edit(" if(id==='sample-custom-expiration')", " if(id==='feature-search-options')return 'swift/search-options';\n if(id==='sample-custom-expiration')")


def pages(edit):
    """The Settings window of the element examples has its own search."""
    edit("""    if(!rows.length)return empty('search','No settings found','Try a different setting or section name.');
    return '<div class="cr-pref-results"><h2>Search results</h2>'+rows.map(([t,key,title,group],i)=>{
      const section=sectionName(t);
      const path=section+(group===section?'':'  ›  '+group);
      const [,label,symbol,color]=tabs.find(item=>item[0]===t);
      return btn(tile(color,symbol,'cr-small')+'<span><strong>'+esc(title)+'</strong><small>'+esc(path)+'</small></span>'+gap+icon('chevron-r'),
        'search-jump',t+'.'+key,'cr-pref-result',title+', '+section,attr('aria-pressed',i===(state.settingIndex||0)));
    }).join('')+'</div>';""", """    if(!rows.length)return '';
    return '<div class="cr-pref-results" role="group" aria-label="Matching settings">'+rows.map(([t,key,title,group],i)=>{
      const path=sectionName(t)+' · '+group;
      return btn('<strong>'+esc(title)+'</strong><small>'+esc(path)+'</small>',
        'search-jump',t+'.'+key,'cr-pref-result',title+', '+path,attr('aria-pressed',i===(state.settingIndex||0)));
    }).join('')+'</div>';""")
    edit("    render({top:!!text.trim()});\n", "    render();\n")
    edit("    if(index)revealSetting(get('page')?.querySelector('[aria-pressed=true]'),true);\n",
         "    get('stage').querySelector('.cr-pref-result[aria-pressed=true]')?.scrollIntoView?.({block:'nearest'});\n")
    edit("  function revealSetting(target,compact=false){", "  function revealSetting(target){")
    edit("    if(!compact||box.y<frame.y||box.bottom>frame.bottom)page.scrollTop+=box.y-frame.y-15;",
         "    page.scrollTop+=box.y-frame.y-15;")
    edit("editSettingQuery(search.value,Math.max(0,Math.min(list.length-1,index+(key==='ArrowDown'?1:-1))))",
         "list.length&&editSettingQuery(search.value,(index+(key==='ArrowDown'?1:-1)+list.length)%list.length)")
    edit("const sidebar=tabs.filter(([id])=>Object.hasOwn(sections,id)).map(",
         """const query=state.settingQuery?.trim(),held=new Set(settingResults(query||'').map(([id])=>id));
    const sidebar=tabs.filter(([id,text])=>Object.hasOwn(sections,id)&&(!query||held.has(id)||lower(text).includes(lower(query)))).map(""")
    edit("${searchBox()}${sidebar}${gap}",
         "${searchBox()}${query?settingMatches():''}${sidebar||'<p class=\"cr-note\">No sections match.</p>'}${gap}")
    edit("""<div class="cr-settings-page${state.settingQuery?.trim()?' cr-searching':state.tab==='logs'?' cr-logs-page':''}" id="cr-page">${state.settingQuery?.trim()?settingMatches():sections[state.tab]()}</div>""",
         """<div class="cr-settings-page${state.tab==='logs'?' cr-logs-page':''}" id="cr-page">${sections[state.tab]()}</div>""")
    edit("#swift-review .cr-pref-results{display:grid;gap:4px}\n"
         "#swift-review .cr-pref-results h2{color:var(--ink);font:600 16px var(--font-ui);margin:0 0 10px}\n"
         "#swift-review button.cr-pref-result{display:flex;text-align:left;gap:9px;justify-content:flex-start;padding:9px;border-radius:7px;font:400 12.5px var(--font-ui)}",
         "#swift-review .cr-pref-results{display:grid;gap:3px;border-bottom:1px solid var(--line);padding-bottom:8px;margin-bottom:5px}\n"
         "#swift-review .cr-sidebar button.cr-pref-result{display:block;padding:7px;border-radius:7px;font:400 11.5px var(--font-ui)}\n"
         "#swift-review .cr-pref-result[aria-pressed=true] strong{color:var(--tint)}")
    edit("#swift-review .cr-pref-result strong{font-weight:550}", "#swift-review .cr-pref-result strong{font-weight:600}")
    edit("margin-top:3px;font-size:11.5px}\n#swift-review .cr-pref-result>svg{width:13px;height:13px;color:var(--dim)}",
         "margin-top:3px;font-size:10px}")
