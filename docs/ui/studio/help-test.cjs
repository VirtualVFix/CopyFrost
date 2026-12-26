// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,click,d,f,assert})=>{
 const choose=key=>get('#popover [data-do=help-action][data-v="'+key+'"]').click();
 const menu=()=>get('#menubar [data-v=help]').click();
 const overlay=()=>get('#overlay');
 const field=id=>get('[data-support="'+id+'"]');
 const fill=(id,text)=>{
  field(id).value=text;
  field(id).dispatchEvent(new f.Event('input',{bubbles:true}))
 };
 const esc=()=>d.activeElement.dispatchEvent(new f.KeyboardEvent('keydown',{key:'Escape',bubbles:true,cancelable:true}));
 const titles=['Getting Started','Frequently Asked Questions','Send Feedback…','Report a Bug…','Suggest a Feature…','Rate on the App Store…','Support','Privacy Policy','Website','Source Code','About CopyFrost'];
 const opened=[],open=f.open;
 f.open=(...args)=>opened.push(args);
 show('match-history');menu();
 assert.deepEqual(Array.from(d.querySelectorAll('#popover .command'),b=>b.querySelector('span').textContent.trim()),titles);
 assert.equal(d.querySelectorAll('#popover hr').length,2);
 for(const id of ['start','faq','rate','website']){
  choose(id);
  assert.match(overlay().textContent,/Link coming soon/);
  click('support-done');menu()
 }
 assert.equal(opened.length,0);
 // Support and the privacy policy are pages of the public repository. About links to the policy too.
 const project='https://github.com/VirtualVFix/CopyFrost';
 for(const id of ['support','privacy','source']){choose(id);menu()}
 choose('about');assert.equal(get('.about h1').textContent,'CopyFrost');
 get('.about [data-do=help-action][data-v=privacy]').click();
 assert.deepEqual(opened.splice(0),[project+'/blob/main/SUPPORT.md',project+'/blob/main/PRIVACY.md',project,project+'/blob/main/PRIVACY.md'].map(url=>[url,'_blank','noopener,noreferrer']));
 for(const [id,names] of [['feedback',['subject','message']],['bug',['subject','steps','expected','actual','email']],['feature',['subject','need','idea']]]){
  show('help-menu');choose(id);
  assert.ok(get('.support-window[role=dialog]'));
  assert.equal(d.activeElement,field('subject'));
  if(id==='bug'){
   assert.equal(get('.support-fields').firstElementChild,get('.bug-diagnostics'));
   assert.match(get('.bug-environment').textContent,/CopyFrost 0.1.0.*build 1.*macOS.*Apple silicon/);
   assert.equal(get('#support-logs').getAttribute('aria-checked'),'false');
   assert.equal(get('.bug-logs'),null)
  }else assert.equal(get('.bug-diagnostics'),null);
  assert.deepEqual(Array.from(d.querySelectorAll('[data-support]'),el=>el.dataset.support),names);
  assert.ok(names.every(key=>field(key).value===''));
  assert.doesNotMatch(overlay().textContent,/Preview only|Sample data|sample data only/i);
  click('support-review');
  assert.equal(field('subject').getAttribute('aria-invalid'),'true');
  assert.equal(get('#support-error').closest('footer').className,'window-foot');
  assert.equal(get('#support-error').hidden,false);
  for(const name of names)fill(name,'<b>example</b>');
  if(id==='bug'){
   click('support-review');assert.equal(d.activeElement,field('email'));
   fill('email','reply@example.org')
  }
  click('support-review');
  if(id==='bug'){
   assert.equal(get('.support-review').firstElementChild,get('.bug-diagnostics'));
   assert.match(get('.bug-diagnostics').textContent,/not attached/);
   assert.equal(get('.bug-logs'),null);
   click('support-edit');click('support-logs');
   assert.equal(field('email').value,'reply@example.org');
   const sample=get('.bug-logs pre').textContent;
   assert.doesNotMatch(sample,/example.org|<b>|Users|@/);
   click('support-review');
   assert.equal(get('.bug-logs[open] pre').textContent,sample);
   click('support-edit');
   assert.equal(get('#support-logs').getAttribute('aria-checked'),'true');
   click('support-logs');click('support-review');
   assert.equal(get('.bug-logs'),null)
  }
  assert.equal(get('.support-review dd').textContent,'<b>example</b>');
  assert.equal(get('.support-review dd b'),null);
  click('support-edit');assert.equal(field('subject').value,'<b>example</b>');
  esc();assert.ok(get('[data-do=support-keep]'));click('support-keep');
  assert.equal(field('subject').value,'<b>example</b>');
  click('support-review');
  assert.doesNotMatch(overlay().textContent,/Simulate|Preview only/);
  assert.equal(get('.support-heading p').textContent,id==='feature'
   ?'This is the complete text. Paste it into the form on the website.':'This is the complete text of the draft.');
  const handover={feedback:['support-submit','Opened in Mail','Check the draft and send it from your mail app.'],
   bug:['support-save','Saved','The text is in the file you chose.'],
   feature:['support-submit','Copied','Paste the text into the form on the website.']}[id];
  assert.ok(get('[data-do=support-copy]'));click(handover[0]);
  assert.equal(get('.support-heading h2').textContent,handover[1]);
  assert.equal(get('.support-heading p').textContent,handover[2]);
  assert.doesNotMatch(overlay().textContent,/\bsent\b/i);
  click('support-done');assert.ok(overlay().hidden);
  assert.equal(d.activeElement,get('#menubar [data-v=help]'));
  menu();choose(id);assert.equal(field('subject').value,'');
  if(id==='bug')assert.equal(get('#support-logs').getAttribute('aria-checked'),'false');
  fill('subject','Sample draft');click('support-close');click('support-done');
  assert.ok(overlay().hidden)
 }
 assert.equal(opened.length,0,'a form opens no page');
 f.open=open;
};
