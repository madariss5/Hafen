import json,struct,concurrent.futures,urllib.request,time
from pathlib import Path
from high_quality_assets import get
catalog=json.loads(get('https://raw.githubusercontent.com/mintdotgg/free-3d-models/a028d38f220534dfbc9f1ec486f6d2a4f0470c64/catalog.json'))
def records(x):
    if isinstance(x,list):
        for v in x: yield from records(v)
    elif isinstance(x,dict):
        if 'glbUrl' in x: yield x
        else:
            for v in x.values(): yield from records(v)
lookup={r.get('slug') or r['url'].rstrip('/').split('/')[-1]:r for r in records(catalog)}
print('Models',len(lookup),flush=True)
cars=["black-sedan-car","blue-rally-hatchback","silver-luxury-suv","red-sports-car","black-city-taxi","blue-pickup-truck","1990s-tuner-coupe","1990s-supercar","1960s-fastback-coupe","black-coupe-suv","gray-station-wagon","silver-sedan-car","1980s-wedge-sports-car","grand-tourer-coupe","jdm-tuner-sports-car","burgundy-luxury-sedan","green-electric-suv","gold-sports-car","1970s-japanese-coupe","electric-coupe"]
city=["apartment-tower-block","art-deco-apartment-building","bookstore-storefront","brick-apartment-building","brick-bakery-shop","brownstone-townhouse","car-mechanic-workshop","concrete-parking-garage","corner-cafe-building","downtown-storefront-row","glass-office-building","glass-skyscraper-tower","hotel-building","industrial-metal-warehouse","mid-rise-office-building","modern-apartment-building","modern-coffee-shop","modern-office-building","modern-townhouse","parisian-apartment-building","pizza-restaurant-building","restaurant-building","small-apartment-building","townhouse-row"]
def fetch(slug):
    dest=Path('assets/district')/(slug+'.glb')
    dest.parent.mkdir(parents=True,exist_ok=True)
    data=get(lookup[slug]['glbUrl'])
    assert data[:4]==b'glTF',slug
    doc=json.loads(data[20:20+struct.unpack_from('<I',data,12)[0]])
    assert all('uri' not in e or e['uri'].startswith('data:') for e in doc.get('buffers',[])+doc.get('images',[]))
    dest.write_bytes(data)
    print('Local model',slug,len(data),flush=True)
with concurrent.futures.ThreadPoolExecutor(4) as pool:
    list(pool.map(fetch,cars+city+["elm-tree","large-green-oak-tree","tall-poplar-tree","sugar-maple-tree","autumn-red-maple-tree"]))

for i,name in enumerate(['loop_0']+['loop_%s_0'%n for n in range(1,6)]):
    data=get('https://raw.githubusercontent.com/yashimosh/border-run/38d6afa442a06bbd414f21ac05c0f1b4d08bd705/public/sfx/engine/'+name+'.wav')
    assert data[:4]==b'RIFF'
    Path('assets/audio/rev%d.wav'%i).write_bytes(data)
