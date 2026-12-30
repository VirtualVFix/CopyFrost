// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later
// The night behind the stage: aurora, and frost that grows in from the right. The same drawing as in the film,
// so the loop, the stage and the film are one place. Nothing in it moves while the page rests.
window.Sky = (() => {
  'use strict';
  const FRAGMENT = `precision highp float;
uniform vec2 R; uniform float T, FROST, COLD, WAVEX, WAVES, FDIM, WIDE; uniform sampler2D ICE;
float hash(vec2 p){p=fract(p*vec2(123.34,456.21));p+=dot(p,p+45.32);return fract(p.x*p.y);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+vec2(1.,1.)),f.x),f.y);}
float fbm(vec2 p){float a=.5,s=0.;for(int i=0;i<5;i++){s+=a*vn(p);p=p*2.03+vec2(17.1,9.2);a*=.5;}return s;}
vec3 curtain(vec2 uv,vec2 lp,float seed,float base,float amp){
 float w=fbm(vec2(uv.x*1.4+seed,uv.y*.6)+lp*.22);
 float y0=base+amp*fbm(vec2(uv.x*1.7+seed*3.,.5)+lp*.18);
 float h=uv.y-y0;
 float rays=.5+.5*fbm(vec2(uv.x*24.+w*7.+seed,uv.y*.7)+lp*.6);
 float dens=smoothstep(.30,.70,fbm(vec2(uv.x*3.0+w*1.5,1.7+seed)+lp*.3));
 float prof=smoothstep(-.025,.03,h)*exp(-max(h,0.)*4.2)+.25*exp(-abs(h)*26.);
 vec3 c=mix(vec3(.08,.92,.70),vec3(.16,.48,1.),smoothstep(0.,.22,h));
 c=mix(c,vec3(.46,.30,1.),smoothstep(.18,.55,h));
 c=mix(c,vec3(.50,.78,1.),COLD*.75);
 return c*prof*dens*rays;
}
void main(){
 vec2 uv=gl_FragCoord.xy/R;vec2 iuv=vec2(uv.x,1.-uv.y);
 float ang=6.2831853*T/12.;vec2 lp=vec2(cos(ang),sin(ang));
 vec3 col=mix(vec3(.011,.021,.052),vec3(.017,.038,.098),smoothstep(0.,1.,uv.y));
 col+=vec3(.012,.034,.080)*exp(-pow((uv.x-.74)/.42,2.))*(.5+.5*uv.y);
 float right=smoothstep(.26,.68,uv.x);
 vec3 au=curtain(uv,lp,0.,.58,.26)*1.5+curtain(uv*vec2(.8,1.)+vec2(.3,0.),-lp.yx,4.7,.40,.30)*.5;
 col+=au*right*(1.-.30*COLD);
 col+=vec3(.02,.05,.10)*COLD*right;
 // The ferns keep their shape on a narrow screen: only the right part of the picture is used there.
 vec2 fuv=vec2(1.-(1.-iuv.x)*WIDE,iuv.y);
 vec3 t1=texture2D(ICE,fuv).rgb;vec3 t2=texture2D(ICE,vec2(1.-fuv.x,fuv.y)).rgb;
 float f1=smoothstep(.20,.62,dot(t1,vec3(.3,.5,.2)))*smoothstep(.42,.54,fuv.x);
 float f2=smoothstep(.20,.62,dot(t2,vec3(.3,.5,.2)))*smoothstep(.52,.62,fuv.x);
 float f=max(f1,f2*.92);
 float n=fbm(iuv*vec2(6.,4.)+3.7);
 float g=(1.-fuv.x)/.62+(n-.5)*.24-abs(iuv.y-.5)*.22;
 float rev=smoothstep(g,g+.10,FROST*2.2-.27);
 float front=rev*(1.-rev)*4.;
 vec3 fc=mix(vec3(.42,.66,1.),vec3(.93,.97,1.),f);
 col+=fc*f*.80*rev*FDIM;
 col+=vec3(.60,.85,1.)*front*(f*.9+.05)*smoothstep(.40,.60,fuv.x);
 col+=vec3(.30,.58,.92)*exp(-pow((uv.x+(uv.y-.5)*.16-WAVEX)/.085,2.))*WAVES*smoothstep(.34,.62,uv.x)*(.35+.65*n);
 col*=1.-.38*pow(length((uv-vec2(.62,.5))*vec2(.95,1.1)),2.);
 col+=(hash(gl_FragCoord.xy+.5)-.5)/110.;
 gl_FragColor=vec4(max(col,0.),1.);
}`;
  let gl, canvas, places = {}, last = '';

  async function start(target, picture) {
    canvas = target;
    gl = canvas.getContext('webgl', { antialias: false, alpha: false, preserveDrawingBuffer: true });
    if (!gl) throw new Error('no WebGL');
    const image = new Image();
    image.src = picture;
    await image.decode();
    const part = (kind, text) => {
      const it = gl.createShader(kind);
      gl.shaderSource(it, text); gl.compileShader(it);
      if (!gl.getShaderParameter(it, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(it) || 'shader');
      return it;
    };
    const program = gl.createProgram();
    gl.attachShader(program, part(gl.VERTEX_SHADER, 'attribute vec2 p;void main(){gl_Position=vec4(p,0.,1.);}'));
    gl.attachShader(program, part(gl.FRAGMENT_SHADER, FRAGMENT));
    gl.linkProgram(program); gl.useProgram(program);
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
    const at = gl.getAttribLocation(program, 'p');
    gl.enableVertexAttribArray(at); gl.vertexAttribPointer(at, 2, gl.FLOAT, false, 0, 0);
    for (const name of ['R', 'T', 'FROST', 'COLD', 'WAVEX', 'WAVES', 'FDIM', 'WIDE', 'ICE']) places[name] = gl.getUniformLocation(program, name);
    gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGB, gl.RGB, gl.UNSIGNED_BYTE, image);
    for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
    gl.uniform1i(places.ICE, 0);
  }

  /** state: time 0 to 12, frost 0 to 1, dim of the ferns, wave of light 0 to 1 */
  function draw(width, height, state) {
    const scale = Math.min(1.25, 1500 / width, devicePixelRatio || 1), w = Math.round(width * scale), h = Math.round(height * scale);
    const key = [w, h, ...Object.values(state).map(v => v.toFixed(3))].join();
    if (key === last) return;
    last = key;
    if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; gl.viewport(0, 0, w, h); }
    gl.uniform2f(places.R, w, h);
    gl.uniform1f(places.T, state.time);
    gl.uniform1f(places.FROST, state.frost);
    gl.uniform1f(places.COLD, state.cold);
    gl.uniform1f(places.WAVEX, 1.15 - .79 * state.wave);
    gl.uniform1f(places.WAVES, state.wave > 0 && state.wave < 1 ? Math.sin(Math.PI * state.wave) : 0);
    gl.uniform1f(places.FDIM, state.dim);
    gl.uniform1f(places.WIDE, Math.min(1, w / h / 1.45));
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }
  return { start, draw };
})();
