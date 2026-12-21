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
    list(pool.map(fetch,city+["elm-tree","large-green-oak-tree","tall-poplar-tree","sugar-maple-tree","autumn-red-maple-tree"]))

