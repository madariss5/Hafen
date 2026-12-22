#!/usr/bin/env python3
"""Derive offline loop banks from actual engine field recordings.

Hashes pin precisely the publicly licensed media reviewed for this version.
The values are estimated pulse-rate anchors, not measured dyno/RPM telemetry.
The loops retain the original waveform, with filtering, level normalization,
fractional resampling and a short overlap. No synth replaces the motor itself.
"""
import argparse, concurrent.futures, hashlib, json, math, subprocess, wave
from pathlib import Path
import numpy as np
from scipy import signal
from high_quality_assets import get

SOURCES = {
    # Freesound CC0, CC-BY 4.0: public high-quality listening copies.
    "bmw_m4": ("https://cdn.freesound.org/previews/335/335345_3157579-hq.mp3", "9db39568d7b37cdf461bcecc45c48ffd263bb60f4243e0c756c175a1f2a5f22f", 3, "Andreabarata", "https://freesound.org/people/Andreabarata/sounds/335345/", "CC0"),
    "audi_r8": ("https://cdn.freesound.org/previews/457/457733_1900571-hq.mp3", "725985a6aece34d177a23d8bb18cefac797a3510b4451502a4bf27fcbd37afe2", 4, "Jonas Jocys", "https://freesound.org/people/Jonas_Jocys/sounds/457733/", "CC BY 4.0"),
    # Commons provides CC BY 3.0 author attribution; pending volunteer
    # license review on its file pages (documented, not called official).
    "nissan_gtr": ("https://upload.wikimedia.org/wikipedia/commons/4/42/Nissan_GT-R_with_Fi_Exhaust_-_engine_and_exhaust_sound_%28YouTube_FC-YlgfD7sc%29.opus", "db1909e38bb7a0325763f819abcf57be74bb11e35049d78165dcad5d9dd142a3", 3, "FiExhaust", "https://commons.wikimedia.org/wiki/File:Nissan_GT-R_with_Fi_Exhaust_-_engine_and_exhaust_sound_(YouTube_FC-YlgfD7sc).opus", "CC BY 3.0"),
    "mazda_rx7": ("https://upload.wikimedia.org/wikipedia/commons/3/35/Mazda_RX-7_-_engine_and_exhaust_sound_%28YouTube_4z0y1H2REvE%29.opus", "e5645052c9ca13e1f9fa0dd05ffbac8a580673fc08a4a55dfa236d1a0f0b87a5", 2, "Taz Ringer", "https://commons.wikimedia.org/wiki/File:Mazda_RX-7_-_engine_and_exhaust_sound_(YouTube_4z0y1H2REvE).opus", "CC BY 3.0"),
    "four": ("https://cdn.freesound.org/previews/669/669618_5672786-hq.mp3", "5f487dd82d5c4a75e44e651dcaa9c48617d36c0e475cb167987ebc57dba9f07d", 2, "TheLittleCrow", "https://freesound.org/people/TheLittleCrow/sounds/669618/", "CC0"),
    "v8": ("https://cdn.freesound.org/previews/505/505321_7236652-hq.mp3", "28c1a811eaebfd53fb7e77f272105e78b4056e905a1d38e7a0951590f1e66a85", 4, "marcelweiss", "https://freesound.org/people/marcelweiss/sounds/505321/", "CC0"),
}
RATE=48000
AN=8000
ANCHORS=[950,1750,2700,3700,4850,6250]
OUT=Path("assets/audio/engines")
LOOP_LENGTH=1.8
def capture(name,src,cache):
    url,digest,pulses,author,page,license=src
    path=cache/(name+".audio")
    if not path.is_file():
        path.write_bytes(get(url))
    data=path.read_bytes()
    if hashlib.sha256(data).hexdigest()!=digest:
        raise RuntimeError(f"Unreviewed source changed: {name}")
    pcm=subprocess.check_output(["ffmpeg","-v","error","-i",str(path),"-vn","-ac","1","-ar",str(RATE),"-f","f32le","-"])
    x=np.frombuffer(pcm,dtype="<f4").astype(np.float64)
    x=signal.sosfilt(signal.butter(3,[28,9500],btype="bandpass",fs=RATE,output="sos"),x)
    y=signal.resample_poly(x,1,6)
    # Detect periodic engine pulses in short frames; rank by signal strength,
    # repeatability, and distance from target firing frequency. A long raw
    # recording does not get replayed unedited as a vehicle sound.
    length=int(AN*.34); hop=int(AN*.11)
    records=[]
    for i in range(AN//2,len(y)-length-AN//2,hop):
        v=y[i:i+length]
        rms=np.sqrt(np.mean(v*v))
        if rms<0.003:continue
        v=v-v.mean()
        ac=signal.correlate(v,v,method="fft")[length-1:]
        ac=ac/(max(ac[0],1e-8)*(1-np.arange(length)/length))
        peaks,_=signal.find_peaks(ac[16:370],height=.21)
        if not len(peaks):continue
        # The shortest near-max repeat period avoids selecting subharmonics.
        peaks=peaks+16
        best=float(np.max(ac[peaks]))
        for lag in peaks[ac[peaks]>=best*.76][:5]:
            if lag<=1:continue
            k=lag
            a,b,c=ac[k-1:k+2]
            frac=.5*(a-c)/min(-1e-8,a-2*b+c)
            hz=AN/(k+np.clip(frac,-.5,.5))
            rpm=hz*60/pulses
            if rpm<560 or rpm>9500:continue
            records.append((i/AN,rpm,float(ac[k]),rms,hz))
    if not records: raise RuntimeError("no periodic candidate "+name)
    vol=np.quantile([r[3] for r in records],.55)
    used=[]
    meta=[]
    for n,rpm in enumerate(ANCHORS):
        # Prefer distinct regions, a genuine periodic waveform, and a
        # modest pitch correction. The nearest good take may be shared if
        # a source has no sustained speed at one of the requested anchors.
        def score(item):
            t,r,corr,rms,hz=item
            distance=abs(math.log(r/rpm))
            reused=min([abs(t-u) for u in used],default=10)
            return 2.4*distance-1.6*corr-.20*min(rms/vol,2)+(.52 if reused<.45 else 0)
        t,estimated,corr,rms,hz=min(records,key=score)
        used.append(t)
        start=round(t*RATE)
        # About .32s of stable real pulses, with an integer-cycle length.
        count=max(5,round(.31*hz))
        take=max(2000,round(RATE*count/hz))
        body=x[start:start+take].copy()
        if len(body)<1000:raise RuntimeError("short loop")
        # Choose the target rate by changing the speed of the real sample.
        goal=max(1000,round(len(body)*estimated/rpm))
        body=signal.resample(body,goal)
        overlap=min(round(RATE*.037),len(body)//5)
        fade=.5-.5*np.cos(np.linspace(0,np.pi,overlap))
        body[-overlap:]=body[-overlap:]*(1-fade)+body[:overlap]*fade
        body=body[overlap:]
        body-=body.mean()
        body*=min(.23/max(1e-6,np.sqrt(np.mean(body**2))),.86/max(1e-6,np.max(abs(body))))
        # Tile the seamless loop into a >1s PCM asset; no synthetic pulses.
        body=np.tile(body,math.ceil(RATE*LOOP_LENGTH/len(body)))
        buf=np.clip(body*32767,-32767,32767).astype("<i2")
        outfile=OUT/f"rec_{name}_{n}.wav"
        with wave.open(str(outfile),"wb") as w:
            w.setparams((1,2,RATE,0,"NONE","not compressed"))
            w.writeframes(buf.tobytes())
        assert len(buf)>RATE and np.std(buf)>500
        meta.append({"anchor_rpm":rpm,"source_second":round(t,3),"estimated_rpm":round(estimated),"periodicity":round(corr,3),"frames":len(buf),"sha256":hashlib.sha256(outfile.read_bytes()).hexdigest()})
    print("RECORDED",name,author,[(m["anchor_rpm"],m["source_second"],m["estimated_rpm"],m["periodicity"]) for m in meta],flush=True)
    return name,{"author":author,"source":page,"license":license,"sha256":digest,"anchors":meta}
def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--cache",default="/tmp/hafen-recordings")
    args=parser.parse_args()
    cache=Path(args.cache);cache.mkdir(parents=True,exist_ok=True)
    OUT.mkdir(parents=True,exist_ok=True)
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        results=dict(pool.map(lambda p:capture(*p,cache),SOURCES.items()))
    (OUT/"recording_receipt.json").write_text(json.dumps(results,indent=2))
    print("RECORDED ENGINE BANKS OK",len(results)*len(ANCHORS))
if __name__=="__main__":main()
