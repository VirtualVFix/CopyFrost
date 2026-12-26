(()=>{
'use strict';
const byId=id=>document.getElementById(id);
const $=s=>document.querySelector(s),all=s=>[...document.querySelectorAll(s)];
const data=JSON.parse(byId('index').textContent),screens=data.frames;
byId('index').textContent='';
const esc=value=>String(value??'').replace(/[<>"'&]/g,k=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'})[k]);
const glyph=k=>' <svg aria-hidden="true"><use href="#'+k+'"/></svg>';
const action=(text,target,kind='link')=>'<a class="'+kind+'" target="_blank" rel="noopener" href="'+esc(target)+'">'+esc(text)+glyph('external')+'</a>';
const names={paired:'Matched views',all:'All states'};
const kinds={pair:'Paired',unpaired:'Design only',native:'Native only',waiting:'No native picture yet'};
const badge=type=>'<span class="badge" data-state="'+type+'">'+kinds[type]+'</span>';
const query=byId('query'),category=byId('category'),kind=byId('kind'),rail=byId('rail');
const mobile=matchMedia('(max-width:940px)');
const palette=matchMedia('(prefers-color-scheme: dark)');
let linked=true;
function syncSize(){
 const pictures=all('#board img');
 const share=linked&&pictures.length===2;
 if(!share){for(const img of pictures)img.style.removeProperty('width');return}
 if(!pictures.every(x=>x.dataset.ready&&!x.hidden))return;
 const limits=pictures.map(img=>{
   const box=img.parentElement,style=getComputedStyle(box),[w,h]=screens[img.dataset.frame].points[tone];
   return Math.min((box.clientWidth-parseFloat(style.paddingLeft)-parseFloat(style.paddingRight)-1)/w,
      (box.clientHeight-parseFloat(style.paddingTop)-parseFloat(style.paddingBottom)-1)/h,img.naturalWidth/w)
 });
 const factor=Math.min(...limits);
 if(factor<=0)return;
 for(const img of pictures)img.style.width=(factor*screens[img.dataset.frame].points[tone][0])+'px'
}
new ResizeObserver(syncSize).observe(byId('board'));
byId('linked').onclick=()=>{
 linked=!linked;byId('linked').setAttribute('aria-pressed',String(linked));syncSize()
};
let tone='dark',base='paired',mode='pair',side=0,active,entries=[],matching=[],ratio=50,session=0,lastFocus=null;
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
 const key=img.dataset.frame,frame=screens[key],asset=frame[tone];
 if(!asset){img.nextElementSibling.textContent='No image for this appearance in the last run.';img.dataset.absent=key;return}
 const [bundle,digest]=asset;
 try{
  const collection=await loadPack(bundle);
  if(!img.isConnected||serial!==session)return;
  if(!collection[digest])throw Error('Frame unavailable');
  img.src='data:image/webp;base64,'+collection[digest];
  await img.decode();
  if(!img.isConnected||serial!==session)return;
  img.hidden=false;img.nextElementSibling.hidden=true;
  const holder=img.closest('dialog')?byId('boxInfo'):byId('size-'+img.dataset.which);
  const [width,height]=frame.points[tone];
  if(holder)holder.textContent=img.closest('dialog')?img.naturalWidth+' × '+img.naturalHeight+' px · '+frame[tone+'Commit']:width+' × '+height+(frame.kind==='native'?' pt · app ':' CSS px · design ')+frame[tone+'Commit'];
  img.dataset.ready=digest;syncSize()
 }catch(err){
  if(!img.isConnected||serial!==session)return;
  img.nextElementSibling.innerText='The image could not load. Keep design-frames and native-frames alongside this page.';
  img.dataset.failed=key
 }
}
function picture(id,index){
 return '<img hidden decoding="sync" alt="'+esc((screens[id].kind==='native'?'Swift on macOS':'CopyFrost design')+' · '+screens[id].title)+'" data-which="'+index+'" data-frame="'+esc(id)+'"><span class="loader">Loading screenshot…</span>'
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
 base=value;entries=data.entries.filter(x=>base==='all'||x.status==='pair');
 category.innerHTML=option('','All sections')+[...makeGroups(entries).keys()].map(v=>option(v,v)).join('');
 kind.innerHTML=option('','All evidence')+Object.keys(kinds).filter(k=>entries.some(x=>x.status===k)).map(k=>option(k,kinds[k])).join('');
 selected('bases','base',base);
 byId('mapBadge').textContent=entries.length
}
const indexTerms=e=>[e.title,e.group,e.note,e.reason,e.id,kinds[e.status]].join(' ').toLowerCase().replace(/[-·]/g,' ');
function filter(){
 const q=query.value.toLowerCase().trim().split(/[\s-]+/).filter(Boolean);
 matching=entries.filter(item=>(!kind.value||item.status===kind.value)&&(!category.value||item.group===category.value)&&(!q.length||q.every(w=>indexTerms(item).includes(w))));
 byId('clear').hidden=!(q.length||category.value||kind.value);
 byId('result').innerText=matching.length+' of '+entries.length+' views';
 if(!matching.includes(active)){active=matching[0];ratio=50}
 byId('screenList').innerHTML=[...makeGroups(matching)].map(([g,items])=>'<section><h2 class="group-name">'+esc(g)+'<span>'+items.length+'</span></h2>'+items.map(x=>{
  return '<button class="list-item" data-id="'+esc(x.id)+'" data-state="'+x.status+'" title="'+esc(x.title+' · '+kinds[x.status])+'"><i class="mark"></i><span>'+esc(x.title)+'</span></button>'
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
function single(){return !active||!active.left.length||!active.right.length}
const currentKey=i=>(i===0?active.left:active.right)[0];
function titleFor(i){return i?'Swift on macOS':'CopyFrost design'}
function paneStart(i){
 return '<div class="pane-title"><span class="stage-id">'+(i?'B':'A')+'</span><h2>'+esc(titleFor(i))+'</h2><button class="ic" title="Enlarge" aria-label="Enlarge '+esc(titleFor(i))+'" data-zoom="'+i+'">'+glyph('zoom')+'</button></div><div class="pager"><span class="single">'+esc(i?screens[currentKey(i)].scene:screens[currentKey(i)].example)+'</span></div>'
}
function paneBottom(i){
 return '<div class="shot-caption"><small id="size-'+i+'"></small>'+(i?'<button class="link" data-zoom="1">Inspect capture'+glyph('zoom')+'</button>':action('Open design',screens[currentKey(0)].url))+'</div>'
}
function pane(i,slider){
 return '<article class="pane '+(i?'right':'left')+'">'+paneStart(i)+(slider?'':'<button class="mat" data-zoom="'+i+'" aria-label="Enlarge '+esc(titleFor(i))+'">'+picture(currentKey(i),i)+'</button>'+paneBottom(i))+'</article>'
}
function updateRatio(value){
 ratio=Math.max(0,Math.min(100,Number(value)));
 const range=byId('range');if(range){range.value=ratio;range.setAttribute('aria-valuetext',ratio+'% design');range.parentElement.style.setProperty('--at',ratio+'%')}
}

function compare(){
 const root=byId('board'),serial=++session,wipe=mode==='slider'&&!single();
 root.classList.toggle('solo',single());
 const both=(active.left.length?pane(0,wipe):'')+(active.right.length?pane(1,wipe):'');
 root.innerHTML=wipe?'<div class="wipegroup"><div class="wipe-controls">'+both+'</div><div class="wipe"><div class="layer">'+picture(currentKey(0),0)+'</div><div class="layer later">'+picture(currentKey(1),1)+'</div><div class="line-at"><span class="handle">'+glyph('wipe')+'</span></div><input id="range" type="range" min="0" max="100" step="1" value="'+ratio+'" aria-label="Reveal design and Swift capture"></div><div class="wipe-foot">'+paneBottom(0)+paneBottom(1)+'</div></div>':both;
 if(wipe){byId('range').oninput=e=>updateRatio(e.target.value);updateRatio(ratio)}
 for(const img of root.querySelectorAll('img'))loadPicture(img,serial);
 const detail=active.status==='unpaired'?'No native image: '+active.reason+'.':active.status==='native'?'':active.status==='waiting'?'The app has not been photographed for this screen yet.':'Sample records are synthetic on both sides.';
 byId('evidence').innerHTML=glyph('dot')+'<div class="findings"><strong>'+esc(kinds[active.status])+'</strong><p>'+esc([active.note,detail].filter(Boolean).join(' '))+'</p></div>';
 byId('footnote').textContent=(tone==='dark'?'Dark':'Light')+' · '+data.platform+' · App '+data.appCommit+' · Design '+data.designCommit+' · '+data.date;
}
function audit(){
 const totals=new Map(),reasons=new Map();
 for(const entry of data.entries){
  totals.set(entry.status,(totals.get(entry.status)||0)+1);
  if(entry.reason)reasons.set(entry.reason,(reasons.get(entry.reason)||0)+1)
 }
 byId('audit').innerHTML='<div class="audit-evidence"><p>App '+esc(data.appCommit)+', design '+esc(data.designCommit)+', '+esc(data.date)+'. Design only, by reason:</p><ul>'+[...reasons].map(([reason,n])=>'<li>'+n+' · '+esc(reason)+'</li>').join('')+'</ul></div><div class="summary">'+[...totals].map(([name,n])=>'<button data-state="'+name+'" data-scope="'+name+'" aria-pressed="'+(kind.value===name)+'"><span class="badge"><i class="mark"></i>'+kinds[name]+'</span><b>'+n+'</b></button>').join('')+'</div>'+
 [...makeGroups(matching)].map(([group,items])=>'<section class="map-section"><h2>'+esc(group)+'<small>'+items.length+'</small></h2><div class="map-card">'+items.map(x=>'<button class="state-row" data-id="'+esc(x.id)+'"><span>'+esc(x.title)+'</span>'+badge(x.status)+'<span>'+esc(x.reason||x.note)+'</span>'+glyph('next')+'</button>').join('')+'</div></section>').join('')
}
function showState(jump=false){
 const index=matching.indexOf(active),map=mode==='audit';
 if(single()&&mode==='slider')mode='pair';
 selected('modes','mode',mode);selected('tones','tone',tone);
 const slide=$('#modes [data-mode=slider]');slide.disabled=single();slide.title=single()?'Available for paired views':'Compare matching views';
 byId('partbar').hidden=true;byId('linked').disabled=single();
 byId('pair').setAttribute('aria-label',single()?'Single view':'Design and native app');
 document.documentElement.dataset.tone=tone;
 const none=!active;
 byId('noRows').hidden=!none;byId('pair').hidden=none||map;byId('audit').hidden=none||!map;
 byId('pageKeys').hidden=map||none;
 byId('backstep').disabled=index<=0;byId('forward').disabled=index>=matching.length-1;
 byId('sequence').value=(index+1)+' / '+matching.length;
 byId('pageTitle').textContent=none?'Design vs. native app':map?'Coverage':active.title;
 byId('trail').innerHTML=map||none?'<span>'+names[base]+'</span>':('<span>'+esc(active.group)+'</span>'+badge(active.status));
 byId('description').textContent=none?'':map?'Every screen in the list, with the reason for each missing side.':active.note;
 if(!none){if(map)audit();else compare()}
 if(!none)try{
   const next='#compare/'+tone+'-'+active.id+'/1/'+mode+'/auto/'+base;
   if(location.hash!==next)history.replaceState(null,'',next)
 }catch{}
 byId('back').href='gallery.html?appearance='+tone+'#home';
 document.title=byId('pageTitle').textContent+' · CopyFrost design vs. native app';
 updateList();
 if(jump)window.scrollTo({top:0,behavior:'instant'})
}
function setMode(m){mode=m;showState(true)}
function pick(id){
 const candidate=matching.find(x=>x.id===id);if(!candidate)return;
 active=candidate;ratio=50;if(mode==='audit')mode='pair';toggleNav(false);showState(true)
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
 const place=byId('large'),already=byId('lightbox').open;
 const focused=already&&place.classList.contains('actual');
 const x=(place.scrollLeft+place.clientWidth/2)/Math.max(1,place.scrollWidth);
 const y=(place.scrollTop+place.clientHeight/2)/Math.max(1,place.scrollHeight);
 if(!already){lastFocus=document.activeElement;byId('lightbox').showModal()}
 byId('boxTone').value=tone;
 byId('boxTitle').textContent=titleFor(side)+' · '+screens[key].title;
 byId('boxInfo').textContent='';place.classList.toggle('actual',focused);
 byId('actual').innerText=focused?'Fit to window':'Actual size';byId('swapSide').textContent=side?'Show design':'Show Swift';
 place.innerHTML=picture(key,'box');const img=$('#large img');
 loadPicture(img,session).then(()=>{if(img.isConnected&&focused){
  place.scrollLeft=x*place.scrollWidth-place.clientWidth/2;place.scrollTop=y*place.scrollHeight-place.clientHeight/2
 }})
}
function toggleZoom(){
 const actual=byId('large').classList.toggle('actual');
 byId('actual').innerText=actual?'Fit to window':'Actual size'
}
function resetFilter(){
 query.value='';category.value='';kind.value='';filter();showState(true)
}
function setTone(t,render=true){
 tone=t;
 if(render){showState();if(byId('lightbox').open)openBox(side)}
}
function readUrl(){
 const [,raw='',,layout,,scope]=location.hash.slice(1).split('/');
 const [,t,key]=raw.match(/^(light|dark|system)-(.+)$/)||[];
 const theme=t||new URLSearchParams(location.search).get('appearance');
 setTone(theme==='light'?'light':'dark',false);
 const alias=Object.hasOwn(data.aliases,key||'')?data.aliases[key][0]:key;
 const requested=data.entries.find(x=>x.id===alias);
 changeBase(scope==='all'||requested&&requested.status!=='pair'?'all':'paired');
 if(!entries.length)changeBase('all');
 active=requested||entries[0];query.value='';
 mode=['pair','slider','audit'].includes(layout)?layout:'pair';
 filter();showState()
}
function swapBase(value){
 if(!Object.hasOwn(names,value))return;
 changeBase(value);query.value='';filter();showState(true)
}
function applyFilter(){filter();showState(true)}
query.addEventListener('input',applyFilter);
category.onchange=kind.onchange=applyFilter;
byId('backstep').onclick=()=>step(-1);byId('forward').onclick=()=>step(1);
byId('clear').onclick=byId('clearEmpty').onclick=resetFilter;
byId('browseMap').onclick=()=>{toggleNav(false);setMode('audit')};
byId('hotkeys').onclick=()=>byId('keys').showModal();
byId('closeKeys').onclick=()=>byId('keys').close();
byId('openNav').onclick=()=>toggleNav(true);
byId('closeNav').onclick=byId('shade').onclick=()=>toggleNav(false);
byId('closeBox').onclick=()=>byId('lightbox').close();
byId('lightbox').onclose=()=>lastFocus?.isConnected&&lastFocus.focus({preventScroll:true});
byId('boxTone').onchange=e=>setTone(e.target.value);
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
 else if(a.scope){kind.value=kind.value===a.scope?'':a.scope;applyFilter()}
});
document.addEventListener('keydown',e=>{
 if(e.altKey||e.ctrlKey||e.metaKey||e.isComposing)return;
 const k=e.key.toLowerCase();
 if(byId('lightbox').open){
  if(e.target.matches('select'))return;
  if(['arrowright','arrowleft'].includes(k))openBox(1-side);
  if(k==='t')setTone(tone==='dark'?'light':'dark');
  return
 }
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
 if(k==='t')setTone(tone==='dark'?'light':'dark');
 if(k==='m')setMode(mode==='audit'?'pair':'audit');
 if(k==='s'&&!single())setMode(mode==='slider'?'pair':'slider');
 if(mode==='audit')return;
 if(['arrowleft','arrowup','arrowright','arrowdown'].includes(k)){e.preventDefault();step(k==='arrowleft'||k==='arrowup'?-1:1)}
});
window.addEventListener('hashchange',readUrl);
mobile.addEventListener('change',()=>toggleNav(false));
readUrl();
})();
