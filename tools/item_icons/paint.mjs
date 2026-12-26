// 128 단위의 원화를 한 칸 256px로 굽는다. 굵은 외곽과 상단 조명은 작은 가방에서도 남긴다.
export const ink='1d2935', white='fff7dc', red='d83932', blue='247799', dark='263644',
  grey='7f9199', olive='677844', cyan='44d4cc', gold='ffbe44', paper='f4e7cc';
const gradients = new Map();
const hex = c => c==='none'||c.startsWith('url(') ? c : '#'+c;
export function shade(c, amount) {
  return c.match(/../g).map(h=>{
    const n=parseInt(h,16);
    return Math.round(n+(amount>0?255-n:n)*amount).toString(16).padStart(2,'0');
  }).join('');
}
export function grad(c, tube=false) {
  const id=(tube?'tube':'face')+c;
  if(!gradients.has(id)){
    const stops=tube?[[0,-.22],[.12,.02],[.27,.32],[.44,.09],[.64,0],[.91,-.34],[1,-.17]]:
      [[0,.35],[.28,.08],[.56,0],[1,-.33]];
    gradients.set(id,'<linearGradient id="'+id+'" x2="'+(tube?100:52)+'%" y2="'+(tube?0:100)+'%">'+
      stops.map(([off,a])=>'<stop offset="'+off+'" stop-color="#'+shade(c,a)+'"/>').join('')+'</linearGradient>');
  }
  return 'url(#'+id+')';
}
export const defs=()=>'<defs>'+[...gradients.values()].join('')+'</defs>';
const finish=(c,stroke,w)=>' fill="'+hex(c)+'" stroke="'+hex(stroke)+'" stroke-width="'+w+'"/>';
export const path=(d,c,s='none',w=2.4)=>'<path d="'+d+'"'+finish(c,s,w);
export const line=(d,c=ink,w=2)=>path(d,'none',c,w);
export const rect=(x,y,w,h,r,c,s='none',t=2.4)=>'<rect x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" rx="'+r+'"'+finish(c,s,t);
export const oval=(x,y,rx,ry,c,s='none',w=2.4)=>'<ellipse cx="'+x+'" cy="'+y+'" rx="'+rx+'" ry="'+ry+'"'+finish(c,s,w);
export const dot=(x,y,r,c,s='none',w=2)=>oval(x,y,r,r,c,s,w);
export const group=(a,g)=>'<g '+a+'>'+g+'</g>';
export const transform=(t,g)=>group('transform="'+t+'"',g);
export const turn=(a,g,x=64,y=64)=>transform('rotate('+[a,x,y].join(' ')+')',g);
export const place=(x,y,scale,g)=>transform('translate('+x+' '+y+') scale('+scale+') translate(-64 -64)',g);
export const fade=(a,g)=>group('opacity="'+a+'"',g);
export const mirror=g=>g+transform('translate(128 0) scale(-1 1)',g);
export const times=(n,f)=>Array.from({length:n},(_,i)=>f(i)).join('');
export const text=(x,y,str,size,c=white)=>'<text x="'+x+'" y="'+y+'" text-anchor="middle" font-family="Noto Sans CJK KR" font-weight="900" font-size="'+size+'" fill="#'+c+'">'+str+'</text>';
export const cross=(x,y,r,c=red)=>rect(x-r,y-r*.36,r*2,r*.72,1,c)+rect(x-r*.36,y-r,r*.72,r*2,1,c);
export const gleam=d=>fade(.65,line(d,'ffffff',2.6));
export const stud=(x,y,r=3)=>dot(x,y,r,'a3b2b8',ink,1.1)+line('M'+(x-r*.5)+' '+(y+r*.5)+'l'+r+' -'+r,dark,1);
export const leaf=(x,y,angle=0)=>turn(angle,path('M'+x+' '+y+'q-2 -13 18 -14q-4 15 -18 14','66a644','245c43',1.6)+line('M'+x+' '+y+'l11 -9','c2e56d',1.4),x,y);
export const drop=(x,y,r,c=blue)=>place(x,y,r/21,path('M64 36C54 53 44 62 44 73A20 20 0 1 0 84 73Q84 64 64 36',grad(c))+line('M55 66q-5 9 1 14','d2fcff',4));
export const bolt=(x,y,r,c=gold)=>place(x,y,r/20,path('M64 37L44 68H61L55 92L85 56H68L76 37Z',c));
