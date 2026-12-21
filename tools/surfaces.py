"""Bundle switchable 4K surface sets into the unsigned Godot APK."""
from high_quality_assets import get
import json, hashlib, zipfile, re, os, concurrent.futures
from pathlib import Path
apk=Path('build/unsigned.apk')
catalog=json.loads(get('https://api.polyhaven.com/assets?t=textures'))
kinds={'road':r'asphalt|cobblestone|paving_stones|pavement|road_','walk':r'concrete_floor|concrete_tiles|sidewalk|floor_tiles|stone_tiles|pavement','wall':r'brick_wall|facade|brickwork|brickwall|plastered_wall|concrete_wall'}
groups={k:[i for i in sorted(catalog) if re.fullmatch('[a-zA-Z0-9_]+',i) and re.search(pattern,i) and 'aerial' not in i] for k,pattern in kinds.items()}
seen=set()
manifest=[]
def download(entry):
    data=get(entry['url'])
    if entry.get('md5') and hashlib.md5(data).hexdigest()!=entry['md5']:
        raise ValueError('checksum')
    assert data.startswith((b'\xff\xd8',b'\x89PNG'))
    return data
with zipfile.ZipFile(apk,'a',compression=zipfile.ZIP_STORED) as out, concurrent.futures.ThreadPoolExecutor(3) as pool:
    print('APK layout', [p for p in out.namelist() if 'project.binary' in p],flush=True)
    for i in range(max(map(len,groups.values()))):
        if out.fp.tell()>=2005000000: break
        for kind,names in groups.items():
            if out.fp.tell()>=2005000000: break
            if i>=len(names) or names[i] in seen: continue
            slug=names[i]
            seen.add(slug)
            try:
                meta=json.loads(get('https://api.polyhaven.com/files/'+slug))
                entries=[]
                for channel in ('diff','nor_gl','rough'):
                    def descend(node):
                        if isinstance(node,dict):
                            if 'url' in node and isinstance(node['url'],str): yield node
                            else:
                                for child in node.values(): yield from descend(child)
                    choices=[item for item in descend(meta) if ('_'+channel+'_4k.') in item['url'].lower() and item['url'].lower().endswith(('.png','.jpg'))]
                    preferred='.png' if channel=='nor_gl' else '.jpg'
                    choices.sort(key=lambda e:not e['url'].endswith(preferred))
                    if not choices: raise ValueError((channel,list(meta.keys())))
                    entries.append(choices[0])
                if sum(int(e.get('size',0)) for e in entries)>125000000: continue
                maps=list(pool.map(download,entries))
            except Exception as exc:
                print('Unavailable',slug,exc,flush=True)
                continue
            if out.fp.tell()+sum(map(len,maps))>2130000000: continue
            for n,data in enumerate(maps):
                out.writestr('assets/streets/%s_%d.hkm'%(slug,n),data)
            manifest.append([kind,slug])
            print('4K',kind,slug,out.fp.tell(),flush=True)
    out.writestr('assets/streets/index.hkm',json.dumps(manifest))
print('SURFACES',len(manifest),'APK bytes',apk.stat().st_size,flush=True)
assert apk.stat().st_size>=2000000000 and len(manifest)>0
