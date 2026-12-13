import pathlib,struct,uuid,sys,json

def nodes(b,a=0,z=None):
    z=len(b) if z is None else min(z,len(b))
    out=[];p=a
    while p+8<=z:
        t=b[p:p+4];n=struct.unpack_from('<I',b,p+4)[0];x=p+8;y=x+n
        if y>z: raise ValueError('chunk overrun')
        if t==b'LIST': out.append((b[x:x+4],nodes(b,x+4,y)))
        else: out.append((t,b[x:y]))
        p=y+(n&1)
    return out

def find(o,t):
    return next((x for x in o if x[0]==t),None)

def inspect(proj,want):
    root=find(proj,b'MUIS')
    if not root: raise ValueError('MUIS absent')
    found={}
    for item in root[1]:
        if item[0]==b'LCNT': continue
        mu=find(item[1],b'MUIB');pl=find(item[1],b'PLST');ins=find(item[1],b'INST')
        if not(mu and pl and ins): continue
        gid=str(uuid.UUID(bytes_le=mu[1][:16]))
        if gid not in want: continue
        mode,max_count=struct.unpack_from('<II',pl[1],0)
        b=pl[1][8:];p=0;h=struct.unpack_from('<H',b,p)[0];p+=2
        n=((h&0x7fff)|(struct.unpack_from('<H',b,p)[0]<<15)) if h&0x8000 else h
        if h&0x8000:p+=2
        count=n>>1;same=n&1;entries=[]
        if same and count:
            size=struct.unpack_from('<H',b,p)[0];p+=2
            for _ in range(count): entries.append(b[p:p+size]);p+=size
        elif not same:
            for _ in range(count):
                size=struct.unpack_from('<H',b,p)[0];p+=2;entries.append(b[p:p+size]);p+=size
        weights=[struct.unpack_from('<f',x,16)[0] for x in entries]
        found[gid]={'play_mode':mode,'max_playback_count':max_count,'weights':weights,
                    'parent_volume_db':struct.unpack_from('<f',ins[1],16)[0],
                    'instrument_bytes':len(ins[1])}
    return found

def main():
    path=pathlib.Path(sys.argv[1]);up=sys.argv[2].strip('{}');dn=sys.argv[3].strip('{}')
    data=path.read_bytes()
    top=nodes(data,12,8+struct.unpack_from('<I',data,4)[0])
    proj=find(top,b'PROJ')
    if not proj: raise ValueError('FEV PROJ section absent')
    found=inspect(proj[1],{up,dn})
    if len(found)!=2: raise ValueError(f'Expected 2 MultiSounds, found {len(found)}')
    for gid,r in found.items():
        if r['play_mode']!=2 or r['max_playback_count']!=1 or len(r['weights'])!=4 or any(abs(x-25)>0.0001 for x in r['weights']):
            raise ValueError(f'Shuffle/weights invalid: {gid} {r}')
        if abs(r['parent_volume_db']-3)>0.0001: raise ValueError(f'Parent gain invalid: {gid} {r}')
        if r['instrument_bytes']<=162: raise ValueError(f'Compiled condition payload absent: {gid} INST={r["instrument_bytes"]}')
    print(json.dumps({'result':'PASS','multisounds':found},indent=2))

if __name__=='__main__': main()


