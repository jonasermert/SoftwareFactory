"""Install a previously generated directory without replacing an existing target."""
import ctypes
import os
import sys

from .common import card,choice,digest,require
from .starter_build import host,inventory
from .starters import component,regular


def exclusive_move(source,target):
    # A check followed by a normal POSIX rename can replace an empty directory.
    if os.name=="nt":
        os.rename(source,target)
        return
    libc=ctypes.CDLL(None,use_errno=True)
    src,dst=os.fsencode(source),os.fsencode(target)
    if sys.platform=="linux" and hasattr(libc,"renameat2"):
        result=libc.renameat2(-100,src,-100,dst,1)  # RENAME_NOREPLACE
    elif sys.platform=="darwin" and hasattr(libc,"renamex_np"):
        result=libc.renamex_np(src,dst,4)  # RENAME_EXCL
    else:
        raise OSError("Exclusive takeover not available.")
    if result!=0:
        code=ctypes.get_errno()
        raise OSError(code,os.strerror(code))


def binding(job):
    return digest([job.id,job.item,job.plan,job.sdk,job.files,str(job.base)])


def install(job,token):
    with job.lock:
        require(job.state=="ready" and token==binding(job),"Preview no longer current.")
        binary,base=host()
        name=job.plan["package"]
        require(binary==job.binary and base==job.base and component(name))
        require(job.root.parent.parent==base and regular(job.root.parent) and
                regular(job.root) and job.root.resolve()==job.root and job.root.is_dir())
        require(inventory(job.root)==job.files,"Created files modified. Please re-create.")
        target=base/name
        require(regular(target) and not target.exists(),"Target already identified.")
        try:
            exclusive_move(job.root,target)
        except OSError:
            require(False,"Takeover not possible. Checking the goal, rights and file system.")
        job.state="Acquisition"
        job.root=target
        try:
            job.cleanup()
        except OSError:
            job.error="Check empty temporary folders on the host."


def panel(c,ref,job):
    name=job.plan["package"]
    if c.op=="install" and c.ref==ref:
        c.access(admin=True)
        require(c.fields.get("Package")==name,"Repeat package names for confirmation.")
        install(job,c.fields["token"])
    if job.state=="Acquisition":
        yield card("Project taken over · "+name,"Target · FACTORY_STARTER_ROOT/"+name,
                   "After own Git-Commit and Origin assignment, the registration from phase 96 check.",
                   "python -m scripts.extensions.p096 PATH OWNER/REPO --key "+name.replace("_","-")+" --scope ZIEL")
    elif job.state=="ready":
        yield card("Check of takeover",f"Target · FACTORY_STARTER_ROOT/{name}",binding(job),
                   "Only in a free folder. The project name confirms the takeover.",
                   actions=[choice("Taking over the project","install",ref,{"token":binding(job)},Package=name)])
