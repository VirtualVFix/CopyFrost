// SPDX-License-Identifier: GPL-3.0-or-later
// The settings groups the gallery draws itself carry the lines, switches and words of the rest of the window.
module.exports=function settingsLayout({show,d,assert}){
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
 assert.doesNotMatch(surface().textContent,/this example build/);

 show('view-rows');
 assert.match(d.querySelector('.settings-grid').textContent,/Paste on click hides the Paste button\. Arrow keys select without pasting\./);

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

 // General carries the gear of the menu.
 assert.equal(d.querySelector('.side-tab svg use')?.getAttribute('href'),'#i-gear')
};
