// SPDX-License-Identifier: GPL-3.0-or-later
module.exports=({show,get,click,d,f,assert})=>{
 const choose=(action,value)=>get(`[data-do="${action}"][data-v="${value}"]`).click();
 const list=mode=>choose('list-choice',mode);
 const selected=()=>Array.from(d.querySelectorAll('[data-do=wiz-pin][aria-pressed=true]'),el=>el.dataset.v);
 const active=type=>get('[data-change=active-'+type+']');
 const pins=()=>Array.from(d.querySelectorAll('[data-pin-row]'),el=>el.dataset.pinRow);
 const switchSet=(type,id)=>{
  const menu=active(type);
  menu.value=id;
  menu.dispatchEvent(new f.Event('change',{bubbles:true}));
  assert.equal(active(type).value,id)
 };
 for(const [type,step,other] of [['filters',1,'transforms'],['transforms',2,'filters']]){
  show('setup-'+step);
  assert.equal(get('[data-do=remember-custom]'),null);
  const original=selected();
  assert.ok(original.length>1);
  click('wiz-pin');
  const first=selected();
  assert.equal(first.length,original.length-1);
  assert.ok(get('[data-do=list-choice][data-v=custom][aria-pressed=true]'));
  assert.ok(get('#toast').hidden);
  assert.deepEqual(selected(),first);
  click('wiz-pin');
  const edited=selected();
  list('activity');assert.deepEqual(selected(),original);
  list('custom');assert.deepEqual(selected(),edited);
  click('wiz-restore');assert.deepEqual(selected(),first);
  choose('wiz-step',step===1?2:1);
  assert.ok(get('[data-do=list-choice][data-v=activity][aria-pressed=true]'));

  show('setup-'+step);
  click('wiz-clear');
  assert.equal(selected().length,0);
  assert.ok(get('[data-do=list-choice][data-v=custom][aria-pressed=true]'));
  list('activity');assert.deepEqual(selected(),original);
  click('browse-draft');
  const extra=get('[data-do=draft-pin][aria-pressed=false]');
  assert.ok(extra);
  const added=extra.dataset.v.split('|')[1];
  extra.click();
  click('chooser-done');
  assert.ok(selected().includes(added));
  assert.ok(get('[data-do=list-choice][data-v=custom][aria-pressed=true]'));
  choose('wiz-step','6');click('finish');
  get('.menu-icon').click();
  choose('route','settings');
  choose('settings-route',type);
  assert.equal(active(type).value,'custom-'+type);
  assert.ok(pins().includes(type+'|'+added));
  choose('settings-route',other);assert.equal(active(other).value,'basic');
  show(type);
  get('[data-pin-row] [data-do=pin-tool]').click();
  assert.equal(active(type).value,'custom-'+type);
  switchSet(type,'basic');
  get('[data-do=pin-tool][aria-pressed=false]').click();
  assert.equal(active(type).value,'custom-'+type);
  show(type);
  switchSet(type,'code');
  const current=pins();
  assert.ok(current.length>1);
  switchSet(type,'custom-'+type);
  assert.deepEqual(pins(),current);
  assert.equal(get('[data-do=move-up],[data-do=move-down]'),null);
  const rows=()=>[...d.querySelectorAll('[data-pin-row]')];
  const move=(row,key)=>{
   row.focus();
   row.dispatchEvent(new f.KeyboardEvent('keydown',{key,bubbles:true,cancelable:true}));
  };
  move(rows()[0],'ArrowUp');assert.deepEqual(pins(),current);
  move(rows()[0],'ArrowDown');assert.equal(d.activeElement,rows()[1]);
  assert.equal(d.activeElement.dataset.pinRow,current[0]);
  move(rows()[1],'ArrowUp');assert.deepEqual(pins(),current);
  const drag=(from,to,after)=>{
   const dataTransfer={setData(){}};
   const dispatch=(row,name)=>{
    const event=new f.MouseEvent(name,{clientY:after?15:5,bubbles:true,cancelable:true});
    Object.defineProperty(event,'dataTransfer',{value:dataTransfer});
    row.dispatchEvent(event)
   };
   to.getBoundingClientRect=()=>({top:0,height:20});
   dispatch(from,'dragstart');dispatch(to,'dragover');
   assert.ok(to.classList.contains(after?'pin-insert-after':'pin-insert-before'));
   dispatch(to,'drop')
  };
  drag(rows()[0],rows().at(-1),true);
  assert.deepEqual(pins(),[...current.slice(1),current[0]]);
  assert.equal(d.activeElement,rows().at(-1));
  drag(rows().at(-1),rows()[0],false);assert.deepEqual(pins(),current);
  move(rows()[0],'ArrowDown');
  const moved=pins();assert.notDeepEqual(moved,current);
  switchSet(type,'basic');
  switchSet(type,'custom-'+type);
  assert.deepEqual(pins(),moved);
  choose('settings-route',other);assert.equal(active(other).value,'basic');
  switchSet(other,'custom-'+other);
  choose('settings-route',type);assert.deepEqual(pins(),moved)
 }
 show('slide-2');
 choose('story-choice','custom-transforms');
 assert.ok(get('[data-v=custom-transforms][aria-pressed=true]'));
 click('apply-slide');
 choose('route','transforms');assert.equal(active('transforms').value,'custom-transforms');
 show('history');
 click('filter-menu');
 choose('quick-set','filters|custom-filters');
 assert.match(get('.filter-strip .set-pick').textContent,/Custom/);
};
