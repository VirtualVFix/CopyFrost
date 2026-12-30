// SPDX-License-Identifier: GPL-3.0-or-later
// The night of the frost films as a part of its own: midnight blue, a faint aurora on the right, frost ferns
// that grow in from the right edge. The picture is the one lib/story.js draws; this copy takes any frame size,
// any loop length, and can lay the folded fox into the night. story.js keeps its own, the older films use it.
'use strict';

/** cfg: canvas, ice (image), period (seconds until the aurora repeats), fox (optional: image, x, y, scale in
 *  frame pixels, cx, cy, rx, ry: the lit part as an ellipse in parts of the picture). */
function createNight(cfg) {
  const cv = cfg.canvas, gl = cv.getContext('webgl', { preserveDrawingBuffer: true, antialias: false, alpha: false });
  const FS = `precision highp float;
  uniform vec2 R, FOXO, FOXSZ, FOXC, FOXR; uniform float T, PERIOD, FROST, COLD, WAVEX, WAVES, FDIM, FOXA, RIGHT;
  uniform sampler2D ICE, FOX;
  float hash(vec2 p){ p=fract(p*vec2(123.34,456.21)); p+=dot(p,p+45.32); return fract(p.x*p.y); }
  float vn(vec2 p){ vec2 i=floor(p), f=fract(p); f=f*f*(3.-2.*f);
    return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x), mix(hash(i+vec2(0.,1.)),hash(i+vec2(1.,1.)),f.x), f.y); }
  float fbm(vec2 p){ float a=.5, s=0.; for(int i=0;i<5;i++){ s+=a*vn(p); p=p*2.03+vec2(17.1,9.2); a*=.5; } return s; }
  vec3 curtain(vec2 uv, vec2 lp, float seed, float base, float amp){
    float w = fbm(vec2(uv.x*1.4+seed, uv.y*.6)+lp*.22);
    float y0 = base + amp*fbm(vec2(uv.x*1.7+seed*3., .5)+lp*.18);
    float h = uv.y - y0;
    float rays = .5+.5*fbm(vec2(uv.x*24.+w*7.+seed, uv.y*.7)+lp*.6);
    float dens = smoothstep(.30,.70,fbm(vec2(uv.x*3.0+w*1.5, 1.7+seed)+lp*.3));
    float prof = smoothstep(-.025,.03,h)*exp(-max(h,0.)*4.2) + .25*exp(-abs(h)*26.);
    vec3 c = mix(vec3(.08,.92,.70), vec3(.16,.48,1.), smoothstep(0.,.22,h));
    c = mix(c, vec3(.46,.30,1.), smoothstep(.18,.55,h));
    c = mix(c, vec3(.50,.78,1.), COLD*.75);
    return c*prof*dens*rays;
  }
  void main(){
    vec2 uv = gl_FragCoord.xy/R; vec2 iuv = vec2(uv.x, 1.-uv.y);
    float ang = 6.2831853*T/PERIOD; vec2 lp = vec2(cos(ang), sin(ang));
    vec3 col = mix(vec3(.011,.021,.052), vec3(.017,.038,.098), smoothstep(0.,1.,uv.y));
    col += vec3(.012,.034,.080)*exp(-pow((uv.x-.74)/.42,2.))*(.5+.5*uv.y);
    float right = smoothstep(RIGHT,RIGHT+.42,uv.x);
    vec3 au = curtain(uv, lp, 0., .58, .26)*1.5 + curtain(uv*vec2(.8,1.)+vec2(.3,0.), -lp.yx, 4.7, .40, .30)*.5;
    col += au*right*(1.-.30*COLD);
    col += vec3(.02,.05,.10)*COLD*right;

    // the folded fox, lit where the ellipse is and lost in the dark around it
    vec2 fuv = (vec2(gl_FragCoord.x, R.y-gl_FragCoord.y)-FOXO)/FOXSZ;
    float fm = 1.-smoothstep(.45,1.,length((fuv-FOXC)/FOXR));
    // The picture of the fox begins softly, or its upper edge is a line across the night when the camera steps back.
    fm *= step(0.,fuv.x)*step(fuv.x,1.)*smoothstep(0.,.09,fuv.y)*step(fuv.y,1.);
    vec3 fx = max(texture2D(FOX, clamp(fuv,0.,1.)).rgb-vec3(.035,.085,.19), 0.);
    col += fx*fm*FOXA*(1.+.25*COLD);

    vec3 t1 = texture2D(ICE, iuv).rgb; vec3 t2 = texture2D(ICE, vec2(1.-iuv.x, iuv.y)).rgb;
    float f1 = smoothstep(.20,.62,dot(t1,vec3(.3,.5,.2)))*smoothstep(.42,.54,iuv.x);
    float f2 = smoothstep(.20,.62,dot(t2,vec3(.3,.5,.2)))*smoothstep(.52,.62,iuv.x);
    float f = max(f1, f2*.92)*(1.-.93*sqrt(fm)*smoothstep(0.,.3,FOXA));
    float n = fbm(iuv*vec2(6.,4.)+3.7);
    float g = (1.-iuv.x)/.62 + (n-.5)*.24 - abs(iuv.y-.5)*.22;
    float rev = smoothstep(g, g+.10, FROST*2.2-.27);
    float front = rev*(1.-rev)*4.;
    vec3 fc = mix(vec3(.42,.66,1.), vec3(.93,.97,1.), f);
    col += fc*f*.80*rev*FDIM;
    col += vec3(.60,.85,1.)*front*(f*.9+.05)*smoothstep(.40,.60,iuv.x);
    col += vec3(.30,.58,.92)*exp(-pow((uv.x+(uv.y-.5)*.16-WAVEX)/.085,2.))*WAVES*smoothstep(.34,.62,uv.x)*(.35+.65*n);

    col *= 1.-.38*pow(length((uv-vec2(.62,.5))*vec2(.95,1.1)),2.);
    col += (hash(gl_FragCoord.xy+.5)-.5)/110.;
    gl_FragColor = vec4(max(col,0.),1.);
  }`;
  const sh = (type, src) => { const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s);
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s)); return s; };
  const pr = gl.createProgram();
  gl.attachShader(pr, sh(gl.VERTEX_SHADER, 'attribute vec2 p; void main(){ gl_Position=vec4(p,0.,1.); }'));
  gl.attachShader(pr, sh(gl.FRAGMENT_SHADER, FS)); gl.linkProgram(pr); gl.useProgram(pr);
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
  const loc = gl.getAttribLocation(pr, 'p'); gl.enableVertexAttribArray(loc); gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);
  const U = {};
  for (const n of ['R', 'T', 'PERIOD', 'FROST', 'COLD', 'WAVEX', 'WAVES', 'FDIM', 'ICE', 'FOX', 'FOXO', 'FOXSZ', 'FOXC', 'FOXR', 'FOXA', 'RIGHT']) U[n] = gl.getUniformLocation(pr, n);
  const tex = (unit, img) => {
    gl.activeTexture(gl.TEXTURE0 + unit); gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGB, gl.RGB, gl.UNSIGNED_BYTE, img);
    for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
  };
  tex(0, cfg.ice); gl.uniform1i(U.ICE, 0);
  const fox = cfg.fox;
  tex(1, fox ? fox.image : cfg.ice); gl.uniform1i(U.FOX, 1);
  gl.uniform2f(U.R, cv.width, cv.height); gl.uniform1f(U.PERIOD, cfg.period || 12);
  gl.uniform1f(U.RIGHT, cfg.right == null ? 0.26 : cfg.right);
  if (fox) {
    gl.uniform2f(U.FOXO, fox.x, fox.y); gl.uniform2f(U.FOXSZ, fox.image.naturalWidth * fox.scale, fox.image.naturalHeight * fox.scale);
    gl.uniform2f(U.FOXC, fox.cx, fox.cy); gl.uniform2f(U.FOXR, fox.rx, fox.ry);
  } else { gl.uniform2f(U.FOXSZ, 1, 1); gl.uniform2f(U.FOXR, 1, 1); }

  /** s: t, frost (0..1 how far the ferns have grown), cold, wavex, waves (the bright front), fdim, fox (0..1),
   *  foxAt (optional). */
  function draw(s) {
    gl.uniform1f(U.T, s.t); gl.uniform1f(U.FROST, s.frost); gl.uniform1f(U.COLD, s.cold);
    gl.uniform1f(U.WAVEX, s.wavex); gl.uniform1f(U.WAVES, s.waves); gl.uniform1f(U.FDIM, s.fdim);
    gl.uniform1f(U.FOXA, fox ? s.fox : 0);
    // A film whose camera moves gives the place of the fox with each frame: foxAt = { x, y, scale }.
    if (fox && s.foxAt) {
      gl.uniform2f(U.FOXO, s.foxAt.x, s.foxAt.y);
      gl.uniform2f(U.FOXSZ, fox.image.naturalWidth * s.foxAt.scale, fox.image.naturalHeight * s.foxAt.scale);
    }
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }
  return { draw, canvas: cv };
}
