"""Offline integrity check of every map directory entry, triangle, object ID and boundary link."""
from pathlib import Path
import argparse, hashlib, json, struct, zlib


def cells(root, manifest, band):
    for name, sha in manifest['sha256'].items():
        blob=(root/name).read_bytes()
        assert hashlib.sha256(blob).hexdigest()==sha, name
        magic,n=struct.unpack_from('<4sI',blob)
        assert magic==b'KR01'
        pos=8+16*n
        prev=-1
        for k,offset,size,rawlen in struct.iter_unpack('<4I',blob[8:pos]):
            assert prev<k and k//(band*4096)==int(name[-8:-6]),(name,k)
            assert offset==pos
            pos+=size
            prev=k
            buf=zlib.decompress(blob[offset:pos])
            assert len(buf)==rawlen
            yield k,buf
        assert pos==len(blob)


def audit(root):
    meta=json.loads((root/'dataset.json').read_text())
    roads,buildings,keys=set(),set(),set()
    footprints=holes=0
    for key,buf in cells(root,meta,128):
        keys.add(key)
        i=0
        while i<len(buf):
            kind,flags,dim,n,aux,osm=struct.unpack_from('<BBHHHq',buf,i)
            assert dim and n>=2 and osm
            i+=16+4*n
            if kind<16:
                assert 1<=kind<=10 and osm>0 and aux<600
                roads.add(osm)
            else:
                assert 16<=kind<=20 and 0<=flags<=2 and aux>0
                rings=struct.unpack_from(f'<{aux}H',buf,i)
                assert rings[-1]==n and min(b-a for a,b in zip((0,)+rings,rings))>=3
                i+=aux*2
                count=struct.unpack_from('<I',buf,i)[0]
                i+=4
                assert count>0 and count%3==0
                assert max(struct.unpack_from(f'<{count}H',buf,i))<n
                i+=count*2
                holes+=aux-1
                footprints+=1
                buildings.add(osm)
        assert i==len(buf)
    links=json.loads((root/'links.json').read_text())
    assert all(k in keys for refs in links.values() for k in refs)
    stats=dict(cells=len(keys),buildings=len(buildings),roads=len(roads),footprints=footprints,holes=holes,multiref_cells=len(links))
    assert all(meta['stats'][k]==v for k,v in stats.items())
    print(stats,flush=True)


if __name__=='__main__':
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument('output',type=Path)
    cli.add_argument('--skip-land',action='store_true')
    args=cli.parse_args()
    audit(args.output)
    names=json.loads((args.output/'names.json').read_text())
    named=set()
    for key,buf in cells(args.output,names,128):
        named.update(json.loads(buf))
    assert len(named)==names['named']
    print('named',len(named),flush=True)
    if not args.skip_land:
        meta=json.loads((args.output/'land.json').read_text())
        n=0
        for key,buf in cells(args.output,meta,32):
            assert len(buf)==1024**2 and buf.translate(bytes([0]*9+[1]*247)).find(b'\1')==-1
            n+=1
        print('land',n)
