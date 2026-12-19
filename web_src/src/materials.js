import * as THREE from 'three';
import { NOISE, LOGV_PARS, LOGV, LOGF_PARS, LOGF } from './glsl.js';

const OUT = '\n#include <tonemapping_fragment>\n#include <colorspace_fragment>\n';
export const MAX_LIGHTS = 4;

// One shared light rig: every planet material reads the same uniform objects.
export const lights = {
  pos: { value: Array.from({ length: MAX_LIGHTS }, () => new THREE.Vector3()) },
  col: { value: Array.from({ length: MAX_LIGHTS }, () => new THREE.Color(1, 1, 1)) },
  n: { value: 1 },
};
export const time = { value: 0 };

const PLANET_VERT = /* glsl */ `
${LOGV_PARS}
varying vec2 vUv; varying vec3 vN, vE, vNo, vW;
void main(){
  vUv=uv;
  float ph=uv.x*6.2831853;
  vN=normalize(mat3(modelMatrix)*normal);
  vE=normalize(mat3(modelMatrix)*vec3(sin(ph),0.0,cos(ph)));
  vNo=normalize(cross(vN,vE));
  vec4 wp=modelMatrix*vec4(position,1.0); vW=wp.xyz;
  gl_Position=projectionMatrix*viewMatrix*wp;
  ${LOGV}
}`;

const PLANET_FRAG = /* glsl */ `
${LOGF_PARS}
uniform sampler2D map, aux, ringTex;
uniform vec3 lPos[${MAX_LIGHTS}]; uniform vec3 lCol[${MAX_LIGHTS}]; uniform int lN;
uniform float uBump, uAuxW, uClouds, uCloudOff, uSpec, uShear, uTime, uAmbient;
uniform vec3 uAtmo; uniform float uAtmoK;
uniform vec3 uEmit; uniform float uEmitAlways, uEmitK;
uniform float uRing, uRingIn, uRingOut; uniform vec3 uRingN, uRingC;
uniform vec3 uOcc; uniform float uOccR;
varying vec2 vUv; varying vec3 vN, vE, vNo, vW;
float ringShadow(vec3 P, vec3 L){
  if(uRing<0.5) return 1.0;
  float den=dot(L,uRingN); if(abs(den)<1e-4) return 1.0;
  float t=dot(uRingC-P,uRingN)/den; if(t<0.0) return 1.0;
  float x=(length(P+L*t-uRingC)-uRingIn)/(uRingOut-uRingIn);
  if(x<0.0||x>1.0) return 1.0;
  return 1.0-texture2D(ringTex,vec2(x,0.5)).a*0.85;
}
// Eclipse by one nearby body (a moon or the parent planet), soft-edged.
float occlusion(vec3 P, vec3 L){
  if(uOccR<=0.0) return 1.0;
  vec3 oc=uOcc-P; float b=dot(oc,L); if(b<0.0) return 1.0;
  float d=sqrt(max(dot(oc,oc)-b*b,0.0));
  return mix(0.08,1.0,smoothstep(uOccR*0.85,uOccR*1.15,d));
}
void main(){
  ${LOGF}
  vec2 uv=vUv;
  if(uShear>0.0) uv.x+=uTime*uShear*(0.6+0.4*sin(uv.y*48.0));
  vec4 tex=texture2D(map,uv);
  vec3 alb=pow(tex.rgb,vec3(2.2));
  vec3 Ng=normalize(vN), N=Ng;
  if(uBump>0.0){
    float tx=1.0/uAuxW;
    float h0=texture2D(aux,uv).r, hu=texture2D(aux,uv+vec2(tx,0.0)).r, hv=texture2D(aux,uv+vec2(0.0,tx*2.0)).r;
    N=normalize(Ng-uBump*((hu-h0)*normalize(vE)+(hv-h0)*normalize(vNo)));
  }
  float cl=0.0, cls=0.0;
  if(uClouds>0.5){
    cl=texture2D(aux,uv+vec2(uCloudOff,0.0)).b;
    cls=texture2D(aux,uv+vec2(uCloudOff+0.0025,0.0015)).b;
  }
  vec3 V=normalize(cameraPosition-vW);
  vec3 col=vec3(0.0); float day=-1.0;
  for(int i=0;i<${MAX_LIGHTS};i++){
    if(i>=lN) break;
    vec3 L=normalize(lPos[i]-vW);
    float ng=dot(Ng,L);
    float vis=ringShadow(vW,L)*occlusion(vW,L);
    float diff=max(dot(N,L),0.0)*smoothstep(-0.08,0.12,ng);
    vec3 surf=alb*diff*(1.0-cls*0.45);
    if(uSpec>0.0){
      vec3 H=normalize(L+V);
      surf+=vec3(1.0,0.95,0.85)*pow(max(dot(Ng,H),0.0),70.0)*tex.a*uSpec*0.55*smoothstep(0.0,0.2,ng);
    }
    vec3 cloudCol=vec3(0.96)*max(ng+0.08,0.0);
    surf=mix(surf,cloudCol,cl);
    float term=exp(-pow(ng/0.14,2.0))*uAtmoK;
    surf*=mix(vec3(1.0),vec3(1.0,0.58,0.38),clamp(term*0.6,0.0,0.6));
    col+=surf*lCol[i]*vis;
    day=max(day,ng);
  }
  col+=alb*uAmbient;
  float em=texture2D(aux,uv).g*uEmitK;
  float night=uEmitAlways>0.5?1.0:1.0-smoothstep(-0.18,0.06,day);
  col+=uEmit*em*night*(1.0-cl*0.85);
  float fres=pow(1.0-max(dot(Ng,V),0.0),3.0);
  col+=uAtmo*fres*uAtmoK*smoothstep(-0.25,0.45,day)*1.4;
  gl_FragColor=vec4(col,1.0);
  ${OUT}
}`;

