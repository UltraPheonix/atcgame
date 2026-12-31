"""seedjob.py FOLDER SEED voice,voice,..|all   writes FOLDER/job.txt: eight hard lines (equal figures in a row, one word) for each of these voices of phonon_voices.lst"""
import sys
import os
L=["Contact Departure on one three three point three three five, {own}Skylark three three three.","Squawk two two two four, {own}Meridian five five five.","Roger.","Say again.","Two seven left, cleared to land, {own}Novus eighty one.","Climb and maintain one one thousand, heading three three zero.","Wilco, {own}Vertex niner niner niner.","Altimeter three zero zero zero, wind two two zero at two two, runway two seven right."]
K=[int(l.rstrip("\n").split("\t")[5]) for l in open(os.path.join(os.path.dirname(os.path.abspath(__file__)),"../voice_host/phonon_voices.lst"),encoding="utf8") if l[0]!="#"]
d,seed,vs=sys.argv[1:]; vs=range(len(K)) if vs=="all" else map(int,vs.split(",")); o=[]
def stand(k): return k if k<54 else {54:24,55:26,56:20,57:27,58:25,59:22,60:24,61:23,62:29}[k]
for v in vs:
    for i,t in enumerate(L): o.append(f"say\ts{seed}_{v:02d}_{i}\t1\t{stand(K[v])}/{v}/{seed}\t1.18\t1\t0.74\t0.03\t0.10:0.25\t{t}")
open(d+"/job.txt","w").write("\n".join(o)+"\n")
