// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,click,d,f,assert})=>{
 const all=q=>[...d.querySelectorAll(q)];
 const choose=(action,value)=>get(`[data-do="${action}"][data-v="${value}"]`).click();
 const choice=()=>get('.wizard [data-do=wiz-toggle][data-v=delivery]');
 const on=el=>el.getAttribute('aria-checked')==='true';
 const menu=()=>get('.menu-icon').click();
 const surface=()=>get('.approved-surface').shadowRoot;
 const symbol=el=>el.querySelector('use').getAttribute('href');
 const words=el=>(el.textContent.trim()||el.getAttribute('aria-label')).replace(/\s+/g,' ').trim();
 const useButtons=()=>all('.history .preview-actions .paste,.history .record.selected [data-do=paste]');

 // A new install copies. No label, icon or hint promises a paste, and nothing asks for Accessibility.
 show('match-history');
 assert.ok(useButtons().length);
 for(const button of useButtons()){assert.match(words(button),/^Copy/);assert.equal(symbol(button),'#i-copy')}
 get('.history .preview-head [data-do=more]').click();
 assert.equal(symbol(all('#popover .command').find(b=>b.dataset.do==='paste')),'#i-copy');
 show('match-strip');click('strip-options');
 assert.equal(words(get('[data-do=strip-click]')),'Copy on click');
 show('view-rows');
 assert.deepEqual([...get('[data-change=row-pasteOnClick]').options].map(o=>o.textContent),['Copy button','Copy on click']);
 assert.deepEqual([...get('[data-change=row-stripPaste]').options].map(o=>o.textContent),['Select only','Copy on click','Automatic Peek']);
 assert.ok(get('[data-change=buttons-history-paste][aria-label="Copy in History"]'));
 show('preferences-keyboard-keys');
 assert.match(words(surface()),/Copy items 1–9.*Copy items 1–9 as text/);
 show('match-strip');assert.equal(get('.strip-numbers').getAttribute('aria-label'),'Numbered copy shortcuts');
 show('record-options');assert.equal(symbol(get('[data-do=layout-button][data-v=paste]')),'#i-copy');
 show('preferences-permissions-macos');
 assert.match(words(surface()),/Accessibility Not needed.*Only Paste into active app needs it\. macOS asks when you turn that on\./);

 assert.ok(surface().querySelector('[data-do=ask-permission][data-val=access]').disabled);

 // Setup offers the choice, off, and says what it needs. Finish without it asks for nothing.
 show('setup-4');
 assert.ok(!on(choice()));
 assert.deepEqual(all('.wizard .capture-grid .field-group h2,.wizard .capture-grid .field-group h3,.wizard .capture-grid .field-group h4').map(words),['Using saved items','Clipboard','Storage']);
 assert.match(words(choice().closest('.form-row')),/^Paste into active app ?CopyFrost copies the item\. You press ⌘V to paste it\.$/);
 choose('wiz-step','6');assert.match(words(get('.wizard')),/Using saved items ?Copy for ⌘V/);
 click('finish');assert.equal(get('#overlay .mac-alert'),null);

 // Turned on in setup: macOS asks after Finish, once, and only then the labels say Paste.
 const turnOn=()=>{show('setup-4');choice().click();assert.ok(on(choice()))};
 turnOn();
 assert.match(words(choice().closest('.form-row')),/macOS asks for Accessibility when you finish setup\.$/);
 choose('wiz-step','6');assert.match(words(get('.wizard')),/Using saved items ?Copy until allowed/);
 click('finish');
 assert.match(words(get('#overlay .mac-alert')),/accessibility features/);
 assert.match(words(useButtons()[0]),/^Copy/);
 click('paste-access-ok');
 for(const button of useButtons()){assert.match(words(button),/^Paste/);assert.equal(symbol(button),'#i-return')}
 turnOn();choose('wiz-step','6');click('finish');click('cancel-modal');
 assert.match(words(useButtons()[0]),/^Copy/);

 // A reopened setup asks only if it turned the switch on.
 const alert=()=>get('#overlay .mac-alert');
 const reopen=()=>{menu();click('replay');choose('wiz-step','4')};
 const finish=()=>{choose('wiz-step','6');click('finish')};
 // The note under the switch says what Finish will do.
 const note=()=>words(choice().closest('.form-row')).replace(/^Paste into active app ?/,'');
 const copies='CopyFrost copies the item. You press ⌘V to paste it.';
 const asks='CopyFrost presses ⌘V for you. macOS asks for Accessibility when you finish setup.';
 const waits='Until you allow Accessibility, CopyFrost copies the item for you to paste with ⌘V.';
 reopen();assert.ok(on(choice()));assert.equal(note(),waits);
 assert.ok(words(get('.wizard')).includes(waits));finish();
 assert.equal(alert(),null);
 assert.match(words(useButtons()[0]),/^Copy/);
 reopen();choice().click();assert.equal(note(),copies);choice().click();assert.equal(note(),waits);
 choice().click();finish();assert.equal(alert(),null);
 reopen();choice().click();assert.ok(on(choice()));assert.equal(note(),asks);finish();
 assert.match(words(alert()),/accessibility features/);
 click('cancel-modal');

 // History ends its footer with what is missing, only while paste is on and macOS has not allowed it.
 const hint=()=>get('.history-foot>.paste-hint');
 show('match-history');assert.equal(hint(),null);
 show('match-manual-copy');
 assert.equal(hint(),get('.history-foot').lastElementChild);
 assert.equal(hint().textContent.trim(),'Allow Accessibility to paste');
 assert.equal(hint().title,'Allow Accessibility to paste');assert.equal(hint().getAttribute('aria-label'),hint().title);
 assert.equal(symbol(hint()),'#i-access');assert.ok(get('#i-access'));
 get('[data-bind=search]').value='nothing matches this';get('[data-bind=search]').dispatchEvent(new f.Event('input',{bubbles:true}));
 assert.ok(get('.history-foot.empty-status'));assert.ok(hint());
 show('match-click-history');assert.match(words(get('.history-foot')),/Paste/);assert.equal(hint(),null);

 // Settings shows the same choice and asks when it is turned on there.
 show('preferences-settings-delivery');
 const radio=v=>surface().querySelector(`[data-radio=delivery][value=${v}]`);
 assert.ok(radio('copy').checked);
 radio('auto').checked=true;radio('auto').dispatchEvent(new f.Event('change',{bubbles:true}));
 assert.match(words(surface()),/macOS would show an access request/);
 surface().querySelector('[data-do=permission-ok]').click();
 assert.ok(radio('auto').checked);
 menu();choose('route','history');
 assert.match(words(useButtons()[0]),/^Paste/);

 // Turned on in Settings and refused while the first setup is still open: Finish asks once more.
 show('setup-6');click('close-setup');
 menu();choose('route','settings');choose('setting-part','delivery');
 radio('auto').checked=true;radio('auto').dispatchEvent(new f.Event('change',{bubbles:true}));
 [...surface().querySelectorAll('button')].find(b=>b.textContent.trim()==='Cancel').click();
 assert.ok(radio('auto').checked);
 reopen();assert.ok(on(choice()));assert.equal(note(),asks);finish();
 assert.match(words(alert()),/accessibility features/);
};
