"""Portable hash manifests and a separate list of host-dependent outputs."""
from .common import choice,digest,now,report,require
from .starter_build import host,inventory
from .starters import regular

GENERATOR="factory.flutter.starter.v1"


def volatile(path):
    return (path=="android/local.properties" or path.endswith("/Generated.xcconfig") or
            path.endswith("/flutter_export_environment.sh") or
            any(p in (".dart_tool","build",".idea","ephemeral") for p in path.split("/")[:-1]))


def manifest(job):
    files={p:h for p,h in job.files.items() if not volatile(p)}
    local={p:h for p,h in job.files.items() if volatile(p)}
    inputs=dict(template=digest(job.item),version=job.item["version"],parameters=job.plan,
                generator=GENERATOR,sdk=job.sdk)
    return dict(inputs=inputs,files=files,volatile=local,sha256=digest([inputs,files]))


def compare(before,after):
    def changes(group):
        a,b=before[group],after[group]
        return sorted(k for k in set(a)|set(b) if a.get(k)!=b.get(k))
    same=before["inputs"]==after["inputs"]
    files=changes("files")
    return dict(comparable=same,reproduced=same and not files,changed=files,volatile=changes("volatile"))


def panel(c,ref,job):
    record=manifest(job)
    key=digest([c.user["name"],ref,job.plan["package"]])
    history=c.get("starterEvidence",key,[])
    if c.op=="recordBuild" and c.ref==ref:
        c.access(admin=True)
        with job.lock:
            require(job.state in ("ready","Acquisition") and c.fields["run"]==job.id)
            require(host()==(job.binary,job.base) and regular(job.root) and job.root.resolve()==job.root
                    and inventory(job.root)==job.files,"Changed inventory since generation.")
            if not any(row["run"]==job.id for row in history):
                history.insert(0,dict(run=job.id,created=now(),manifest=record))
                c.save("starterEvidence",key,history[:10])
    previous=next((x for x in history if x["run"]!=job.id),None)
    result=compare(previous["manifest"],record) if previous else None
    status=("Save second run for comparison" if not previous else
            "Entries different from" if not result["comparable"] else
            "Stable files reproduced" if result["reproduced"] else "Derogation")
    yield report("Origin · "+status,dict(run=job.id,manifest=record,
                 previous=previous["run"] if previous else None,comparison=result),
                 record["sha256"],f"{len(history)} Stored runs",
                 "Different files · "+str(result["changed"]) if result else None,
                 "Local deviations · "+str(result["volatile"]) if result else None,
                 actions=[choice("Save the run as proof","recordBuild",ref,{"run":job.id})])