export function planetMaterial(surface, opts = {}) {
  return new THREE.ShaderMaterial({
    vertexShader: PLANET_VERT, fragmentShader: PLANET_FRAG,
    uniforms: {
      map: { value: surface.map }, aux: { value: surface.aux }, ringTex: { value: opts.ringTex || null },
      lPos: lights.pos, lCol: lights.col, lN: lights.n, uTime: time,
      uBump: { value: opts.bump ?? 0 }, uAuxW: { value: surface.aux.image.width },
      uClouds: { value: opts.clouds ? 1 : 0 }, uCloudOff: { value: 0 }, uSpec: { value: opts.spec ?? 0 },
      uShear: { value: opts.shear ?? 0 }, uAmbient: { value: opts.ambient ?? 0.012 },
      uAtmo: { value: new THREE.Color(...(opts.atmo || [0, 0, 0])) }, uAtmoK: { value: opts.atmo ? (opts.atmoK ?? 0.6) : 0 },
      uEmit: { value: new THREE.Color(...(opts.emit || [1.0, 0.72, 0.38])) }, uEmitAlways: { value: opts.emitAlways ? 1 : 0 }, uEmitK: { value: opts.emitK ?? 0 },
      uRing: { value: 0 }, uRingIn: { value: 0 }, uRingOut: { value: 0 }, uRingN: { value: new THREE.Vector3() }, uRingC: { value: new THREE.Vector3() },
      uOcc: { value: new THREE.Vector3() }, uOccR: { value: 0 },
    },
  });
}

// Limb glow shell: bright on the sunlit limb, fading across the terminator.
export function atmosphereMaterial(color, strength = 1) {
  return new THREE.ShaderMaterial({
    vertexShader: `${LOGV_PARS} varying vec3 vN, vW, vNv; void main(){ vN=normalize(mat3(modelMatrix)*normal); vNv=normalize(normalMatrix*normal); vec4 wp=modelMatrix*vec4(position,1.0); vW=wp.xyz; gl_Position=projectionMatrix*viewMatrix*wp; ${LOGV} }`,
    fragmentShader: `${LOGF_PARS} uniform vec3 uC; uniform float uK; uniform vec3 lPos[${MAX_LIGHTS}]; uniform int lN; varying vec3 vN, vW, vNv;
      void main(){ ${LOGF}
        float i=pow(clamp(0.78-dot(vNv,vec3(0.0,0.0,1.0)),0.0,1.0),3.2);
        float lit=0.0; for(int k=0;k<${MAX_LIGHTS};k++){ if(k>=lN) break; lit=max(lit,smoothstep(-0.35,0.55,dot(normalize(vN),normalize(lPos[k]-vW)))); }
        gl_FragColor=vec4(uC*i*lit*uK*2.2,1.0); ${OUT} }`,
    uniforms: { uC: { value: new THREE.Color(...color) }, uK: { value: strength }, lPos: lights.pos, lN: lights.n },
    side: THREE.BackSide, blending: THREE.AdditiveBlending, transparent: true, depthWrite: false,
  });
}

