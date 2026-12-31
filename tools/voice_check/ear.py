"""Does a speech recogniser understand what the voices say? hear() and hear2() write down clips, score() compares them with the words that should be in them.
"What counts" (CRIT) are figures, left and right, letters and names of airlines. Two recognisers: the small one writes down exactly what it hears, the large one
guesses words from the sense; only lines in which the small one misses something that counts go to the large one, and the better of the two is taken.
Needs three folders, given by the environment:
  EAR_PROGRAM  sherpa-onnx-offline, out of the Python package sherpa-onnx-bin 2.0.4 (pypi.org), unpacked
  EAR_LARGE    https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8.tar.bz2  (460 MB)
  EAR_SMALL    https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-nemo-parakeet_tdt_ctc_110m-en-36000-int8.tar.bz2
Few files at a time: with 40 of them the recogniser takes more than 6 GB of memory."""
import sys,os,re,json,subprocess
X=os.environ.get("EAR_PROGRAM","sherpa-onnx-offline"); M=os.environ.get("EAR_LARGE",""); D=os.environ.get("EAR_SMALL","")
def missed(want, got):
    n, m = len(want), len(got)
    c = [[0] * (m + 1) for _ in range(n + 1)]
    for i in range(n + 1): c[i][0] = i
    for j in range(m + 1): c[0][j] = j
    for i in range(1, n + 1):
        for j in range(1, m + 1): c[i][j] = min(c[i - 1][j - 1] + (want[i - 1] != got[j - 1]), c[i - 1][j] + 1, c[i][j - 1] + 1)
    out, i, j = [], n, m
    while i > 0:
        if j > 0 and c[i][j] == c[i - 1][j - 1] + (want[i - 1] != got[j - 1]):
            if want[i - 1] != got[j - 1]: out.append(f"{want[i - 1]}>{got[j - 1]}")
            i, j = i - 1, j - 1
        elif c[i][j] == c[i - 1][j] + 1: out.append(f"{want[i - 1]}>-"); i -= 1
        else: j -= 1
    return out[::-1], c[n][m]
U={w:i for i,w in enumerate("zero one two three four five six seven eight nine".split())}; U.update(niner=9,oh=0,tree=3,fife=5); TE={w:i+10 for i,w in enumerate("ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen".split())}; TY={w:i+2 for i,w in enumerate("twenty thirty forty fifty sixty seventy eighty ninety".split())}
CRIT=set("0 1 2 3 4 5 6 7 8 9 left right alpha golf kilo point mayday ils meridian skylark novus aurelia rescue thousand".split())
SAME={"alfa":"alpha","juliett":"juliet","juliette":"juliet","centimeters":"centimetres","cm":"centimetres","takeoff":"take","ok":"okay","center":"centre","nova's":"novus","runways":"runway"}
def hear(files):
    out=[]
    for i in range(0,len(files),6):
        r=subprocess.run(["nice","-n","10",X,f"--encoder={M}/encoder.int8.onnx",f"--decoder={M}/decoder.int8.onnx",f"--joiner={M}/joiner.int8.onnx",f"--tokens={M}/tokens.txt","--model-type=nemo_transducer","--num-threads=2"]+files[i:i+6],capture_output=True,text=True)
        while r.returncode!=0: __import__("time").sleep(20); r=subprocess.run(r.args,capture_output=True,text=True)
        g=[json.loads(l)["text"] for l in (r.stdout+r.stderr).split("\n") if l.startswith("{") and '"text"' in l]
        if len(g)!=len(files[i:i+6]): raise SystemExit("ear: %s of %s, code %s"%(len(g),len(files[i:i+8]),r.returncode))
        out+=g
    return out
