# SPDX-License-Identifier: GPL-3.0-or-later
"""Draw the transform window like the app: title bar, captions, notice, link and in-place replacement."""

WINDOW = r"""function reviewedText(value,id){
 if(['pretty','minify'].includes(id))return approved.syntax(value,'JSON','');
 return linkSegments({text:value}).map((part,i)=>i%2?`<u>${esc(part.replace(/[).,;]+$/,''))}</u>`+esc(/[).,;]*$/.exec(part)[0]):esc(part)).join('')
}
function transformPreview(){
 const pending=S.reviewTransform,{row:r,id}=pending;
 const t=item('transforms',id),frame=id==='frame',terminal=id==='terminal',color=id==='color';
 const output=transformResult(t,r),failure=pending.error&&(['pretty','minify'].includes(id)?'This text isn’t valid JSON.':pending.error);
 const eligible=!failure&&!!r.text&&!r.protected&&!r.proxy&&!r.fileRef&&r.id!=='sample64'&&!frame;
 const changed=output!==pending.source,replacing=eligible&&changed&&pending.replacing;
 const use=prefs().delivery==='copy'||prefs().access===false?'Copy':'Paste';
 const source=pending.source.trim(),swatch=color&&/^(#[\da-f]{3,8}|(rgb|hsl)a?\([\d\s.,%°/]+\))$/i.test(source)?`<i class="review-swatch" style="background:${esc(source)}"></i>`:'';
 const box=(value,language)=>`<pre class="source" tabindex="0">${reviewedText(value,language)}</pre>`;
 const poster=`<div class="poster">${photo()}</div>`;
 const cmyk=output.startsWith('device-cmyk(')?'Approximate CMYK. No printer profile applied. ':'';
 const note=!eligible?'Using this result leaves the original file unchanged.':!changed?'This result already matches the stored text.':
  terminal?use+' keeps the original. Replace stored item saves the restored layout to History.':'Paste or copy keeps the original. Choose Replace item to update history.';
 const replace=!eligible?'':terminal?btn('Replace stored item…','replace-review','','btn review-replace',changed?'':'The stored text already matches this result.',disabled(!changed)):
  changed?btn('Replace item…','replace-review'):'';
 const symbol=replacing?tile('warn','#ee8a1d','tiny'):color?tile('palette','#5e5ce6','tiny'):tile(terminal?'terminal':'wand','#b453e0','tiny');
 return `<section class="sheet transform-review${terminal?' for-terminal':color?' for-color':''}" role="dialog" aria-modal="true" aria-labelledby="transform-title">
 <header class="sheet-title">${symbol}<h2 id="transform-title">${replacing?'Replace stored item?':color?'Color format':esc(t.name)}</h2>${grow}${ib('x','cancel-modal','','Close transform')}</header>
 <div class="sheet-body">${replacing?'':transformOptions(pending)}
 <h3>${swatch}Original · ${frame?'Video':'Text'}</h3>${frame?poster:box(pending.source,'')}
 ${failure?`<div class="review-failure" role="alert"><b>${esc(failure)}</b><p>Nothing was pasted or saved. Choose a different transform or cancel.</p></div>`:
 `<h3>Result · ${color?esc(pending.format):terminal?lineCount(output):frame?'Image':'Plain text'}</h3>${frame?poster:''}${box(output,id)}`}
 ${frame?'<label class="line">Frame<input aria-label="Frame" type="range" min="0" max="134" value="1" data-bind="frame"><output id="frame-pos">0:01</output></label>':''}</div>
 ${failure?'':replacing?`<p class="review-note review-warning">${icon('warn')}<span>${cmyk}Replaces the text and removes old text formats. Pin, order and media stay. Newly protected results may expire sooner. Nothing will be pasted.</span></p>`:
 `<p class="review-note">${cmyk}${note}</p>`}
 <footer class="sheet-foot">${replacing?grow+btn('Back','replace-back')+btn('Replace stored item','confirm-replace','','btn destructive'):
 link('Other transforms…','other-transforms')+grow+btn('Cancel','cancel-modal')+replace+(failure?'':primary(frame?'Save frame…':use+' result','use-result'))}</footer></section>`
}
const lineCount=text=>{const n=text.split('\n').length;return n+(n===1?' line':' lines')};
function reviewReplacement(on){
 S.reviewTransform.replacing=on;paintOverlay();
 $('#overlay [data-do='+(on?'replace-back':'replace-review')+']')?.focus({preventScroll:true})
}
function transformOptions(current){
 if(current.id==='color')return `<div class="transform-controls">${row('Output format',link('Color settings…','part','transforms|format')+select('Output format','review-format',approved.formats,current.format))}</div>`;
 if(current.id==='terminal'){
  const opts=unique([...approved.widths,current.format,'Custom…']);
  return `<div class="transform-controls">${row('Line width',link('Terminal settings…','part','transforms|format')+select('Line width','review-format',opts,current.format),'List breaks are inferred. Check the preview before applying.')}
  ${current.custom?`<div class="line"><input type="number" aria-label="Custom columns" min="1" value="${esc(current.columns)}" data-bind="columns">columns${btn('Preview','columns-apply','','btn small')}</div>`:''}</div>`
 }
 return ''
}
"""


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    # JSON actions carry the code mark of the other code actions, as on the built-ins page.
    edit("['pretty','JSON pretty-print','data',", "['pretty','JSON pretty-print','code',")
    edit("['minify','JSON minify','data',", "['minify','JSON minify','code',")

    start = source.index("function transformPreview(){")
    end = source.index("// A shared editor for sample filters and transforms.", start)
    edit(source[start:end], WINDOW + "\n")
    edit("if(demo.replace)modal('replace')", "if(demo.replace)reviewReplacement(true)")
    edit("if(id==='replace-item'||id==='terminal-replace')modal('replace')",
         "if(id==='replace-item'||id==='terminal-replace')reviewReplacement(true)")
    edit("case 'replace-review':modal('replace');break;",
         "case 'replace-review':reviewReplacement(true);break;\n  case 'replace-back':reviewReplacement(false);break;")
    edit("  case 'replace':return confirmation('Replace stored text?','The preview will replace the text in this sample item. "
         "This leaves the source file, other records and clipboard untouched.','confirm-replace','','Replace text',true);\n", "")
    # A failed transform is the current window over a text that isn't JSON.
    edit("function transformResult(t,r){", """function failedTransformExample(){
 if(!matchedScene('pretty'))return false;
 const row=S.rows.find(r=>r.k==='text'&&r.text&&!r.protected);
 S.selected=row.id;S.reviewTransform={id:'pretty',row,source:row.text};
 modal('transform-review');setHash('feature-invalid');return true
}
function transformResult(t,r){""")
    edit("if(id.startsWith('feature-')&&approved.entries.has(id.slice(8)))",
         "if(id==='feature-invalid'&&failedTransformExample())return;\n if(id.startsWith('feature-')&&approved.entries.has(id.slice(8)))")
    # Escape steps back from the replacement question before it closes the window.
    edit("if(S.modal.busy)return;if(S.modal.name==='cleanup-done')",
         "if(S.modal.busy)return;if(S.modal.name==='transform-review'&&S.reviewTransform.replacing)reviewReplacement(false);"
         "else if(S.modal.name==='cleanup-done')")
    return source
