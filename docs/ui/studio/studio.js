// SPDX-License-Identifier: GPL-3.0-or-later
'use strict';
const $=q=>document.querySelector(q), frame=$('iframe'), panel=$('#panel');
const esc=s=>String(s??'').replace(/[&<>"']/g,x=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[x]));
const short=(str,n=65)=>str.length>n?str.slice(0,n)+'…':str;
const frost=[
 {id:'frost-icons',group:'Settings',title:'App icons',note:'Choose the CopyFrost icon used throughout the prototype.'},
 {id:'frost-animations',group:'Settings',title:'Menu animations',note:'Select a symbol for the menu bar and replay each action.'}
];
let symbol='fox';
const aliases={'frost-history':'match-history','frost-about':'about','frost-empty':'match-empty'};
let catalog=[],current,api,doc,selected,roots,tree=[],tab='Specification',inspecting=false,kind,observer,queued,historyLog=[],baseline,loadingScene=false;
const controls='button,a,input,select,textarea,summary,[role],[data-do],[data-row],video,audio,[tabindex],.color-bar,.cr-type-bar';
const isFrost=()=>kind==='frost';
const profiles={debug:{},release:{}};
let profile='debug',draftProfile,edits;
const build=()=>({profile,flags:{...profiles[profile]}});
const options=()=>[...['#theme','#icon','#wall'].map(k=>$(k).value),symbol,build()];
const debugOnly=scene=>(scene.requires||[]).some(key=>!snapshot.buildFlags[key].releaseDefault);
const available=scene=>(scene.requires||[]).every(key=>included(profile,key,profiles));
function included(mode,key,choices){
 const flag=snapshot.buildFlags[key];
 if(mode==='debug')return choices.debug[key]!==false;
 return flag.release&&(choices.release[key]??!!flag.releaseDefault)===true
}
function drawFlags(){
 for(const b of document.querySelectorAll('[data-profile]'))b.setAttribute('aria-pressed',String(b.dataset.profile===draftProfile));
 $('#flags').innerHTML=Object.entries(snapshot.buildFlags).map(([key,flag])=>{
  const locked=draftProfile==='release'&&!flag.release;
  return `<label title="${flag.condition}"><input type="checkbox" data-flag="${key}" ${included(draftProfile,key,edits)?'checked':''} ${locked?'disabled':''}>${esc(flag.label)}${locked?'<small>Debug only</small>':''}</label>`
 }).join('');
 $('#build-note').textContent=draftProfile==='release'?'Automatic paste is included by default, the other optional features are not. Telemetry and code tools cannot ship.':'Debug includes all features by default. Telemetry collection still starts off.'
}
const buildOptions=$('#build-options');
buildOptions.ontoggle=()=>{
 if(!buildOptions.open)return;
 edits={debug:{...profiles.debug},release:{...profiles.release}};
 draftProfile=profile;drawFlags()
};
buildOptions.onchange=e=>{if(e.target.dataset.flag)edits[draftProfile][e.target.dataset.flag]=e.target.checked};
for(const b of document.querySelectorAll('[data-profile]'))b.onclick=()=>{draftProfile=b.dataset.profile;drawFlags()};
$('#build-cancel').onclick=()=>{buildOptions.open=false};
$('#build-apply').onclick=()=>{
 profile=draftProfile;Object.assign(profiles,edits);buildOptions.open=false;
 $('#profile-label').textContent=profile==='release'?'Release':'Debug';
 if(!available(current)){location.hash='settings';return}
 openScene()
};
document.addEventListener('keydown',e=>{if(e.key==='Escape')buildOptions.open=false});
document.addEventListener('pointerdown',e=>{if(!buildOptions.contains(e.target))buildOptions.open=false});
const lookup=id=>catalog.find(x=>x.id===id);
const route=()=>aliases[location.hash.slice(1)]||location.hash.slice(1)||'match-history';
function fit(){
 const area=$('#viewport'),margin=2*parseFloat(getComputedStyle(area).paddingLeft);
 const w=Math.max(200,area.clientWidth-margin),h=Math.max(200,area.clientHeight-margin);
 const width=isFrost()?1150:1090,height=isFrost()?845:800;
 const scale=parseFloat($('#zoom').value)/100||Math.min(w/width,h/height,1.35);
 Object.assign(frame.style,{width:width+'px',height:height+'px',transform:'scale('+scale+')'});
 Object.assign($('#frame').style,{width:width*scale+'px',height:height*scale+'px'});
 $('#scale').textContent=width+' × '+height+' · '+Math.round(scale*100)+'%';
}
new ResizeObserver(fit).observe($('#viewport'));
$('#zoom').onchange=fit;
function toggle(id,show){
 $(id).hidden=!show;
 $(id==='#left'?'#browse':'#details').setAttribute('aria-expanded',show);
 if(show&&innerWidth<=930)toggle(id==='#left'?'#right':'#left',false)
}
$('#browse').onclick=()=>toggle('#left',$('#left').hidden);
$('#details').onclick=()=>toggle('#right',$('#right').hidden);
if(innerWidth<1200)toggle('#left',false);
if(innerWidth<=930)toggle('#right',false);
function listing(){
 const q=$('#find').value.trim().toLowerCase(), groups=new Map();
 for(const x of catalog){
  if(!available(x))continue;
  if(![x.title,x.group,x.id,x.note,debugOnly(x)?'debug':''].join(' ').toLowerCase().includes(q))continue;
  if(!groups.has(x.group))groups.set(x.group,[]);
  groups.get(x.group).push(x)
 }
 $('#screens').innerHTML=Array.from(groups,([title,items])=>
  `<details ${q||title==='Start here'||items.includes(current)?'open':''}><summary>${esc(title)}<small>${items.length}</small></summary>${items.map(x=>`<button title="${esc(x.title)}" data-scene="${esc(x.id)}" aria-current="${x===current}">${esc(x.title)}${profile==='debug'&&debugOnly(x)&&!x.title.includes('Debug')?'<small>Debug</small>':''}</button>`).join('')}</details>`).join('')||'<p>No matching screens</p>';
 $('#count').textContent=catalog.filter(available).length+' screens';
}
$('#find').oninput=listing;
document.addEventListener('click',event=>{
 const id=event.target.closest('[data-scene]')?.dataset.scene;
 if(!id)return;
 if(innerWidth<=930)toggle('#left',false);
 if(id===route())openScene();else location.hash=id
});
function openScene(){
 current=lookup(route())||catalog[0];
 if(!available(current)){
  $('#hint').textContent='This example is excluded. Enable it in Build preview.';
  current=lookup('settings')
 }
 const next=frost.includes(current)?'frost':'app';
 if(kind!==next){load(next);return}
 observer?.disconnect();
 historyLog=[];selected=null;
 $('#name').textContent=current.title;
 $('#icon').hidden=current.id==='frost-icons';
 const wasInspecting=inspecting;inspecting=false;
 loadingScene=true;
 try{api.show(current.id,...options())}
 finally{inspecting=wasInspecting;loadingScene=false}
 baseline=surfaceState();
 listing();fit();refresh();setMode(inspecting);
 $('#viewport').scrollTo(0,0);
}
function load(key){
 observer?.disconnect();
 if(queued)cancelAnimationFrame(queued);
 queued=0;
 kind=key;
 frame.onload=()=>{
  doc=frame.contentDocument;api=frame.contentWindow.studio;
  if(!api){$('#hint').textContent='Sample failed to load. Reload the page.';return}
  if(!catalog.length)catalog=[...api.catalog,...frost];
  roots=doc.querySelector('#desktop')||doc.body;
  doc.addEventListener('studio-symbol',event=>{symbol=event.detail});
  if(isFrost())doc.addEventListener('click',e=>{
   const button=e.target.closest('button');
   if(button?.dataset.icon)$('#icon').value=button.dataset.icon;
   if(button?.dataset.symbol)symbol=button.dataset.symbol
  });
  attach();openScene()
 };
 frame.srcdoc=snapshot[key]
}
onhashchange=openScene;
$('#reset').onclick=()=>load(kind);

for(const id of ['#theme','#icon','#wall'])$(id).onchange=()=>{
 if(isFrost())api.show(current.id,...options());else api.theme(...options());
 refresh()
};
let inspectedChoices=new WeakMap();
function preserveChoices(root){
 for(const field of root.querySelectorAll('select')){
  if(!inspectedChoices.has(field))inspectedChoices.set(field,field.selectedIndex)
 }
}
function setMode(value){
 if(value&&!inspecting&&roots){
  preserveChoices(roots);
  for(const node of roots.querySelectorAll('.approved-surface'))if(node.shadowRoot)preserveChoices(node.shadowRoot)
 }
 if(!value)inspectedChoices=new WeakMap();
 inspecting=value;

 if(value)toggle('#right',true);
 $('#inspect').setAttribute('aria-pressed',value);
 $('#try').setAttribute('aria-pressed',!value);
 $('#hint').textContent=value?'Select an element to inspect it. Switch to Try to interact.':'Sample data only · Opening a screen resets its example.';
 if(doc){doc.body.style.cursor=value?'crosshair':'';highlight(value?selected:null)}
}
$('#inspect').onclick=()=>setMode(true);
$('#try').onclick=()=>setMode(false);
function action(el){
 const d=el.dataset;
 if(isFrost()){
  for(const k of ['event','background','icon','tone','symbol'])if(d[k])return 'frost-'+k;
  if(el.id==='replay')return 'frost-replay'
 }
 if(d.do==='help-action')return 'help-'+d.v;
 if(d.support)return 'support-'+d.support;
 if(d.pinRow)return 'pin-order';
 if(d.v==='stripPeek')return 'strip-auto-peek';
 if(d.v==='stripPaste')return 'strip-click';
 const media=d.val||d.v;
 if(['wiz-toggle','toggle'].includes(d.do)&&['images','videos','watch','watchVideo'].includes(media))return 'media-'+media;
 if(d.val==='usage'&&d.do==='toggle')return 'usage-collect';
 if(d.val==='login'&&d.do==='toggle')return 'login-item';
 if(d.v==='login'&&d.do==='wiz-toggle')return 'login-choice';
 if(d.v==='delivery'&&d.do==='wiz-toggle')return 'wiz-delivery';
 if(d.set==='usagePeriod')return 'usage-period';
 if(d.set==='secrets')return 'mask-style';
 if(d.set==='indicator'||el.classList.contains('color-bar')||el.classList.contains('cr-type-bar'))return 'type-indicator';
 if(d.edge)return 'edge';
 if(el.classList.contains('divider'))return 'divider';
 return d.do||d.change||d.bind||d.set||(d.cleanId?'clean-id':'')||el.id||''
}
function label(el){
 if(el.hasAttribute('data-draft-preview'))return 'Message preview';
 if(el.dataset.support)return el.labels?.[0]?.firstChild.textContent||el.dataset.support;
 const name=el.getAttribute('aria-label')||el.title||el.alt||el.placeholder||el.labels?.[0]?.textContent||
  (el.matches('button,a,summary,label,h1,h2,h3,h4,small,p,strong,span,b,dt,dd,option,li,code,kbd')||!el.children.length?el.textContent:'')||
  el.getAttribute('role')||action(el)||el.classList[0]||el.localName;
 return short(name.trim().replace(/\s+/g,' ')||el.localName,90)
}
function role(el){
 return el.getAttribute('role')||(el.localName==='input'?el.type:el.localName)
}
function readTree(){
 tree=[];
 function visit(el,depth){
  if(el===outline||el.hidden||el.matches('script,style,svg,template,source,noscript,option,[aria-hidden=true]:not(button,[data-edge])'))return;
  if(doc.defaultView.getComputedStyle(el).display==='none')return;
  const node={el,depth,name:label(el)};
  tree.push(node);
  for(const child of (el.shadowRoot||el).children)visit(child,depth+1);
 }
 visit(roots,0)
}
let outline;
function highlight(el){
 if(!outline||outline.ownerDocument!==doc){
  outline=doc.createElement('div');
  outline.style.cssText='position:fixed;pointer-events:none;z-index:2147483647;border:2px solid #50cbff;box-shadow:0 0 0 1px #0e4568;background:#2ebaff22;border-radius:4px';
  doc.body.append(outline)
 }
 outline.hidden=!el?.isConnected;
 if(outline.hidden)return;
 const r=el.getBoundingClientRect();
 Object.assign(outline.style,{top:r.top-1+'px',left:r.left-1+'px',width:r.width+2+'px',height:r.height+2+'px'})
}
function pick(el){
 selected=el;setMode(true);showTab('Specification')
}
// Only these public numeric preferences may contribute a value to the trace.
// Never record field text, option labels, selected records or file paths.
const traceableNumbers=new Set(['wiz-limit','wiz-rows','cr-max','cr-range','cr-maxImage','cr-maxText']);
const tracedRoots=new WeakSet();
function traceChange(el){
 const key=action(el)||role(el);
 if(!traceableNumbers.has(key))return key+' changed';
 const value=el.value;
 if(!/^\d{1,4}$/.test(value)||!el.validity.valid)return key+' edited';
 return key+' → '+value
}
function attach(){
 outline=null;
 const target=e=>{
  const path=e.composedPath().filter(v=>v.nodeType===1);
  return path.find(x=>x.matches(controls))||path.find(x=>!x.closest('svg'))||roots
 };
 const schedule=()=>{
  if(queued)return;
  queued=requestAnimationFrame(()=>{queued=0;refresh()})
 };
 observer=new MutationObserver(schedule);
 const win=doc.defaultView;
 win.addEventListener('pointermove',e=>{if(inspecting)highlight(target(e))},true);
 win.addEventListener('scroll',()=>{if(inspecting)highlight(selected)},true);
 function intercept(e){
   const type=e.type;
   if(loadingScene)return;
   const el=target(e);
   if(inspecting){
    e.stopImmediatePropagation();
    if(type==='keydown'&&e.key==='Tab')return;
    e.preventDefault();
    if(type==='keydown'&&e.key==='Escape'){setMode(false);return}
    if((type==='input'||type==='change')&&inspectedChoices.has(el))el.selectedIndex=inspectedChoices.get(el);
    if(e.type==='pointerdown'||(e.type==='click'&&!e.detail)||(e.type==='keydown'&&e.key==='Enter'))pick(el);
   }else if(type==='change'||type==='click'&&!el.matches('select,input,textarea')||type==='keydown'&&['Enter','Escape'].includes(e.key)){
    const command=type==='change'?traceChange(el):action(el)||role(el);
    const before=api.state?.()||api.route();
    const trace=historyLog,entry=[before,command,before];
    trace.push(entry);
    if(trace.length>10)trace.shift();
    queueMicrotask(()=>{
     if(trace!==historyLog||win!==doc.defaultView||!doc.defaultView)return;
     entry[2]=api.state?.()||api.route();
     schedule()
    })
   }
 }
 for(const type of ['pointerdown','mousedown','click','dblclick','contextmenu','keydown','keyup','beforeinput','submit','dragstart','drop','input','change']){
  win.addEventListener(type,intercept,true)
 }
 // Native change events do not cross a shadow boundary. Observe the embedded
 // settings at their own root too, without double-counting composed events.
 observer.watchChanges=root=>{
  if(!(root.host&&!tracedRoots.has(root)))return;
  root.addEventListener('change',event=>{if(!event.composed)intercept(event)},true);
  tracedRoots.add(root)
 };
 win.addEventListener('input',schedule,true);
}
// Fixture routes can outlive a sheet, popover or editor. Follow the controls
// actually on screen and retain the original fixture only while it still fits.
function surfaceState(){
 const stage=doc.getElementById('stage');
 return {route:api.route(),page:stage?.dataset.page,modal:doc.getElementById('overlay')?.dataset.name,
  popup:doc.getElementById('popover')?.dataset.placement,
  editing:!!stage?.querySelector('.editor-open'),peek:!!stage?.querySelector('.peek')}
}
function liveScene(){
 const now=surfaceState();
 const stage=doc.getElementById('stage');
 const same=now.route===baseline.route;
 let id=same?current.id:now.route;
 if(now.modal==='capacity-review'){
  const heading=doc.querySelector('#overlay #limit-title,#overlay #verify-limit');
  return {id:'history-limit-review',group:'History & limits',title:heading?.textContent||'Review History limit',
   note:doc.querySelector('#overlay .sheet-body p')?.textContent||''}
 }
 if(now.page==='capture'&&!now.modal&&id==='history-limit-review')id='preferences-capture-limits';
 if(now.modal==='info'&&now.modal!==baseline.modal)id='match-details';
 if(now.popup?.startsWith('more-')&&now.popup!==baseline.popup)id='match-actions';
 if(now.popup?.startsWith('lifetime-')&&now.popup!==baseline.popup)id='match-ttl';
 if(now.popup==='transform'&&now.popup!==baseline.popup)id='match-transform';
 if(now.page==='setup'&&!now.modal&&baseline.modal&&same){
  const step=stage.querySelector('.step.current')?.dataset.v;
  if(step!==undefined)id='setup-'+step
 }
 if(now.page==='history'&&stage&&!now.modal&&!now.popup){
  if(now.editing){
   if(stage.querySelector('.peek-edit'))id=stage.querySelector(':scope>.strip')?'strip-edit-peek':'edit-from-peek';
   else if(!same||!baseline.editing)id='match-edit-item'
  }else if(same&&(baseline.editing||baseline.modal||baseline.popup||baseline.peek!==now.peek)){
   id=stage.querySelector(':scope>.strip')?(now.peek?'strip-peek':'match-strip'):
    stage.querySelector(':scope>.with-side')?'match-history':now.peek?'list-peek':'match-list'
  }
 }
 return lookup(id)||lookup(now.page)||{id,title:id.replaceAll('-',' '),group:'Prototype'}
}
function refresh(){
 observer.disconnect();
 $('#name').textContent=liveScene().title;
 $('header img').src='copyfrost/'+$('#icon').value+'-'+(doc.documentElement.dataset.tone||'dark')+'.png';
 if(!selected?.isConnected)selected=null;
 if(inspecting)highlight(selected);
 if(tab!=='Notes')renderPanel();
 const watch=root=>{
  if(inspecting)preserveChoices(root);
  observer.watchChanges(root);
  observer.observe(root,{childList:true,subtree:true,attributes:true,attributeFilter:['aria-pressed','aria-checked','disabled','hidden','open','aria-expanded']});
  for(const el of root.querySelectorAll('.approved-surface'))if(el.shadowRoot)watch(el.shadowRoot)
 };
 watch(roots)
}
function showTab(next){
 tab=next;renderPanel();panel.scrollTop=0
}
for(const button of document.querySelectorAll('.tabs button'))button.onclick=()=>showTab(button.textContent);
function treePanel(){
 readTree();
 panel.innerHTML=`<div class="label">Live hierarchy · ${tree.length}</div><p>Choose any layer to locate and inspect it.</p><input type="search" placeholder="Find an element…" aria-label="Find an element"><div id="nodes"></div>`;
 const search=panel.querySelector('input');
 const draw=()=>{
  const q=search.value.toLowerCase();
  $('#nodes').innerHTML=tree.map(({el,depth,name},i)=>[name,role(el),action(el)].join(' ').toLowerCase().includes(q)?
   `<button class="node" data-index="${i}" style="padding-left:${q?3:Math.min(depth,14)*10}px" aria-current="${el===selected}" title="${esc(name)}"><span>${esc(role(el))}</span>${esc(name)}</button>`:'').join('')
 };
 search.oninput=draw;draw();
 $('#nodes').onclick=e=>{
  const button=e.target.closest('button');
  if(button){const el=tree[button.dataset.index].el;el.scrollIntoView({block:'nearest',inline:'nearest'});pick(el)}
 }
}
function interaction(el){
 const value=el.dataset.v||el.dataset.val||el.dataset.event||el.dataset.icon||el.dataset.background||el.dataset.symbol||el.dataset.tone;
 const key=action(el);
 if(contracts[key])return contracts[key];
 if(key==='route')return 'Navigate to '+(lookup(value)?.title||value)+' using the current sample state.';
 if(el.matches('[role=switch],input[type=checkbox]')){
  const on=el.checked||el.getAttribute('aria-checked')==='true';
  return 'Switch '+label(el)+' '+(on?'off':'on')+'. The control reflects the new state after activation.'
 }
 if(el.matches('summary'))return 'Expand or collapse the details without changing the selected records.';
 if(el.matches('a'))return 'Open '+(el.getAttribute('href')||label(el)).replace(/^data:.*/,'the selected artwork')+'.';
 if(el.matches('select'))return 'Choose one of the listed values for '+label(el)+'.';
 if(el.matches('[aria-pressed]'))return 'Change the selection for '+label(el)+'. Current state is '+(el.getAttribute('aria-pressed')==='true'?'selected.':'unselected.');
 return ''
}
function properties(el){
 const css=doc.defaultView.getComputedStyle(el),rect=el.getBoundingClientRect();
 const names=[];
 for(let n=el;n&&n!==roots;n=n.parentElement||n.getRootNode().host)names.unshift(short(label(n),30));
 const state=['aria-pressed','aria-checked','aria-expanded','aria-selected','aria-current','aria-disabled','aria-keyshortcuts','min','max','step','maxlength','placeholder','title']
 .filter(key=>el.hasAttribute(key)).map(key=>[key.replace('aria-',''),el.getAttribute(key)]);
 if(el.matches('input[type=checkbox],input[type=radio]'))state.push(['Checked',el.indeterminate?'Mixed':el.checked]);
 if(el.matches('select'))state.push(['Choices',[...el.options].map(o=>(o.selected?'✓ ':'')+o.textContent).join(' · ')]);
 const color=v=>`<i style="background:${esc(v)}"></i>${esc(v)}`;
 const rows=data=>'<dl>'+data.map(([k,v])=>`<dt>${esc(k)}</dt><dd>${esc(v)}</dd>`).join('')+'</dl>';
 return '<h3>Interaction</h3>'+rows([
  ['Role',role(el)],['Binding',action(el)||'Presentation'],['Target',el.dataset.v||el.dataset.val||el.dataset.kind||el.dataset.event||el.dataset.symbol||el.dataset.icon||el.dataset.edge||'—'],
  ['Keyboard',el.matches('button,summary')?'Return or Space':el.matches('a')?'Return':el.matches('select,input[type=range]')?'Arrow keys':el.matches('input[type=checkbox]')?'Space':el.getAttribute('aria-keyshortcuts')||'—'],
  ['Access',el.closest('[inert]')?'Behind dialog':el.matches(':disabled,[aria-disabled=true]')?'Disabled':el.tabIndex>=0?'Keyboard focusable':'Outside tab order'],...state])+
  '<h3>Geometry · CSS px</h3>'+rows([['Size',Math.round(rect.width)+' × '+Math.round(rect.height)],['Position',Math.round(rect.x)+', '+Math.round(rect.y)],['Layout',css.display],['Gap',css.gap],['Padding',css.padding],['Margin',css.margin],['Radius',css.borderRadius],['Border',css.borderTop]])+
  '<h3>Appearance</h3>'+rows([['Typeface',css.fontFamily],['Text',css.fontSize+' / '+css.lineHeight+' · '+css.fontWeight],['Opacity',css.opacity],['Shadow',css.boxShadow]])+
  '<dl><dt>Text</dt><dd>'+color(css.color)+'</dd><dt>Fill</dt><dd>'+color(css.backgroundColor)+'</dd></dl><h3>Path</h3><p>'+esc(names.join(' › '))+'</p>'
}
function decision(row){
 const [id,title,rule,path,routes]=row;
 const scenes=routes.map(k=>lookup(k)||lookup('match-'+k)||lookup('feature-'+k)).filter(Boolean);
 return `<details><summary>${esc(id+' · '+title)}</summary><p>${esc(rule)}</p>${scenes.map(x=>`<button data-scene="${esc(x.id)}">▶ ${esc(x.title)}</button>`).join('')}<a target="_blank" rel="noopener" href="${esc(path)}">Source ↗</a></details>`
}
function specRecord(r){
 const refs=list=>list.map(([path,anchor])=>{
  const href=path.split('/').map(encodeURIComponent).join('/');
  return `<a href="../../${href}" target="_blank" rel="noopener">${esc(path.split('/').pop())} ↗</a><code>${esc(anchor)}</code>`
 }).join('');
 return `<details><summary>${esc(r.title)}</summary><code>${esc(r.id)}</code>
 <h3>Current Swift behavior</h3><p>${esc(r.current)}</p>
 <h3>Design target</h3><p>${esc(r.target)}</p>
 <h3>Must hold</h3><p>${esc(r.invariant)}</p><h3>Acceptance example</h3><p>${esc(r.example)}</p>
 ${r.scenes.map(id=>lookup(id)?`<button data-scene="${esc(id)}">▶ ${esc(lookup(id).title)}</button>`:'').join('')}
 <h3>Evidence</h3>${refs(r.source)}<h3>Test references</h3>${refs(r.tests)}<p>${esc(r.testGap||'Test results require a matching run.')}</p></details>`
}
// A note can point to a second example. It opens like the title does.
function updateText(body){
 return esc(body).replace(/\[([^\]]+)\]\(\.\.\/studio\.html#([\w-]+)\)/g,'<button class="note-link" data-scene="$2">$1</button>')
}
function updateNotes(items){
 return items.map(([name,id,body])=>`<article class="change"><button data-scene="${esc(id)}">${esc(name)} ↗</button><p>${updateText(body)}</p></article>`).join('')
}
function notes(){
 panel.innerHTML=`<div class="label">${esc(snapshot.updated)}</div>
 <h2>CopyFrost updates</h2>
 <p>Choose an update to try it with sample records.</p>
 <input id="find-change" type="search" aria-label="Search updates" placeholder="Find an update…">
 <div id="changes">${updateNotes(snapshot.updates)}</div>
 <hr><h3>Earlier reviews</h3>
 <a href="design-refresh.md" target="_blank" rel="noopener">Previous corrections ↗</a>
 <a href="swift-review-notes.md" target="_blank" rel="noopener">Desktop walkthrough ↗</a>
 <a href="design-compare.html" target="_blank" rel="noopener">Compare earlier designs ↗</a>
 <a href="compare.html" target="_blank" rel="noopener">Compare with the Swift app ↗</a>

 <hr><div class="label">App and UI specifications</div>${snapshot.specs.map(specRecord).join('')}
 <hr><input type="search" aria-label="Search design decisions" placeholder="Search ${snapshot.decisions.length} decisions…"><div id="rules"></div>`;
 const find=$('#find-change');
 find.oninput=()=>$('#changes').innerHTML=updateNotes(snapshot.updates.filter(x=>x.join(' ').toLowerCase().includes(find.value.toLowerCase())))||'<p>No matching updates</p>';
 const search=panel.querySelector('[aria-label="Search design decisions"]');
 const draw=()=>$('#rules').innerHTML=snapshot.decisions.filter(r=>r.join(' ').toLowerCase().includes(search.value.trim().toLowerCase())).map(decision).join('')||'<p>No matching decisions</p>';
 search.oninput=draw;draw()
}
function handler(el){
 const key=el.dataset.do||action(el);
 if(!key||!/^[-\w]+$/.test(key)||isFrost())return '';
 const nested=!!el.getRootNode().host;
 const start=nested?'function action(name,value,element)':'function act(b)';
 const src=snapshot.app.slice(snapshot.app.indexOf(start));
 const token=nested?"name==='"+key+"'":"case '"+key+"':";
 const pos=src.indexOf(token);
 if(pos<0)return '';
 const fragment=src.slice(pos,pos+1200).split(nested?/\n    if\(name===/:/\n  case '/)[0];
 return '<details><summary>Prototype handler</summary><pre>'+esc(fragment)+'</pre></details>'
}
function diagram(nodes){
 return '<div class="flow">'+nodes.map(s=>{
  const [title,id]=s.split('|'),branch=title.startsWith('?'),text=esc(title.replace(/^\?/,''));
  return lookup(id)?`<button class="${branch?'branch':''}" data-scene="${esc(id)}">${text} ↗</button>`:`<div class="${branch?'branch':''}">${text}</div>`
 }).join('<em>↓</em>')+'</div>'
}
function renderPanel(){
 for(const button of document.querySelectorAll('.tabs button'))button.setAttribute('aria-pressed',button.textContent===tab);
 if(tab==='Tree')return treePanel();
 if(tab==='Notes')return notes();
 const scene=liveScene(),id=scene.id;
 const key=selected?action(selected):'',title=selected?label(selected):scene.title;
 const target=workflowTarget(selected,key,id,doc);
 const specific=target&&flows.slice(0,-1).find(([re])=>re.test(target));
 const [,cn,task,note,nodes]=specific||flows.find(([re])=>re.test(id));
 const help=selected?.getAttribute('aria-describedby')?.split(' ').map(k=>selected.getRootNode().getElementById(k)?.textContent).filter(Boolean).join(' ');
 const family=selected?.closest('label,.form-row,.cr-setting,.field-group,fieldset');
 const context=family?.querySelector('small,.note,.cr-note,legend')?.textContent;
 const purpose=contracts[key]||help||(selected&&interaction(selected))||context||scene.note||note;
 let html=`<div class="label">${esc(selected?role(selected):scene.group)}</div><h2>${esc(title)}</h2><p>${esc(purpose)}</p>`;
 if(!selected&&tab==='Specification'&&doc.querySelector('.tab-telemetry')){
  html+='<button data-scene="telemetry">Sample data</button><button data-scene="telemetry-off">Off</button><button data-scene="feature-telemetry-features">Features</button>'
 }
 if(tab==='Workflow'){
  if(selected)html+=diagram([short(scene.title),short(title),selected.matches(':disabled')?'?Disabled → no change':interaction(selected)||help||'See the live trace below for this action.']);
  html+='<h3>'+esc(task)+'</h3><p>Dashed steps show alternate paths. Arrows on buttons open fresh examples.</p>'+diagram(nodes)+'<h3>Live trace</h3>';
  html+=historyLog.length?historyLog.slice().reverse().map(([a,b,c])=>'<p>'+esc(a)+' → <code>'+esc(b)+'</code> → '+esc(c)+'</p>').join(''):'<p>Use Try to follow your own path. The trace shows controls, screen states and numeric limits. Typed text is omitted.</p>'
 }else{
  if(selected)html+=properties(selected)+handler(selected);
  else html+=`<h3>Explore this screen</h3><p>Use Try to operate the prototype. Choose Inspect and click a control to see its behavior, dimensions, type and colors. Tree includes nested components.</p><button id="pick" aria-pressed="true">⌖　Inspect an element</button><hr><h3>Current state</h3><code>${esc(api.state?.()||api.route())}</code>`;
  if(purpose!==note)html+='<h3>'+esc(task)+'</h3><p>'+esc(note)+'</p>';
  const changes=snapshot.updates.filter(([,route])=>route===id);
  if(changes.length)html+='<hr><div class="label">Design updates</div>'+updateNotes(changes);
  const evidence=snapshot.specs.filter(r=>r.scenes.includes(id)||key==='open-cleanup'&&r.id==='ui.history.cleanup');
  if(evidence.length)html+='<hr><div class="label">App and UI specifications</div>'+evidence.map(specRecord).join('');
  const relevant=snapshot.decisions.filter(r=>r[0]===cn||r[4].includes(id)||r[4].includes(id.replace(/^(feature|match)-/,'')));
  if(relevant.length)html+='<hr><div class="label">Related decisions</div>'+relevant.map(decision).join('');
  if(!selected)html+='<hr><small>English prototype · Synthetic records · Measurements describe the web preview. Native behavior may differ.</small>'
 }
 panel.innerHTML=html;
 if($('#pick'))$('#pick').onclick=()=>setMode(true)
}
load('app');
