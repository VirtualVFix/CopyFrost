# SPDX-License-Identifier: GPL-3.0-or-later
"""Ask every short question in the standard macOS alert, with the app icon and Cancel as the default."""

# The corner of the app's own icon file: a radius of 280 on a 1254 px square.
ICON_RADIUS = '22.3%'


def apply(source, replace):
    def edit(old, new):
        nonlocal source
        source = replace(source, old, new)

    edit("function confirmation(title,caption,action,v,cta,danger=false){\n return panel(title,`<p>${esc(caption)}</p>`,"
         "grow+btn('Cancel','cancel-modal')+btn(cta,action,v,danger?'btn destructive':'btn primary'),'compact-sheet')\n}",
         """function itemName(r){
 if(S.locked||S.masked||r.protected)return 'Protected item';
 const file=r.proxy||r.fileRef||['file','image','video','audio'].includes(r.k);
 const line=((file?r.name:r.text||r.name)||'').split(/\\s+/).filter(Boolean).slice(0,40).join(' ');
 return line.length>80?line.slice(0,80)+'…':line||displayKind(r)
}
// Return keeps things as they are. A message with nothing to decide has one button.
function confirmation(title,caption,action,v,cta,danger=false,{item:name='',extra='',keep='Cancel'}={}){
 const only=action==='cancel-modal';
 return `<div class="sheet mac-alert" role="alertdialog" aria-modal="true" aria-label="${esc(title)}" aria-describedby="alert-copy">
 <img class="brand-art" alt="" data-img="${displayTone(S.page==='setup'&&S.wiz?S.wiz.config:undefined)}-app-icon"><h2>${esc(title)}</h2>
 <div class="alert-copy" id="alert-copy">${name?`<p class="alert-item">${esc(name)}</p>`:''}<p>${esc(caption)}</p></div>${extra}
 <footer class="alert-actions${keep==='Cancel'?'':' keep-first'}">${btn(only?cta:keep,'cancel-modal','','btn primary')}${only?'':btn(cta,action,v,danger?'btn alert-danger':'btn')}</footer></div>`
}""")
    edit("['capacity-review','cleanup-review','info'].includes(n)?'[data-do=cancel-modal]':'.sheet-title button')",
         "['capacity-review','cleanup-review','info'].includes(n)||target.querySelector('.mac-alert')?'[data-do=cancel-modal]':'.sheet-title button')")
    edit("return confirmation('Remove this item?','This example will disappear from History. The original source stays unchanged.','delete-example',m.id,'Remove',true);",
         "return confirmation('Remove this item?','This removes the item from History. The original source stays unchanged.','delete-example',m.id,'Remove',true,{item:itemName(getRow(m.id))});")
    edit("return confirmation('Move to Secrets?','The example will be hidden and excluded from custom rules. The original stays in its source app.','protect-example',m.id,'Move to Secrets');",
         "return confirmation('Move to Secrets?','The item will be hidden and left out of text search and custom filters. The expiration for Secrets applies.','protect-example',m.id,'Move to Secrets',false,{item:itemName(getRow(m.id))});")
    edit("confirmation('Ignore '+getRow(m.id).source+'?',", "confirmation('Ignore '+(getRow(m.id).protected||isHidden(getRow(m.id))?'this app':getRow(m.id).source)+'?',")

    edit("else $('#overlay .sheet-title button')?.click();return}", "else $('#overlay .sheet-title button,#overlay .mac-alert [data-do=cancel-modal]')?.click();return}")

    edit("'The stored item will stay as it was.','edit-discard','','Discard',true)",
         "'The stored item is unchanged.','edit-discard','','Discard changes',true,{keep:'Keep editing'})")

    # The same alert with a control or a note between the text and the buttons.
    edit(" return panel('Confirm privacy changes',`<p>${esc(effects.join(' '))}</p><p class=\"note\">The app would ask macOS to verify your identity. This example only simulates that step.</p>`,\n"
         "  grow+btn('Cancel','cancel-modal')+primary('Verify and apply','confirm-setup'),'compact-sheet')",
         " return confirmation('Confirm privacy changes',effects.join(' '),'confirm-setup','','Verify and apply',false,\n"
         "  {extra:'<p class=\"note\">The app would ask macOS to verify your identity. This example only simulates that step.</p>'})")
    edit(" return panel('Open link?',`<p class=\"link-destination\">${esc(m.url)}</p><p class=\"note\">This preview keeps the link local. No browser will open.</p>`,"
         "btn('Cancel','cancel-modal')+grow+primary('Open link','open-link-example'),'compact-sheet')",
         " return confirmation('Open link?',m.url,'open-link-example','','Open link',false,\n"
         "  {extra:'<p class=\"note\">This preview keeps the link local. No browser will open.</p>'})")
    edit(" return panel('Move out of Secrets?',`<p>${origin} Choose the category where this item should appear. Its contents will be visible there. Authentication is required.</p>`+\n"
         " group('Destination',row('Category',select('Category','move-category',",
         " return confirmation('Move out of Secrets?',`${origin} Choose the category where this item should appear. Its contents will be visible there. Authentication is required.`,'move-back',r.id,'Move',false,\n"
         " {extra:'<div class=\"alert-choice\">'+select('Category','move-category',")
    edit("['personal','Personal']],S.moveKind))),\n grow+btn('Cancel','cancel-modal')+primary('Move','move-back',r.id),'compact-sheet')",
         "['personal','Personal']],S.moveKind)+'</div>'})")

    # The Settings pages keep their own dialog code. Cancel is always the last button there.
    edit("  function describe(row){\n    const privacy=", """  function ask(title,message,actions,extra='',footnote='') {
    const keep=actions.lastIndexOf('<button');
    return `<div class="cr-prompt cr-ask" role="alertdialog" aria-modal="true" aria-labelledby="cr-dialog-title" aria-describedby="cr-dialog-copy"><div class="cr-app-icon" aria-hidden="true"></div>
      <h3 id="cr-dialog-title">${esc(title)}</h3><p id="cr-dialog-copy">${esc(message)}</p>${extra}
      ${footnote?`<p class="cr-footnote">${esc(footnote)}</p>`:''}
      <div class="cr-ask-actions">${actions.slice(keep)}${actions.slice(0,keep)}</div></div>`;
  }
  function describe(row){
    const privacy=""")
    for symbol, tone, title in [
            ('gear', 'warning', "'Reset all settings?'"), ('file', 'main', "'Save changes to '"),
            ('chart', 'warning', "'Clear usage data?'"), ('edit', 'warning', "'Discard your changes?'"),
            ('trash', 'secret', "'Remove this item?'"), ('trash', 'secret', "'Delete this transform?'"),
            ('wand', 'code', "'Restore transform defaults?'"), ('trash', 'secret', "`Clear ${human(p.count)}"),
            ('trash', 'secret', "'Clear the activity log?'"), ('pin', 'warning', "'History is full'"),
            ('history', 'warning', "'Reduce history to '"), ('ban', 'warning', "'Ignore '+row.source"),
            ('keyboard', 'main', "'Restore default shortcuts?'"), ('arrow-ur', 'main', "'Open in your browser?'")]:
        edit(f"return prompt('{symbol}','{tone}',{title}", f"return ask({title}")
    edit("ask('Remove this item?','This example will disappear from History. The original source stays unchanged.',danger('Remove','remove-ok')+cancel)",
         "ask('Remove this item?','This removes the item from History. The original source stays unchanged.',danger('Remove','remove-ok')+cancel,row?`<p>${esc(row.protected||covered(row)?'Protected item':lineOf(row))}</p>`:'')")

    # The artwork files are plain squares. Every place that draws the icon rounds it like the app does.
    edit("#swift-review .cr-app-icon{background:var(--cf-selected-mark) center/contain no-repeat;}",
         "#swift-review .cr-app-icon{background:var(--cf-selected-mark) center/contain no-repeat;border-radius:" + ICON_RADIUS + ";}\n"
         "#swift-review .cr-overlay[data-kind=modal]:has(>.cr-ask){backdrop-filter:none;-webkit-backdrop-filter:none}\n"
         "#swift-review .cr-ask{width:260px;background:#282829;padding:20px 16px 16px;border-radius:11px}\n"
         "#swift-review[data-appearance=light] .cr-ask{background:#e9e9ea}\n"
         "#swift-review .cr-ask .cr-footnote{margin:0 0 14px}\n"
         "#swift-review .cr-ask .cr-app-icon{width:64px;height:64px;display:block;margin:0 auto 18px}\n"
         "#swift-review .cr-ask h3{font-size:13px;font-weight:700;letter-spacing:0;line-height:16px}\n"
         "#swift-review .cr-ask p{font-size:11px;line-height:14px;color:var(--ink)}\n"
         "#swift-review .cr-ask-actions{display:flex;flex-wrap:wrap-reverse;gap:6px 8px}\n"
         "#swift-review .cr-ask .cr-button{flex:1 1 106px;width:auto;min-width:max-content;padding:0 6px;margin:0;min-height:28px;font-size:13px}\n"
         "#swift-review .cr-ask [data-default]{color:white;background:linear-gradient(#168bf5,#0574e3)}\n"
         "#swift-review .cr-ask .cr-danger,#swift-review .cr-ask .cr-danger:hover{color:var(--danger);background:var(--bevel)}\n"
         "#swift-review[data-appearance] .cr-ask .cr-button.cr-primary,#swift-review[data-appearance] .cr-ask .cr-button.cr-primary:not(:disabled):hover{color:var(--ink);background:var(--bevel);box-shadow:var(--key-shadow)}")
    return source