// Radial ring profile as a 1-D texture (alpha = optical depth).
export function ringTexture(kind) {
  const W = 1024, data = new Uint8Array(W * 4);
  let seed = 7;
  const rnd = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
  for (let i = 0; i < W; i++) {
    const r = 1.24 + (i / (W - 1)) * (2.27 - 1.24);
    let a = 0, c = [0.78, 0.70, 0.58];
    if (kind === 'saturn') {
      if (r < 1.53) { a = 0.18 + 0.08 * Math.sin(r * 140); c = [0.55, 0.50, 0.45]; }
      else if (r < 1.95) { a = 0.80 + 0.15 * Math.sin(r * 90); c = [0.88, 0.80, 0.66]; }
      else if (r < 2.03) { a = 0.06; }
      else if (Math.abs(r - 2.214) < 0.006) { a = 0.05; }
      else { a = 0.55 + 0.12 * Math.sin(r * 120); c = [0.80, 0.74, 0.64]; }
      a *= 0.85 + 0.3 * rnd();
    } else {
      const x = i / W;
      for (const p of [0.05, 0.22, 0.38, 0.55, 0.93]) a += Math.exp(-(((x - p) / 0.006) ** 2)) * 0.5;
      c = [0.55, 0.6, 0.65];
    }
    const edge = Math.min(i, W - 1 - i) < 6 ? Math.min(i, W - 1 - i) / 6 : 1;
    data.set([c[0] * 255, c[1] * 255, c[2] * 255, Math.min(1, a) * edge * 255], i * 4);
  }
  const t = new THREE.DataTexture(data, W, 1);
  t.magFilter = THREE.LinearFilter; t.minFilter = THREE.LinearFilter; t.needsUpdate = true;
  return t;
}

export function ringMaterial(tex, inner, outer) {
  return new THREE.ShaderMaterial({
    vertexShader: `${LOGV_PARS} varying float vR; varying vec3 vW, vN; void main(){ vR=length(position.xy); vN=normalize(mat3(modelMatrix)*vec3(0.0,0.0,1.0)); vec4 wp=modelMatrix*vec4(position,1.0); vW=wp.xyz; gl_Position=projectionMatrix*viewMatrix*wp; ${LOGV} }`,
    fragmentShader: `${LOGF_PARS} uniform sampler2D tex; uniform float uIn, uOut, uPR; uniform vec3 uPC; uniform vec3 lPos[${MAX_LIGHTS}]; uniform vec3 lCol[${MAX_LIGHTS}]; uniform int lN; varying float vR; varying vec3 vW, vN;
      void main(){ ${LOGF}
        vec4 t=texture2D(tex,vec2((vR-uIn)/(uOut-uIn),0.5));
        vec3 V=normalize(cameraPosition-vW); vec3 col=vec3(0.0);
        for(int k=0;k<${MAX_LIGHTS};k++){ if(k>=lN) break;
          vec3 L=normalize(lPos[k]-vW);
          float side=dot(vN,L)*dot(vN,V)>0.0?1.0:0.18+0.6*(1.0-t.a);
          vec3 oc=uPC-vW; float b=dot(oc,L); float d=sqrt(max(dot(oc,oc)-b*b,0.0));
          float sh=b>0.0?smoothstep(uPR*0.96,uPR*1.04,d):1.0;
          col+=pow(t.rgb,vec3(2.2))*lCol[k]*side*sh*(0.35+0.65*abs(dot(vN,L)));
        }
        gl_FragColor=vec4(col,t.a); ${OUT} }`,
    uniforms: { tex: { value: tex }, uIn: { value: inner }, uOut: { value: outer }, uPR: { value: 1 }, uPC: { value: new THREE.Vector3() }, lPos: lights.pos, lCol: lights.col, lN: lights.n },
    side: THREE.DoubleSide, transparent: true, depthWrite: false,
  });
}

