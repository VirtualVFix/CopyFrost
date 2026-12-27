# CopyFrost: secure clipboard manager for macOS.
# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""The History window where its older drawings differ from the app: rows, the preview lines, the editor,
two examples and two icons."""

HELPERS = """const formatNames=r=>{
 const ext=String(r.ext||'').toUpperCase();
 return (r.formats||'').split(', ').filter(name=>name&&name!=='File URL'&&name!=='File reference').join(', ')||(ext==='JPG'?'JPEG':ext)
};
const editorTitle=r=>r.proxy||isPhoto(r)||r.k==='file'||r.k==='audio'?r.name:r.typeName||displayKind(r);
const editNote=r=>isPhoto(r)?'Only the attached text changes. The image stays intact.':'Saving updates the stored text without pasting. Rich formatting is removed.';
const missingWords=r=>({bin:['Original in Bin','Restore the original in Finder to use it again. The reference stays in History.'],
 deleted:['Original deleted','The reference stays in History. Locate a restored original to preview or paste again.'],
 unavailable:['Original file unavailable','Reconnect the drive, check access or locate the original. This reference stays in History.']
})[r.sourceNotice]||[problemLabel(r),originals[selectedSourceState(r)]?.[1]||'The original file is unavailable.'];
// A missing original has one recovery button, so its line only says what the reference was.
function previewFacts(r,hidden){
 if(hidden)return 'Protected';
 if(unavailable(r))return [({image:'Image',video:'Video',audio:'Audio'})[r.k]||'File',esc(r.name),esc(r.size)].filter(Boolean).join(dot);
 return (r.proxy?btn(icon('folder')+'Proxy','locate',r.id,'btn proxy-link blue-text')+' ':'')+
  [formatNames(r),r.size,r.duration].filter(Boolean).map(esc).join(dot)
}
function historyAlerts(){
 if(!S.historyAlerts||S.locked||S.masked)return '';
 const one=S.historyAlerts===1;
 const mark=one?icon('folder'):'<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M8.3 3h7.4L21 8.3v7.4L15.7 21H8.3L3 15.7V8.3zM9 9l6 6M15 9l-6 6" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round" stroke-linecap="round"/></svg>';
 return `<div class="history-alerts"><i>${mark}</i><div><strong>${one?'Folder access needed':'Couldn’t save to history'}</strong>
 <small>${one?'1 unresolved alert · 1 needs attention':'3 unresolved alerts · 2 need attention · 1 advisory'}</small></div>${btn((one?'Review':'Review all')+icon('chevron-r'),'feature','alerts-review','link')}</div>`
}
// These examples are the current History window, not the older review pages.
const currentExamples=new Set(['markdown-file','countdown']);
function historyExample(id){
 if(id!=='alerts-history'&&!currentExamples.has(id))return false;
 const alerts=S.alertCount||2;
 if(!matchedScene(currentExamples.has(id)?id:'history'))return false;
 if(id==='alerts-history'){S.historyAlerts=alerts;render()}
 setHash('feature-'+id);return true
}
// A table is plain text in the app.
const codeLanguage=r=>/^[ct]sv$/.test(r.ext)?'':r.lang||r.ext.toUpperCase();
const deliveryIcon=()=>automaticDelivery(prefs())?'return':'copy';
// The header already says how long ago it was, so the details give the moment.
function capturedAt(r){
 const [,count,unit]=/^(\\d+) (sec|min|hour|day|week)/.exec(r.capturedAgo||r.ago||'')||[0,0,'sec'];
 const at=new Date(new Date(2026,11,25,14,30)-count*({sec:1,min:60,hour:3600,day:86400,week:604800})[unit]*1000);
 return at.toLocaleString('en-US',{dateStyle:'medium',timeStyle:'medium'}).replace(/, (?=\\d+:)/,' at ')
}
function recordTitle(r){
 if(isHidden(r)||r.protected)return rowTitle(r);
 if(r.name&&(r.k==='file'||isPhoto(r)))return highlightedText(r.name);
 // A search marks code rows too; without one the row keeps the colors it shares with the strip.
 const query=S.masked||S.locked||hasGlob(S.query||'')?'':S.query;
 return query&&(r.k==='data'||r.k==='code')?approved.syntax(excerpt(r).slice(0,115),codeLanguage(r),query):rowTitle(r)
}
function metaRow(r){"""


# The preview's More is its own list in the app: details and edit lead, and a covered record offers little.
MORE = """const neverCapture=r=>r.source&&command('ban',r.protected?'Never capture from this app':'Never capture from “'+r.source+'”','ignore-source',r.id);
function moreMenu(r){return popupOrigin?.closest?.('.preview-head,.preview-actions')?previewMenu(r):recordMenu(r)}
function previewMenu(r){
 const c=prefs(),keys=c.bindings||{},delivery=deliveryLabel(c),hidden=isHidden(r),missing=unavailable(r);
 const restricted=S.masked||hidden||missing,open=!r.protected;
 const submenu=(symbol,label,action)=>btn(icon(symbol)+'<span>'+label+'</span>'+grow+icon('chevron-r'),action,r.id,'command','',' aria-haspopup="dialog"');
 const hint=key=>restricted?'':key;
 const group=lines=>lines.filter(Boolean).join('');
 const details=!missing&&(!S.masked||(!hidden&&!r.protected))&&command('info','Show item details','info',r.id);
 const edit=!restricted&&r.text&&command('edit',r.k==='file'?'Edit file':'Edit item…','edit-example',r.id);
 const pin=command(r.pinned?'pinned':'pin',r.pinned?'Unpin':'Pin','pin-row',r.id,hint(keys.pin||'⌘P'));
 const expiry=submenu('timer','Set expiration','item-life');
 const remove=command('trash','Delete','ask-delete',r.id,hint(keys.remove||'⌫'));
 if(r.bad)return remove;
 const groups=restricted?[
  [details],
  [!S.masked&&!missing&&command('copy',delivery==='Paste'?'Copy without pasting':'Copy','copy-item',r.id),
   !S.masked&&open&&missing&&command('folder-q','Locate original…','locate',r.id)],
  [pin,expiry],
  [remove]
 ]:[
  [details,edit],
  [command('return',delivery,'paste',r.id,keys.paste||'↩'),
   r.text&&command('text',delivery+' as text','paste-plain',r.id,keys.plain||'⌥↩'),
   command('copy',delivery==='Paste'?'Copy without pasting':'Copy original','copy-item',r.id),
   command('export','Save to File…','save-item',r.id,'⇧⌘S')],
  [pin,r.proxy&&open&&command('folder','Go to Folder','locate',r.id),expiry,
   open&&command('shield','Move to Secrets…','ask-protect',r.id),
   r.protected&&command('move','Move out of Secrets…','move-secret',r.id),
   r.protected&&command('hidden','Hide again','reveal',r.id,keys.reveal||'⌘R')],
  [open&&submenu('wand',r.text&&!isPhoto(r)?delivery+' with transform':'Transform','transform'),
   r.k==='link'&&open&&command('arrow-ur','Open link…','preview-link','1')],
  [neverCapture(r)],
  [remove]
 ];
 return groups.map(group).filter(Boolean).join('<hr>')
}"""


# The fingerprint on Unlock and the questioned folder on a missing original, as the app draws them.
FINGERPRINT = ('M5 10a9 9 0 0 1 14 0M8 11a5 5 0 0 1 8 0M12 13v4M9.5 13.5v3.5M14.5 13.5v3.5',
               'M5.2 8.4C6.6 5.9 9.1 4.3 12 4.3s5.4 1.6 6.8 4.1M4.4 14.6c.5-1 .7-2.1.7-3.4a6.9 6.9 0 0 1 13.8 0'
               'c0 1.7-.1 3.2-.5 4.6M7.4 17.9c1-1.9 1.5-4.1 1.5-6.7a3.1 3.1 0 0 1 6.2 0c0 3-.4 5.5-1.4 7.7'
               'M12 11.2c0 3.6-.7 6.4-2.2 8.6')
FOLDER_QUESTION = ('<symbol id="i-folder-q" viewBox="0 0 24 24"><path d="M3.5 7A1.5 1.5 0 0 1 5 5.5h4l2 2h8A1.5 1.5 0 0 1 '
                   '20.5 9v8.5A1.5 1.5 0 0 1 19 19H5a1.5 1.5 0 0 1-1.5-1.5z" fill="none" stroke="currentColor" '
                   'stroke-width="1.6" stroke-linejoin="round"/><path d="M10.1 11.4a1.9 1.9 0 1 1 2.6 1.8c-.5.2-.7.6-.7 '
                   '1.1v.2" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/><circle cx="12" '
                   'cy="16.7" r=".95" fill="currentColor"/></symbol>\n')

CHEVRON = "left:'<path d=\"m15 6-6 6 6 6\"/>',"
RESTART = "restart:'<path d=\"M6.5 6v12\"/><path d=\"M18 6v12L9 12z\" fill=\"currentColor\"/>',"


def apply(source, replace):
    assert source.count(CHEVRON) == 2
    source = source.replace(CHEVRON, CHEVRON + RESTART)
    assert FINGERPRINT[0] in source and '<symbol id="i-folder"' in source
    source = source.replace(*FINGERPRINT).replace('<symbol id="i-folder"', FOLDER_QUESTION + '<symbol id="i-folder"')

    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    edit("ib('left','restart-music','Restart track')", "ib('restart','restart-music','Restart track')")

    # The layout popover shows all of its rows and its buttons.
    edit("max-height:min(598px,calc(100vh - 44px))", "max-height:min(657px,calc(100vh - 44px))")

    # Rows: the preview's code colors, search marks in links and sources, file names on files and pictures.
    edit("function metaRow(r){", HELPERS)
    edit("return '<span class=\"link-snippet\">'+esc(excerpt(r).slice(0,130))+'</span>';",
         "return '<span class=\"link-snippet\">'+highlightedText(excerpt(r).slice(0,130))+'</span>';")
    edit("return (r.proxy?proxyBadge(r)+' ':'')+esc(r.source)+dot+esc(itemTime(r))",
         "return (r.proxy?proxyBadge(r)+' ':'')+highlightedText(r.source)+dot+esc(itemTime(r))")
    edit("""${!hidden&&(r.k==='code'||r.k==='data')?'mono':''}">${rowTitle(r)}</span><span class="row-meta">""",
         """${!hidden&&(r.k==='code'||r.k==='data')?'mono':''}">${recordTitle(r)}</span><span class="row-meta">""")
    edit("function moreMenu(r){return recordMenu(r)}", MORE)
    # The menu of a row has the same command. A protected record never names its app.
    edit("canEdit&&r.source&&command('ban','Never capture from '+r.source+'…','ignore-source',r.id)", "!S.masked&&neverCapture(r)")
    edit("mi('ban','Never capture from '+esc(row.source)+'…',", "mi('ban','Never capture from “'+esc(row.source)+'”',")
    # A protected row shortens its kind, never its countdown.
    edit("if(r.protected)return 'Protected'+dot+deadlineMark(age(r));",
         "if(r.protected)return `<span class=\"meta-kind\">${r.userProtected?'Marked by you':'Protected'}</span>`+dot+deadlineMark(age(r));")
    # The sample records name what was copied, as the app does. A file extension only says how a file is saved.
    edit("const list = value => value ? value.split(' ') : [];",
         "for(const r of sampleRows){\n"
         " if(r.text)r.formats=r.rich?'Text, RTF':r.k==='link'?'URL, Text':'Text';\n"
         " if(r.k==='text')r.typeName='Text snippet';\n"
         "}\n"
         "Object.assign(sampleRows.find(r=>r.id==='swift'),{typeName:'Swift code'});\n"
         "Object.assign(sampleRows.find(r=>r.id==='json'),{typeName:'JSON data'});\n"
         "Object.assign(sampleRows.find(r=>r.id==='table'),{typeName:'Data'});\n"
         "const list = value => value ? value.split(' ') : [];")
    # The line under the player names the format as the app does. Finder's Kind column keeps Finder's words.
    edit("secondsLeft:86400,formats:'MPEG-4 movie'", "secondsLeft:86400,formats:'MP4'")
    edit("approved.syntax(r.text||'',r.lang||r.ext.toUpperCase(),S.query)", "approved.syntax(r.text||'',codeLanguage(r),S.query)")
    edit("if(r.k==='data'||r.k==='code')return highlight(excerpt(r).slice(0,115));",
         "if(codeLanguage(r)&&(r.k==='data'||r.k==='code'))return highlight(excerpt(r).slice(0,115));")
    # A missing original can't be pasted by number. The menu says as much about it as History does.
    edit("return r.number?`<span class=\"digit\">", "return r.number&&!unavailable(r)?`<span class=\"digit\">")
    edit("proxyBadge(r)+(unavailable(r)?'':esc(r.source)+dot+esc(itemTime(r)))", "proxyBadge(r)+' '+esc(r.source)+dot+esc(itemTime(r))")
    # A revealed secret can be edited, and its key opens More on a masked row too.
    edit("${!hidden&&!r.protected&&r.text&&!unavailable(r)&&!S.masked?ib('edit',", "${!hidden&&r.text&&!unavailable(r)&&!S.masked?ib('edit',")
    edit("attrs('title','More actions')+' aria-haspopup=\"dialog\" aria-expanded=\"false\"'):'';\n return `<footer",
         "attrs('title','More actions')+' aria-haspopup=\"dialog\" aria-expanded=\"false\"'):r?hint(kbd(keys.actions||'⌘.'),'More'):'';\n return `<footer")
    # Copy has its own icon. The return arrow belongs to Paste.
    edit("btn(icon('return')+paste,'paste',r.id,'btn primary paste'", "btn(icon(deliveryIcon())+paste,'paste',r.id,'btn primary paste'")
    edit("add('paste','return','paste',", "add('paste',deliveryIcon(),'paste',")
    edit("['Captured',r.capturedAgo||itemTime(r)]", "['Captured',capturedAt(r)]")

    # A pinned row keeps the room of More, so its pin stays in one column.
    edit("actions.push(ib('dots','more',r.id,'More actions','tiny'));\n",
         "actions.push(ib('dots','more',r.id,'More actions','tiny'));\n"
         " else if(!menu&&!masked&&S.mode!=='side'&&r.pinned&&choices.pin)actions.push('<span class=\"more-slot\" aria-hidden=\"true\"></span>');\n")

    edit("add('location','folder','locate',", "add('location',unavailable(r)?'folder-q':'folder','locate',")
    edit("command('folder',missing?'Locate original…':'Go to Folder','locate',r.id)",
         "command(missing?'folder-q':'folder',missing?'Locate original…':'Go to Folder','locate',r.id)")

    # Footer: numbered paste needs a record that can be pasted, and the editor names Redo.
    edit("${S.masked?'':btn(kbd((keys.quick||'⌘')+'1–9'),'route','keyboard','key-hint numbered-help'",
         "${S.masked||(r&&unavailable(r))?'':btn(kbd((keys.quick||'⌘')+'1–9'),'route','keyboard','key-hint numbered-help'")
    edit("${hint(kbd('⌘Z'),'Undo')}</footer>", "${hint(kbd('⌘Z'),'Undo')}${hint(kbd('⇧⌘Z'),'Redo')}</footer>")

    # Preview: the app's words for a missing original, one recovery button and only the actions it has.
    edit("<h3>${esc(problemLabel(r))}</h3><p>${esc(originals[selectedSourceState(r)]?.[1]||'The original file is unavailable.')}</p>",
         "<h3>${esc(missingWords(r)[0])}</h3><p>${esc(missingWords(r)[1])}</p>")
    edit("${r.proxy&&!hidden?btn(icon('folder')+'Proxy','locate',r.id,'btn proxy-link blue-text')+' ':''}"
         "${hidden?'Protected':esc(r.formats||r.ext.toUpperCase())}${r.size&&!hidden?dot+esc(r.size):''}"
         "${r.duration&&!hidden?dot+esc(r.duration):''}", "${previewFacts(r,hidden)}")
    edit("${ib('export','save-item',r.id,'Save to File… (⇧⌘S)','',disabled(hidden||S.masked))}",
         "${S.masked||(unavailable(r)&&!hidden)?'':ib('export','save-item',r.id,'Save to File… (⇧⌘S)','',disabled(hidden))}")
    # A masked preview explains itself. Reveal stays in the header and on the row.
    edit("'Only one item can be revealed at a time.':'Hidden from content search and transforms.'",
         "'Only one item can be revealed at a time. A camera or recorder can see what you reveal.':'Hidden from content search and transforms.'")
    edit("${S.masked?ib('eye','reveal',r.id,'Reveal item','big'):", "${S.masked?'':")
    edit("${!S.masked?ib('info','info',r.id,'Item details'):''}",
         "${!S.masked&&(hidden||!unavailable(r))?ib('info','info',r.id,'Item details'):''}")
    edit("<b>Sample protected text</b>", "<b>Synthetic secret</b>")

    # Editor: the preview's own header, in the Peek on one line, the note under the text and a list button.
    edit("""<strong class="truncate">${esc(r.name)}</strong>${grow}${tag('Editing','blue')}""",
         """<div class="preview-name"><strong>${esc(editorTitle(r))}</strong>${inline?'':'<small>from '+esc(r.source)+dot+esc(r.ago==='just now'?r.ago:r.ago+' ago')+'</small>'}</div>${tag('Editing','blue')}""")
    edit("""<div class="preview-actions">${btn('Cancel','edit-close')}""",
         """<p class="edit-note">${esc(editNote(r))}</p><div class="preview-actions">${btn('Cancel','edit-close')}""")
    edit("['•','list','List']", "[icon('list'),'list','List']")

    edit("""filterStrip(c)}
 <div class="history-body">""", """filterStrip(c)}${historyAlerts()}
 <div class="history-body">""")
    edit("if(!matchingViews.has(id)||!approved.entries.has(id))return false;",
         "if(!(matchingViews.has(id)||currentExamples.has(id))||!approved.entries.has(id))return false;")
    edit(" if(!approved.entries.has(id))return;\n if(S.page==='features'",
         " if(!approved.entries.has(id))return;\n if(historyExample(id))return;\n if(S.page==='features'")
    return source
