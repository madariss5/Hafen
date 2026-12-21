import pathlib, urllib.request, json
p=pathlib.Path("textures")
# Poly Haven CC0 assets; retain generated fallback if download fails.
for name,asset in [("asphalt","asphalt_02"),("concrete","concrete_floor_02"),("brick","brick_wall_001")]:
 try:
  with urllib.request.urlopen("https://api.polyhaven.com/files/"+asset,timeout=30) as r: files=json.load(r)
  for kind,suffix in [("diff",""),("nor_gl","_normal"),("rough","_rough")]:
   variants=files.get(kind,{}).get("2k",{})
   entry=variants.get("png") or variants.get("jpg")
   if not entry: continue
   dest=p/(name+suffix+(".png" if "png" in variants else ".jpg"))
   urllib.request.urlretrieve(entry["url"],dest)
   print("Downloaded",asset,kind,dest)
 except Exception as e: print("Asset fallback:",asset,e)