export function sunMaterial() {
  return new THREE.ShaderMaterial({
    vertexShader: `${LOGV_PARS} varying vec3 vP, vN, vW; void main(){ vP=normalize(position); vN=normalize(mat3(modelMatrix)*normal); vec4 wp=modelMatrix*vec4(position,1.0); vW=wp.xyz; gl_Position=projectionMatrix*viewMatrix*wp; ${LOGV} }`,
    fragmentShader: `${LOGF_PARS} ${NOISE} uniform float uTime; uniform vec3 uTint; varying vec3 vP, vN, vW;
      void main(){ ${LOGF}
        float t=uTime*0.04;
        float big=fbm(vP*3.0+vec3(0.0,t,t*0.5),4);
        float gran=snoise(vP*38.0+vec3(t*3.0))*0.5+snoise(vP*80.0-vec3(t*4.0))*0.25;
        float spots=smoothstep(0.55,0.7,fbm(vP*2.2+vec3(t*0.2,0.0,7.0),3));
        vec3 col=mix(vec3(0.95,0.22,0.02),vec3(1.0,0.66,0.2),clamp(0.5+0.55*big+0.35*gran,0.0,1.0));
        col*=1.0-spots*0.7;
        float mu=max(dot(normalize(vN),normalize(cameraPosition-vW)),0.0);
        col*=0.45+0.55*pow(mu,0.45);
        gl_FragColor=vec4(col*uTint*1.25,1.0); ${OUT} }`,
    uniforms: { uTime: time, uTint: { value: new THREE.Color(1, 1, 1) } },
  });
}

// Camera-facing corona with slowly turning streamers.
export function coronaMaterial(color = [1.0, 0.62, 0.25], k = 1) {
  return new THREE.ShaderMaterial({
    vertexShader: `${LOGV_PARS} varying vec2 vUv; void main(){ vUv=uv-0.5; vec4 mv=modelViewMatrix*vec4(0.0,0.0,0.0,1.0); vec2 s=vec2(length(modelMatrix[0].xyz),length(modelMatrix[1].xyz)); mv.xy+=position.xy*s; gl_Position=projectionMatrix*mv; ${LOGV} }`,
    fragmentShader: `${LOGF_PARS} ${NOISE} uniform float uTime, uK; uniform vec3 uC; varying vec2 vUv;
      void main(){ ${LOGF}
        float r=length(vUv)*2.0; float a=atan(vUv.y,vUv.x);
        float rays=0.6+0.4*snoise(vec3(cos(a)*2.5,sin(a)*2.5,uTime*0.05))+0.25*snoise(vec3(cos(a)*9.0,sin(a)*9.0,uTime*0.08));
        float g=pow(max(1.0-r,0.0),2.6)*(0.55+0.45*rays)+pow(max(1.0-r,0.0),9.0)*1.5;
        gl_FragColor=vec4(uC*g*uK,1.0); ${OUT} }`,
    uniforms: { uTime: time, uK: { value: k }, uC: { value: new THREE.Color(...color) } },
    transparent: true, blending: THREE.AdditiveBlending, depthWrite: false,
  });
}

