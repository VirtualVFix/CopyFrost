# SPDX-License-Identifier: GPL-3.0-or-later
"""Route both gallery menu implementations into one CopyFrost Help model."""


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    def span(start, end, new):
        i = source.index(start)
        edit(source[i:source.index(end, i)], new)

    span(" return send('help','CopyFrost Help'", "\n}\nfunction historyLayout", " return helpCommands()")
    span("      case 'help':return [\n        ['help','CopyFrost Help'", "      default:return [];",
         """      case 'help':return helpOrder.filter(helpAvailable).map(key=>key?['support-'+key,helpTopics[key].label+(debugReview&&debugScene('help-'+key)?' · Debug':''),'',free]:null);
""")
    edit("    const r=active();state.popup=null;\n    switch(id){",
         """    const r=active();state.popup=null;
    if(id.startsWith('support-')){render();return openHelpTopic(id.slice(8))}
    switch(id){""")
    edit("Find help, keyboard shortcuts, privacy options, acknowledgements and version information.",
         "Open the online guides, send feedback, report a bug, suggest a feature or find the app and source links.")
    edit("case 'step-help':return stepHelpSheet(S.wiz,m.id);", """case 'support':return supportWindow();
  case 'step-help':return stepHelpSheet(S.wiz,m.id);""")
    edit("case 'bar':toggleMenu(barMenu(v),'bar-'+v);break;", """case 'bar':
   if(v==='help'&&currentPopup!=='bar-help')showHelpMenu();
   else toggleMenu(barMenu(v),'bar-'+v);
   break;
  case 'help-action':openHelpTopic(v);break;""")
    edit("if(a==='open-cleanup'||a.startsWith('clean-'))", """if(a.startsWith('support-'))return supportAction(a);
 if(a==='open-cleanup'||a.startsWith('clean-'))""")
    edit("function closePopup(){", """function closePopup(){
 if(S.popup==='bar-help')$('#menubar [data-v=help]')?.setAttribute('aria-expanded','false');""")
    edit("if(S.editing&&!S.modal&&!['bar','tone'", "if(S.editing&&!S.modal&&!(b.dataset.do==='help-action'&&b.dataset.v!=='about')&&!['bar','tone'")
    edit("if(S.modal){stop();if(S.modal.busy)return;", "if(S.modal){stop();if(S.modal.name==='support')return supportAction('support-close');if(S.modal.busy)return;")
    edit("if(target.closest('.step-picker')&&", """if(S.modal?.name==='support'&&mod&&lower(key)==='w'){stop();supportAction('support-close');return}
 if(target.closest('.step-picker')&&""")
    edit("let index=commands.indexOf(target);", "let index=commands.indexOf(target);if(index===-1&&key==='ArrowUp')index=0;")
    edit("if(S.page==='setup')localizeSetup(target.firstElementChild);", "if(S.page==='setup'&&n!=='support')localizeSetup(target.firstElementChild);")
    # Keep About's Website action consistent with the new Help menu.
    span('  <a class="btn" href="https://github.com/VirtualVFix/CopyFrost#readme"', '  <a class="btn" href="https://github.com/VirtualVFix/CopyFrost"',
         """  ${btn('Website','help-action','website')}
""")
    edit("window.addEventListener('resize',()=>{applyWindowFrame();stripEdges();scaleMinis();closePopup()});",
         "window.addEventListener('resize',()=>{applyWindowFrame();stripEdges();scaleMinis();if(S.popup==='bar-help')showHelpMenu();else closePopup()});")
    return source
