import sys; sys.path.insert(0,'.')
from pb_dump import try_parse, printable
data=open('block0.pb','rb').read()
def find(buf,want,path='root'):
    for f,w,v in (try_parse(buf) or []):
        if w==2 and isinstance(v,bytes):
            if len(v)==want: return v
            r=find(v,want,path)
            if r is not None: return r
    return None
t=find(data,1993)
for i,(f,w,v) in enumerate(try_parse(t)):
    if w==2:
        sub=try_parse(v)
        if sub:
            parts=[]
            for f2,w2,v2 in sub:
                if w2==2:
                    s=printable(v2); parts.append(f'[{f2}]={s!r}' if s else f'[{f2}]hex={v2[:24].hex()}')
                else: parts.append(f'[{f2}]v={v2}')
            print(f'#{i} f{f} len={len(v)} :: '+' | '.join(parts))
        else:
            s=printable(v); print(f'#{i} f{f} len={len(v)} RAW {s!r}' if s else f'#{i} f{f} len={len(v)} hex={v[:24].hex()}')
    else:
        print(f'#{i} f{f} wt{w} = {v}')
