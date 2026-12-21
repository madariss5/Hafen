"""Fetch only the reviewed, pinned CC0 vehicle source files."""
from pathlib import Path
from high_quality_assets import get
import hashlib,concurrent.futures,sys
dest=Path(sys.argv[1]);dest.mkdir(parents=True,exist_ok=True)
base='https://raw.githubusercontent.com/pawelbudziszewski/o3de-sample-vehicle-assets/6047f2b431708202c37b196ee7cced94ff2fc302/Assets/Vehicles/Dodge_Challenger_1970_rt/Models/'
sources={
 'body.fbx':base+'dodge-challenger-1970-r-t_body.fbx',
 'wheel.fbx':base+'dodge-challenger-1970-r-t_wheel.fbx',
 'spectral.glb':'https://raw.githubusercontent.com/JaronKBragg7337/spectral-gt-rs/34499c501908818a2b08e589a7aecf963343cee7/spectral_gt_rs_game_ready.glb'
}
EXPECTED={'body.fbx':'356272dd17d76f7a39e5b0c26fe105d9530727f937c8dd96ba078701ff128ca1','wheel.fbx':'fbe9d52cc3856a8511d7c6966c30693fe384a20faea4b685e85f8d4b01dc2cf4','spectral.glb':'e7b7f0d9de0c3bc3897c8134b1ceae5631b1da2690d336df18c3ea82e7238c73'}
def load(kv):
    name,url=kv
    data=get(url)
    assert data.startswith(b'glTF' if name.endswith('.glb') else b'Kaydara FBX Binary')
    assert hashlib.sha256(data).hexdigest()==EXPECTED[name],name
    (dest/name).write_bytes(data)
    print(name,len(data),hashlib.sha256(data).hexdigest(),flush=True)
with concurrent.futures.ThreadPoolExecutor(3) as pool:list(pool.map(load,sources.items()))
