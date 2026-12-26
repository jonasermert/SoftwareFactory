"""Local visual regression run. Requires the optional Playwright and Pillow packages."""
import argparse
import hashlib
import json
from pathlib import Path
import time
from urllib.parse import urlsplit, unquote


def compare(reference, actual, output):
    from PIL import Image, ImageChops
    with Image.open(reference) as a, Image.open(actual) as b:
        if a.size!=b.size:
            return dict(sizeChanged=True)
        diff = ImageChops.difference(a.convert("RGB"),b.convert("RGB"))
        red,green,blue = diff.split()
        mask = ImageChops.lighter(red,ImageChops.lighter(green,blue))
        mask.point(lambda v:255 if v else 0).save(output)
        total = a.width*a.height
        changed = total-mask.histogram()[0]
        return dict(sizeChanged=False,changed=changed,ratio=changed/total,bounds=mask.getbbox())


def asset(build, address):
    url = urlsplit(address)
    if url.netloc!="127.0.0.1" or url.scheme!="http" or not url.path.startswith("/demo/"):
        return None
    rel = unquote(url.path[6:]) or "index.html"
    path = (build/rel).resolve()
    return path if path.is_relative_to(build) and path.is_file() else None


def probe(build, destination, ready, baseline=None, browser="chromium", executable=None):
    from playwright.sync_api import sync_playwright
    build = Path(build).resolve(strict=True)
    target = Path(destination).resolve()
    if target.is_relative_to(build) or not (build/"index.html").is_file():
        raise ValueError("Separate build and report")
    target.mkdir(exist_ok=False)
    profiles = [("mobile",390,844),("desktop",1440,900)]
    result = {}
    with sync_playwright() as pw:
        engine = getattr(pw,browser) if browser in ("chromium","firefox","webkit") else None
        if not engine:
            raise ValueError("browser")
        client = engine.launch(executable_path=executable)
        for key,width,height in profiles:
            context = client.new_context(viewport=dict(width=width,height=height),locale="en-US",
                                         reduced_motion="reduce",service_workers="block",timezone_id="UTC")
            page = context.new_page()
            failed,loaded,errors = [],[],[]
            def handle(route):
                path = asset(build, route.request.url)
                if path is None:
                    failed.append("blocked-or-missing")
                    return route.abort()
                loaded.append(path.stat().st_size)
                route.fulfill(path=path)
            context.route("**/*",handle)
            page.on("pageerror",lambda exc:errors.append(type(exc).__name__))
            start = time.monotonic()
            page.goto("http://127.0.0.1/demo/",wait_until="domcontentloaded")
            page.locator(ready).first.wait_for(state="visible",timeout=15000)
            ready_ms = round(1000*(time.monotonic()-start))
            page.evaluate("document.fonts.ready.then(()=>true)")
            picture = target/(key+".png")
            page.screenshot(path=picture,animations="disabled",caret="hide")
            focus = []
            for _ in range(6):
                page.keyboard.press("Tab")
                focus.append(page.evaluate("""() => {
                  const el=document.activeElement, r=el.getBoundingClientRect();
                  return {tag:el.tagName, index:[...document.querySelectorAll('*')].indexOf(el),
                    visible:r.width>0 && r.height>0 && r.bottom>0 && r.top<innerHeight && r.right>0 && r.left<innerWidth};
                }"""))
            result[key] = dict(browser=browser,version=client.version,width=width,height=height,
                               screenshot=hashlib.sha256(picture.read_bytes()).hexdigest(),
                               readyMs=ready_ms,bytes=sum(loaded),requests=len(loaded),
                               errors=errors,failed=failed,focus=focus,
                               overflow=page.evaluate("document.documentElement.scrollWidth>innerWidth"))
            if baseline:
                prior = json.loads((Path(baseline)/"report.json").read_text(encoding="utf-8"))[key]
                reference = Path(baseline)/picture.name
                if any(prior[k]!=result[key][k] for k in ("browser","version","width","height")):
                    raise ValueError("Deviating browser profile")
                if hashlib.sha256(reference.read_bytes()).hexdigest()!=prior["screenshot"]:
                    raise ValueError("Reference modified")
                result[key]["diff"] = compare(reference,picture,target/(key+"-diff.png"))
            context.close()
        client.close()
    (target/"report.json").write_text(json.dumps(result,indent=2),encoding="utf-8")
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("build")
    parser.add_argument("destination")
    parser.add_argument("--ready",required=True)
    parser.add_argument("--baseline")
    parser.add_argument("--browser",choices=("chromium","firefox","webkit"),default="chromium")
    parser.add_argument("--executable")
    results = probe(**vars(parser.parse_args()))
    return int(any(r["errors"] or r["failed"] or r["overflow"] or r.get("diff",{}).get("changed")
                   or r.get("diff",{}).get("sizeChanged") for r in results.values()))


if __name__=="__main__":
    raise SystemExit(main())
