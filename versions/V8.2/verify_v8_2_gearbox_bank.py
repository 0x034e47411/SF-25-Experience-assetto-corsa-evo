import json
import pathlib
import struct
import sys
import uuid
import xml.etree.ElementTree as ET


def chunks(data, start=0, end=None):
    end = len(data) if end is None else min(end, len(data))
    out, pos = [], start
    while pos + 8 <= end:
        tag = data[pos:pos + 4]
        size = struct.unpack_from("<I", data, pos + 4)[0]
        a, b = pos + 8, pos + 8 + size
        if b > end:
            raise ValueError(f"chunk overrun: {tag!r}")
        out.append((data[a:a + 4], chunks(data, a + 4, b)) if tag == b"LIST" else (tag, data[a:b]))
        pos = b + (size & 1)
    return out


def find(items, tag):
    return next((value for key, value in items if key == tag), None)


def norm(value):
    return value.strip("{}").lower()


def destinations(obj, name):
    rel = obj.find(f"./relationship[@name='{name}']")
    return [] if rel is None else [x.text for x in rel.findall("destination")]


def prop(obj, name):
    value = obj.find(f"./property[@name='{name}']/value")
    return None if value is None else value.text


def verify_binary(bank_path, up, down):
    data = pathlib.Path(bank_path).read_bytes()
    declared = 8 + struct.unpack_from("<I", data, 4)[0]
    top = chunks(data, 12, declared)
    project = find(top, b"PROJ")
    if project is None:
        raise ValueError("FEV PROJ chunk missing")
    multisounds = find(project, b"MUIS")
    if multisounds is None:
        raise ValueError("MUIS chunk missing")
    wanted, found = {norm(up), norm(down)}, {}
    for _, children in multisounds:
        if not isinstance(children, list):
            continue
        meta, playlist, instrument = find(children, b"MUIB"), find(children, b"PLST"), find(children, b"INST")
        if not (meta and playlist and instrument):
            continue
        ident = str(uuid.UUID(bytes_le=meta[:16]))
        if ident not in wanted:
            continue
        mode, maximum = struct.unpack_from("<II", playlist, 0)
        raw, pos = playlist[8:], 0
        header = struct.unpack_from("<H", raw, pos)[0]
        pos += 2
        count_word = ((header & 0x7FFF) | (struct.unpack_from("<H", raw, pos)[0] << 15)) if header & 0x8000 else header
        if header & 0x8000:
            pos += 2
        count, same = count_word >> 1, count_word & 1
        entries = []
        if same and count:
            size = struct.unpack_from("<H", raw, pos)[0]
            pos += 2
            for _ in range(count):
                entries.append(raw[pos:pos + size])
                pos += size
        elif not same:
            for _ in range(count):
                size = struct.unpack_from("<H", raw, pos)[0]
                pos += 2
                entries.append(raw[pos:pos + size])
                pos += size
        weights = [struct.unpack_from("<f", entry, 16)[0] for entry in entries]
        gain = struct.unpack_from("<f", instrument, 16)[0]
        row = {"play_mode": mode, "max_playback_count": maximum, "weights": weights,
               "parent_volume_db": gain, "instrument_bytes": len(instrument)}
        if mode != 2 or maximum != 1 or len(weights) != 4 or any(abs(w - 25) > 1e-4 for w in weights):
            raise ValueError(f"Shuffle / weights mismatch for {ident}: {row}")
        if abs(gain - 3) > 1e-4:
            raise ValueError(f"+3 dB gain mismatch for {ident}: {row}")
        found[ident] = row
    if set(found) != wanted:
        raise ValueError(f"Expected both compiled MultiSounds, found {sorted(found)}")
    return found


def verify_metadata(xml_path, up, down, up_proxy, down_proxy, speed_proxy, spatial_id):
    root = ET.parse(xml_path).getroot()
    objects = {norm(o.attrib["id"]): o for o in root.findall("object")}
    event = next((o for o in objects.values() if o.attrib.get("class") == "Event"), None)
    if event is None:
        raise ValueError("Gearbox Event missing")
    params = [norm(x) for x in destinations(event, "parameters")]
    if set(params) != {norm(up_proxy), norm(down_proxy)} or norm(speed_proxy) in params:
        raise ValueError(f"Gearbox Event parameter list incorrect: {params}")
    if any(o.attrib.get("class") == "ParameterCondition" for o in objects.values()):
        raise ValueError("ParameterCondition remains")
    if any(o.find("./relationship[@name='triggerConditions']") is not None for o in objects.values()):
        raise ValueError("triggerConditions remains")
    if norm(speed_proxy) in objects:
        raise ValueError("drivetrain_speed ParameterProxy remains")
    multi = {}
    for mid in (up, down):
        obj = objects.get(norm(mid))
        if obj is None or obj.attrib.get("class") != "MultiSound":
            raise ValueError(f"MultiSound missing: {mid}")
        if len(destinations(obj, "sounds")) != 4 or abs(float(prop(obj, "volume")) - 3) > 1e-4:
            raise ValueError(f"Four sounds / +3 dB mismatch: {mid}")
        multi[norm(mid)] = {"sounds": 4, "trigger_conditions": 0, "parent_volume_db": 3}
    spatialisers = [o for o in objects.values() if o.attrib.get("class") == "SpatialiserEffect"]
    if len(spatialisers) != 1 or norm(spatialisers[0].attrib["id"]) != norm(spatial_id):
        raise ValueError("V7.7 Spatialiser is missing")
    expected = {
        "stereoPosition": "0", "surroundPanDirection": "0", "surroundPanExtent": "360",
        "surroundPanRotation": "0", "userLFELevel": "-3", "stereoSeparation": "60",
        "stereoAxis": "0", "minimumDistance": "5", "maximumDistance": "30",
        "soundSize": "2", "minimumExtent": "40", "stereoToSurroundUserPanMode": "1",
        "distanceRolloffType": "3", "extentMode": "0", "LFEUpmixEnabled": "true",
        "overrideRange": "false",
    }
    for name, value in expected.items():
        actual = prop(spatialisers[0], name)
        if actual is None or actual.lower() != value.lower():
            raise ValueError(f"Spatialiser {name} mismatch: {actual} != {value}")
    master = next((o for o in objects.values() if o.attrib.get("class") == "EventMixerMaster"), None)
    if master is None:
        raise ValueError("EventMixerMaster missing")
    chains = destinations(master, "effectChain")
    if len(chains) != 1 or norm(chains[0]) not in objects:
        raise ValueError("Master effect chain missing")
    effects = destinations(objects[norm(chains[0])], "effects")
    if norm(spatial_id) not in [norm(x) for x in effects] or len(effects) < 2:
        raise ValueError("Spatialiser is detached from the master chain")
    last = objects.get(norm(effects[-1]))
    if last is None or last.attrib.get("class") != "MixerBusFader":
        raise ValueError("Master fader ordering changed")
    return {"conditions": 0, "parameter_proxies": 2, "spatialiser": norm(spatial_id),
            "spatialiser_properties": expected, "multisounds": multi}


def main():
    if len(sys.argv) != 9:
        raise SystemExit("usage: verify BANK GEARBOX_XML UP DOWN UP_PROXY DOWN_PROXY SPEED_PROXY SPATIALISER")
    bank, xml, up, down, up_proxy, down_proxy, speed_proxy, spatial = sys.argv[1:]
    result = {
        "result": "PASS",
        "compiled_bank": verify_binary(bank, up, down),
        "compiled_metadata": verify_metadata(xml, up, down, up_proxy, down_proxy, speed_proxy, spatial),
    }
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()

