"""seedear.py FOLDER   scores the clips of seedjob.py voice by voice"""
import sys,json,ear,os,re
d=sys.argv[1]; J=[l.split("\t") for l in open(d+"/job.txt",encoding="utf8").read().strip().split("\n")]; J=[j for j in J if os.path.exists(f"{d}/wav/{j[1]}.wav")]
N=[l.split("\t")[1] for l in open(os.path.join(os.path.dirname(os.path.abspath(__file__)),"../voice_host/phonon_voices.lst"),encoding="utf8") if l[0]!="#"]
r=ear.score([f"{d}/wav/{j[1]}.wav" for j in J],[j[9] for j in J]); json.dump([dict(x,key=j[1],want=j[9]) for x,j in zip(r,J)],open(d+"/ear.json","w")); by={}
for x,j in zip(r,J): v=int(j[1].split("_")[1]); by.setdefault(v,[]).append((x,j))
print(d,"missed %d/%d, %d/%d of what counts"%(sum(x["miss"] for x in r),sum(x["words"] for x in r),sum(x["crit"] for x in r),sum(x["ncrit"] for x in r)))
for v in sorted(by):
    c=sum(x["crit"] for x,_ in by[v]); m=sum(x["miss"] for x,_ in by[v]); print("%2d %-11s %d/%d"%(v,N[v],m,c), " | ".join("%s: %s [%s]"%(j[1][-1],x["what"],x["heard"][:90]) for x,j in by[v] if x["miss"]))
