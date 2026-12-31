#!/usr/bin/env python3
"""Turns the two networks of the speech model Phonon 31M (Apache 2.0) into the files the game ships: text.onnx and sound.onnx.
  phonon_convert.py BUNDLE OUT
BUNDLE = the folder phonon-31m-en out of phonon-31m-en-coreml.zip (https://github.com/gradium-ai/xn-ptts/releases/tag/v0.10.2), made for Core ML on a Mac.
OUT    = a folder. Then phonon_pack.py makes the third file, tables.bin.
Needs the Python packages onnx, onnxruntime and coremltools (only its message classes).
Changed by us, and nothing else: the same operations written down as ONNX graphs; the one for the text takes any number of words at once and also does the work
for every single frame of sound; its large tables are kept as whole numbers of 8 bits. The sum of the results is in tools/get_voices.sh."""
import sys, os, struct, tempfile, types, importlib.util, numpy as np
import onnx; from onnx import helper as h, numpy_helper as nh, TensorProto as TP
from onnxruntime.quantization import quantize_dynamic, QuantType
ct=types.ModuleType("coremltools"); ct.__path__=list(importlib.util.find_spec("coremltools").submodule_search_locations); sys.modules["coremltools"]=ct      # none of the package's own code runs
from coremltools.proto import Model_pb2, MIL_pb2
def blob(w,off):
    m,dt,size,at=struct.unpack("<IIQQ",w[off:off+24]); assert m==0xdeadbeef; return np.frombuffer(w[at:at+size],{1:"<f2",2:"<f4"}[dt]).astype(np.float32)
def value(v,w):
    t=v.type.tensorType; shape=[d.constant.size for d in t.dimensions]
    if v.WhichOneof("value")=="blobFileValue": return blob(w,v.blobFileValue.offset).reshape(shape)
    x=v.immediateValue.tensor; k=x.WhichOneof("value"); y=getattr(x,k).values
    if k=="strings": return y[0]
    if k=="bytes": return np.frombuffer(bytes(y),{MIL_pb2.FLOAT16:"<f2",MIL_pb2.INT16:"<i2"}.get(t.dataType,"<f2")).astype(np.float32).reshape(shape)
    return np.array(list(y),{"floats":np.float32,"ints":np.int64,"longInts":np.int64,"bools":bool,"doubles":np.float32}[k]).reshape(shape)
def convert(pkg,fn,out):
    b=pkg+"/Data/com.apple.CoreML/"; m=Model_pb2.Model(); m.ParseFromString(open(b+"model.mlmodel","rb").read()); w=open(b+"weights/weight.bin","rb").read()
    F=m.mlProgram.functions; print(list(F)); f=F[fn]; bl=f.block_specializations[f.opset]; N=[]; I={}; C={}; n=[0]
    def new(p="t"): n[0]+=1; return f"zz{p}_{n[0]}"
    def init(a,name=None): name=name or new("c"); I[name]=nh.from_array(np.ascontiguousarray(a),name); return name
    def nm(v):          # name of a value as graph input or constant
        if v in C and v not in I: init(C[v] if C[v].dtype!=np.float64 else C[v].astype(np.float32),v)
        return v
    def nd(op,ins,outs,**a): N.append(h.make_node(op,ins,outs,**a))
    for op in bl.operations:
        o=op.outputs[0].name; g=lambda k: op.inputs[k].arguments[0].name
        if op.type=="const": C[o]=value(op.attributes["val"],w); continue
        c=lambda k: C[g(k)]; t=op.type
        if t in("add","sub","mul"): nd(t.capitalize(),[nm(g("x")),nm(g("y"))],[o])
        elif t=="identity": nd("Identity",[nm(g("x"))],[o])
        elif t=="matmul":
            y=nm(g("y"))
            if "transpose_y" in op.inputs and bool(c("transpose_y")): z=new(); nd("Transpose",[y],[z],perm=[0,1,3,2]); y=z
            assert not("transpose_x" in op.inputs and bool(c("transpose_x"))); nd("MatMul",[nm(g("x")),y],[o])
        elif t=="linear":
            W=init(c("weight").T); z=new(); bias=c("bias")
            if np.any(bias): nd("MatMul",[nm(g("x")),W],[z]); nd("Add",[z,init(bias)],[o])
            else: nd("MatMul",[nm(g("x")),W],[o])
        elif t=="layer_norm": nd("LayerNormalization",[nm(g("x")),nm(g("gamma")),nm(g("beta"))],[o],axis=-1,epsilon=float(c("epsilon")))
        elif t=="gelu": nd("Gelu",[nm(g("x"))],[o],approximate="none" if c("mode")=="EXACT" else "tanh")
        elif t=="silu": z=new(); nd("Sigmoid",[nm(g("x"))],[z]); nd("Mul",[nm(g("x")),z],[o])
        elif t=="elu": nd("Elu",[nm(g("x"))],[o],alpha=float(c("alpha")))
        elif t=="softmax": nd("Softmax",[nm(g("x"))],[o],axis=int(c("axis")))
        elif t=="reduce_sum": nd("ReduceSum",[nm(g("x")),init(c("axes").astype(np.int64))],[o],keepdims=int(bool(c("keep_dims"))))
        elif t=="concat": nd("Concat",[nm(a.name) for a in op.inputs["values"].arguments],[o],axis=int(c("axis")))
        elif t=="reshape": nd("Reshape",[nm(g("x")),init(c("shape").astype(np.int64))],[o])
        elif t=="transpose": nd("Transpose",[nm(g("x"))],[o],perm=[int(i) for i in c("perm")])
        elif t=="slice_by_index":
            b0=c("begin").astype(np.int64).copy(); e=c("end").astype(np.int64).copy()
            if "begin_mask" in op.inputs: b0[c("begin_mask")]=0
            if "end_mask" in op.inputs: e[c("end_mask")]=2**31-1
            nd("Slice",[nm(g("x")),init(b0),init(e),init(np.arange(len(b0)))],[o])
        elif t=="conv": nd("Conv",[nm(g("x")),nm(g("weight"))]+([nm(g("bias"))] if "bias" in op.inputs else []),[o],group=int(c("groups")),strides=[int(i) for i in c("strides")])
        elif t=="conv_transpose": nd("ConvTranspose",[nm(g("x")),nm(g("weight"))]+([nm(g("bias"))] if "bias" in op.inputs else []),[o],group=int(c("groups")),strides=[int(i) for i in c("strides")])
        else: raise SystemExit("operation "+t)
    sh=lambda t:[d.constant.size for d in t.tensorType.dimensions]
    ins=[h.make_tensor_value_info(i.name,TP.FLOAT,sh(i.type)) for i in f.inputs]; outs=[h.make_tensor_value_info(x,TP.FLOAT,None) for x in bl.outputs]
    G=h.make_graph(N,fn,ins,outs,list(I.values())); M=h.make_model(G,opset_imports=[h.make_opsetid("",20)],ir_version=9); onnx.save(M,out); print(fn,len(N),"nodes",[(i.name,sh(i.type)) for i in f.inputs][:7],list(bl.outputs)[:4],sum(np.prod(x.dims) for x in I.values())/1e6,"M")