// Round, twinkling points (stars, ring ice, galaxies, comet tails).
export function pointsMaterial({ twinkle = 0, sizeAtten = false, opacity = 1, fadeNear = 0 } = {}) {
  return new THREE.ShaderMaterial({
    vertexShader: `${LOGV_PARS} attribute vec3 aColor; attribute float aSize; uniform float uTime, uPR, uTw, uAtten, uFadeNear; varying vec3 vC; varying float vA;
      void main(){ vC=aColor; vec4 mv=modelViewMatrix*vec4(position,1.0); gl_Position=projectionMatrix*mv;
        float tw=1.0+uTw*0.35*sin(uTime*(1.5+fract(aSize*13.7)*4.0)+position.x*0.37);
        float s=aSize*uPR*tw; if(uAtten>0.0) s*=uAtten/max(-mv.z,0.001);
        vA=uFadeNear>0.0?smoothstep(uFadeNear,uFadeNear*0.25,-mv.z):1.0;
        gl_PointSize=clamp(s,0.0,64.0); ${LOGV} }`,
    fragmentShader: `${LOGF_PARS} uniform float uOp; varying vec3 vC; varying float vA; void main(){ ${LOGF} vec2 c=gl_PointCoord-0.5; float d=length(c); float a=smoothstep(0.5,0.0,d); a*=a; gl_FragColor=vec4(vC*a*uOp*vA,1.0); ${OUT} }`,
    uniforms: { uTime: time, uPR: { value: 1 }, uTw: { value: twinkle }, uAtten: { value: sizeAtten ? 300 : 0 }, uOp: { value: opacity }, uFadeNear: { value: fadeNear } },
    transparent: true, blending: THREE.AdditiveBlending, depthWrite: false,
  });
}

// Generic flat glow billboard (impact flashes, black-hole photon ring, comet coma).
export function glowMaterial(color, k = 1, ring = 0) {
  return new THREE.ShaderMaterial({
    vertexShader: `${LOGV_PARS} varying vec2 vUv; void main(){ vUv=uv-0.5; vec4 mv=modelViewMatrix*vec4(0.0,0.0,0.0,1.0); vec2 s=vec2(length(modelMatrix[0].xyz),length(modelMatrix[1].xyz)); mv.xy+=position.xy*s; gl_Position=projectionMatrix*mv; ${LOGV} }`,
    fragmentShader: `${LOGF_PARS} uniform vec3 uC; uniform float uK, uRing; varying vec2 vUv; void main(){ ${LOGF} float r=length(vUv)*2.0;
      float g=uRing>0.0?exp(-pow((r-uRing)/0.03,2.0))*step(uRing*0.9,r)+exp(-pow((r-uRing)/0.12,2.0))*0.15*step(uRing,r):pow(max(1.0-r,0.0),3.0);
      gl_FragColor=vec4(uC*g*uK,1.0); ${OUT} }`,
    uniforms: { uC: { value: new THREE.Color(...color) }, uK: { value: k }, uRing: { value: ring } },
    transparent: true, blending: THREE.AdditiveBlending, depthWrite: false,
  });
}

export function accretionMaterial() {
  return new THREE.ShaderMaterial({
    vertexShader: `${LOGV_PARS} varying vec2 vP; varying vec3 vW; void main(){ vP=position.xy; vec4 wp=modelMatrix*vec4(position,1.0); vW=wp.xyz; gl_Position=projectionMatrix*viewMatrix*wp; ${LOGV} }`,
    fragmentShader: `${LOGF_PARS} ${NOISE} uniform float uTime, uIn, uOut; varying vec2 vP; varying vec3 vW;
      void main(){ ${LOGF}
        float r=length(vP); float x=(r-uIn)/(uOut-uIn); float a=atan(vP.y,vP.x);
        float sw=a-uTime*1.5/sqrt(max(r,0.1)); float swirl=fbm(vec3(cos(sw)*1.5,sin(sw)*1.5,x*6.0),4);
        float dens=smoothstep(0.0,0.06,x)*smoothstep(1.0,0.4,x)*(0.55+0.6*swirl);
        vec3 hot=mix(vec3(1.0,0.95,0.85),vec3(1.0,0.45,0.12),smoothstep(0.0,0.5,x));
        hot=mix(hot,vec3(0.5,0.08,0.03),smoothstep(0.5,1.0,x));
        vec2 dir=normalize(vec2(-vP.y,vP.x));
        vec3 V=normalize(cameraPosition-vW);
        float doppler=1.0+0.7*dot(vec3(dir.x,0.0,dir.y),V);
        gl_FragColor=vec4(hot*dens*doppler*1.1,dens); ${OUT} }`,
    uniforms: { uTime: time, uIn: { value: 1 }, uOut: { value: 1 } },
    transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide,
  });
}
