# SPDX-License-Identifier: GPL-3.0-or-later
"""Offer sets of filters in What's New, like the transforms slide after it."""


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    edit("['filters','Your own filters','sliders','Keep an eye on action items, project files or quoted text. "
         "Start with conditions, or write a text-only match and try a sample.','Add a History shortcut','Pin filter']",
         "['filters','Favorite filters','sliders','Choose which filters appear above History. "
         "Each set pins the filters that suit one kind of work.','Pinned filters','Use these pins']")
    edit("const featuredFilters=['todo','prompt','pdf','proxies','media','json','tables','markdown','missing','screenshot','terminal'];\n", "")
    edit("featuredFilters.find(k=>!p.filters.includes(k))||'todo',p.transformId", "p.filterId,p.transformId")
    edit("  case 1:return featuredFilters.map((id,i)=>({...item('filters',id),color:['#087ceb','#6e58d6','#cc4b57','#158e79'][i%4]}));",
         "  case 1:return setChoicesFor('filters');")
    edit("  case 1:if(!c.filters.includes(k)){c.filters.push(k);c.filterId=customID}break;", "  case 1:useSet(c,k,'filters');break;")
    edit(" if(i===0)return wizScene(draft,'filters');\n"
         " if(i===1)return wizScene({...draft,selected:[c.filterId],focus:c.filterId,previewChip:k},'filters');\n",
         " if(i<=1)return wizScene(draft,'filters');\n")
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
