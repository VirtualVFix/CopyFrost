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
const fixedName=()=>tone==='light'?'Light':'Dark';
const kinds={pair:'Captured',scroll:'All sections',fixture:'Sample differs',debug:'Debug only',unpaired:'Design only'};
const badge=type=>'<span class="badge" data-state="'+type+'">'+kinds[type]+'</span>';
const query=byId('query'),category=byId('category'),kind=byId('kind'),rail=byId('rail');
const mobile=matchMedia('(max-width:940px)');
const palette=matchMedia('(prefers-color-scheme: dark)');
let simulate='auto',linked=true;
const themeKey=()=>preference==='system'?(tone==='dark'?'systemDark':'systemLight'):tone;
function syncSize(){
 const pictures=all('#board img');
 const share=linked&&pictures.length===2;
 if(!share){for(const img of pictures)img.style.removeProperty('width');return}
 if(!pictures.every(x=>x.dataset.ready&&!x.hidden))return;
 const limits=pictures.map(img=>{
   const box=img.parentElement,style=getComputedStyle(box),[w,h]=screens[img.dataset.frame].points[themeKey()];
   return Math.min((box.clientWidth-parseFloat(style.paddingLeft)-parseFloat(style.paddingRight)-1)/w,
      (box.clientHeight-parseFloat(style.paddingTop)-parseFloat(style.paddingBottom)-1)/h,img.naturalWidth/w)
 });
 const factor=Math.min(...limits);
 if(factor<=0)return;
 for(const img of pictures)img.style.width=(factor*screens[img.dataset.frame].points[themeKey()][0])+'px'
}
new ResizeObserver(syncSize).observe(byId('board'));
byId('linked').onclick=()=>{
 linked=!linked;byId('linked').setAttribute('aria-pressed',String(linked));syncSize()
};
let preference='dark',tone='dark',base='paired',mode='pair',side=0,cursor=[0,0],active,entries=[],matching=[],ratio=50,session=0,lastFocus=null;
const packs=new Map(),pending=new Map();
window.copyNestFrames=(id,records)=>{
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
 const key=img.dataset.frame,frame=shownFrame(key),asset=assetFor(key,frame);
 if(!asset){img.nextElementSibling.textContent='This appearance is awaiting a native capture.';img.dataset.absent=key;return}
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
  const [width,height]=frame.points[themeKey()];
  if(holder)holder.textContent=img.closest('dialog')?img.naturalWidth+' × '+img.naturalHeight+' px':width+' × '+height+(frame.kind==='native'?' pt':' CSS px');
  img.dataset.ready=digest;syncSize()
 }catch(err){
  if(!img.isConnected||serial!==session)return;
  img.nextElementSibling.innerText='The image could not load. Keep design-frames and native-frames alongside this page.';
  img.dataset.failed=key
 }
}
function picture(id,index){
 return '<img hidden decoding="sync" alt="'+esc((screens[id].kind==='native'?'Swift on macOS':'CopyFrost design')+' · '+shownFrame(id).title)+'" data-which="'+index+'" data-frame="'+esc(id)+'"><span class="loader">Loading screenshot…</span>'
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
 base=value;entries=data.entries.filter(x=>base==='all'||x.right.length);
 category.innerHTML=option('','All sections')+[...makeGroups(entries).keys()].map(v=>option(v,v)).join('');
 kind.innerHTML=option('','All evidence')+Object.keys(kinds).filter(k=>entries.some(x=>x.status===k)).map(k=>option(k,kinds[k])).join('');
 selected('bases','base',base);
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
function shownFrame(key){return screens[key]}
function single(){return !active||!active.left.length||!active.right.length}
function assetFor(key,f){
 if(preference!=='system')return f[tone];
 const field=tone==='light'?'systemLight':'systemDark';
 return f[field] || (f.sharedTheme ? f[tone] : null)
}
function pathFor(f){
 const target=(f.url||'').replaceAll('{t}',tone);
 if(!target.startsWith('activities.html'))return target;
 if(preference!=='system')return target.replace('#','&app='+tone+'#');
 return simulate==='auto'?target.replace('appearance='+tone+'&','').replace('?appearance='+tone+'#','#'):target
}
function currentParts(i){return active[i===0?'left':'right']}
function currentKey(i){return currentParts(i)[cursor[i]]}
function titleFor(i){return i?'Swift on macOS':'CopyFrost design'}
function paneStart(i){
 const f=shownFrame(currentKey(i));
 return '<div class="pane-title"><span class="stage-id">'+(i?'B':'A')+'</span><h2>'+esc(titleFor(i))+'</h2><button class="ic" title="Enlarge" aria-label="Enlarge '+esc(titleFor(i))+'" data-zoom="'+i+'">'+glyph('zoom')+'</button></div><div class="pager"><span class="single">'+esc(f.title)+'</span></div>'
}
function paneBottom(i){
 const f=shownFrame(currentKey(i));
 return '<div class="shot-caption"><small id="size-'+i+'"></small>'+(i?'<button class="link" data-zoom="1">Inspect capture'+glyph('zoom')+'</button>':action('Open design',pathFor(f)))+'</div>'
}
function pane(i,slider){
 return '<article class="pane '+(i?'right':'left')+'">'+paneStart(i)+(slider?'':'<button class="mat" data-zoom="'+i+'" aria-label="Enlarge '+esc(screens[currentKey(i)].title)+'">'+picture(currentKey(i),i)+'</button>'+paneBottom(i))+'</article>'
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
 const key=currentKey(1),native=shownFrame(key);
 const label=single()?'Design only':active.status==='debug'?'Debug build':active.status==='scroll'?'Full scroll coverage':active.settingsPart?'Matching Settings pane':'Native window checked';
 const context=active.context||'The two views show the same task and record type. Small text and window placement can vary with macOS.';
 const detail=!native?'':native.surface==='attachment'?'An automated test used this control in the macOS test host with sample data.':'The test host displayed the production Swift view with synthetic records.';
 const note=active.partNotes?.[cursor[0]]||'';
 const report=single()?'':detail;
 const nearby=active.related&&data.entries.find(row=>row.id===active.related&&row.right.length);
 const reference=nearby?'<a class="link" data-related="'+esc(nearby.id)+'" href="#compare/'+preference+'-'+esc(nearby.id)+'/1/pair/'+simulate+'/paired">Related comparison · '+esc(nearby.title)+glyph('next')+'</a>':'';
 byId('evidence').innerHTML=glyph('dot')+'<div class="findings"><strong>'+esc(label)+'</strong><p>'+esc([context,note,report].filter(Boolean).join(' '))+'</p></div><div class="links">'+reference+action('Design history',diffLink(active))+'</div>';
 const appearance=preference==='system'?'System · '+fixedName():tone==='dark'?'Dark · Original palette':'Light';
 byId('footnote').textContent=appearance+' · '+data.platform+(wipe?' · Drag the divider to compare.':single()?'':' · Select an image to enlarge it.');
}
function diffLink(entry){
 const [key,part]=entry?.comparisonLinks?.[cursor[0]]||['swift/history',1];
 return 'design-compare.html#diff/'+preference+'/'+key+'/'+part+'/'+part+'/pair'+
     (preference==='system'&&simulate!=='auto'?'?system='+simulate:'')
}
function renderParts(){
 const b=byId('partbar');
 b.hidden=!active||active.left.length<2||mode==='audit';
 if(b.hidden){b.replaceChildren();return}
 b.innerHTML='<span>'+esc(active.settingsPart?'Settings pane':active.status==='scroll'?'Scroll position':'View')+'</span><div class="seg" role="group" aria-label="Matching parts">'+active.left.map((key,i)=>'<button data-pane="0" data-step="'+i+'" aria-pressed="'+(i===cursor[0])+'">'+esc((i+1)+' · '+(active.parts[i]||screens[key].label||'Part '+(i+1)))+'</button>').join('')+'</div>';
}
function audit(){
 const totals=new Map();
 for(const entry of entries)totals.set(entry.status,(totals.get(entry.status)||0)+1);
 const note=data.paired+' comparison entries cover '+data.parts+' states in each appearance. All 27 Settings panes have named desktop counterparts. History and About also include independent test captures.';
 const unpaired=data.entries.filter(x=>!x.right.length).length;
 const gaps='<button class="link" data-unpaired="1">Design only · '+unpaired+glyph('next')+'</button>';
 byId('audit').innerHTML='<div class="audit-evidence"><p>'+esc(note)+'</p>'+gaps+action('Earlier Paper Nest captures','compare-2026-12-23.html')+action('Read verification report','../engineering/copyfrost-verification.md')+'</div><div class="summary">'+[...totals].map(([name,n])=>'<button data-state="'+name+'" data-scope="'+name+'" aria-pressed="'+(kind.value===name)+'"><span class="badge"><i class="mark"></i>'+kinds[name]+'</span><b>'+n+'</b></button>').join('')+'</div>'+
 [...makeGroups(matching)].map(([group,items])=>'<section class="map-section"><h2>'+esc(group)+'<small>'+items.length+'</small></h2><div class="map-card">'+items.map(x=>'<button class="state-row" data-id="'+esc(x.id)+'"><span>'+esc(x.title)+'</span>'+badge(x.status)+'<span>'+esc(x.note)+'</span>'+glyph('next')+'</button>').join('')+'</div></section>').join('')
}
function showState(jump=false){
 const index=matching.indexOf(active),map=mode==='audit';
 if(single()&&mode==='slider')mode='pair';
 selected('modes','mode',mode);selected('tones','tone',preference);
 const slide=$('#modes [data-mode=slider]');slide.disabled=single();slide.title=single()?'Available for paired views':'Compare matching views';
 selected('simulate','sim',simulate);
 byId('systemStrip').hidden=preference!=='system';
 byId('systemLabel').textContent='Showing '+fixedName();
 for(const [id,group] of [['storage','Cleanup & wildcards'],['prefs','Settings'],['setup','Setup & What’s New']]){
   byId(id).setAttribute('aria-pressed',String(category.value===group));
 }
 byId('storage-count').textContent=data.entries.filter(x=>x.group==='Cleanup & wildcards'&&x.right.length).length;
 byId('settings-count').textContent=data.entries.filter(x=>x.group==='Settings'&&x.right.length).length;
 byId('setup-count').textContent=data.entries.filter(x=>x.group==='Setup & What’s New'&&x.right.length).length;
 renderParts();byId('linked').disabled=single();
 document.documentElement.dataset.preference=preference;
 byId('pair').setAttribute('aria-label',single()?'Single design view':'Design and native app');
 document.documentElement.dataset.tone=tone;
 const none=!active;
 byId('noRows').hidden=!none;byId('pair').hidden=none||map;byId('audit').hidden=none||!map;
 byId('pageKeys').hidden=map||none;
 byId('backstep').disabled=index<=0;byId('forward').disabled=index>=matching.length-1;
 byId('sequence').value=(index+1)+' / '+matching.length;
 byId('pageTitle').textContent=none?'Design vs. native app':map?'Coverage':active.title;
 byId('trail').innerHTML=map||none?'<span>'+names[base]+'</span>':('<span>'+esc(active.group)+'</span>'+badge(active.status));
 byId('description').textContent=none?'':map?'Browse native evidence and design states by feature. Choose an entry to inspect the two views.':active.note;
 if(!none){if(map)audit();else compare()}
 if(!none)try{
   const next='#compare/'+preference+'-'+active.id+'/'+(cursor[0]+1)+'/'+mode+'/'+simulate+'/'+base;
   if(location.hash!==next)history.replaceState(null,'',next)
 }catch{}
 byId('reference').href=diffLink(active);
 byId('back').href='gallery.html?appearance='+tone+'#home';
 byId('archive').href='compare-2026-12-20.html#compare/'+tone+'-'+(active?.archive||'overview');
 document.title=byId('pageTitle').textContent+' · CopyFrost design vs. native app';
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
 const place=byId('large'),already=byId('lightbox').open;
 const focused=already&&place.classList.contains('actual');
 const x=(place.scrollLeft+place.clientWidth/2)/Math.max(1,place.scrollWidth);
 const y=(place.scrollTop+place.clientHeight/2)/Math.max(1,place.scrollHeight);
 if(!already){lastFocus=document.activeElement;byId('lightbox').showModal()}
 byId('boxTone').value=preference;
 byId('boxTitle').textContent=titleFor(side)+' · '+shownFrame(key).title;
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
 preference=t;
 tone=t==='system'?(simulate==='auto'?(palette.matches?'dark':'light'):simulate):t;
 if(render){showState();if(byId('lightbox').open)openBox(side)}
}
function readUrl(){
 const [,raw='',part,layout,sim,scope]=location.hash.slice(1).split('/');
 const [slug,queryString='']=raw.split('?'), args=new URLSearchParams(queryString);
 const [,t,key]=slug.match(/^(light|dark|system)-(.+)$/)||[];
 const theme=t||new URLSearchParams(location.search).get('appearance');
 simulate=['auto','dark','light'].includes(sim)?sim:'auto';
 setTone(['light','dark','system'].includes(theme)?theme:'dark',false);
 const request=Math.max(1,parseInt(part||args.get('part'),10)||1);
 const pages=Object.hasOwn(data.routes,key||'')?data.routes[key]:null;
 const translated=pages?.[Math.min(pages.length,request)-1];
 const alias=translated||(Object.hasOwn(data.aliases,key||'')?data.aliases[key]:null);
 const requested=data.entries.find(x=>x.id===(alias?.[0]||key));
 changeBase(scope==='all'||requested?.right.length===0?'all':'paired');
 active=requested||entries[0];query.value='';
 mode=['pair','slider','audit'].includes(layout)?layout:args.get('mode')==='slider'?'slider':'pair';
 const i=Math.max(0,Math.min(active.left.length-1,(translated?.[1]||parseInt(part||args.get('part'),10)||alias?.[1]||1)-1));
 cursor=[i,i];filter();showState()
}
function swapBase(value){
 if(!Object.hasOwn(names,value))return;
 changeBase(value);query.value='';filter();showState(true)
}
palette.addEventListener('change',()=>{if(preference==='system'&&simulate==='auto')setTone('system')});
function applyFilter(){filter();showState(true)}
query.addEventListener('input',applyFilter);
category.onchange=kind.onchange=applyFilter;
byId('backstep').onclick=()=>step(-1);byId('forward').onclick=()=>step(1);
byId('clear').onclick=byId('clearEmpty').onclick=resetFilter;
function jumpGroup(group){
 changeBase('paired');query.value='';category.value=group;mode='pair';filter();
 if(matching.length)pick(matching[0].id);else resetFilter()
}
byId('storage').onclick=()=>jumpGroup('Cleanup & wildcards');
byId('prefs').onclick=()=>jumpGroup('Settings');
byId('setup').onclick=()=>jumpGroup('Setup & What’s New');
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
 else if(a.sim){simulate=a.sim;setTone('system')}
 else if(a.base)swapBase(a.base);
 else if(a.unpaired){
   changeBase('all');kind.value='unpaired';query.value='';filter();showState(true)
 }
 else if(a.mode)setMode(a.mode);
 else if(a.zoom!=null)openBox(+a.zoom);
 else if(a.pane!=null){
   cursor=[+a.step,+a.step];showState();$('button[data-pane="'+a.pane+'"][data-step="'+a.step+'"]')?.focus({preventScroll:true})
 }else if(a.scope){kind.value=kind.value===a.scope?'':a.scope;applyFilter()}
});
document.addEventListener('keydown',e=>{
 if(e.altKey||e.ctrlKey||e.metaKey||e.isComposing)return;
 const k=e.key.toLowerCase();
 if(byId('lightbox').open){
  if(e.target.matches('select'))return;
  if(['arrowright','arrowleft'].includes(k))openBox(1-side);
  if(k==='t')setTone(preference==='dark'?'light':preference==='light'?'system':'dark');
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
 if(k==='t')setTone(preference==='dark'?'light':preference==='light'?'system':'dark');
 if(k==='m')setMode(mode==='audit'?'pair':'audit');
 if(k==='s'&&!single())setMode(mode==='slider'?'pair':'slider');
 if(mode==='audit')return;
 if(active?.left.length>1&&['[',']'].includes(k)){
   const part=Math.max(0,Math.min(active.left.length-1,cursor[0]+(k===']'?1:-1)));cursor=[part,part];showState();return
 }
 if(['arrowleft','arrowup','arrowright','arrowdown'].includes(k)){e.preventDefault();step(k==='arrowleft'||k==='arrowup'?-1:1)}
});
window.addEventListener('hashchange',readUrl);
mobile.addEventListener('change',()=>toggleNav(false));
readUrl();
})();
