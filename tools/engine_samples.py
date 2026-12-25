"""Loop preparation of CryHam's CC BY 4.0 engine-sim captures."""
from pathlib import Path
from high_quality_assets import get
import array, math, wave, io, concurrent.futures
ROOT=Path('assets/audio/engines')
ROOT.mkdir(parents=True,exist_ok=True)
BASE='https://raw.githubusercontent.com/stuntrally/stuntrally3/85f743ec51d969507541028879a483334210edb3/data/sounds/engines/'
banks={'v8':('b-v8',range(1,7)), 'six':('b-i6r',range(1,7)), 'four':('su-low',range(1,7)), 'diesel':('ds8',range(0,6))}
def process(job):
    bank,prefix,i,n=job
    raw=get(BASE+f'{prefix}-{n}.wav')
    with wave.open(io.BytesIO(raw)) as w:
        assert w.getsampwidth()==2 and w.getnchannels()==1
        rate=w.getframerate()
        pcm=array.array('h');pcm.frombytes(w.readframes(w.getnframes()))
    assert len(pcm)>rate
    # Short overlap avoids clicks at the loop seam without making the whole
    # loop periodic or removing the original engine firing pulses.
    overlap=min(rate//25,len(pcm)//8)
    mean=sum(pcm)/len(pcm)
    rms=math.sqrt(sum((s-mean)**2 for s in pcm)/len(pcm))
    gain=min(2.2,6900/max(1,rms),29500/max(1,max(abs(s-mean) for s in pcm)))
    out=array.array('h')
    for k in range(overlap,len(pcm)):
        x=pcm[k]-mean
        if k>=len(pcm)-overlap:
            t=(k-(len(pcm)-overlap))/(overlap-1)
            t=t*t*(3-2*t)
            x=x*(1-t)+(pcm[k-(len(pcm)-overlap)]-mean)*t
        out.append(max(-32768,min(32767,round(x*gain))))
    with wave.open(str(ROOT/f'{bank}_{i}.wav'),'wb') as w:
        w.setparams((1,2,rate,0,'NONE','not compressed'));w.writeframes(out.tobytes())
    print('ENGINE',bank,i,len(out),rate,flush=True)
with concurrent.futures.ThreadPoolExecutor(2) as pool:
    list(pool.map(process,[(bank,prefix,i,n) for bank,(prefix,ns) in banks.items() for i,n in enumerate(ns)]))