def norm(t):
    t=re.sub(r"\{[^}]*\}"," ",t).lower().replace("i l s","ils").replace("i.l.s.","ils").replace("s i d","sid").replace("s.i.d.","sid").replace("push back","pushback").replace("take off","takeoff").replace("may day","mayday")
    t=t.replace("north coast","northcoast"); t=re.sub(r"(\d)\.(\d*)9 ?or 1000",r"\1.\g<2>9000",t); t=re.sub(r"\b9 ?or 1,?000\b","9000",t); t=re.sub(r"(9|nine)[- ]?(er|or|r)(?=[\s.,-]|$)[- ]*","9 ",t); t=re.sub(r"\b1000\b","1000",t)
    t=re.sub(r"(\d),(\d{3})",r"\1\2",t); t=re.sub(r"(\d+)\s?([lr])\b",lambda m:m[1]+(" left" if m[2]=="l" else " right"),t); t=re.sub(r"(\d)\.(\d)",r"\1 point \2",t); t=re.sub(r"(\d):(\d)",r"\1 \2",t); t=t.replace("-"," ").replace("%"," percent")
    w=re.findall(r"[a-z']+|\d+",t); o=[]; i=0
    def two(i):   # a number below 100 in words
        if i<len(w) and w[i] in TY:
            if i+1<len(w) and w[i+1] in U and 0<U[w[i+1]]: return TY[w[i]]*10+U[w[i+1]],i+2
            return TY[w[i]]*10,i+1
        if i<len(w) and w[i] in TE: return TE[w[i]],i+1
        return None,i
    while i<len(w):
        x=w[i]
        if x in("uh","um","er"): i+=1; continue
        if x in U or x.isdigit():
            v=str(U[x]) if x in U else x
            if i+1<len(w) and w[i+1]=="hundred":
                n=int(v)*100; i+=2
                if i<len(w) and w[i]=="and": i+=1
                a,j=two(i)
                if a is not None: n+=a; i=j
                elif i<len(w) and w[i] in U and n>=100 and w[i-1]=="and": n+=U[w[i]]; i+=1
                o+=list(str(n)); continue
            o+=list(v); i+=1
            if i<len(w) and w[i]=="thousand": o+=["0","0","0"]; i+=1
            if i+1<len(w) and w[i] in U and w[i+1]=="hundred" and o[-3:]==["0","0","0"]: o[-3:]=[str(U[w[i]]),"0","0"]; i+=2
            continue
        a,j=two(i)
        if a is not None: o+=list(str(a)); i=j; continue
        o.append(SAME.get(x,x)); i+=1
    return o
def score1(files,texts,hear):
    res=[]
    for f,t,g in zip(files,texts,hear(files)):
        a,b=norm(t),norm(g); m,n=missed(a,b); c=[x for x in m if x.split(">")[0] in CRIT]; res.append(dict(f=os.path.basename(f),miss=n,words=len(a),crit=len(c),ncrit=sum(x in CRIT for x in a),what=" ".join(m),heard=g))
    return res
def hear2(files):
    out=[]
    for i in range(0,len(files),8):
        r=subprocess.run(["nice","-n","10",X,f"--nemo-ctc-model={D}/model.int8.onnx",f"--tokens={D}/tokens.txt","--num-threads=2"]+files[i:i+8],capture_output=True,text=True)
        while r.returncode!=0: __import__("time").sleep(20); r=subprocess.run(r.args,capture_output=True,text=True)
        g=[json.loads(l)["text"] for l in (r.stdout+r.stderr).split("\n") if l.startswith("{") and '"text"' in l]
        if len(g)!=len(files[i:i+8]): raise SystemExit("ear: %s of %s, code %s"%(len(g),len(files[i:i+8]),r.returncode))
        out+=g
    return out
def score(files,texts):
    """two recognisers: the one that writes words as they are, and for the lines in which it misses something the large one; the better of the two counts"""
    a=score1(files,texts,hear2); k=[i for i,x in enumerate(a) if x["crit"]]
    if k:
        for i,y in zip(k,score1([files[i] for i in k],[texts[i] for i in k],hear)):
            a[i]["other"]=y["heard"]
            if (y["crit"],y["miss"])<(a[i]["crit"],a[i]["miss"]): y["other"]=a[i]["heard"]; a[i]=y
    return a
def rep(files,texts,name,show=True):
    r=score(files,texts); print(name,"| missed %d/%d words, %d/%d of what counts"%(sum(x["miss"] for x in r),sum(x["words"] for x in r),sum(x["crit"] for x in r),sum(x["ncrit"] for x in r)),flush=True)
    if show:
        for x in r:
            if x["miss"]: print("  %-16s %d %d  %s   [%s]"%(x["f"],x["miss"],x["crit"],x["what"],x["heard"][:200]))
    return r
