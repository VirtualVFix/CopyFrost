# SPDX-License-Identifier: GPL-3.0-or-later
"""Show one countdown, one protected preview and one details popover, as the app does."""


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    edit("const secretOrigin=r=>r.userProtected?'Marked by you':'Detected automatically';",
         """const secretOrigin=r=>r.userProtected?'Marked by you':'Detected automatically';
// Gray from one hour, then yellow, orange under five minutes and red under one.
const deadlineMark=text=>{
 if(!/^(left |Expired)/.test(text))return esc(text);
 const short=/^left (\\d+) (sec|min)/.exec(text),s=text==='Expired'?0:short?short[1]*(short[2]==='sec'?1:60):3600;
 return `<span class="deadline" data-urgency="${s<60?'urgent':s<300?'near':s<3600?'soon':'normal'}">${icon('timer')}${esc(text)}</span>`;
};""")
    edit("""return 'Protected'+dot+'<span class="warn-text">'+esc(age(r))+'</span>';""",
         "return 'Protected'+dot+deadlineMark(age(r));")
    edit("r.protected?secretOrigin(r)+dot+esc(age(r)):", "r.protected?secretOrigin(r)+dot+deadlineMark(age(r)):")
    edit("${dot}${age(r)}</div>", "${dot}${deadlineMark(age(r))}</div>")

    # A protected or nearly expired card names the time left in place of its age, without the timer icon.
    edit("""S.masked?'':`<small>${esc(r.ago||'')}</small>`;""",
         """S.masked?'':`<small>${!r.pinned&&(r.protected||r.remaining<=600)&&/^left |^Expired/.test(age(r))?deadlineMark(age(r)).replace(icon('timer'),''):esc(r.ago||'')}</small>`;""")

    # A timed deadline follows the origin after a dot, like a pinned or endless one.
    edit("${row.pin||row.secondsLeft===Infinity?' · ':''}${deadlineLabel(row)}", " · ${deadlineLabel(row)}")

    # The protected preview body names no characters. The list row keeps the chosen mask.
    edit("${protectedLabel(row,true)}</strong>", "${reveal?protectedLabel(row,true):'Protected item'}</strong>")
    edit("""<strong class="cr-safe-text" aria-label=""", """<strong class="${reveal?'cr-safe-text':'cr-cover-title'}" aria-label=""")

    edit("""['Type',r.protected?'Secret':'Protected item'],['Protection',r.userProtected?'Marked as secret':'Protected'],""",
         """['Type','Protected item'],['Protection',r.protected?secretOrigin(r):'Protected'],""")
    edit("const fields=detailsFields(r).map(([key,v])=>`<dt>${esc(key)}</dt><dd>${esc(v)}</dd>`).join('');",
         "const fields=detailsFields(r).map(([key,v])=>`<dt>${esc(key)}</dt><dd>${key==='Expiry'?deadlineMark(v):esc(v)}</dd>`).join('');")

    # A file name never repeats copied text. Only a file or a picture brings its own name.
    edit("r.k==='personal'?'Personal item':r.name.replace(",
         "r.k==='personal'?'Personal item':!isRef(r)&&!['image','video','audio','file'].includes(r.k)?'CopyFrost item':r.name.replace(")

    # The app shows Item details as a popover at the info button, not as a centered dialog.
    edit("target.innerHTML=modalMarkup();target.dataset.name=n;target.hidden=false;assignImages(target);",
         "target.innerHTML=modalMarkup();target.dataset.name=n;target.hidden=false;assignImages(target);\n"
         " if(n==='info')anchorDetails(target.firstElementChild);")
    edit("function paintOverlay(){", """function anchorDetails(sheet){
 const button=$('#stage [data-do=info]'),panel=button?.closest('.history');
 if(!panel)return;
 sheet.classList.add('anchored');
 const at=button.getBoundingClientRect(),over=$('#overlay').getBoundingClientRect();
 const middle=at.left+at.width/2,left=Math.min(middle-sheet.offsetWidth/2,panel.getBoundingClientRect().right-sheet.offsetWidth-8);
 sheet.style.left=left-over.left+'px';sheet.style.top=at.bottom-over.top+10+'px';
 sheet.style.setProperty('--arrow',middle-left+'px');
}
function paintOverlay(){""")
    # Save to File has no options dialog of its own. The link sits under the note, as in the app's system
    # panel, and leaves for Settings with nothing saved.
    edit("""`,\n link('Save options…','save-options')+grow+""",
         """<div class="save-options">${link('Save options…','save-options')}</div>`,\n grow+""")
    edit("case 'save-options':S.backToSave=S.modal?.name==='save';modal('save-options');break;",
         "case 'save-options':cancelSave(true);openSaveSettings();break;")
    edit("case 'return-to-save':\n   if(S.backToSave)modal('save');else {cancelModal();render(true)}\n   break;\n  ", "")
    edit(" if(f.from==='save-options')modal('save-options');\n else if", " if")
    start = source.index("  case 'save-options':return panel(")
    source = source[:start] + source[source.index("  case 'reset':return confirmation(", start):]
    edit("function finishFolder(v){", """function openSaveSettings(){
 showPart('settings','setup');
 [...document.querySelectorAll('#stage h3')].find(h=>h.textContent==='Save to File')?.scrollIntoView({block:'nearest'});
}
function finishFolder(v){""")
    return source
