"""Index public Korean road and building names by their signed source object ID."""
from pathlib import Path
import argparse, hashlib, json, struct, zlib
import osmium as osm
from verify import cells


def names(pbf):
    src=(osm.FileProcessor(str(pbf)).with_filter(osm.filter.EntityFilter(osm.osm.WAY|osm.osm.RELATION))
         .with_filter(osm.filter.KeyFilter('highway','building'))
         .with_filter(osm.filter.KeyFilter('name:ko','name')))
    result={}
    for obj in src:
        name=obj.tags.get('name:ko') or obj.tags.get('name')
        if not name or len(name)>120:continue
        key=obj.id if obj.is_way() else -obj.id
        result[key]=name
    print('source',len(result),flush=True)
    return result


def write(root,lookup):
    manifest=json.loads((root/'dataset.json').read_text())
    seen=set()
    groups={}
    for key,buf in cells(root,manifest,128):
        i=0
        labels={}
        while i<len(buf):
            kind,flags,dim,n,aux,osm=struct.unpack_from('<BBHHHq',buf,i)
            if osm in lookup:
                labels[str(osm)]=lookup[osm]
                seen.add(osm)
            i+=16+4*n
            if kind>=16:
                i+=2*aux
                i+=4+2*struct.unpack_from('<I',buf,i)[0]
        if labels:
            payload=json.dumps(labels,ensure_ascii=False,separators=(',',':')).encode()
            band=key//(128*4096)
            groups.setdefault(band,[]).append((key,len(payload),zlib.compress(payload)))
    hashes={}
    for band,records in groups.items():
        file=root/f'names{band:02}.krmap'
        with file.open('wb') as f:
            f.write(struct.pack('<4sI',b'KR01',len(records)))
            f.seek(16*len(records),1)
            headers=bytearray()
            for key,length,payload in records:
                headers.extend(struct.pack('<4I',key,f.tell(),len(payload),length))
                f.write(payload)
            f.seek(8)
            f.write(headers)
        hashes[file.name]=hashlib.sha256(file.read_bytes()).hexdigest()
    print('named',len(seen))
    (root/'names.json').write_text(json.dumps(dict(named=len(seen),sha256=hashes),indent=2)+'\n')


if __name__=='__main__':
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument('pbf',type=Path)
    cli.add_argument('output',type=Path)
    args=cli.parse_args()
    write(args.output,names(args.pbf))
