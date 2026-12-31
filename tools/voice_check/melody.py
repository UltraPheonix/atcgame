"""melody.py LIST FOLDER   pitch (Hz), width of the melody (semitones, 10 to 90 %), length, colour of FOLDER/000_0.wav, 001_0.wav .. in the order of LIST. RadioVoices.FRESH[..][2] = 7 / (0.74 * width), at least 0.55, at most 1.15"""
import numpy as np, soundfile as sf, sys, json
V=[l.rstrip("\n").split("\t") for l in open(sys.argv[1],encoding="utf8")]
out={}
for i,v in enumerate(V):
    x,sr=sf.read(f"{sys.argv[2]}/{i:03d}_0.wav"); h=240; n=720; f0=[]; e=[]
    for a in range(0,len(x)-n*2,h):
        w=x[a:a+n*2]*np.hanning(n*2); en=np.sqrt((w**2).mean()); e.append(20*np.log10(en+1e-9)); F=np.fft.rfft(w,4096); ac=np.fft.irfft(abs(F)**2); lo,hi=sr//420,sr//60; k=lo+np.argmax(ac[lo:hi]); f0.append(sr/k if ac[k]>.45*ac[0] and en>.01 else 0)
    f0=np.array(f0); e=np.array(e); g=f0[f0>0]; S=abs(np.fft.rfft(x))**2; fr=np.fft.rfftfreq(len(x),1/sr); c=(S*fr)[fr<5000].sum()/S[fr<5000].sum(); act=(e>np.percentile(e,95)-28).mean()*len(x)/sr
    med=np.median(g); st=12*np.log2(g/med); out[i]=(round(med),round(float(np.percentile(st,90)-np.percentile(st,10)),1),round(len(x)/sr,2),round(act,2),round(c)); print(i,v[1],v[2],v[3],v[4],*out[i])
json.dump(out,open(sys.argv[2]+"/melody.json","w"))
