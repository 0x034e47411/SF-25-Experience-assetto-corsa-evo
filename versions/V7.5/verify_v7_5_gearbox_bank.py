import json, pathlib, struct, sys, uuid, xml.etree.ElementTree as ET

def chunks(b, a=0, z=None):
    z=len(b) if z is None else min(z,len(b)); out=[]; p=a
    while p+8<=z:
        tag=b[p:p+4]; n=struct.unpack_from("<I",b,p+4)[0]
        x=p+8; y=x+n
        if y>z: raise ValueError(f"chunk overrun: {tag!r}")
        out.append((b[x:x+4],chunks(b,x+4,y)) if tag==b"LIST" else (tag,b[x:y]))
        p=y+(n&1)
    return out

def find(items,tag):
    return next((v for v in items if v[0]==tag),None)

def destinations(obj,name):
    rel=obj.find(f"./relationship[@name='{name}']")
    return [] if rel is None else [x.text for x in rel.findall("destination")]

def val(obj,name):
    x=obj.find(f"./property[@name='{name}']/value")
    return None if x is None else x.text

def inspect_xml(path,up,down,lgrl):
    root=ET.parse(path).getroot()
    lgrl="{"+lgrl.strip("{}")+"}"
    objects={o.attrib["id"].strip("{}").lower():o for o in root.findall("object")}
    result={}
    for guid in (up,down):
        obj=objects.get(guid)
        if obj is None or obj.attrib.get("class")!="MultiSound":
            raise ValueError(f"MultiSound missing: {guid}")
        if obj.find("./relationship[@name='triggerConditions']") is not None:
            raise ValueError(f"triggerConditions remains: {guid}")
        if len(destinations(obj,"sounds"))!=4:
            raise ValueError(f"sound count changed: {guid}")
        if abs(float(val(obj,"volume"))-3)>1e-4:
            raise ValueError(f"parent gain changed: {guid}")
        result[guid]={"sound_entries":4,"parent_volume_db":float(val(obj,"volume"))}
    for obj in objects.values():
        if obj.attrib.get("class")=="ParameterCondition" and lgrl in destinations(obj,"parameter"):
            raise ValueError("Lgrl ParameterCondition remains")
        if obj.attrib.get("class")=="ParameterProxy" and lgrl in destinations(obj,"preset"):
            raise ValueError("Lgrl ParameterProxy remains")
    ev=root.find("object[@class='Event']")
    if ev is None:
        raise ValueError("Gearbox Event is missing")
    params=destinations(ev,"parameters")
    if len(params)!=2 or any(p.strip("{}").lower() not in objects for p in params):
        raise ValueError(f"Gearbox parameter proxies unexpected: {params}")
    return result

def main():
    if len(sys.argv)!=6:
        raise SystemExit("usage: verifier BANK UP DOWN LGRL GEARBOX_XML")
    bank=pathlib.Path(sys.argv[1]); up=sys.argv[2].strip("{}").lower()
    down=sys.argv[3].strip("{}").lower(); lgrl=sys.argv[4].strip("{}").lower()
    xml=pathlib.Path(sys.argv[5])
    b=bank.read_bytes()
    top=chunks(b,12,8+struct.unpack_from("<I",b,4)[0])
    proj=find(top,b"PROJ")
    if proj is None: raise ValueError("FEV PROJ chunk missing")
    root=find(proj[1],b"MUIS")
    if root is None: raise ValueError("MUIS chunk missing")
    found={}
    for item in root[1]:
        if item[0] == b"LCNT" or not isinstance(item[1], list): continue
        mu=find(item[1],b"MUIB"); pl=find(item[1],b"PLST"); ins=find(item[1],b"INST")
        if not(mu and pl and ins): continue
        guid=str(uuid.UUID(bytes_le=mu[1][:16]))
        if guid not in {up,down}: continue
        mode,maximum=struct.unpack_from("<II",pl[1],0)
        raw=pl[1][8:]; pos=0; h=struct.unpack_from("<H",raw,pos)[0]; pos+=2
        n=((h&0x7fff)|(struct.unpack_from("<H",raw,pos)[0]<<15)) if h&0x8000 else h
        if h&0x8000: pos+=2
        count=n>>1; same=n&1; entries=[]
        if same and count:
            size=struct.unpack_from("<H",raw,pos)[0];pos+=2
            for _ in range(count): entries.append(raw[pos:pos+size]);pos+=size
        elif not same:
            for _ in range(count):
                size=struct.unpack_from("<H",raw,pos)[0];pos+=2
                entries.append(raw[pos:pos+size]);pos+=size
        weights=[struct.unpack_from("<f",e,16)[0] for e in entries]
        row={"play_mode":mode,"max_playback_count":maximum,"weights":weights,
             "parent_volume_db":struct.unpack_from("<f",ins[1],16)[0],
             "instrument_bytes":len(ins[1])}
        if mode!=2 or maximum!=1 or len(weights)!=4 or any(abs(w-25)>1e-4 for w in weights):
            raise ValueError(f"Shuffle/weights mismatch: {guid}: {row}")
        if abs(row["parent_volume_db"]-3)>1e-4: raise ValueError(f"gain mismatch: {guid}: {row}")
        if len(ins[1])!=162: raise ValueError(f"condition payload still present or unexpected INST layout: {guid}: {row}")
        found[guid]=row
    if len(found)!=2: raise ValueError(f"expected two MultiSounds, found {len(found)}")
    xml_result=inspect_xml(xml,up,down,lgrl)
    print(json.dumps({"result":"PASS","gearbox_event_xml":str(xml),
        "lgrl_conditions":"removed","multisounds":found,"xml":xml_result},indent=2))

if __name__=="__main__": main()

