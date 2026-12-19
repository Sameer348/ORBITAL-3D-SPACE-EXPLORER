// Bakes procedural planet surfaces and the sky into equirectangular textures once,
// so per-frame shading is a cheap texture lookup instead of live noise.
import * as THREE from 'three';
import { NOISE } from './glsl.js';

export const STYLE = { rocky: 0, venus: 1, earth: 2, mars: 3, gas: 4, ice: 5, pluto: 6, io: 7, europa: 8, titan: 9, ganymede: 10, callisto: 11, lava: 12 };

const BAKE_FRAG = /* glsl */ `
precision highp float;
${NOISE}
uniform int uStyle; uniform int uPass; uniform int uOct;
uniform float uSeed, uSea, uGrs, uSpot, uBright, uPink, uLights, uTint;
uniform vec3 c1, c2, c3;
varying vec2 vUv;
const float PI=3.14159265;
void main(){
  float phi=vUv.x*2.0*PI, th=(1.0-vUv.y)*PI;
  vec3 d=vec3(-cos(phi)*sin(th),cos(th),sin(phi)*sin(th));
  float lat=asin(clamp(d.y,-1.0,1.0)), alat=abs(lat)/(0.5*PI);
  vec3 p=d+vec3(uSeed*7.13,uSeed*3.71,uSeed*1.93);
  vec3 col=c1; float spec=0.0, h=0.5, lights=0.0, clouds=0.0;

  if(uStyle==0||uStyle==10||uStyle==11){
    float n=fbm(p*3.0,uOct);
    float cr=craters(p*4.0)+0.5*craters(p*9.0+3.0)+0.25*craters(p*21.0+7.0);
    h=0.5+0.22*n+0.3*cr;
    float maria=smoothstep(0.0,0.35,fbm(p*1.2+11.0,4));
    col=mix(c2,c1,maria*0.85)*(0.86+0.28*n)+0.06*cr;
    if(uStyle==10){
      float g=smoothstep(-0.1,0.25,fbm(p*1.5,4));
      float grooves=0.5+0.5*sin(dot(d,normalize(vec3(1.0,2.0,0.5)))*140.0+fbm(p*3.0,3)*9.0);
      col=mix(vec3(0.30,0.27,0.24)*(0.85+0.3*n),vec3(0.72,0.70,0.66)*(0.82+0.18*grooves),g)+0.05*cr;
    }
    if(uStyle==11){col=vec3(0.26,0.23,0.20)*(0.8+0.4*n)+vec3(0.55)*pow(max(cr,0.0),1.5);}
  } else if(uStyle==1){
    vec3 q=vec3(d.x*1.6,d.y*5.0,d.z*1.6)+uSeed;
    vec3 w=vec3(fbm(q,4),fbm(q+5.2,4),fbm(q+9.7,4));
    float v=fbm(q+w*1.4,uOct);
    col=mix(c1,c2,0.5+0.6*v); h=0.5;
  } else if(uStyle==2){
    float c=fbm(p*1.55,uOct)+0.18*ridged(p*3.2,4)-0.09;
    float e=c-uSea;
    float land=smoothstep(0.0,0.015,e);
    float moist=fbm(p*2.4+5.0,5);
    vec3 deep=vec3(0.010,0.045,0.14);
    vec3 shallow=vec3(0.04,0.24,0.36);
    vec3 ocean=mix(deep,shallow,smoothstep(-0.14,0.0,e));
    float dry=exp(-pow((alat-0.27)/0.11,2.0))*(0.7+0.7*moist);
    vec3 green=mix(vec3(0.07,0.20,0.05),vec3(0.20,0.28,0.10),smoothstep(-0.3,0.4,moist));
    vec3 ground=mix(green,vec3(0.66,0.53,0.33),smoothstep(0.35,0.75,dry));
    ground=mix(ground,vec3(0.34,0.32,0.24),smoothstep(0.55,0.75,alat));
    ground=mix(ground,vec3(0.36,0.31,0.26),smoothstep(0.16,0.3,e));
    ground=mix(ground,vec3(0.92,0.93,0.95),smoothstep(0.34,0.42,e));
    float ice=smoothstep(0.80,0.84,alat+0.06*fbm(p*4.0,4)+(1.0-land)*0.04);
    col=mix(ocean,ground,land);
    col=mix(col,vec3(0.90,0.94,0.98),ice);
    if(uTint>0.5) col=mix(col,col*c1*1.8,0.45);
    spec=(1.0-land)*(1.0-ice);
    h=land*clamp(e*1.6,0.0,1.0)*(1.0-ice*0.5);
    float coast=1.0-smoothstep(0.0,0.2,e);
    float town=step(0.9,hash3(floor(d*420.0)).x)*0.6;
    float city=pow(max(fbm(p*13.0+2.0,4)+0.25,0.0),2.2)*smoothstep(-0.1,0.4,fbm(p*2.6+9.0,3)+0.2)*(0.6+0.8*coast);
    lights=uLights*land*(1.0-ice)*(1.0-smoothstep(0.62,0.75,alat))*(1.0-smoothstep(0.5,0.8,dry))*clamp(city*1.6+town*0.5,0.0,1.0);
    vec3 q=p*1.4; vec3 w=vec3(fbm(q,3),fbm(q+4.0,3),fbm(q+8.0,3));
    float cf=fbm(p*2.6+w*0.9,uOct)+0.08*sin(alat*9.4+1.3);
    clouds=smoothstep(0.14,0.6,cf)*0.88;
  } else if(uStyle==3){
    float n=fbm(p*1.8,uOct);
    float cr=craters(p*5.0)*0.6+craters(p*12.0)*0.3;
    col=mix(vec3(0.66,0.33,0.17),vec3(0.32,0.17,0.10),smoothstep(-0.05,0.35,n));
    col=mix(col,vec3(0.78,0.52,0.32),smoothstep(0.2,0.6,fbm(p*4.0+3.0,4))*0.4);
    float valles=exp(-pow((lat+0.14+0.03*fbm(p*6.0,3))/0.018,2.0))*smoothstep(0.7,0.9,sin(phi+1.2)*0.5+0.5);
    col*=1.0-valles*0.5;
    float cap=smoothstep(0.86,0.9,alat+0.05*fbm(p*5.0,3));
    col=mix(col,vec3(0.95,0.92,0.90),cap);
    h=0.5+0.3*n+0.25*cr-valles*0.4;
  } else if(uStyle==4){
    float w=fbm(p*vec3(2.0,9.0,2.0),5)*0.06+fbm(p*7.0,uOct)*0.025;
    float y=d.y+w;
    float b=sin(y*30.0+sin(y*7.0)*2.0);
    float belts=smoothstep(0.1,0.9,sin(y*13.0+1.0));
    col=mix(mix(c2,c1,0.5+0.5*b),c3,belts*0.6);
    col*=0.72+0.28*(1.0-pow(abs(d.y),4.0));
    if(uGrs>0.5){
      float lat0=-0.384, lon0=1.0;
      float dl=atan(sin(phi-lon0),cos(phi-lon0))*cos(lat), dv=lat-lat0;
      float e=dl*dl/(0.2*0.2)+dv*dv/(0.1*0.1);
      float swirl=0.5+0.5*sin(sqrt(e)*9.0+atan(dv,dl)*2.0);
      col=mix(col,mix(vec3(0.70,0.30,0.18),vec3(0.85,0.50,0.32),swirl*0.5),1.0-smoothstep(0.55,1.0,e));
      col=mix(col,vec3(0.95,0.92,0.88),(1.0-smoothstep(0.8,1.4,e))*smoothstep(0.9,1.1,e)*0.5);
      float ovals=smoothstep(0.82,0.9,snoise(vec3(phi*3.0,lat*30.0,uSeed)))*step(-0.75,lat)*step(lat,-0.55);
      col=mix(col,vec3(0.96,0.94,0.9),ovals*0.8);
    }
  } else if(uStyle==5){
    float t=fbm(vec3(d.x*2.0,d.y*14.0,d.z*2.0)+uSeed,4);
    col=mix(c1,c2,0.5+0.5*sin(d.y*9.0+t*0.8))*(0.92+0.1*t);
    if(uSpot>0.5){
      float lat0=-0.35, lon0=2.2;
      float dl=atan(sin(phi-lon0),cos(phi-lon0))*cos(lat), dv=lat-lat0;
      float e=dl*dl/(0.16*0.16)+dv*dv/(0.08*0.08);
      col=mix(col,c1*0.45,1.0-smoothstep(0.5,1.0,e));
      float streak=smoothstep(0.55,0.85,fbm(vec3(d.x*3.0,d.y*40.0,d.z*3.0),4))*exp(-pow((lat+0.2)/0.12,2.0));
      col=mix(col,vec3(0.92,0.95,1.0),streak*0.7);
    }
  } else if(uStyle==6){
    float n=fbm(p*2.2,uOct);
    col=mix(vec3(0.80,0.68,0.54),vec3(0.62,0.48,0.36),smoothstep(-0.2,0.4,n));
    float dark=smoothstep(0.0,0.4,fbm(p*1.5+2.0,4)+0.2)*exp(-pow(lat/0.38,2.0));
    col=mix(col,vec3(0.30,0.16,0.11),dark*0.85);
    vec3 hc1=normalize(vec3(-0.5,0.25,0.82)), hc2=normalize(vec3(-0.15,0.22,0.96));
    float heart=max(1.0-smoothstep(0.30,0.42,length(d-hc1)),1.0-smoothstep(0.22,0.33,length(d-hc2)));
    col=mix(col,vec3(0.96,0.93,0.88),heart*0.92);
    h=0.5+0.25*n+0.15*craters(p*6.0)*(1.0-heart);
  } else if(uStyle==7){
    float n=fbm(p*3.0,uOct);
    col=mix(vec3(0.93,0.86,0.42),vec3(0.86,0.58,0.22),smoothstep(-0.2,0.4,n));
    col=mix(col,vec3(0.96,0.95,0.86),smoothstep(0.3,0.6,fbm(p*5.0+2.0,4)));
    float s=fbm(p*10.0+4.0,4);
    col=mix(col,vec3(0.72,0.28,0.12),smoothstep(0.3,0.42,s)*0.6);
    col=mix(col,vec3(0.10,0.07,0.05),smoothstep(0.45,0.52,s));
    h=0.5+0.2*n;
  } else if(uStyle==8){
    vec3 base=uPink>0.5?vec3(0.86,0.76,0.72):(uBright>0.5?vec3(0.96,0.97,0.98):vec3(0.86,0.82,0.74));
    if(uTint>0.5) base=c1;
    float n=fbm(p*3.0,uOct);
    col=base*(0.9+0.15*n);
    float l1=1.0-smoothstep(0.0,0.03,abs(snoise(p*2.5)));
    float l2=1.0-smoothstep(0.0,0.02,abs(snoise(p*5.0+7.0)));
    vec3 lineCol=uBright>0.5?base*0.85:vec3(0.55,0.33,0.22);
    col=mix(col,lineCol,max(l1,l2*0.7)*(uBright>0.5?0.4:0.8));
    if(uPink>0.5) col*=0.9+0.2*craters(p*14.0);
    h=0.5+0.1*n+0.2*l1;
  } else if(uStyle==9){
    float t=fbm(vec3(d.x*2.0,d.y*6.0,d.z*2.0)+uSeed,4);
    col=mix(vec3(0.82,0.52,0.20),vec3(0.92,0.66,0.30),0.5+0.5*t);
  } else if(uStyle==12){
    float n=fbm(p*2.5,uOct);
    float cracks=1.0-smoothstep(0.0,0.06,abs(snoise(p*4.0))*(0.6+n));
    col=mix(vec3(0.07,0.05,0.05),vec3(0.18,0.12,0.10),n*0.5+0.5);
    lights=clamp(cracks+smoothstep(0.35,0.6,fbm(p*1.5,4)),0.0,1.0);
    col=mix(col,c1*0.6,lights*0.5);
    h=0.5+0.3*n-lights*0.3;
  }
  gl_FragColor=uPass==0?vec4(clamp(col,0.0,1.0),spec):vec4(clamp(h,0.0,1.0),lights,clouds,1.0);
}`;

