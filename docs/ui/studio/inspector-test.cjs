// SPDX-License-Identifier: GPL-3.0-or-later
// Drive the studio shell itself. Direct api.show calls bypass fixture baselines.
module.exports=({w,$,get,d,f,assert})=>{
 const choose=id=>{
  $('#try').click();
  w.location.hash=id;
  w.onhashchange();
  $('.tabs button').click()
 };
 const refresh=()=>w.eval('refresh()');
 const workflow=()=>{
  $('.tabs button:nth-child(2)').click();
  return $('#panel').textContent
 };
 const inspect=selector=>{
  $('#inspect').click();get(selector).click();
  return workflow()
 };
 const change=field=>field.dispatchEvent(new f.Event('change',{bubbles:true}));
 const escape=()=>d.activeElement.dispatchEvent(new f.KeyboardEvent('keydown',{key:'Escape',bubbles:true,cancelable:true}));
 // Notes show the date of the list, and a second example in a note is a button, not Markdown.
 choose('match-history');
 $('.tabs button:nth-child(4)').click();
 assert.equal($('#panel .label').textContent,w.snapshot.updated);
 assert.match(w.snapshot.updated,/^\d+ \w+ \d{4}$/);
 assert.doesNotMatch($('#changes').textContent,/\]\(/);
 const reference=$('#changes p [data-scene=match-reveal-one]');
 assert.equal(reference.textContent,'a revealed row');
 reference.click();
 assert.equal(w.location.hash,'#match-reveal-one');
 $('.tabs button').click();
 choose('history-limit-review');
 assert.match($('#name').textContent,/100/);
 $('#inspect').click();
 assert.equal(escape(),false);
 assert.equal($('#try').getAttribute('aria-pressed'),'true');
 assert.equal(get('#overlay').hidden,false);
 escape();refresh();
 assert.equal(get('#overlay').hidden,true);
 assert.equal($('#name').textContent,'History & limits');
 assert.doesNotMatch($('#panel').textContent,/Review 400 affected/);
 choose('history-limit-review');
 get('[data-do=capacity-confirm]').click();refresh();
 assert.equal($('#name').textContent,get('#verify-limit').textContent);
 get('[data-do=capacity-confirm]').click();refresh();
 assert.equal($('#name').textContent,'History & limits');
 assert.doesNotMatch($('#panel').textContent,/Review 400 affected/);
 assert.match(workflow(),/History capacity/);
 choose('history-color-bar');
 assert.match(workflow(),/History type indicator/);
 assert.doesNotMatch(workflow(),/Quick strip and Peek/);
 choose('match-history');
 assert.match(inspect('.preview-head [data-do=edit-example]'),/Edit in the side preview/);
 assert.doesNotMatch(workflow(),/Edit in Peek/);
 $('#try').click();get('.preview-head [data-do=edit-example]').click();refresh();
 assert.ok(get('.with-side .editor-open'));
 assert.match(workflow(),/Edit in the side preview/);
 choose('list-peek');
 get('.peek [data-do=more]').click();
 assert.match(inspect('#popover [data-do=edit-example]'),/Edit in Peek/);
 choose('setup-4');
 const limit=get('[data-change=wiz-limit]');
 $('#inspect').click();
 limit.value='512';change(limit);
 assert.equal(get('[data-change=wiz-limit]').value,'25');
 $('#try').click();
 limit.value='512';change(limit);
 assert.equal(get('[data-change=wiz-limit]').value,'512');
 assert.match(workflow(),/wiz-limit → 512/);
 choose('help-feedback');
 const subject=get('[data-support=subject]');
 subject.value='private sample to exclude';
 subject.dispatchEvent(new f.Event('input',{bubbles:true}));
 change(subject);
 assert.match(workflow(),/support-subject changed/);
 assert.doesNotMatch(workflow(),/private sample to exclude/);
 choose('preferences-capture-limits');
 const number=get('.approved-surface').shadowRoot.querySelector('#cr-maxImage');
 number.value='13';change(number);
 assert.match(workflow(),/cr-maxImage → 13/);
 choose('match-history')
};
