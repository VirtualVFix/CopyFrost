// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,click,d,f,assert})=>{
 const all=selector=>[...d.querySelectorAll(selector)];
 const row=text=>all('.history .record').find(record=>record.textContent.includes(text));

 // Rows color keys apart from strings and name a file by its file name.
 show('match-history');
 assert.ok(get('.record .row-title.mono .syn-key'));
 assert.equal(get('.preview-meta').textContent.includes('File URL'),false);

 // A search marks the source line as well.
 show('match-search');
 assert.ok(get('.record .row-meta mark'));

 // A pinned row keeps the room of More, so the pin stays in its column.
 show('list-wrap');
 assert.ok(get('.history .record:not(.selected) .row-tools:has(.is-pin) .more-slot'));
 assert.equal(get('.history .record.selected .row-tools .more-slot'),null);

 // A compact row is as high as the app's.
 show('match-thumb-compact');
 assert.equal(f.getComputedStyle(get('.history.compact .record')).minHeight,'40px');

 // A missing original: the app's words, one recovery button, More alone and no numbered paste.
 show('match-proxy-tracking');
 const preview=get('.history .preview');
 assert.equal(preview.querySelector('.original-missing h3').textContent,'Original in Bin');
 assert.equal(preview.querySelector('.proxy-link'),null);
 assert.match(preview.querySelector('.preview-meta').textContent,/^File\s*·\s*Studio assets\.zip\s*·\s*84 MB\s*·\s*left 30 days$/);
 assert.equal(preview.querySelector('.preview-head [data-do=save-item],.preview-head [data-do=info]'),null);
 assert.ok(preview.querySelector('.preview-head [data-do=more]'));
 assert.equal(get('.history-foot .numbered-help'),null);
 assert.equal(get('.history .record.selected [data-do=locate] use').getAttribute('href'),'#i-folder-q');

 // It can't be pasted by number, so the row has none. The other rows keep theirs.
 assert.equal(get('.history .record.selected .digit').textContent,'');
 assert.ok([...d.querySelectorAll('.history .record .digit')].some(digit=>digit.textContent==='5'));
 show('match-proxy-state-menu');
 const states=[...d.querySelectorAll('.menu-caption')].map(caption=>caption.textContent.replace(/\s+/g,' ').trim());
 assert.ok(states.some(text=>/In Bin ?Finder ?· ?2 min ago$/.test(text)),states.join(' | '));

 // A file reference names its type, as any other record does.
 show('match-proxy-history');
 assert.match(get('.history .preview-meta').textContent,/Proxy\s*(JPEG|PNG)\s*·/);

 // Protected rows show one sample text in the list and in the preview.
 show('match-secret-visible');
 assert.equal(get('.history .preview .centered>b').textContent,'Synthetic secret');
 // Once it's revealed it can be edited, as in the app.
 assert.ok(get('.history .preview-head [data-do=edit-example]'));
 show('match-secret');
 assert.equal(get('.history .preview-head [data-do=edit-example]'),null);

 // The editor says what Save does, draws a list button and offers Redo.
 show('match-edit-code');
 assert.match(get('.editor-open .edit-note').textContent,/^Saving updates the stored text without pasting\./);
 assert.match(get('.history-foot.editor-status').textContent,/Redo/);
 show('match-edit-item');
 assert.ok(get('.format-tools [data-v=list] svg')||get('.format-tools [aria-label=List] svg'));
 // The editor keeps the preview's header: the kind and where the record came from.
 assert.equal(get('.history .editor-open .preview-name strong').textContent,'Text snippet');
 assert.match(get('.history .editor-open .preview-name small').textContent,/^from .+ ago$/);

 // Unlock shows a fingerprint.
 show('match-locked');
 assert.match(d.querySelector('#i-touchid path').getAttribute('d'),/^M5\.2 8\.4/);

 // The preview's More is the app's list and order. The row's own menu is a different one.
 const commands=()=>[...d.querySelectorAll('#popover button.command')].map(button=>button.querySelector('span').textContent);
 show('match-history');
 get('.history .preview-head [data-do=more]').click();
 assert.deepEqual(commands().slice(0,6),['Show item details','Edit item…','Copy','Copy as text','Copy original','Save to File…']);
 assert.ok(commands().indexOf('Move to Secrets…')>commands().indexOf('Set expiration'));
 assert.equal(commands().at(-1),'Delete');
 assert.match(commands().at(-2),/^Never capture from “.+”$/);
 assert.equal(commands().includes('Show details'),false);
 show('match-secret');
 get('.history .preview-head [data-do=more]').click();
 assert.deepEqual(commands(),['Show item details','Copy','Pin','Set expiration','Delete']);
 assert.equal(get('.history .record.selected .row-meta>.meta-kind').textContent,'Protected');

 // A revealed secret keeps its source app out of the menu's words.
 show('match-secret-visible');
 get('.history .preview-head [data-do=more]').click();
 assert.ok(commands().includes('Never capture from this app'));
 assert.ok(commands().includes('Move out of Secrets…'));
 assert.equal(commands().includes('Move to Secrets…'),false);
 // The menu of a row has the same words. Neither it nor the question names a protected record's app.
 const rowMenu=(scene,row)=>{show(scene);get(row).dispatchEvent(new f.MouseEvent('contextmenu',{bubbles:true,cancelable:true}))};
 const question=()=>{get('#popover [data-do=ignore-source]').click();return get('#overlay .mac-alert h2').textContent};
 rowMenu('match-history','.history .record');
 assert.ok(commands().includes('Never capture from “Slack”'));
 assert.equal(question(),'Ignore Slack?');
 for(const scene of ['match-secret','match-secret-visible']){
  rowMenu(scene,'.history .record.selected');
  assert.ok(commands().includes('Never capture from this app'),scene);
  assert.equal(question(),'Ignore this app?',scene);
 }
 // A reveal during a recording shows the item and adds no command.
 for(const scene of ['match-masked','match-reveal-one']){
  rowMenu(scene,'.history .record.selected');
  assert.ok(commands().includes(scene==='match-masked'?'Reveal…':'Hide again'),scene);
  assert.equal(commands().some(name=>name.startsWith('Never capture')),false,scene);
 }

 // A masked record: Reveal on every row and in the header, nothing to save and no second eye.
 show('match-masked');
 assert.match(get('.history-foot').textContent.replace(/\s+/g,' '),/⌘\. ?More/);
 assert.equal(all('.history .record').every(record=>record.querySelector('[data-do=reveal]')),true);
 assert.equal(get('.history .preview-head [data-do=save-item]'),null);
 assert.equal(get('.history .preview-pane [data-do=reveal]'),null);
 assert.match(get('.history .preview-pane .centered p').textContent,/A camera or recorder can see what you reveal\.$/);
 get('.history .preview-head [data-do=more]').click();
 assert.deepEqual(commands(),['Unpin','Set expiration','Delete']);

 // The older examples are the current window.
 show('feature-countdown');
 assert.ok(get('.history.with-side .filter-strip .set-pick'));
 assert.deepEqual([...d.querySelectorAll('.history .record .row-meta')].map(row=>row.textContent.replace(/\s+/g,' ').trim()),
  ['Marked by you·left 29 days','Marked by you·left 1 day','Marked by you·left 2 hours','Protected·left 5 min','Protected·left 2 min','Protected·left 39 sec']);
 assert.equal(get('.history .preview-name .deadline').dataset.urgency,'soon');
 // Paste keeps the return arrow. Copy has its own icon, on the row and in the preview.
 for(const [scene,symbol] of [['match-click-history','#i-return'],['match-history','#i-copy'],['match-manual-copy','#i-copy']]){
  show(scene);
  for(const button of d.querySelectorAll('.history .preview-actions .paste,.history .record.selected [data-do=paste]'))
   assert.equal(button.querySelector('use').getAttribute('href'),symbol,scene);
 }
 // The sets' samples name what was copied.
 for(const [scene,title,facts] of [['set-basic','Text snippet','Text, RTF · 156 B'],['set-code','Swift code','Text · 117 B'],
  ['set-ai','Text snippet','Text · 142 B'],['set-data','Data','Text · 43 B'],['set-writing','Text snippet','Text, RTF · 156 B']]){
  show(scene);
  assert.equal(get('.history .preview-name strong').textContent.trim(),title,scene);
  assert.ok(get('.history .preview-meta').textContent.replace(/\s+/g,' ').replace(/ ?· ?/g,' · ').trim().startsWith(facts),scene+': '+get('.history .preview-meta').textContent);
 }
 show('set-data');
 assert.equal(d.querySelectorAll('.history .record.selected .row-title span,.history .preview .source span').length,0,'a table has no code colors');
 show('match-video');
 assert.match(get('.history .preview-meta').textContent.replace(/\s+/g,' ').trim(),/^MP4 ?· ?323 KB ?· ?0:06/);
 show('match-details');
 assert.match(get('.item-dl').textContent,/CapturedDec 25, 2026 at 2:28:00 PM/);
 show('feature-alerts-history');
 assert.ok(get('.history.with-side .filter-strip .set-pick'));
 assert.match(get('.history>.history-alerts').textContent,/Couldn’t save to history[\s\S]*3 unresolved alerts · 2 need attention · 1 advisory[\s\S]*Review all/);
 assert.ok(get('.history .preview-head [data-do=save-item]'));
 show('feature-markdown-file');
 assert.ok(get('.history.with-side .filter-strip .set-pick'));
 assert.equal(get('.history .preview-head strong').textContent,'Studio brief.md');
 assert.match(get('.history .record.selected .row-title').textContent,/^Studio brief\.md$/);
 assert.ok(get('.history .preview .md-toggle'));
 assert.ok(get('.history .preview-actions [data-do=transform]'));
 assert.match(get('.history .preview-meta').textContent,/^MD\b/);
};