const SKY_FRAG = /* glsl */ `
precision highp float;
${NOISE}
varying vec2 vUv;
uniform int uOct;
const float PI=3.14159265;
void main(){
  float phi=vUv.x*2.0*PI, th=(1.0-vUv.y)*PI;
  vec3 d=vec3(-cos(phi)*sin(th),cos(th),sin(phi)*sin(th));
  vec3 gn=normalize(vec3(0.35,0.86,0.37));
  float g=dot(d,gn);
  vec3 gc=normalize(cross(gn,vec3(0.0,0.0,1.0)));
  float core=pow(max(dot(d,gc),0.0),5.0);
  float band=exp(-g*g*16.0)*(0.55+0.7*fbm(d*4.0,uOct));
  float dust=smoothstep(0.05,0.45,fbm(d*7.0+3.0,uOct))*exp(-g*g*70.0);
  vec3 col=vec3(0.55,0.58,0.72)*band*0.2+vec3(0.95,0.72,0.45)*core*band*0.32;
  col*=1.0-0.75*dust;
  float n1=smoothstep(0.25,0.95,fbm(d*2.0+11.0,uOct)), n2=smoothstep(0.3,0.95,fbm(d*2.6+23.0,uOct)), n3=smoothstep(0.4,1.0,fbm(d*3.1+37.0,uOct));
  col+=vec3(0.42,0.14,0.58)*n1*0.11+vec3(0.06,0.32,0.46)*n2*0.09+vec3(0.60,0.22,0.16)*n3*0.06;
  vec3 cell=floor(d*900.0);
  vec3 r=hash3(cell);
  col+=vec3(0.8,0.85,1.0)*step(0.996,r.x)*r.y*0.6*(1.0+band*3.0);
  vec3 r2=hash3(floor(d*2400.0)+5.0);
  col+=vec3(0.7)*step(0.9985,r2.x)*r2.y*0.35;
  gl_FragColor=vec4(col,1.0);
}`;

