"""earlines.py FOLDER   scores FOLDER/wav/KEY.wav against FOLDER/want.tsv (tests/voices_lines_test.gd writes it), and shows every line with a lost figure"""
import sys,json,ear,os
d=sys.argv[1]; W=[l.rstrip("\n").split("\t") for l in open(d+"/want.tsv",encoding="utf8") if l.strip()]
W=[w for w in W if os.path.exists(f"{d}/wav/{w[0]}.wav")]; r=ear.score([f"{d}/wav/{w[0]}.wav" for w in W],[w[2] for w in W]); json.dump([dict(x,mood=w[1],want=w[2]) for x,w in zip(r,W)],open(d+"/ear.json","w"))
print(d,len(W),"lines | missed %d/%d words, %d/%d of what counts, %d lines with a lost figure"%(sum(x["miss"] for x in r),sum(x["words"] for x in r),sum(x["crit"] for x in r),sum(x["ncrit"] for x in r),sum(x["crit"]>0 for x in r)))
for x,w in zip(r,W):
    if x["crit"]: print(" ",w[0][:6],w[1],x["what"],"|",w[2],"|",x["heard"][:220],"||",x.get("other","")[:160])
