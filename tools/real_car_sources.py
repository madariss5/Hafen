"""Reproducible, reviewed CC BY 4.0 sources. Download at build time only."""
from pathlib import Path
import hashlib,sys,concurrent.futures
from high_quality_assets import get
ROOT=Path(sys.argv[1]);ROOT.mkdir(parents=True,exist_ok=True)
HF='https://huggingface.co/datasets/allenai/objaverse/resolve/main/'
SOURCES={
'bmw_m4':('https://raw.githubusercontent.com/lukaizj/car-mod-saas/2a4cbf3b06769d7dff84bfdd3d1f445ef672be1a/public/models/bmw-m4.glb','913ac951ba2645777c91393b86aed2def2433a807e57e626b203908aa474b8fb'),
'nissan_gtr':(HF+'glbs/000-111/e595ef868dd94f77b83c332f9d5c6f5d.glb','f9f2c08aef442454757d213d304695a733e2a453b23488b1ffe64e2b4012527c'),
'audi_r8':(HF+'glbs/000-051/d10f75f74355452f8e417cc36f253841.glb','84a4d127563b73fc809eeff08452c81ae8551039623d73fbe3a431276b02a2e2'),
'bmw_m2':(HF+'glbs/000-070/394feedd0a0742c595917c7b0f6edcad.glb','e4d9445c333acfe70ed8aaaa800b1c79a60d1702cdc2db0bdffc5124450aff0e'),
'mazda_rx7':(HF+'glbs/000-131/d9f736f66ee24544bec4326ee9b135b9.glb','f38c657b17b921af82b698c9f8ac1f5690ea505c8f03d25dcf8753fb30fd75ed'),
'mercedes_300sl':(HF+'glbs/000-158/5a387c25af3847b1bf12390d57fb5a53.glb','945bea0a15a2d3d402b9b378c9c720b3e69ce51fb594a7ea7860b90479d545fc')
}
def fetch(item):
 name,(url,sha)=item
 data=get(url);assert data[:4]==b'glTF' and hashlib.sha256(data).hexdigest()==sha,name
 (ROOT/(name+'.glb')).write_bytes(data)
 print('VERIFIED SOURCE',name,len(data),sha,flush=True)
with concurrent.futures.ThreadPoolExecutor(4) as pool:list(pool.map(fetch,SOURCES.items()))

