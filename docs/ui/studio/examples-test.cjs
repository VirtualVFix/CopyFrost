// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,click,d,f,assert})=>{
 const all=q=>[...d.querySelectorAll(q)];
 const text=q=>get(q)?.textContent.replace(/\s+/g,' ').trim()||'';
 const type=(field,value)=>{field.value=value;field.dispatchEvent(new f.Event('input',{bubbles:true}))};
 const times=/\b(just now|\d+ (sec|min|hour|day|hr)s?( ago)?)\b/;
 const rowOf=title=>all('.form-row').find(row=>row.textContent.includes(title));

 // The notice can be closed only when setup was skipped.
 for(const [id,closable] of [['pending',false],['pending-menu',false],['skipped',true],['reminder-menu',true]]){
  show(id);
  assert.ok(get('.reminder [data-do=snooze]'),id);
  assert.equal(!!get('.reminder [data-do=dismiss-reminder]'),closable,id)
 }

 // Masked surfaces give away neither times nor counts, and offer no dead shortcuts.
 for(const id of ['match-record-menu','match-mask-menu']){
  show(id);
  assert.ok(get('.menu-record .redacted'),id);
  for(const row of all('.menu-record'))assert.doesNotMatch(row.textContent,times,id)
 }
 for(const id of ['match-manual','match-masked']){
  show(id);
  assert.equal(get('.preview .protected>svg').innerHTML,get('.callout [data-do=mask]').closest('.callout').querySelector('svg').innerHTML,id);
  assert.doesNotMatch(text('.history'),times,id);
  assert.doesNotMatch(text('.history-foot'),/items?\b|Paste|Copy|As text|1–9/,id);
  assert.match(text('.history-foot'),/Select/,id);
  assert.doesNotMatch(text('.history-tools'),/⌘F/,id);
  // Every masked row looks the same, whatever it holds. The notice above keeps its distance.
  assert.equal(new Set(all('.row-title').map(el=>el.className.trim()+el.textContent)).size,1,id);
  assert.equal(get('.history-body').previousElementSibling,get('.callout [data-do=mask]').closest('.callout'),id);
 }
 assert.ok(all('style').some(el=>el.textContent.includes('.history>:is(.callout,.reminder):has(+.history-body){margin-bottom:8px}')));
 show('match-record-strip');
 const cards=all('.strip-entry');
 assert.ok(cards.length);
 assert.ok(cards.every(card=>card.querySelector('[data-do=pin-row]')&&!times.test(card.textContent)));
 assert.equal(get('.strip-numbers'),null);

 // A protected record names its origin and deadline. Delivery waits for Reveal.
 show('match-secret');
 assert.match(text('.preview-name small'),/^Detected automatically ?· ?left \d+ min$/);
 assert.ok(get('.protected-controls [data-do=reveal]'));
 assert.ok(get('.preview .paste').disabled);
 assert.ok(all('.history-foot .key-hint').every(h=>!/Paste$|As text/.test(h.textContent)));
 assert.match(text('.history-foot'),/1–9/);
 const secret=get('.record.selected').dataset.row;
 get('.protected-controls [data-do=move-secret]').click();
 assert.match(text('.sheet'),/Authentication is required\./);
 click('move-back');
 assert.notEqual(get('.record[data-row="'+secret+'"]').dataset.kind,'secret');

 show('match-locked');
 assert.equal(get('.titlebar'),null);
 assert.equal(get('.history').style.height,'560px');
 assert.equal(get('.locked p').innerHTML,'Use Touch ID or your Mac password to unlock history.<br>Nothing is saved while locked.');
 assert.equal(text('.locked [data-do=unlock]'),'Unlock…');

 // Counts follow the search and empty shortcuts leave.
 show('match-history');
 const chip=id=>get('.chips [data-v="'+id+'"]');
 const before=Number(chip('all').querySelector('span').textContent),shortcuts=all('.chips .chip').length;
 type(get('[data-bind=search]'),'harbor');
 assert.equal(Number(chip('all').querySelector('span').textContent),all('.record').length);
 assert.ok(all('.record').length<before);
 assert.ok(all('.chips .chip').length<shortcuts);
 assert.ok(all('.chips .chip').every(c=>Number(c.querySelector('span').textContent)>0));

 show('match-photo');
 assert.match(text('.history-foot'),/Paste/);
 assert.doesNotMatch(text('.history-foot'),/As text/);

 show('strip-peek');
 const captions=all('.peek .poster~p');
 assert.equal(captions.length,2);
 assert.ok(captions.every(p=>f.getComputedStyle(p).textAlign==='center'));
 show('match-strip-text');
 assert.ok(get('.strip.no-icons .strip-text'));
 assert.equal(get('.strip-entry [data-do=strip-pick] .tile'),null);
 show('match-strip');
 const protectedCard=all('.strip-entry').find(card=>card.querySelector('.strip-reveal'));
 assert.ok(protectedCard);assert.equal(protectedCard.querySelector('.tile'),null);
 assert.ok(get('.strip-entry .tile'));

 show('preferences-capture-limits');
 assert.match(rowOf('Clean Up History').textContent,/^\s*Clean Up HistoryReview records by age, type, app, text or file name\./);

 show('preferences-capture-excluded');
 const ignored=get('.approved-surface').shadowRoot.querySelector('[data-do=remove-app]').closest('.cr-line').querySelector('.cr-inline');
 assert.ok(ignored.querySelector('svg'));assert.equal(ignored.textContent,'1Password');

 // CopyFrost starts at login by default. Reset All Settings keeps the choice.
 const surface=()=>get('.approved-surface').shadowRoot;
 const login=scene=>{show(scene);return surface().querySelector('[role=switch][data-val=login]')};
 for(const scene of ['preferences-settings-startup','preferences-permissions-app'])
  assert.equal(login(scene).getAttribute('aria-checked'),'true',scene);
 // Only Finish agrees to the login item.
 assert.match(require('fs').readFileSync(__dirname+'/spec.js','utf8'),/'login-item':'[^']*when setup is finished, never before\. Skipping setup leaves it off\./);

 // The folder picker is the only way to change the starting folder.
 show('settings');
 const folder=()=>get('.folder-choices');
 assert.equal(folder().querySelector('select'),null);
 assert.equal(text('.folder-name'),'Downloads');
 assert.ok(folder().querySelector('[data-do=reset-folder]').disabled);
 folder().querySelector('[data-do=default-folder]').click();
 get('.sheet [data-do=save-folder][data-v=Documents]').click();
 assert.equal(text('.folder-name'),'Documents');
 click('reset-folder');assert.equal(text('.folder-name'),'Downloads');

 show('filters');
 assert.match(d.body.textContent,/All shows each record once\. Only filters with matches appear in History\./);
 assert.doesNotMatch(d.body.textContent,/The current \w+ category/);

 // The set samples open at the app's window size, and the audio filter keeps one name.
 const stage=get('#stage');
 Object.defineProperty(stage,'clientWidth',{configurable:true,get:()=>1200});
 show('set-audio');
 assert.ok(get('[data-do=restart-music] path[fill=currentColor]'));
 assert.deepEqual([get('.history').style.width,get('.history').style.height],['720px','560px']);
 delete stage.clientWidth;
 const chips=all('.history button').map(b=>b.textContent.trim());
 assert.ok(chips.some(name=>/^Music\s*\d+$/.test(name)),'Music filter');
 assert.ok(!chips.some(name=>/^Audio\s*\d+$/.test(name)),'No Audio filter');
}
