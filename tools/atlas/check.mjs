// Godot의 현관 좌표를 기준으로 오프라인 지도에 표시되는 결과를 전수 비교한다.
import {execFileSync} from 'node:child_process'
import {readFileSync} from 'node:fs'
import {fileURLToPath} from 'node:url'
import {runInNewContext} from 'node:vm'
import assert from 'node:assert/strict'

const root = fileURLToPath(new URL('../../', import.meta.url))
const output = execFileSync(process.argv[2] || 'godot', [
  '--headless', '--path', 'game', '--script', '../tools/atlas/export.gd', '--', '--check'
], {cwd:root, encoding:'utf8'})
const doors = JSON.parse(output.split(/\r?\n/).find(line => line.startsWith('DOORS ')).slice(6))
const html = readFileSync(new URL('../../docs/art/atlas.html', import.meta.url), 'utf8')
const script = html.split('<script>')[1].split('</script>')[0]
const controls = {}
const document = {
  getElementById(id) {return controls[id] ??= {style:{}, setAttribute(){}}},
  addEventListener(){}
}
// 브라우저의 표시 결과 중 위치와 상세 설명만 비교한다.
const map = runInNewContext(script + `
  ;({show(c,k,h,n){city=c; filter=k; high=h; chosen=n; render()},
     towns:towns.length, names, id})
`, {document})
const seen = new Set()
let floors = 0, views = 0
for (let c=-1;c<map.towns;c++) {
  for (let k=-1;k<map.names.length;k++) for (const h of [true,false]) {
    map.show(c,k,h,0)
    assert.doesNotMatch(controls.map.innerHTML, /undefined|NaN/)
    views++
  }
}
for (const [town,number,kind,x,z,north,up] of doors) {
  const key = town+'/'+number
  assert(!seen.has(key), key)
  seen.add(key)
  map.show(town,-1,false,number)
  const detail = controls.read.innerHTML
  assert(detail.includes(map.names[kind]+' '+map.id(number)), key)
  assert(detail.includes('현관　X '+x+'　Z '+z+'　'+(north?'북향':'남향')), key)
  assert.equal(detail.includes('2층'), up, key)
  floors += Number(up)
}
map.show(-1,-1,false,0)
assert(controls.facts.textContent.includes(((seen.size+floors)*2).toLocaleString('ko-KR')))
console.log('atlas PASS',views,'views',seen.size,'doors',floors,'upper floors')
