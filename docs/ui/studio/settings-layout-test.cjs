// SPDX-License-Identifier: GPL-3.0-or-later
// The settings groups the gallery draws itself carry the lines, switches and words of the rest of the window.
module.exports=function settingsLayout({show,d,f,assert}){
 const surface=()=>[...d.querySelectorAll('*')].find(e=>e.shadowRoot)?.shadowRoot||d;
 const has=(element,text)=>[...element.querySelectorAll('.cr-subhead')].some(h=>h.textContent===text);
 const styles=()=>[...surface().querySelectorAll('style'),...d.querySelectorAll('style')].map(s=>s.textContent).join('\n');

 show('preferences-permissions-macos');
 assert.match(surface().textContent,/Review opens System Settings\. Only macOS can grant these permissions\./);
 assert.doesNotMatch(surface().textContent,/permission states are simulated/);
 const reviews=[...surface().querySelectorAll('[data-do=permission]')];
 assert.equal(reviews.length,3);
 assert.deepEqual([...new Set(reviews.map(b=>b.className))],['cr-button cr-small']);
 show('preferences-permissions-protection');
 assert.match(surface().textContent,/The App Sandbox entitlement could not be verified for this build\./);
 show('preferences-security-recording');
 assert.match(surface().textContent,/Check its preview\. A camera sees everything you reveal\. Other apps control their own windows\./);
 show('preferences-keyboard-panel');
 assert.match(surface().textContent,/Press Option and an arrow key, or drag the whole row\./);
 assert.match(surface().textContent,/Side preview shows the selected item\. Switch to List only or Quick strip to peek\.|Use this shortcut in List only, Space peek or Quick strip\./);

 // A global shortcut refuses the keys of History. The old one stays.
 const line='A History shortcut already uses these keys.';
 const status=()=>surface().querySelector('.cr-key-status');
 const save=()=>surface().querySelector('[data-do=bind-ok]');
 const row=id=>surface().querySelector(`[data-do=key-binding][data-val=${id}]`);
 const press=(key,mods,code='')=>surface().querySelector('.cr-recorder').dispatchEvent(new f.KeyboardEvent('keydown',{key,code,...mods,bubbles:true,composed:true,cancelable:true}));
 show('preferences-keyboard-keys');
 const old=row('panic').textContent;
 row('panic').click();assert.ok(!save().disabled);
 const option={altKey:true},command={metaKey:true},control={ctrlKey:true};
 for(const [key,mods,code] of [['1',command,'Digit1'],['9',{...option,...command},'Digit9'],['Enter',option],['.',command],['p',command,'KeyP'],['ArrowUp',option],['ArrowLeft',option],['z',control,'KeyZ'],['Z',{...control,shiftKey:true},'KeyZ']]){
  press(key,mods,code);
  assert.equal(status().textContent,line,key);assert.ok(status().classList.contains('cr-danger-text'));assert.ok(save().disabled)
 }
 press('k',{...option,...command},'KeyK');assert.notEqual(status().textContent,line);assert.ok(!save().disabled);
 press('1',command,'Digit1');surface().querySelector('.cr-key-editor [data-do=cancel]').click();
 assert.equal(row('panic').textContent,old);
 // The other global shortcut and the History shortcuts keep their own words.
 row('panic').click();press('v',{...option,...command},'KeyV');assert.match(status().textContent,/^Already used by “Open history”/);
 show('feature-bind-global');assert.equal(status().textContent,line);assert.ok(save().disabled);

 show('view-rows');
 assert.match(d.querySelector('.settings-grid').textContent,/Copy on click hides the Copy button\. Arrow keys select without copying\./);

 // Lines sit between any two rows of a group, whatever the rows are made of.
 show('preferences-settings-delivery');
 assert.ok(has(surface(),'When I pick an item'));
 for(const rule of ['.cr-settings-page .cr-box>*+*::before{','left:12px;right:12px',
  '.cr-settings-page .cr-toggle{width:38px;height:22px}','flex:0 0 125px;padding-block:0}',
  '[hidden]+:not([hidden]){margin-top:13px}',
  '.form-box>.layout-options+.options-row{','.side-tab{white-space:nowrap'])
  assert.ok(styles().includes(rule),rule)

 // JSON actions carry the code mark of the built-ins page, and the pin grip shows whole dots.
 show('transforms');
 const mark=id=>d.querySelector(`.pin-entry[data-pin-row="transforms|${id}"]>.rank+svg use`)?.getAttribute('href');
 assert.deepEqual([mark('pretty'),mark('minify')],['#i-code','#i-code']);
 assert.ok(styles().includes('.pin-entry .pin-grip{width:8px'))

 // Rows, cards and the menu take the preview's code colors in both themes.
 for(const rule of [':root,.app-surface[data-tone=light] { --key:#1257ae','.app-surface[data-tone=dark] { --key:#82c3ff'])assert.ok(styles().includes(rule),rule)

 // The History layout popover is high enough for its rows and its buttons.
 assert.ok(styles().includes('#popover[data-placement=views] .win-pop{width:100%;max-height:min(657px,'));

 // Keys are written with their symbols, Control first, on the page and in every tooltip.
 show('preferences-keyboard-panel');
 const undo=[...surface().querySelectorAll('.cr-line')].find(row=>/^Undo an edit/.test(row.textContent.trim()));
 assert.deepEqual([...undo.querySelectorAll('kbd')].map(k=>k.textContent),['⌘Z','⌃Z']);
 for(const script of d.scripts)assert.ok(!script.textContent.includes('Ctrl'));

 // Review draws a line between any two rows, also around the icon set, which keeps its name in every language.
 // jsdom does not compute a border with a color variable, so ask which rule draws the line.
 const lines=[...d.styleSheets].flatMap(sheet=>[...sheet.cssRules]).filter(rule=>rule.selectorText&&/^1px solid/.test(rule.style.getPropertyValue('border-top')));
 for(const scene of ['setup-6','review-strip']){
  show(scene);
  const rows=[...d.querySelector('.review-grid .form-box').querySelectorAll('.form-row')];
  assert.ok(rows.some(row=>/^Menu bar icon set/.test(row.textContent.trim())));
  assert.deepEqual(rows.map(row=>lines.some(rule=>row.matches(rule.selectorText))),rows.map((row,i)=>i>0),scene)
 }

 // The icon set stands as far below the group above it as every other group added to a page.
 show('preferences-settings-startup');
 const icons=d.querySelector('.settings-body>.surface-host+.cf-general-symbol');
 assert.ok(icons);assert.equal(f.getComputedStyle(icons).marginTop,'16px');
 show('preferences-keyboard-keys');
 assert.equal(f.getComputedStyle(d.querySelector('.settings-body>.surface-host+section')).marginTop,'16px');
 show('preferences-settings-startup');

 // General carries the gear of the menu.
 assert.equal(d.querySelector('.side-tab svg use')?.getAttribute('href'),'#i-gear')
};