const VERT = 'varying vec2 vUv; void main(){ vUv=uv; gl_Position=vec4(position.xy,0.0,1.0); }';

let quad, cam, scene;
function render(renderer, material, w, h, mipmaps = true) {
  if (!quad) {
    quad = new THREE.Mesh(new THREE.PlaneGeometry(2, 2));
    quad.frustumCulled = false;
    cam = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1);
    scene = new THREE.Scene();
    scene.add(quad);
  }
  quad.material = material;
  const rt = new THREE.WebGLRenderTarget(w, h, {
    generateMipmaps: mipmaps, minFilter: mipmaps ? THREE.LinearMipmapLinearFilter : THREE.LinearFilter,
    magFilter: THREE.LinearFilter, wrapS: THREE.RepeatWrapping, depthBuffer: false,
  });
  rt.texture.wrapS = THREE.RepeatWrapping;
  rt.texture.anisotropy = Math.min(8, renderer.capabilities.getMaxAnisotropy());
  const prev = renderer.getRenderTarget();
  renderer.setRenderTarget(rt);
  renderer.render(scene, cam);
  renderer.setRenderTarget(prev);
  return rt;
}

const bakeMat = new THREE.ShaderMaterial({
  vertexShader: VERT, fragmentShader: BAKE_FRAG, depthTest: false, depthWrite: false,
  uniforms: {
    uStyle: { value: 0 }, uPass: { value: 0 }, uOct: { value: 6 }, uSeed: { value: 0 }, uSea: { value: 0.12 },
    uGrs: { value: 0 }, uSpot: { value: 0 }, uBright: { value: 0 }, uPink: { value: 0 }, uLights: { value: 0 }, uTint: { value: 0 },
    c1: { value: new THREE.Color() }, c2: { value: new THREE.Color() }, c3: { value: new THREE.Color() },
  },
});

