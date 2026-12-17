"""Losslessly classify disconnected original window panes and preserve exact face data."""
import argparse,ast,re,struct,zipfile
from pathlib import Path
from collections import Counter
from io import BytesIO

def split_glass(old):
    m=re.search(r'(def Xform "glass"\s*\{\s*)(def Mesh "glazing_mesh"[^\n]*\n\{[\s\S]*?\n\})(\s*\n\})',old)
    assert m and old.count('def Xform "glass"')==1
    mesh=m[2]
    def arr(t,k): return ast.literal_eval(re.search(r'\b'+k+r' = (\[[^\n]*\])',t)[1])
    def sig(t):
        p=arr(t,'points'); ix=arr(t,'faceVertexIndices'); ns=arr(t,'normals')
        assert set(arr(t,'faceVertexCounts'))=={3} and len(ix)==len(ns)
        return Counter(tuple((p[ix[j+k]],ns[j+k]) for k in range(3)) for j in range(0,len(ix),3))
    p=arr(mesh,'points'); ix=arr(mesh,'faceVertexIndices'); ns=arr(mesh,'normals')
    assert 'primvars:' not in mesh and 'interpolation = "faceVarying"' in mesh
    groups=[]
    for j in range(0,len(ix),3):
        pts={p[k] for k in ix[j:j+3]}; faces=[j]
        for i in range(len(groups)-1,-1,-1):
            g,f=groups[i]
            if g & pts: pts|=g; faces+=f; groups.pop(i)
        groups.append((pts,faces))
    bins={k:[] for k in ('front','rear','left','right')}
    for g,f in groups:
        x=[v[0] for v in g];z=[v[2] for v in g]
        assert max(x)<0 or min(x)>0 or max(z)<0 or min(z)>0
        side='left' if max(x)<0 else 'right' if min(x)>0 else 'front' if max(z)<0 else 'rear'
        bins[side]+=f
    sub=[]; verified=Counter()
    for side,ff in bins.items():
        ff.sort(); assert ff
        j=[i+k for i in ff for k in range(3)]
        sel=sorted({ix[i] for i in j}); idx={a:b for b,a in enumerate(sel)}; pp=[p[i] for i in sel]
        arrays={'faceVertexCounts':[3]*len(ff),'faceVertexIndices':[idx[ix[i]] for i in j], 'points':pp,'normals':[ns[i] for i in j],'extent':[tuple(op(v[k] for v in pp) for k in range(3)) for op in (min,max)]}
        child=mesh
        for a,b in arrays.items():
            child,num=re.subn(r'(\b'+a+r' = )\[[^\n]*\]',lambda q:q[1]+repr(b),child); assert num==1
        verified+=sig(child); sub.append('def Xform "glass_'+side+'"\n{\n'+child+'\n}')
    assert verified==sig(mesh)
    return old[:m.start()]+m[1]+'\n'.join(sub)+m[3]+old[m.end():], {k:len(v) for k,v in bins.items()}

def repack(source,destination):
    assert source.resolve()!=destination.resolve()
    stream=BytesIO()
    with zipfile.ZipFile(source) as src,zipfile.ZipFile(stream,'w',compression=zipfile.ZIP_STORED) as out:
        name=src.namelist()[0]; assert name.endswith('.usda')
        new,counts=split_glass(src.read(name).decode())
        for i in src.infolist():
            data=new.encode() if i.filename==name else src.read(i.filename)
            info=zipfile.ZipInfo(i.filename,i.date_time);info.compress_type=zipfile.ZIP_STORED
            info.external_attr=i.external_attr;info.internal_attr=i.internal_attr;info.create_system=i.create_system
            pad=(-(stream.tell()+30+len(i.filename.encode())+4))%64
            info.extra=struct.pack('<HH',0x1986,pad)+bytes(pad)
            out.writestr(info,data)
    raw=stream.getvalue()
    with zipfile.ZipFile(source) as src,zipfile.ZipFile(BytesIO(raw)) as out:
        assert out.testzip() is None and out.namelist()==src.namelist()
        for i in out.infolist():
            a,b=struct.unpack_from('<HH',raw,i.header_offset+26)
            assert i.compress_type==0 and (i.header_offset+30+a+b)%64==0
            if i.filename!=name: assert out.read(i.filename)==src.read(i.filename)
    destination.write_bytes(raw)
    print(source.name,counts,'bytes',source.stat().st_size,'->',destination.stat().st_size)
if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('source',type=Path);p.add_argument('destination',type=Path)
    args=p.parse_args();repack(args.source,args.destination)
