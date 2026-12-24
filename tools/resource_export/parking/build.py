"""Build the shared parking scene with Python 3 and Godot 4.7.2. No Python packages needed."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import mesh
from street import streets
from cars import fleet
from blocks import buildings

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
REL = Path("assets/parking/courtyard.scn")


def bake():
    if sys.byteorder != 'little' or mesh.array('f').itemsize != 4:
        raise RuntimeError("Need little-endian float32")
    streets()
    fleet()
    buildings()
    ids = [o["id"] for o in mesh.obstacles]
    assert len(ids) == len(set(ids)), [s for s in ids if ids.count(s) > 1]
    info = dict(start=[0,0,13], goal=[0,0,-12.6], obstacles=mesh.obstacles, labels=mesh.labels, surfaces=[])
    with tempfile.TemporaryDirectory(prefix='parking-') as scratch:
        folder = Path(scratch)
        with (folder/'mesh.bin').open('wb') as file:
            for (group,mat),arrays in mesh.surfaces.items():
                for part in arrays:
                    part.tofile(file)
                info["surfaces"].append(dict(group=group,mat=mat,count=len(arrays[0])//3))
        (folder/'layout.json').write_text(json.dumps(info,ensure_ascii=False),encoding='utf-8')
        shutil.copyfile(HERE/'jeju.png',folder/'jeju.png')
        subprocess.run(['godot','--headless','--path',str(ROOT/'lab'),'--script',str(HERE/'bake.gd'),
                        '--',scratch],check=True,timeout=90)
    # Keep the physical layout readable for the Unity comparison.
    for key in ['labels','surfaces']:
        del info[key]
    (HERE/'layout.json').write_text(json.dumps(info,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')


def sync(check):
    source = ROOT/'lab'/REL
    target = ROOT/'game'/REL
    if not check:
        target.parent.mkdir(parents=True,exist_ok=True)
        shutil.copyfile(source,target)
    if not source.stat().st_size or source.read_bytes() != target.read_bytes():
        raise SystemExit('Parking assets differ')
    print('Parking scene matches in lab and game.')


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    actions=parser.add_mutually_exclusive_group()
    actions.add_argument('--check',action='store_true',help='compare without writing')
    actions.add_argument('--sync',action='store_true',help='only copy the existing lab scene')
    args=parser.parse_args()
    if not args.check and not args.sync:
        bake()
    sync(args.check)
