import random, struct, zlib, pathlib
random.seed(42)
p=pathlib.Path("textures"); p.mkdir(exist_ok=True)
def chunk(t,d):
 return struct.pack(">I",len(d))+t+d+struct.pack(">I",zlib.crc32(t+d)&0xffffffff)
for name,base in [("asphalt",(65,68,72)),("concrete",(172,170,165)),("brick",(142,94,73))]:
 rows=[]
 for y in range(512):
  row=bytearray([0])
  for x in range(512):
   n=random.randint(-19,19)
   c=base
   if name=="brick" and (y%32<3 or (x+(y//32%2)*32)%64<3): c=(160,151,140)
   row.extend(max(0,min(255,v+n)) for v in c)
  rows.append(row)
 (p/(name+".png")).write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",512,512,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(b"".join(rows)))+chunk(b"IEND",b""))