const v3 = (a, fb) => new THREE.Color().setRGB(...(a || fb));

// vis: appearance spec from bodies.json or the creator. Returns {map, aux, targets}.
export function bakeSurface(renderer, vis, width, octaves) {
  const u = bakeMat.uniforms;
  u.uStyle.value = STYLE[vis.style] ?? 0;
  u.uSeed.value = vis.seed ?? 1;
  u.uSea.value = vis.sea ?? 0.12;
  u.uTint.value = vis.tint ? 1 : 0;
  u.uGrs.value = vis.grs ? 1 : 0; u.uSpot.value = vis.spot ? 1 : 0;
  u.uBright.value = vis.bright ? 1 : 0; u.uPink.value = vis.pink ? 1 : 0;
  u.uLights.value = vis.night ? 1 : 0;
  u.c1.value.copy(v3(vis.c1, [0.5, 0.5, 0.5])); u.c2.value.copy(v3(vis.c2, [0.7, 0.7, 0.7])); u.c3.value.copy(v3(vis.c3, [0.4, 0.4, 0.4]));
  u.uOct.value = octaves;
  u.uPass.value = 0;
  const a = render(renderer, bakeMat, width, width / 2);
  u.uPass.value = 1;
  const b = render(renderer, bakeMat, width / 2, width / 4);
  return { map: a.texture, aux: b.texture, targets: [a, b] };
}

export function bakeSky(renderer, width, octaves) {
  const m = new THREE.ShaderMaterial({ vertexShader: VERT, fragmentShader: SKY_FRAG, uniforms: { uOct: { value: octaves } }, depthTest: false });
  const rt = render(renderer, m, width, width / 2, false);
  m.dispose();
  return rt;
}
