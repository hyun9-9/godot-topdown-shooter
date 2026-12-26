// 저장소 루트에서 node tools/item_icons/build.mjs [--check]
import {execFileSync} from 'node:child_process';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {defs,place,transform} from './paint.mjs';
import {arms,gear} from './gear.mjs';
import {food,medicine} from './packages.mjs';
import {utility} from './utility.mjs';

const source='game/assets/items/', lab='lab/assets/items/';
const code=readFileSync(source+'icons.gd','utf8');
const rows=JSON.parse(code.match(/const ROWS := (\[[\s\S]*?\n\])/)[1].replace(/,\s*\]/g,']'));
const art={...arms,...gear,...food,...medicine,...utility};
const labels=(file,key)=>[...readFileSync('game/src/'+file,'utf8')
  .split('const '+key+' := {')[1].split('}')[0].matchAll(/"([^"]+)":/g)].map(m=>m[1]);
const ids=[...labels('neighborhood/inventory.gd','LABELS'), ...labels('ui/field_panel.gd','SUPPLIES'),'parcel'];
const cols=rows[0].length;
if(rows.some(r=>r.length!==cols)||new Set(ids).size!==ids.length) throw Error('아이템 표 규격 확인');
for(const list of [Object.keys(art),rows.flat()]){
  if(list.sort().join()!==ids.sort().join()) throw Error('그림 또는 좌표 누락 '+ids.filter(k=>!list.includes(k)));
}
const body=rows.map((row,y)=>row.map((id,x)=>transform('translate('+[x*128,y*128].join(' ')+')',
  place(64,64,.945,art[id]))).join('')).join('');
const svg='<svg xmlns="http://www.w3.org/2000/svg" width="'+cols*256+'" height="'+rows.length*256+
  '" viewBox="0 0 '+cols*128+' '+rows.length*128+'" stroke-linejoin="round" stroke-linecap="round">'+defs()+body+'</svg>';
const hash=data=>createHash('sha256').update(data).digest('hex');
const stamp='tools/item_icons/sheet.sha256';
const check=process.argv.includes('--check');
if(!check){
  execFileSync('inkscape',['--pipe','--export-type=png','--export-filename='+source+'sheet.png'],{input:svg});
  mkdirSync(lab,{recursive:true});
}
const signature=hash(svg)+'  source.svg\n'+hash(readFileSync(source+'sheet.png'))+'  sheet.png\n';
if(!check) writeFileSync(stamp,signature);
if(readFileSync(stamp,'utf8')!==signature) throw Error('원화나 배치가 바뀌었습니다. 다시 빌드하세요.');
for(const file of ['icons.gd','sheet.png']){
  const data=readFileSync(source+file);
  if(!check) writeFileSync(lab+file,data);
  if(!data.equals(readFileSync(lab+file))) throw Error('실험실과 본편 불일치 '+file);
}
console.log('아이템 '+(ids.length-2)+'종, 맨손과 예비 상자 그림 일치');