bundle,out=sys.argv[1:]; os.makedirs(out,exist_ok=True); tmp=tempfile.mkdtemp()
convert(bundle+"/flow-c1200.mlpackage","step",tmp+"/step.onnx"); convert(bundle+"/flow-c1200.mlpackage","prefill_64",tmp+"/pre64.onnx"); convert(bundle+"/mimi-c266.mlpackage","step4",out+"/sound.onnx")
# --- one graph for the text (many rows) and for every frame (one row): prefill_64 with a free number of rows, and the heads of `step`
P=onnx.load(tmp+"/pre64.onnx"); S=onnx.load(tmp+"/step.onnx"); g=P.graph; s=S.graph
I={i.name:i for i in g.initializer}
for n in g.node:
    if n.op_type=="Reshape":
        a=nh.to_array(I[n.input[1]]).copy(); 
        if len(a)>1 and a[1]==64: a[1]=-1; I[n.input[1]].CopyFrom(nh.from_array(a,n.input[1]))
SI={i.name:nh.to_array(i) for i in s.initializer}
cut=[k for k,n in enumerate(s.node) if n.op_type=="Slice" and len(SI[n.input[1]])==3 and SI[n.input[1]][1]==-1]; assert len(cut)==1; k=cut[0]; body=s.node[k].input[0]
# the last Add of the body in both graphs
last=[n for n in g.node if n.op_type=="Add"][-1].output[0]; assert [n for n in s.node[:k] if n.op_type=="Add"][-1].output[0]==body
need=set(); keep=[]; want={"next_latent","eos"}
for n in reversed(s.node):
    if any(o in want for o in n.output) and n is not None:
        keep.append(n); want|=set(n.input)
    if n==s.node[k]: want.discard(body); break
ren=lambda x: last if x==body else ("noise" if x=="noise" else "h_"+x if x not in("next_latent","eos","") else x)
for n in reversed(keep):
    m=onnx.NodeProto(); m.CopyFrom(n); del m.input[:]; m.input.extend(ren(x) for x in n.input); del m.output[:]; m.output.extend(ren(x) for x in n.output); g.node.append(m)
    for x in n.input:
        if x in SI and ren(x) not in I: q=nh.from_array(SI[x],ren(x)); I[ren(x)]=q; g.initializer.append(q)
g.input.append(h.make_tensor_value_info("noise",1,[1,32]))
for i in g.input:
    d=i.type.tensor_type.shape.dim
    if i.name=="emb": d[1].dim_param="t"
    if i.name in("cos","sin","mask"): d[2].dim_param="t"
    if i.name=="mask": d[3].dim_param="w"
    if i.name in("k_all_in","v_all_in"): d[2].dim_param="c"          # the memory may be as long as is needed, not always 1200
for x in("next_latent","eos"): g.output.append(h.make_tensor_value_info(x,1,None))
onnx.save(P,tmp+"/flow.onnx")
quantize_dynamic(tmp+"/flow.onnx",out+"/text.onnx",op_types_to_quantize=["MatMul"],per_channel=True,weight_type=QuantType.QInt8)
