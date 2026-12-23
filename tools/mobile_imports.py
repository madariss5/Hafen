"""Limit peak GPU memory on Android; preserve geometry and authored texture files."""
from pathlib import Path
import re
count=0
for path in Path("assets").rglob("*.import"):
    text=path.read_text()
    if 'importer="texture"' not in text:
        continue
    name=path.as_posix()
    if "/sky/" in name:
        continue
    limit=1024 if any(x in name for x in ("/real_traffic/","/new_traffic/","/canopy/")) else (2048 if "/district/" in name else (3072 if "/vehicles/real/" in name else 4096))
    settings={"compress/mode":"2","compress/high_quality":"false","mipmaps/generate":"true","process/size_limit":str(limit)}
    if "/streets/" in name and name.endswith("_normal.png.import"):
        settings["compress/normal_map"]="1"
    for setting,value in settings.items():
        text=re.sub(r"(?m)^"+re.escape(setting)+r"=.*$",lambda _:setting+"="+value,text)
    if text!=path.read_text():
        path.write_text(text)
        count+=1
print("MOBILE IMPORTS",count,"VRAM compressed textures, up to 4K")
