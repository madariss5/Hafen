#!/usr/bin/env python3
"""Build-time asset vendoring. The APK never needs network access."""
from pathlib import Path
import hashlib, json, struct, time, urllib.request, zlib

ROOT = Path(__file__).resolve().parents[1]
UPSTREAM = "6927e3f720516e33929f0361d564a2c075f4b3d2"
CAR_URL = ("https://raw.githubusercontent.com/KhronosGroup/glTF-Sample-Assets/"
           + UPSTREAM + "/Models/CarConcept/glTF-Binary/CarConcept.glb")
CAR_BLOB = "c0f38c989a78cc4ba63253b5338705e0afb0142f"

def get(url):
    # Shared raw-GitHub/CDN backends can temporarily reject concurrent asset
    # downloads with 429/5xx responses. Retry transient HTTP and network errors
    # with a bounded exponential backoff; fail immediately for permanent 4xx.
    for attempt in range(10):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent":"Hafenkurve-asset-builder/1.0"}), timeout=120) as response:
                return response.read()
        except urllib.error.HTTPError as exc:
            if exc.code not in (408, 425, 429, 500, 502, 503, 504) or attempt == 9:
                raise
            retry_after = exc.headers.get("Retry-After")
            delay = int(retry_after) if retry_after and retry_after.isdigit() else min(60, 3 * (2 ** attempt))
            time.sleep(delay)
        except (urllib.error.URLError, TimeoutError, ConnectionError):
            if attempt == 9:
                raise
            time.sleep(min(60, 3 * (2 ** attempt)))

def pad(data, value=b" "):
    return data + value * ((-len(data)) % 4)

def create_car():
    raw = get(CAR_URL)
    sha = hashlib.sha1(("blob %d\0" % len(raw)).encode() + raw).hexdigest()
    if sha != CAR_BLOB:
        raise RuntimeError("Car source differs from the reviewed Git object")
    magic, version, length = struct.unpack_from("<4sII",raw)
    assert magic == b"glTF" and version == 2 and length == len(raw)
    jlen, jtype = struct.unpack_from("<I4s",raw,12)
    assert jtype == b"JSON"
    doc = json.loads(raw[20:20+jlen])
    blen, btype = struct.unpack_from("<I4s",raw,20+jlen)
    assert btype == b"BIN\0"
    binary = bytearray(raw[28+jlen:28+jlen+blen])
    # The model is CC BY 4.0, but its source logos are not included in that
    # license. Remove the plate and steering emblem, and erase the embedded
    # branded texture itself rather than merely hiding it.
    banned = {i for i,n in enumerate(doc["nodes"])
              if "license plate" in n.get("name","").lower()
              or "emblem" in n.get("name","").lower()
              or "logo" in n.get("name","").lower()}
    for n in doc["nodes"]:
        if "children" in n:
            n["children"] = [i for i in n["children"] if i not in banned]
    for s in doc["scenes"]:
        s["nodes"] = [i for i in s["nodes"] if i not in banned]
    for i in banned:
        doc["nodes"][i].pop("mesh",None)
        doc["nodes"][i].pop("children",None)
    logo_images = set()
    for m in doc["materials"]:
        if "license" in m.get("name","").lower():
            pbr = m.get("pbrMetallicRoughness",{})
            tex = pbr.pop("baseColorTexture",None)
            if tex:
                logo_images.add(doc["textures"][tex["index"]]["source"])
            pbr["baseColorFactor"] = [0.2,0.2,0.2,1.0]
        name=m.get("name","")
        if name.startswith("Paint"):
            m.pop("normalTexture",None)
            m.pop("occlusionTexture",None)
            pbr=m.setdefault("pbrMetallicRoughness",{})
            pbr.update(roughnessFactor=0.235,metallicFactor=0.48)
            if name=="Paint 1 Carmine":
                pbr["baseColorFactor"]=[0.35,0.012,0.008,1]
            m.setdefault("extensions",{})["KHR_materials_clearcoat"]={"clearcoatFactor":0.95,"clearcoatRoughnessFactor":0.13}
        if name=="Signallight":
            m["emissiveFactor"]=[0,0,0]
        if name=="Glass":
            m.get("extensions",{}).pop("KHR_materials_transmission",None)
            m["alphaMode"] = "BLEND"
            pbr=m.setdefault("pbrMetallicRoughness",{})
            pbr["baseColorFactor"]=[0.061,0.105,0.15,0.51]
            pbr["roughnessFactor"]=0.08
    def chunk(kind, payload):
        return struct.pack(">I",len(payload))+kind+payload+struct.pack(">I",zlib.crc32(kind+payload)&0xffffffff)
    blank=b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",1,1,8,2,0,0,0))
    blank+=chunk(b"IDAT",zlib.compress(b"\0\x55\x55\x55"))+chunk(b"IEND",b"")
    for idx, image in enumerate(doc["images"]):
        if any(s in image.get("name","").lower() for s in ("khronos","logo")):
            logo_images.add(idx)
    for idx in logo_images:
        image=doc["images"][idx]
        view=doc["bufferViews"][image["bufferView"]]
        start=view.get("byteOffset",0)
        old=view["byteLength"]
        assert old>=len(blank)
        binary[start:start+old] = blank+bytes(old-len(blank))
        view["byteLength"]=len(blank)
        image["mimeType"]="image/png"
        image["name"]="Neutral"
    # No demo door-opening animation or animated wheel transforms in runtime.
    doc.pop("animations",None)
    doc["asset"]["copyright"]="Car Concept, Eric Chadwick / Darmstadt Graphics Group GmbH (2024); CC BY 4.0; modified by Hafenkurve; logos removed."
    encoded = pad(json.dumps(doc,separators=(",",":")).encode())
    data = pad(bytes(binary),b"\0")
    result = struct.pack("<4sII",b"glTF",2,12+8+len(encoded)+8+len(data))
    result += struct.pack("<I4s",len(encoded),b"JSON")+encoded
    result += struct.pack("<I4s",len(data),b"BIN\0")+data
    dst=ROOT/"assets/vehicles/premium/harbor_gt.glb"
    dst.parent.mkdir(parents=True,exist_ok=True)
    dst.write_bytes(result)
    print("Validated and vendored",dst,len(result),"bytes; removed",len(banned),"logo nodes")

def create_sky():
    info=json.loads(get("https://api.polyhaven.com/files/kloppenheim_03_puresky"))
    variants=info["hdri"]["2k"]
    entry=variants.get("hdr") or variants.get("exr")
    if not entry:
        raise RuntimeError("HDRI variant absent")
    url=entry["url"]
    ext=".hdr" if "hdr" in variants else ".exr"
    data=get(url)
    if entry.get("md5") and hashlib.md5(data).hexdigest()!=entry["md5"]:
        raise RuntimeError("Sky checksum mismatch")
    assert len(data)>100_000
    folder=ROOT/"assets/sky"
    folder.mkdir(parents=True,exist_ok=True)
    (folder/("coast"+ext)).write_bytes(data)
    print("Vendored HDRI",len(data),"bytes")

def configure_texture_imports():
    # Keep authored texture dimensions, enable GPU mipmaps and mobile compression.
    for path in (ROOT/"assets/textures").glob("*.import"):
        text=path.read_text()
        text=text.replace("compress/mode=0","compress/mode=2")
        text=text.replace("mipmaps/generate=false","mipmaps/generate=true")
        if "_nor_gl_" in path.name:
            text=text.replace("compress/normal_map=0","compress/normal_map=1")
        path.write_text(text)

if __name__=="__main__":
    create_sky()
    configure_texture_imports()

