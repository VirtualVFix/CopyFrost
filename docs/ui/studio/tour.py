# SPDX-License-Identifier: GPL-3.0-or-later
"""Five slides in What's New. The first two choose filters and transforms by activity."""


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    edit("['filters','Your own filters','sliders','Keep an eye on action items, project files or quoted text. "
         "Start with conditions, or write a text-only match and try a sample.','Add a History shortcut','Pin filter']",
         "['filters','Favorite filters','sliders','Choose filters based on your activity. "
         "The ones that suit it appear above History.','Pinned filters','Use these pins']")
    edit("'Put often-used actions at the top of Transform. The menu shows compatible pins for the selected item.'",
         "'Choose transforms based on your activity. The ones that suit it appear at the top of the Transform menu.'")
    edit("in the six-slide tour", "in the five-slide tour")
    # Without the slide of activity sets the numbers and addresses start at 1. The old address 0 opens the first slide.
    edit(" ['activities','Activity sets','layers','Give History a starting point for the work you do. Pair filters and "
         "transforms now, or choose each list separately later.','Activity set','Use both lists'],\n", " null,\n")
    edit(" S.slide=Math.max(0,Math.min(slideData.length-1,Number(n)));", " S.slide=Math.max(1,Math.min(slideData.length-1,Number(n)));")
    edit("[p.filterId===p.transformId?p.filterId:'basic',featuredFilters.find(k=>!p.filters.includes(k))||'todo',"
         "p.transformId,p.exportFormat,p.layout,p.appearance][S.slide]",
         "[p.filterId,p.transformId,p.exportFormat,p.layout,p.appearance][S.slide-1]")
    edit("  case 0:return getSets();\n", "")
    edit(""" if(S.slide===0&&activities.some(t=>t.id===id)&&id!=='basic'){
  const selection=S.slideActivities.filter(k=>k!=='basic');
  S.slideActivities=selection.includes(id)?selection.filter(k=>k!==id):[...selection,id];
  if(!S.slideActivities.length)S.slideActivities=['basic']
 }else S.slideActivities=[id];
 S.slideDraft=S.slideActivities.at(-1);""", " S.slideActivities=[id];S.slideDraft=id;")
    edit(" const c=clone(prefs()),ids=S.slideActivities,k=S.slideDraft;", " const c=clone(prefs()),k=S.slideDraft;")
    edit("""  case 0:
   if(ids.length===1)useSet(c,k,'both');
   else for(const type of ['filters','transforms']){
    c[type]=unique(ids.flatMap(id=>picks(id,type)));c[packKey(type)]='combined'
   }
   break;
""", "")
    edit(""" if(id===0){
  const c=storyConfig();
  if(S.slideActivities.length===1)useSet(p,k,'both');
  else for(const type of libraries){
   p[type]=c[type].slice();rememberCustom(p,type,'combined')
  }
  resetSelection(pack(k).focus)
 }
""", "")
    edit(" const text=i===0?'Choose an activity. Combining several updates your two Custom lists when you apply.':copy;\n", "")
    edit("<p>${esc(text)}</p></div>${grow}<span class=\"step-count\">${i+1} of ${slideData.length}</span>",
         "<p>${esc(copy)}</p></div>${grow}<span class=\"step-count\">${i} of ${slideData.length-1}</span>")
    edit("i===0?tag(c.filters.length+' filters · '+c.transforms.length+' transforms','blue'):", "")
    edit("${ib('left','slide',i-1,'Previous slide','',disabled(i===0))}", "${ib('left','slide',i-1,'Previous slide','',disabled(i===1))}")
    edit("${slideData.map((s,ix)=>btn('', 'slide',ix,'page-dot',s[1],attrs('aria-pressed',ix===i))).join('')}",
         "${slideData.slice(1).map((s,ix)=>btn('', 'slide',ix+1,'page-dot',s[1],attrs('aria-pressed',ix+1===i))).join('')}")
    edit(" if(id==='updates-mix'){go('updates');selectSlide(0);S.slideActivities=['code','ai'];S.slideDraft='ai';render();setHash(id);return}\n", "")
    edit("[['First slide','slide-0'],['Code + AI','updates-mix'],", "[['First slide','slide-1'],")
    edit(" ['updates-mix','What’s New · Mix activities','news','updates-mix'],\n", "")
    edit("...slideData.map((item,i)=>['slide-'+i,'What’s New · '+item[1],'news','slide-'+i]),",
         "...slideData.slice(1).map((item,i)=>['slide-'+(i+1),'What’s New · '+item[1],'news','slide-'+(i+1)]),")
    edit("const featuredFilters=['todo','prompt','pdf','proxies','media','json','tables','markdown','missing','screenshot','terminal'];\n", "")
    edit("  case 1:return featuredFilters.map((id,i)=>({...item('filters',id),color:['#087ceb','#6e58d6','#cc4b57','#158e79'][i%4]}));",
         "  case 1:return setChoicesFor('filters');")
    edit("  case 1:if(!c.filters.includes(k)){c.filters.push(k);c.filterId=customID}break;", "  case 1:useSet(c,k,'filters');break;")
    edit(" if(i===0)return wizScene(draft,'filters');\n"
         " if(i===1)return wizScene({...draft,selected:[c.filterId],focus:c.filterId,previewChip:k},'filters');\n",
         " if(i===1)return wizScene(draft,'filters');\n")
    edit(" if(id===1&&!p.filters.includes(k))togglePin('filters',k);", " if(id===1)useSet(p,k,'filters');")
    edit(" const pinned=i===1&&prefs().filters.includes(selected);\n", "")
    edit("primary(S.slideDone?'Applied':pinned?'Pinned':apply,'apply-slide','',S.slideDone||pinned)",
         "primary(S.slideDone?'Applied':apply,'apply-slide','',S.slideDone)")
    edit("const many=i===0||i===2;", "const many=i<=2;")
    edit("i===2?tag(c.transforms.length+' pinned','blue'):''", "many?tag(c[key].length+' pinned','blue'):''")
    # Only links with a place to go in the app. The version and its notes stay beside the checkbox.
    edit("const calls=['Compare sets',", "const calls=['',")
    edit("'Edit pins…','Try a proxy…','Open History','Compare sizes'];", "'Edit pins…','','Open History',''];")
    edit("${link(calls[i],'route',destinations[i])}${grow}${primary(S.slideDone", "${calls[i]?link(calls[i],'route',destinations[i]):''}${grow}${primary(S.slideDone")
    edit("Show after updates</label>${grow}", """Show after updates</label>
 <details class="news-notes"><summary class="link">Release notes</summary><div class="popover">
  <b>New features</b><p>Setup and What’s New show your choices on sample copies before you apply them.</p>
  <b>Fixes &amp; improvements</b><p>Quick strip keeps its place when you change the number of rows.</p></div></details>
 <small>Version 1.0</small>${grow}""")
    # The three slides with sets share one tile size, and the Custom button fits under them.
    edit(".story-filters .activity-tiles .activity-tile{min-height:55px;padding:4px 3px;gap:4px}\n"
         ".story-filters .activity-tile .tile{width:21px;height:21px;border-radius:5px}\n"
         ".story-filters .activity-tile .tile svg{height:13px;width:13px}\n.story-filters .activity-tiles{gap:6px}\n", "")
    edit(" .story-filters .activity-summary{margin-top:8px}\n", " .story-cards:has(.extra-choices)+.activity-summary{margin-top:8px}\n")
    edit(".extra-choices{display:flex;", ".story-cards:has(.extra-choices) .activity-tile{min-height:64px;padding-block:6px}\n.extra-choices{display:flex;")
    return source
