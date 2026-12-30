// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// Draws a thing inside a block of ice that freezes and thaws. One hidden WebGL canvas serves every block on the page.
window.Ice = (() => {
  'use strict';

  const VERTEX = 'attribute vec2 a;varying vec2 v;void main(){v=a*.5+.5;gl_Position=vec4(a,0.,1.);}';
  const FRAGMENT = `
precision highp float;
varying vec2 v;
uniform vec4 frame;          // left, top, width, height of the picture, in heights of the block
uniform vec2 half_;          // half size of the block
uniform vec2 card;           // half size of the thing inside
uniform float freeze, melt, seed, time, pixel;
uniform vec2 light;
uniform sampler2D thing, fern, sky;

float hash(vec2 p){p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
float noise(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);}
float cloud(vec2 p){float s=0.,a=.5;for(int i=0;i<4;i++){s+=a*noise(p);p=p*2.03+17.1;a*=.5;}return s;}
float rnd(float n){return fract(sin(n*78.233+seed*12.9898)*43758.5453);}
float box(vec2 p,vec2 b,float r){vec2 q=abs(p)-b+r;return length(max(q,0.))+min(max(q.x,q.y),0.)-r;}
float join(float a,float b,float k){float h=max(k-abs(a-b),0.)/k;return min(a,b)-h*h*k*.25;}

// Distance to the edge of the ice, below zero inside.
float high;
float dome(float d,float w){float e=clamp(-d/w,0.,1.);return sqrt(max(0.,1.-(1.-e)*(1.-e)));}
float top_(float a,float b,float k){float h=max(k-abs(a-b),0.)/k;return max(a,b)+h*h*k*.25;}
// Sets high, how far the ice stands out at this place.
float edge(vec2 p){

 float wet=smoothstep(.0,.5,melt);
 vec2 q=p;
 float lane0=noise(vec2(p.x*3.3+seed*2.,seed));
 q.y-=melt*melt*(.10+.34*lane0);
 q.x+=melt*melt*(noise(vec2(p.y*2.4,seed))-.5)*.22;
 float d=box(q,half_,min(.49,.07+.18*wet+.34*melt));
 // Cut corners, like a block that was sawn by hand.
 for(int i=0;i<4;i++){
  float n=float(i);
  vec2 corner=half_*vec2(mod(n,2.)*2.-1.,n<2.?-1.:1.);
  float turn=.55+.5*rnd(n+1.);
  vec2 dir=normalize(vec2(sign(corner.x)*cos(turn),sign(corner.y)*sin(turn)));
  d=max(d,mix(dot(q-corner,dir)+.04+.17*rnd(n+7.),d,wet));
 }
 d+=(noise(q*3.1+seed)-.5)*.035+(noise(q*9.+seed*2.)-.5)*.012;
 // Thawing eats the block from the top and the sides.
 float bite=melt*(.16+.46*melt)*(.40+.8*noise(q*1.6+seed*3.)+.55*smoothstep(.7,-.8,q.y/half_.y));
 bite+=smoothstep(.72,1.,melt)*.55;
 d+=bite*.85;
 // Late, holes open in what is left.
 float hole=smoothstep(.42,1.,melt);
 float gap=(cloud(q*vec2(2.1,1.5)+seed*6.)-mix(.02,.62,hole))*.5;
 d=-join(-d,gap,.10);
 high=dome(d,.17)*.17;
 float runs=9.,beads=0.;
 // Drops run down, hang and fall.
 float foot=half_.y+melt*melt*.2-bite*.55;
 for(int i=0;i<7;i++){
  float n=float(i),start=.08+.62*rnd(n+20.);
  float grow=smoothstep(start,start+.3,melt);
  if(grow<=0.)continue;
  float x=(rnd(n+30.)*1.7-.85)*half_.x*(1.-.35*melt);
  float size=(.022+.03*rnd(n+40.))*(1.-smoothstep(.8,1.,melt)*.6);
  float len=grow*(.12+.42*rnd(n+50.));
  float top=foot-.12,low=foot-.03+len;
  float y=clamp(p.y,top,low);
  float thin=mix(1.25,.42,smoothstep(top,low-.05,p.y));
  float dry=smoothstep(.72,.95,melt)*.09;
  float stem=length(vec2(p.x-x,p.y-y))-size*thin+dry,bead=length(vec2(p.x-x,(p.y-low)*.8))-size*1.12+dry;
  float run=join(stem,bead,.03);
  runs=join(runs,run,.05);
  beads=top_(beads,top_(dome(stem,size*thin)*size*thin*1.4,dome(bead,size*1.1)*size*1.4,.02),.012);
  float fall=max(0.,melt-start-.3);
  float drop=length(vec2(p.x-x,(p.y-low-fall*fall*9.)*.78))-size*.92*step(.0001,fall);
  if(fall>0.){runs=min(runs,drop);beads=max(beads,dome(drop,size*.95)*size*1.4);}
 }
 d=join(d,runs,.08);
 high=top_(top_(high,beads,.035),dome(d,.07)*.022,.02);
 return d;
}
float relief(vec2 p){
 float wet=smoothstep(.05,.6,melt);
 edge(p);
 return high+(cloud(p*2.2+seed)-.5)*mix(.050,.075,wet)+(noise(p*7.+seed*5.)-.5)*mix(.006,.018,wet);
}
vec4 sample_(vec2 p){
 vec2 u=p/card*.5+.5;
 vec2 m=smoothstep(vec2(0.),vec2(.004),u)*smoothstep(vec2(0.),vec2(.004),1.-u);
 vec4 c=texture2D(thing,clamp(u,.002,.998));
 return vec4(c.rgb,c.a*m.x*m.y);
}
void main(){
 vec2 p=frame.xy+vec2(v.x,1.-v.y)*frame.zw;
 float reach=length(p-vec2(-half_.x,half_.y))/length(half_*2.);
 // Ice grows from the lower left corner.
 float grown=freeze>=1.?1.:smoothstep(0.,.22,freeze*1.35-reach-.14*(cloud(p*5.+seed)-.5)*2.);
 float d=edge(p)+(1.-grown)*.3;
 float aa=pixel*1.2;
 float body=smoothstep(aa,-aa,d);
 vec2 e=vec2(.006,0.);
 float h=relief(p);
 vec2 slope=vec2(relief(p+e.xy)-h,relief(p+e.yx)-h)/e.x;
 vec3 N=normalize(vec3(-slope*.95,1.));
 float t=dome(d,.17);
 vec2 bend=N.xy*mix(.015,.10,1.-t*.35)*grown;

 // A crack shifts what lies behind it.
 vec2 cp=vec2((rnd(60.)-.5)*half_.x*1.1,(rnd(61.)-.5)*half_.y);
 float ca=rnd(62.)*1.2+.5;vec2 cn=vec2(cos(ca),sin(ca));
 float cs=dot(p-cp,cn)+(noise(p*4.+seed*9.)-.5)*.09;
 float along=dot(p-cp,vec2(-cn.y,cn.x));
 float crack=smoothstep(.62,.1,abs(along+.15))*grown*(1.-smoothstep(.1,.5,melt));
 bend+=cn*sign(cs)*.0045*crack;

 // The thing itself. When the ice is gone its ink runs down with the water.
 float run=smoothstep(.22,1.,melt);
 float lane=noise(vec2(p.x*9.+seed,p.y*.7))*.7+noise(vec2(p.x*24.,p.y*1.4+seed))*.3;
 vec2 q=p-bend;
 q.y-=melt*melt*(.10+.34*noise(vec2(p.x*3.3+seed*2.,seed)));
 q.y-=run*run*(lane*1.1)*(.35+.65*smoothstep(-half_.y,half_.y,p.y))*.55;
 q.x+=run*(noise(p*3.+seed+run)-.5)*.10;
 vec4 r=sample_(q-N.xy*.0055*grown),g=sample_(q),b=sample_(q+N.xy*.0055*grown);
 vec4 inner=vec4(r.r,g.g,b.b,g.a);
 float gone=smoothstep(.45,.98,run*1.12-(cloud(p*vec2(5.,2.2)+seed)-.5)*.75);
 inner.a*=1.-gone;
 inner.a*=grown*body; // the thing comes with its ice, never before it

 // Sky behind and around the block.
 vec3 behind=texture2D(sky,clamp(vec2(.5)+N.xy*.42+p*.10+light*.05,0.,1.)).rgb;
 vec3 mirror=texture2D(sky,clamp(vec2(.5)+N.xy*vec2(.62,.8)-light*.12,0.,1.)).rgb;
 float veil=cloud(p*vec2(2.6,1.3)+seed*4.);
 float milk=smoothstep(.5,.78,veil)*.55+smoothstep(.62,.0,t)*.35;
 vec2 bubble=p*vec2(26.,17.)+seed;vec2 bi=floor(bubble);
 float bub=smoothstep(.16,.05,length(fract(bubble)-.5-(vec2(hash(bi),hash(bi+3.))-.5)*.6))*step(.90,hash(bi+9.));
 float rim=1.-N.z;

 vec3 ice=vec3(.10,.21,.40)*.55+behind*.85+vec3(.55,.73,.95)*milk*.38;
 float iceA=.34+.34*milk+.5*smoothstep(.65,.0,t);

 // Frost grows on the outside, first at the edges.
 float cold=(1.-smoothstep(.0,.32,melt))*grown;
 vec2 fu=p*.62+vec2(seed*.37,seed*.21);
 float f1=texture2D(fern,fract(vec2(p.x+half_.x,p.y+half_.y)*.52)).r;
 float f2=texture2D(fern,fract(vec2(half_.x-p.x,half_.y-p.y)*.44+.02)).r;
 float corner1=smoothstep(1.15,.1,length((p+half_)*vec2(.8,1.)));
 float corner2=smoothstep(1.25,.1,length((half_-p)*vec2(.8,1.)));
 float middle=smoothstep(-.12,.30,box(p,half_*vec2(.62,.42),.1)+.10);
 float frost=(smoothstep(.20,.85,f1)*corner1+smoothstep(.20,.85,f2)*corner2)*cold*mix(.10,1.,middle);
 frost+=smoothstep(.55,0.,t)*.34*cold*(.45+cloud(p*16.)*1.1);

 vec3 L1=normalize(vec3(-.55+light.x*.9,-.75+light.y*.8,.62));
 vec3 L2=normalize(vec3(.85+light.x*.5,.15+light.y*.5,.5));
 vec3 L3=normalize(vec3(.1,.9,.35));
 float s1=pow(max(dot(N,normalize(L1+vec3(0,0,1))),0.),70.);
 float s2=pow(max(dot(N,normalize(L2+vec3(0,0,1))),0.),34.);
 float s3=pow(max(dot(N,normalize(L3+vec3(0,0,1))),0.),22.);

 float paperLight=.66+.30*dot(N,L1)-.16*dot(p/half_,vec2(.45,.7));
 vec3 paper=inner.rgb*mix(1.,paperLight,grown);
 paper=mix(paper,paper*vec3(.80,.91,1.05)+vec3(.0,.012,.035),grown*.8);
 vec3 col=ice*iceA;float al=iceA;
 float veilOn=milk*.30*grown;
 vec3 seen=mix(paper,vec3(.80,.90,1.),veilOn);
 float shade=smoothstep(.10,-.02,box(q-vec2(.0,.03),card,.03))*(1.-inner.a)*(1.-run);
 col*=1.-shade*.45;al=mix(al,min(1.,al+.25),shade);
 col=mix(col,seen,inner.a);al=mix(al,1.,inner.a);
 float frostLit=.45+.55*smoothstep(-.9,.9,dot(p/half_,vec2(-.6,-.8)));
 col+=vec3(.78,.90,1.)*frost*.74*frostLit;al=min(1.,al+frost*.6);
 float line=exp(-abs(cs)*170.)*crack;
 float lit=smoothstep(0.,.06,cs)*smoothstep(.17,.0,cs)*crack;
 col+=vec3(.85,.94,1.)*(line*.65+lit*.10);al=min(1.,al+line*.5+lit*.08);
 col+=vec3(.8,.9,1.)*bub*.20*(1.-melt);
 col+=mirror*(rim*1.5+.05);
 col+=vec3(.78,1.,.93)*s1*.85+vec3(.70,.86,1.)*s2*.55+vec3(.30,.72,.68)*s3*.35;
 // The rim is lit from the upper left only, the far side stays in the dark.
 float facing=dot(N.xy/(length(N.xy)+.0001),normalize(vec2(-.55+light.x*.5,-.83+light.y*.4)));
 float moon=smoothstep(-.1,1.,facing),back=smoothstep(.35,1.,-facing);
 col+=(vec3(.80,.95,1.)*moon*1.05+vec3(.12,.36,.62)*back*.55)*pow(rim,1.7);
 col*=1.-.55*pow(rim,1.5)*(1.-moon)*(1.-back*.6);
 al=min(1.,al+s1*.8+s2*.5+rim*.55);

 vec4 frozen=vec4(col,al)*body;
 vec4 bare=vec4(inner.rgb,1.)*inner.a;
 vec4 outc=mix(bare,frozen,smoothstep(.15,.8,grown)*mix(1.,body,inner.a*(1.-smoothstep(.85,1.,grown))));
 // The front of the frost is white.
 float crystal=texture2D(fern,fract(p*.9+seed*.13)).r;
 float front=grown*(1.-grown)*4.*smoothstep(.08,.62,crystal+.22);
 float ground=max(inner.a,smoothstep(.01,-.05,edge(p))*.55);
 outc.rgb+=vec3(.78,.91,1.)*front*.8*ground;outc.a=max(outc.a,min(1.,front*.8)*ground);
 outc=max(outc,vec4(0.));
 // Light that leaves the block and falls into the night around it.
 float glow=exp(-max(d,0.)*4.2)*(1.-body)*.045*grown*(1.-smoothstep(.55,.95,melt));
 vec2 rest=smoothstep(vec2(0.),vec2(.12),v)*smoothstep(vec2(0.),vec2(.12),1.-v);
 outc+=vec4(.30,.55,.85,.0)*glow*rest.x*rest.y;
 gl_FragColor=vec4(min(outc.rgb,vec3(1.)),min(outc.a,1.));
}`;

  let gl, program, places = {}, pictures = {}, surface, ready = null, broken = false;

  function shader(kind, text) {
    const it = gl.createShader(kind);
    gl.shaderSource(it, text);
    gl.compileShader(it);
    if (!gl.getShaderParameter(it, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(it) || 'shader');
    return it;
  }

  async function load(name) {
    const image = new Image();
    image.src = window.THINGS[name].src;
    await image.decode();
    const it = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, it);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, image);
    for (const side of [gl.TEXTURE_WRAP_S, gl.TEXTURE_WRAP_T]) gl.texParameteri(gl.TEXTURE_2D, side, gl.CLAMP_TO_EDGE);
    for (const way of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D, way, gl.LINEAR);
    pictures[name] = it;
  }

  function start() {
    if (ready) return ready;
    ready = (async () => {
      surface = document.createElement('canvas');
      gl = surface.getContext('webgl', {alpha: true, premultipliedAlpha: true, antialias: false, preserveDrawingBuffer: true});
      if (!gl || !window.THINGS) throw new Error('no WebGL');
      surface.addEventListener('webglcontextlost', () => { broken = true; dispatchEvent(new Event('icelost')); });
      program = gl.createProgram();
      gl.attachShader(program, shader(gl.VERTEX_SHADER, VERTEX));
      gl.attachShader(program, shader(gl.FRAGMENT_SHADER, FRAGMENT));
      gl.linkProgram(program);
      if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program) || 'program');
      gl.useProgram(program);
      gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
      gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
      gl.enableVertexAttribArray(0);
      gl.bindAttribLocation(program, 0, 'a');
      gl.vertexAttribPointer(gl.getAttribLocation(program, 'a'), 2, gl.FLOAT, false, 0, 0);
      for (const name of ['frame', 'half_', 'card', 'freeze', 'melt', 'seed', 'time', 'pixel', 'light', 'thing', 'fern', 'sky'])
        places[name] = gl.getUniformLocation(program, name);
      await Promise.all(Object.keys(window.THINGS).map(load));
    })();
    ready.catch(() => { broken = true; });
    return ready;
  }

  // Room around the block, in heights of the block. The room below is for the drops.
  const ROOM = {side: .16, top: .16, foot: .62};
  const RIM = .17;
  const SEEDS = {secret: 3.1, picture: 7.7, text: 1.6, link: 5.2, pin: 9.4, code: 2.3, color: 6.6};

  /** Width of the whole picture divided by its height, and where the block lies in it. */
  function shape(name) {
    const ratio = window.THINGS[name].ratio;
    const inner = 1 - RIM * 2;                       // height of the thing, block height is 1
    const width = ratio * inner + RIM * 2;
    return {ratio: (width + ROOM.side * 2) / (1 + ROOM.top + ROOM.foot), width, inner};
  }

  function draw(target, name, state) {
    if (broken || !pictures[name] || !target.width || !target.height) return false;
    const {width, inner} = shape(name), ratio = window.THINGS[name].ratio;
    const w = target.width, h = target.height;
    if (surface.width < w || surface.height < h) {
      surface.width = Math.max(surface.width, w);
      surface.height = Math.max(surface.height, h);
    }
    gl.viewport(0, surface.height - h, w, h);
    gl.scissor(0, surface.height - h, w, h);
    gl.enable(gl.SCISSOR_TEST);
    gl.clearColor(0, 0, 0, 0);
    gl.clear(gl.COLOR_BUFFER_BIT);
    const total = [width + ROOM.side * 2, 1 + ROOM.top + ROOM.foot];
    gl.uniform4f(places.frame, -width / 2 - ROOM.side, -.5 - ROOM.top, total[0], total[1]);
    gl.uniform2f(places.half_, width / 2, .5);
    gl.uniform2f(places.card, inner * ratio / 2, inner / 2);
    gl.uniform1f(places.freeze, state.freeze ?? 1);
    gl.uniform1f(places.melt, state.melt ?? 0);
    gl.uniform1f(places.seed, SEEDS[name] ?? 4);
    gl.uniform1f(places.time, state.time ?? 0);
    gl.uniform1f(places.pixel, total[1] / h);
    gl.uniform2f(places.light, ...(state.light ?? [0, 0]));
    ['thing', 'fern', 'sky'].forEach((unit, number) => {
      gl.activeTexture(gl.TEXTURE0 + number);
      gl.bindTexture(gl.TEXTURE_2D, pictures[unit === 'thing' ? name : unit]);
      gl.uniform1i(places[unit], number);
    });
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    const context = target.getContext('2d');
    context.clearRect(0, 0, w, h);
    context.drawImage(surface, 0, 0, w, h, 0, 0, w, h);
    return true;
  }

  return {start, draw, shape, room: ROOM};
})();
