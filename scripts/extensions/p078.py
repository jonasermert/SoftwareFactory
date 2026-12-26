"""Phase 78 · Test Flutter-Golden Tests with Visual Difference."""
import base64
import struct
import zlib
import re
from .common import card,choice,require,digest,checkout,json_field
from scripts.stability import name

TITLE = "Golden comparison"


def png(w,h,pixels):
    def chunk(tag,body):
        return struct.pack(">I",len(body))+tag+body+struct.pack(">I",zlib.crc32(tag+body))
    raw=b"".join(b"\0"+pixels[i:i+w*4] for i in range(0,len(pixels),w*4))
    data=(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,6,0,0,0))
          +chunk(b"IDAT",zlib.compress(raw))+chunk(b"IEND",b""))
    return base64.b64encode(data).decode()


def compare(before,after,width):
    require(width>0 and len(before)==len(after) and len(after)%(4*width)==0)
    count=0
    left,top,right,bottom=width,len(after),0,0
    image=bytearray(b"\x22\x22\x22\xff"*(len(after)//4))
    for i in range(0,len(after),4):
        if before[i:i+4]==after[i:i+4]:
            continue
        count+=1
        y,x=divmod(i//4,width)
        left,top,right,bottom=min(left,x),min(top,y),max(right,x),max(bottom,y)
        image[i:i+4]=b"\xff\x79\x00\xff"
    return count,[left,top,right,bottom] if count else None,bytes(image)


def unpack(data,size):
    raw=base64.b64decode(data,validate=True)
    stream=zlib.decompressobj()
    try:
        pixels=stream.decompress(raw,size+1)
    except zlib.error as exc:
        raise ValueError("Image damaged") from exc
    require(stream.eof and len(pixels)==size and not stream.unused_data)
    return pixels


def panel(c):
    _,head=checkout(c)
    if c.operator:
        yield card("Flutter-Golden","Read RGBA as hex or compressed PNG parts from the CLI in order.",
            actions=[choice("Reading the picture","upload",**{"Enter JSON":'{"widget":"Login","renderer":"skia","font":"Geist","width":1,"height":1,"rgba":"ffffffff"}'})])
    if c.op=="upload":
        require(head)
        v=json_field(c)
        w,h=v["width"],v["height"]
        require(type(w) is int and type(h) is int and w>0 and h>0 and w*h<=4194304)
        meta=dict(widget=name(v["widget"]),renderer=name(v["renderer"]),font=name(v["font"]),width=w,height=h)
        if "part" in v:
            require(v["commit"]==head and 1<=v["part"]<=v["total"]<=512 and len(v["data"])<=48000)
            key=digest([meta,head,c.user["name"]])
            item=c.get("upload",key,{}) if v["part"]!=1 else {}
            require(item.get("next",1)==v["part"] and item.get("sha",v["sha"])==v["sha"])
            data=item.get("data","")+v["data"]
            if v["part"]<v["total"]:
                c.save("upload",key,dict(next=v["part"]+1,sha=v["sha"],data=data))
                yield card(f"Part {v['part']} of {v['total']} eingelesen")
                return
            pixels=unpack(data,4*w*h)
            require(__import__("hashlib").sha256(pixels).hexdigest()==v["sha"])
            c.save("upload",key,{})
            v["rgba"]=pixels.hex()
        require(re.fullmatch(r"[a-fA-F0-9]+",v["rgba"]) and len(v["rgba"])==8*w*h)
        c.save("image",digest(meta),dict(meta,rgba=v["rgba"],commit=head))
    for image in c.all("image"):
        w,h=image["width"],image["height"]
        key=digest({k:v for k,v in image.items() if k not in ("rgba","commit")})
        token=digest([image,c.get("baseline",key)])
        if c.op=="accept" and c.ref==token:
            require(head==image["commit"] and c.fields["Reason"].strip())
            c.save("baseline",key,dict(image,reason=c.fields["Reason"],actor=c.user["name"]))
        base=c.get("baseline",key)
        current=bytes.fromhex(image["rgba"])
        frames=[png(w,h,current)]
        summary="Reference missing · open"
        if base:
            previous=bytes.fromhex(base["rgba"])
            count,bounds,diff=compare(previous,current,w)
            frames=[png(w,h,b) for b in (previous,current,diff)]
            summary=f"{count} different pixels · Area {bounds or '–'} · Baseline {base['commit']}"
        yield card(image["widget"],image["renderer"]+" · "+image["font"]+f" · {w}×{h}",image["commit"],
            summary if head==image["commit"] else "Updating required",images=frames,
            actions=[choice("Confirming the image","accept",digest([image,base]),Reason="Reason")] if c.operator and head==image["commit"] else [])


def example(t):
    x=bytes(16)
    t.assertEqual(compare(x,x,2)[0],0)
    t.assertEqual(compare(x,x[:-1]+b"x",2)[:2],(1,[1,1,1,1]))
    data=base64.b64encode(zlib.compress(x))
    t.assertEqual(unpack(data,len(x)),x)
    from scripts.access import Denied
    t.assertRaises(Denied,unpack,data,2)
    t.assertTrue(png(2,2,x).startswith("iVBOR"))

if __name__=="__main__":
    import argparse,json,hashlib
    from PIL import Image
    p=argparse.ArgumentParser(description="PNG → JSON lines for the Golden Comparison (Pillow required))")
    for field in ("png","commit","widget","renderer","font"):
        p.add_argument(field)
    args=p.parse_args()
    with Image.open(args.png,formats=["PNG"]) as im:
        require(im.width*im.height<=4194304)
        pixels=im.convert("RGBA").tobytes()
        data=base64.b64encode(zlib.compress(pixels)).decode()
        for i in range(0,len(data),48000):
            print(json.dumps(dict(width=im.width,height=im.height,commit=args.commit,widget=args.widget,
                renderer=args.renderer,font=args.font,sha=hashlib.sha256(pixels).hexdigest(),part=i//48000+1,
                total=(len(data)+47999)//48000,data=data[i:i+48000])))
