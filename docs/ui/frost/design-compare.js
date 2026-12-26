(()=>{
'use strict';
const byId=id=>document.getElementById(id);
const $=s=>document.querySelector(s),all=s=>[...document.querySelectorAll(s)];
const data=JSON.parse(byId('index').textContent),screens=data.frames;
byId('index').textContent='';
const esc=value=>String(value??'').replace(/[<>"'&]/g,k=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'})[k]);
const glyph=k=>' <svg aria-hidden="true"><use href="#'+k+'"/></svg>';
const action=(text,target,kind='link')=>'<a class="'+kind+'" target="_blank" rel="noopener" href="'+esc(target)+'">'+esc(text)+glyph('external')+'</a>';
const names={frost:'Paper Nest · Dec 23',swift:'Swift design',paper:'Earlier Paper Nest',colors:'App colors'};
const fixedName=()=>tone==='light'?'Light':'Dark';
const kinds={revised:'Updated',moved:'Moved',example:'In examples',debug:'Debug only',new:'New view',same:'Same view',retired:'Removed',colors:'App colors'};
const badge=type=>'<span class="badge" data-state="'+type+'">'+kinds[type]+'</span>';
const query=byId('query'),category=byId('category'),kind=byId('kind'),rail=byId('rail');
const mobile=matchMedia('(max-width:940px)');
const palette=matchMedia('(prefers-color-scheme: dark)');
let wizardLocale='en',systemPreview='auto';
const effectiveSystem=()=>systemPreview==='auto'?(palette.matches?'dark':'light'):systemPreview;
const simulationQuery=()=>preference==='system'&&systemPreview!=='auto'?'?system='+systemPreview:'';
let preference='dark',tone='dark',base='frost',mode='pair',side=0,cursor=[0,0],active,entries=[],matching=[],ratio=50,session=0,lastFocus=null;
const packs=new Map(),pending=new Map();
window.copyFrostFrames=(id,records)=>{
 if(!Object.hasOwn(data.packs,id)||Object.keys(records).length!==data.packs[id].count)throw Error('Incorrect local screenshot pack');
 packs.set(id,records)
};
function loadPack(id){
 if(packs.has(id))return Promise.resolve(packs.get(id));
 if(!pending.has(id)){
  const src=data.packs[id].src;
  pending.set(id,new Promise((resolve,reject)=>{
    const el=document.createElement('script');
    el.onload=()=>{el.remove();packs.has(id)?resolve(packs.get(id)):reject(Error(id))};
    el.onerror=()=>{el.remove();pending.delete(id);reject(Error(id))};
    el.src=src;document.head.append(el)
  }))
 }
 return pending.get(id)
}
async function loadPicture(img,serial){
 const key=img.dataset.frame,frame=shownFrame(key),[bundle,digest]=assetFor(key,frame);
 try{
  const collection=await loadPack(bundle);
  if(!img.isConnected||serial!==session)return;
  if(!collection[digest])throw Error('Frame unavailable');
  img.src='data:image/webp;base64,'+collection[digest];
  await img.decode();
  if(!img.isConnected||serial!==session)return;
  img.hidden=false;img.nextElementSibling.hidden=true;
  const holder=img.closest('dialog')?byId('boxInfo'):byId('size-'+img.dataset.which);
  if(holder)holder.textContent=img.naturalWidth+' × '+img.naturalHeight+' px';
  img.dataset.ready=digest
 }catch(err){
  if(!img.isConnected||serial!==session)return;
  img.nextElementSibling.innerText='Image unavailable. Keep design-frames beside this page or open the linked design.';
  img.dataset.failed=key
 }
}
function picture(id,index){
 return '<img hidden decoding="sync" alt="'+esc((base==='colors'?titleFor(index):index?'CopyFrost':names[base])+' · '+shownFrame(id).title)+'" data-which="'+index+'" data-frame="'+esc(id)+'"><span class="loader">Loading screenshot…</span>'
}
function makeGroups(elements){
 const groups=new Map();
 for(const item of elements){
  if(!groups.has(item.group))groups.set(item.group,[]);
  groups.get(item.group).push(item)
 }
 return groups
}
function option(v,t){return '<option value="'+esc(v)+'">'+esc(t)+'</option>'}
const selected=(container,attr,value)=>all('#'+container+' button').forEach(b=>b.setAttribute('aria-pressed',String(b.dataset[attr]===value)));
function changeBase(value){
 base=value;entries=data.sets[base];
 category.innerHTML=option('','All sections')+[...makeGroups(entries).keys()].map(v=>option(v,v)).join('');
 kind.innerHTML=option('','All changes')+Object.keys(kinds).filter(k=>entries.some(x=>x.status===k)).map(k=>option(k,kinds[k])).join('');
 selected('bases','base',base);
 byId('colors').setAttribute('aria-pressed',String(base==='colors'));
 byId('colorCount').textContent=data.sets.colors.length;
 kind.hidden=base==='colors';
 byId('mapBadge').textContent=entries.length
}
const indexTerms=e=>[e.title,e.group,e.note,e.id,kinds[e.status],...[...e.left,...e.right].map(f=>screens[f].title)].join(' ').toLowerCase().replace(/[-·]/g,' ');
function filter(){
 const q=query.value.toLowerCase().trim().split(/[\s-]+/).filter(Boolean);
 matching=entries.filter(item=>(!kind.value||item.status===kind.value)&&(!category.value||item.group===category.value)&&(!q.length||q.every(w=>indexTerms(item).includes(w))));
 byId('clear').hidden=!(q.length||category.value||kind.value);
 byId('result').innerText=matching.length+' of '+entries.length+' views';
 if(!matching.includes(active)){active=matching[0];cursor=[0,0];ratio=50}
 byId('screenList').innerHTML=[...makeGroups(matching)].map(([g,items])=>'<section><h2 class="group-name">'+esc(g)+'<span>'+items.length+'</span></h2>'+items.map(x=>{
  const count=Math.max(x.left.length,x.right.length);
  return '<button class="list-item" data-id="'+esc(x.id)+'" data-state="'+x.status+'" title="'+esc(x.title+' · '+kinds[x.status])+'"><i class="mark"></i><span>'+esc(x.title)+'</span>'+(count>1?'<span class="side-count">'+count+' parts'+'</span>':'')+'</button>'
 }).join('')+'</section>').join('');
 byId('screenList').scrollTop=0;updateList()
}
function updateList(){
 const list=byId('screenList');
 let target;
 for(const b of list.querySelectorAll('.list-item')){
  const activeRow=!!active&&active.id===b.dataset.id;
  b.setAttribute('aria-current',String(activeRow));
  if(activeRow)target=b
 }
 if(target){
  const row=target.getBoundingClientRect(),box=list.getBoundingClientRect();
  if(row.top<box.top+40)list.scrollTop-=box.top+40-row.top;
  else if(row.bottom>box.bottom-8)list.scrollTop+=row.bottom-box.bottom+8
 }
}
function shownFrame(key){
 const frame=screens[key];
 return frame?.localized?.[wizardLocale]||frame
}
function single(){return !active||!active.left.length||!active.right.length}
function usesSystem(key){
 return base==='colors'?active?.left.includes(key):preference==='system'
}
function assetFor(key,f){
 const attr=tone==='light'?'systemLight':'systemDark';
 return (usesSystem(key)&&f[attr])||f[tone]
}
function pathFor(frame,key){
 const target=frame.url.replaceAll('{t}',tone);
 if(!/^activities(?:-2026-12-23)?[.]html/.test(target))return target;
 const app=usesSystem(key)?'':'&app='+tone;
 const link=target.replace('#',app+'#');
 return (preference==='system'&&systemPreview==='auto'&&base!=='colors')?link.replace('appearance='+tone+'&','').replace('?appearance='+tone+'#','#'):link
}
function currentParts(i){return active[i===0?'left':'right']}
function currentKey(i){return currentParts(i)[cursor[i]]}
function titleFor(i){
 if(base==='colors')return !i?'System · macOS '+fixedName():tone==='dark'?'Dark · Original colors':'Light · Fixed appearance';
 if(!i)return names[base];
 return screens[currentKey(i)].kind==='example'?'CopyFrost · Retained':'CopyFrost'
}
function tabs(i){
 const list=currentParts(i),cur=screens[currentKey(i)];
 if(list.length===1)return '<span class="single">'+esc(cur.title)+'</span>';
 const buttons=list.map((k,j)=>{
  const f=screens[k];
  return '<button data-pane="'+i+'" data-step="'+j+'" title="'+esc(f.title)+'" aria-pressed="'+(j===cursor[i])+'">'+esc(f.label||'View '+(j+1))+'</button>'
 }).join('');
 const caption=cur.title===cur.label?'':('<span class="where">'+esc(cur.title)+'</span>');
 return buttons+caption
}
function languagePick(i){
 if(!i||!screens[currentKey(i)]?.localized)return '';
 return '<label class="locale-pick">Wizard language<select id="locale" aria-label="Updated wizard language">'+data.languages.map(([key,label])=>'<option value="'+key+'" lang="'+key+'"'+(key===wizardLocale?' selected':'')+'>'+esc(label)+'</option>').join('')+'</select></label>'
}
function paneStart(i){
 return '<div class="pane-title"><span class="stage-id">'+(i?'B':'A')+'</span><h2>'+esc(titleFor(i))+'</h2><button class="ic" title="Enlarge" aria-label="Enlarge '+esc(titleFor(i))+'" data-zoom="'+i+'">'+glyph('zoom')+'</button></div><div class="pager" role="group" aria-label="'+esc(titleFor(i))+' views">'+tabs(i)+languagePick(i)+'</div>'
}
function paneBottom(i){
 const f=shownFrame(currentKey(i));
 const label=base==='colors'?'Open '+(i?fixedName():'System')+' view':i?(f.kind==='example'?'Open retained example':active.debugFeature?'Open Debug example':active.status==='new'?'Try this feature':'Open updated view'):'Open Swift design';
 return '<div class="shot-caption"><small id="size-'+i+'"></small>'+(f.url?action(label,pathFor(f,currentKey(i))):'<button class="link" data-zoom="0">Enlarge earlier snapshot'+glyph('zoom')+'</button>')+'</div>'
}
function pane(i,slider){
 return '<article class="pane '+(i?'right':'left')+'">'+paneStart(i)+(slider?'':'<button class="mat" data-zoom="'+i+'" aria-label="Enlarge '+esc(screens[currentKey(i)].title)+'">'+picture(currentKey(i),i)+'</button>'+paneBottom(i))+'</article>'
}
function updateRatio(value){
 ratio=Math.max(0,Math.min(100,Number(value)));
 const range=byId('range');if(range){range.value=ratio;range.setAttribute('aria-valuetext',ratio+(base==='colors'?'% System':'% earlier design'));range.parentElement.style.setProperty('--at',ratio+'%')}
}

function compare(){
 const root=byId('board'),serial=++session,wipe=mode==='slider'&&!single();
 root.classList.toggle('solo',single());
 const both=(active.left.length?pane(0,wipe):'')+(active.right.length?pane(1,wipe):'');
 root.innerHTML=wipe?'<div class="wipegroup"><div class="wipe-controls">'+both+'</div><div class="wipe"><div class="layer">'+picture(currentKey(0),0)+'</div><div class="layer later">'+picture(currentKey(1),1)+'</div><div class="line-at"><span class="handle">'+glyph('wipe')+'</span></div><input id="range" type="range" min="0" max="100" step="1" value="'+ratio+'" aria-label="Reveal original and updated design"></div><div class="wipe-foot">'+paneBottom(0)+paneBottom(1)+'</div></div>':both;
 if(wipe){byId('range').oninput=e=>updateRatio(e.target.value);updateRatio(ratio)}
 for(const img of root.querySelectorAll('img'))loadPicture(img,serial);
 const prior=currentKey(0),now=currentKey(1),extra=[];
 let heading,body;
 if(base==='colors'){
  heading=tone==='light'?'Same light colors':'Two dark palettes';
  body=tone==='light'?'Light stays light as macOS changes. System follows the Mac. Both use the same light colors.':'System uses the alternate dark palette on a dark Mac. Choosing Dark explicitly restores the original window and control colors.';
  extra.push(action('View settings',act('view-layout'),'soft'))
 }else if(active.debugFeature){
  heading='Code · Debug only';body='The Release build keeps ordinary filter rules and transform steps. Choose Debug preview in the interactive design to try the code controls.'
 }else if(active.status==='new'){
  heading='New in this design';
  body='There is no equivalent earlier screen. Open the live example to try its controls.'
 }else if(active.status==='retired'){
  heading='Removed from Paper Nest';
  body='This named preset form was retired. You can still save individual filters and transforms.';
  extra.push(action('Open Custom selection',act(active.id==='preset-filters'?'setup-custom':'setup-custom-transforms'),'soft'))
 }else if(base==='frost'){
  heading='Paper Nest to CopyFrost';
  body=active.context||'Both captures use the same task and appearance. The earlier picture is the previous Swift proposal from December 23.';
 }else if(base==='paper'){
  heading='Same task in both versions';
  body='The earlier proposal is a snapshot. The link under the current version opens its interactive example.'
 }else if(active.status==='debug'){
  heading='Debug only';body='These are demonstration counts. The release design has no telemetry collection or sharing.'
 }else if(screens[now].kind==='example'){
  heading='Retained example';body='This example preserves the earlier interaction. Open it to try the controls.'
 }else{
  heading=active.parts?.[cursor[1]]||'Same task in both designs';
  body=active.context||'The two views show the same action or record state. Select either image for a larger view.'
 }
 if(base!=='colors'&&data.sets.colors.some(item=>item.left.includes(now)||item.id===active.colorID))extra.push('<button class="link" data-base="colors">App colors'+glyph('next')+'</button>');
 if(active?.right.length)extra.push(action('Design vs. native app',nativeLink()));
 byId('evidence').innerHTML=glyph('dot')+'<div class="findings"><strong>'+esc(heading)+'</strong><p>'+esc(body)+'</p></div>'+(extra.length?'<div class="links">'+extra.join('')+'</div>':'');
 byId('footnote').textContent=(base==='colors'?'Select Light or Dark to simulate the same desktop on both sides.':preference==='system'?(systemPreview==='auto'?'System currently uses '+fixedName()+'.':'Simulating macOS '+fixedName()+'. Select System to follow this Mac.'):'App appearance · '+fixedName()+'.')+(wipe?' Drag the divider to compare.':single()?' Select the image to enlarge it.':' Select either image to enlarge it.')
}
function act(id){return 'activities.html?appearance='+tone+(preference==='system'?'':'&app='+tone)+'#'+id}
function audit(){
 const totals=new Map();
 for(const entry of entries)totals.set(entry.status,(totals.get(entry.status)||0)+1);
 const note=base==='colors'?'Use the same sample to check appearance.':base==='swift'?'The Swift design covers 178 cases. Original controls remain where the feature did not change. Entirely new views open on their own.':'The earlier proposal and current design are paired by task. New and removed views open on their own.';
 byId('audit').innerHTML='<div class="audit-evidence"><p>'+esc(note)+'</p>'+action('Read coverage notes','design-comparison.md')+action('Earlier comparison','design-compare-2026-12-23.html')+'</div><div class="summary">'+[...totals].map(([name,n])=>'<button data-state="'+name+'" data-scope="'+name+'" aria-pressed="'+(kind.value===name)+'"><span class="badge"><i class="mark"></i>'+kinds[name]+'</span><b>'+n+'</b></button>').join('')+'</div>'+
 [...makeGroups(matching)].map(([group,items])=>'<section class="map-section"><h2>'+esc(group)+'<small>'+items.length+'</small></h2><div class="map-card">'+items.map(x=>'<button class="state-row" data-id="'+esc(x.id)+'"><span>'+esc(x.title)+'</span>'+badge(x.status)+'<span>'+esc(x.note)+'</span>'+glyph('next')+'</button>').join('')+'</div></section>').join('')
}
function nativeLink(){
 if(!active)return 'compare.html#compare/'+preference+'-history-before';
 const section=base==='colors'?'paper':base;
 const id=active.id;
 return 'compare.html#compare/'+preference+'-ref-'+section+'-'+id+'/'+(cursor[1]+1)+
     (simulationQuery()?'/pair/'+systemPreview:'')
}
function showState(jump=false){
 const index=matching.indexOf(active),map=mode==='audit';
 if(single()&&mode==='slider')mode='pair';
 selected('modes','mode',mode);selected('tones','tone',preference);
 const slide=$('#modes [data-mode=slider]');slide.disabled=single();slide.title=single()?'Available for paired views':'Compare matching views';
 byId('storage').setAttribute('aria-pressed',String(active?.group==='Cleanup & wildcards'));
 byId('storage-count').textContent=data.sets.paper.filter(x=>x.group==='Cleanup & wildcards').length;
 document.documentElement.dataset.preference=preference;
 byId('pair').setAttribute('aria-label',single()?'Single design view':'Design comparison');
 document.documentElement.dataset.tone=tone;
 const none=!active;
 byId('noRows').hidden=!none;byId('pair').hidden=none||map;byId('audit').hidden=none||!map;
 byId('pageKeys').hidden=map||none;
 byId('backstep').disabled=index<=0;byId('forward').disabled=index>=matching.length-1;
 byId('sequence').value=(index+1)+' / '+matching.length;
 byId('pageTitle').textContent=none?'Design comparison':map?'Feature map':active.title;
 byId('trail').innerHTML=map||none?'<span>'+names[base]+'</span>':('<span>'+esc(active.group)+'</span>'+badge(active.status));
 byId('description').textContent=none?'':map&&base==='colors'?'Compare System with fixed appearance on '+entries.length+' screens. Select Light or Dark to change the simulated macOS appearance.':map?(base==='swift'?'All 178 Swift examples are mapped by task. Only matching screens are paired.':'Compare the selected reference with CopyFrost. Each new or retired view occupies its own panel.'):active.note;
 if(!none){if(map)audit();else compare()}
 if(!none)try{const next='#diff/'+[preference,base,active.id,cursor[0]+1,cursor[1]+1,mode].join('/')+(wizardLocale==='en'||!screens[currentKey(1)]?.localized?'':'/'+wizardLocale)+simulationQuery();if(location.hash!==next)history.replaceState(null,'',next)}catch{}
 byId('native').hidden=!!active&&!active.right.length;
 byId('native').href=nativeLink();
 $('#tones [data-tone=system]').title=simulationQuery()?'Simulated '+fixedName()+' · Select to follow this Mac':'Follow system appearance';
 byId('back').href='gallery.html?appearance='+tone+'#home';
 byId('changes').href='design-changes.html?appearance='+tone;
 document.title=byId('pageTitle').textContent+' · CopyFrost design comparison';
 updateList();
 if(jump)window.scrollTo({top:0,behavior:'instant'})
}
function setMode(m){mode=m;showState(true)}
function pick(id){
 const candidate=matching.find(x=>x.id===id);if(!candidate)return;
 active=candidate;cursor=[0,0];ratio=50;if(mode==='audit')mode='pair';toggleNav(false);showState(true)
}
function step(n){
 const dest=matching[matching.indexOf(active)+n];if(dest)pick(dest.id)
}
function collapseRail(force){
 if(mobile.matches){toggleNav(!document.body.classList.contains('nav'));return}
 const closed=document.body.classList.toggle('wide',force??!document.body.classList.contains('wide'));
 byId('railToggle').setAttribute('aria-expanded',String(!closed));updateList()
}
byId('railToggle').onclick=()=>collapseRail();
function toggleNav(on){
 const visible=on&&mobile.matches;
 document.body.classList.toggle('nav',visible);byId('shade').hidden=!visible;
 byId('stage').inert=visible;byId('openNav').setAttribute('aria-expanded',visible);
 if(visible){updateList();query.focus()}else if(rail.contains(document.activeElement)&&mobile.matches)byId('openNav').focus()
}
function openBox(i){
 side=active&&!currentKey(i)?1-i:i;const key=currentKey(side);
 if(!key)return;
 byId('swapSide').hidden=single();
 if(!byId('lightbox').open){lastFocus=document.activeElement;byId('lightbox').showModal()}
 byId('boxTitle').textContent=titleFor(side)+' · '+shownFrame(key).title;
 byId('boxInfo').textContent='';byId('large').classList.remove('actual');
 byId('actual').innerText='Actual size';byId('swapSide').textContent=base==='colors'?'Show '+(side?'System':fixedName()):side?'Show earlier':'Show updated';
 byId('large').innerHTML=picture(key,'box');loadPicture($('#large img'),session)
}
function toggleZoom(){
 const actual=byId('large').classList.toggle('actual');
 byId('actual').innerText=actual?'Fit to window':'Actual size'
}
function resetFilter(){
 query.value='';category.value='';kind.value='';filter();showState(true)
}
function readUrl(){
 const [path,params='']=location.hash.slice(1).split('?');
 const [,t,b,id,l,r,m,language]=path.split('/');
 const simulated=new URLSearchParams(params).get('system');
 systemPreview=t==='system'&&['dark','light'].includes(simulated)?simulated:'auto';
 wizardLocale=data.languages.some(([key])=>key===language)?language:'en';
 preference=['light','dark','system'].includes(t)?t:'dark';
 tone=preference==='system'?effectiveSystem():preference;
 changeBase(Object.hasOwn(names,b)?b:'frost');
 const route=b==='swift'&&id==='ttl'&&r==='2'?'custom-time':id;
 query.value='';active=entries.find(x=>x.id===route)||entries[0];
 mode=['pair','slider','audit'].includes(m)?m:'pair';
 const part=Math.max(0,Math.min(active.left.length-1,Math.max(parseInt(l,10)||1,parseInt(r,10)||1)-1));
 cursor=[part,part];
 filter();showState()
}
function swapBase(value){
 toggleNav(false);
 if(value===base){if(value==='colors')setMode('pair');return}
 const key=active&&currentKey(base==='colors'?0:1),alt=active?.right.find(n=>n.startsWith('now-'));
 const id=active?.id,colorID=active?.colorID;
 if(value==='colors'||base==='colors')mode='pair';
 changeBase(value);
 const related=entry=>value==='colors'?entry.left:entry.right;
 const match=frame=>frame&&(entries.find(e=>related(e)[0]===frame)||entries.find(e=>related(e).includes(frame)));
 active=(value==='colors'&&colorID?entries.find(e=>e.id===colorID):null)||match(key)||match(alt)||entries.find(e=>e.id===id)||entries.find(e=>e.colorID===id)||entries[0];
 const part=Math.max(0,active.right.indexOf(key));cursor=[part,part];query.value='';filter();showState(true)
}
function setTone(t){
 systemPreview='auto';preference=t;tone=t==='system'?effectiveSystem():t;showState();
 if(byId('lightbox').open)openBox(side)
}
palette.addEventListener('change',()=>{if(preference==='system'&&systemPreview==='auto')setTone('system')});
function applyFilter(){filter();showState(true)}
query.addEventListener('input',applyFilter);
category.onchange=kind.onchange=applyFilter;
byId('backstep').onclick=()=>step(-1);byId('forward').onclick=()=>step(1);
byId('clear').onclick=byId('clearEmpty').onclick=resetFilter;
byId('storage').onclick=()=>{
 toggleNav(false);changeBase('paper');query.value='';category.value='Cleanup & wildcards';mode='pair';filter();pick('history-full')
};
byId('languages').onclick=()=>{
 toggleNav(false);changeBase('paper');query.value='';filter();setMode('pair');pick('setup-0');byId('locale')?.focus({preventScroll:true})
};
document.addEventListener('change',e=>{
 if(e.target.id!=='locale'||!data.languages.some(([k])=>k===e.target.value))return;
 wizardLocale=e.target.value;showState();byId('locale')?.focus({preventScroll:true})
});
byId('browseMap').onclick=()=>{toggleNav(false);setMode('audit')};
byId('hotkeys').onclick=()=>byId('keys').showModal();
byId('closeKeys').onclick=()=>byId('keys').close();
byId('openNav').onclick=()=>toggleNav(true);
byId('closeNav').onclick=byId('shade').onclick=()=>toggleNav(false);
byId('closeBox').onclick=()=>byId('lightbox').close();
byId('lightbox').onclose=()=>lastFocus?.isConnected&&lastFocus.focus({preventScroll:true});
byId('swapSide').onclick=()=>openBox(1-side);byId('actual').onclick=toggleZoom;
byId('large').onclick=e=>{if(e.target.tagName==='IMG')toggleZoom()};
for(const d of [byId('lightbox'),byId('keys')])d.addEventListener('click',e=>{if(e.target===d)d.close()});
document.addEventListener('click',e=>{
 const b=e.target.closest('button');if(!b)return;
 const a=b.dataset;
 if(a.id)pick(a.id);
 else if(a.tone)setTone(a.tone);
 else if(a.base)swapBase(a.base);
 else if(a.mode)setMode(a.mode);
 else if(a.zoom!=null)openBox(+a.zoom);
 else if(a.pane!=null){
   cursor=[+a.step,+a.step];showState();$('button[data-pane="'+a.pane+'"][data-step="'+a.step+'"]')?.focus({preventScroll:true})
 }else if(a.scope){kind.value=kind.value===a.scope?'':a.scope;applyFilter()}
});
document.addEventListener('keydown',e=>{
 if(e.altKey||e.ctrlKey||e.metaKey||e.isComposing)return;
 const k=e.key.toLowerCase();
 if(byId('lightbox').open){if(['arrowright','arrowleft'].includes(k))openBox(1-side);return}
 if(byId('keys').open)return;
 if(k==='escape'){
  if(document.body.classList.contains('nav'))toggleNav(false);else if(query.value)resetFilter();
  return
 }
 if(e.target.matches('input,select,textarea,[contenteditable]')){
  if(k==='enter'&&e.target===query&&matching.length){pick(matching[0].id);byId('pageTitle').focus()}
  return
 }
 if(k==='/'){e.preventDefault();if(!mobile.matches)collapseRail(false);toggleNav(true);query.focus();query.select();return}
 if(k==='?'){byId('keys').showModal();return}
 if(k==='b')collapseRail();
 if(k==='t')setTone(preference==='dark'?'light':preference==='light'?'system':'dark');
 if(k==='m')setMode(mode==='audit'?'pair':'audit');
 if(k==='s'&&!single())setMode(mode==='slider'?'pair':'slider');
 if(mode==='audit')return;
 if(['arrowleft','arrowup','arrowright','arrowdown'].includes(k)){e.preventDefault();step(k==='arrowleft'||k==='arrowup'?-1:1)}
});
window.addEventListener('hashchange',readUrl);
mobile.addEventListener('change',()=>toggleNav(false));
readUrl();
})();
