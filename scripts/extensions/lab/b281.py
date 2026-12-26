"""Offline operation and synchronisation · 281–290."""
import json
from random import Random

TITLE = "Offline operation and synchronisation"


def network(seed, requests, jitter, drop):
    """Define latency, interruptions and bandwidths for a local test adapter."""
    if not 1<=requests<=512 or not 0<=drop<=1:
        raise ValueError()
    if isinstance(jitter,dict):
        latency,spread,rate=(jitter[k] for k in ("latencyMs","spreadMs","bytesPerSecond"))
        sizes=jitter["sizes"]
        if (len(sizes)!=requests or type(rate) is not int or rate<=0 or type(drop) is bool
                or any(type(n) is not int or n<0 for n in [latency,spread,*sizes])):
            raise ValueError("profile")
        rng=Random(seed)
        return [dict(lost=True) if rng.random()<drop else
                dict(lost=False,ms=latency+rng.randint(0,spread)+(size*1000+rate-1)//rate)
                for size in sizes]
    rng=Random(seed)
    return [None if rng.random()<drop else rng.randint(0,jitter) for _ in range(requests)]


def boot(online, cache):
    """Test initial start and reopening with local data stock separately."""
    if isinstance(cache,dict) and "entries" in cache:
        if type(online) is not bool or not isinstance(cache["entries"],list):
            raise ValueError("cache")
        status=boot(online,cache["entries"])
        return dict(state=status,loading=online,
            message={"fetch":"Data is loaded.","cached":"Stored data available.",
                     "offline-empty":"Offline. Connect to the first store."}[status])
    return "fetch" if online else "cached" if cache else "offline-empty"


def outbox(pending, events, acks):
    """Provide a local test queue with stable process IDs and visible status."""
    queue = {}
    for key, value in pending + events:
        if not isinstance(key, str) or not key or (key in queue and queue[key] != value):
            raise ValueError("ambiguous operation")
        queue[key] = value
    return [[k, v] for k, v in queue.items() if k not in acks]


def replay(deliveries):
    """Match repeated deliveries with the test server based on the process ID."""
    ledger={}
    for key,amount in deliveries:
        if key in ledger and ledger[key]!=amount:
            raise ValueError()
        ledger[key]=amount
    return dict(total=sum(ledger.values()),duplicates=len(deliveries)-len(ledger))


def conflict(base, local, remote):
    """Compare local and remote versions with common output data."""
    return merge(base, local, remote)["blocked"]


def merge(base, local, remote):
    """Merge, Reset and Manual Selection with Configured Rules."""
    if isinstance(base,dict) and set(base)=={"snapshot","rules"} and isinstance(base["rules"],dict) and isinstance(base["snapshot"],dict):
        snapshot=base["snapshot"]
        result=merge_fields(snapshot,local,remote)
        result["conflicts"]={}
        result["deferred"]=[]
        for key in list(result["blocked"]):
            choice=base["rules"].get(key,"defer")
            if choice not in ("local","remote","defer"):
                raise ValueError("rule")
            result["conflicts"][key]=dict(choice=choice,versions=[
                dict(present=key in side,value=side.get(key)) for side in (snapshot,local,remote)])
            if choice=="defer":
                result["deferred"].append(key)
                continue
            chosen=local if choice=="local" else remote
            if key in chosen:
                result["merged"][key]=chosen[key]
            result["blocked"].remove(key)
        return result
    return merge_fields(base,local,remote)


def merge_fields(base,local,remote):
    out={}
    blocked=[]
    missing=object()
    for k in sorted(set(base)|set(local)|set(remote)):
        a,b,c=(v.get(k,missing) for v in (base,local,remote))
        same=lambda x,y: x is y if missing is x or missing is y else json.dumps(x,sort_keys=True)==json.dumps(y,sort_keys=True)
        if not same(b,a) and not same(c,a) and not same(b,c):
            blocked.append(k)
        elif (v:=c if same(b,a) else b) is not missing:
            out[k]=v
    return dict(merged=out,blocked=blocked)


def retry(start, hints, limit):
    """Check backoff, maximum number of trials and server instructions with a test clock."""
    if type(limit) is not int or limit < 0 or any(hint < 0 for hint in hints):
        raise ValueError("invalid retry policy")
    times=[]
    for i,hint in enumerate(hints[:min(limit,32)]):
        start+=max(2**i,hint)
        times.append(start)
    return times


def cache(stored, now, ttl, source):
    """Capture age, source and update status for displayed test data."""
    if ttl < 0 or stored > now:
        raise ValueError("invalid cache age")
    return dict(age=now-stored,stale=now-stored>=ttl,source=source)


def account(user, events):
    """Local caches and pending actions tie to the active test account."""
    if not isinstance(user, str) or not user.strip():
        return []
    return [event for owner,event in events if user==owner]


def journey(events):
    """Automate a multi-stage user journey with network loss, restart, conflict and reconnection."""
    pending, server, blocked, confirmed = set(), set(), set(), set()
    online = True
    resolved = set()
    detailed = False
    for op, key in events:
        if op == "restart":
            saved = json.dumps([sorted(items) for items in (pending, blocked, confirmed, resolved)])
            pending, blocked, confirmed, resolved = map(set, json.loads(saved))
        elif op in ("offline", "online"):
            online = op == "online"
            detailed = True
        elif not isinstance(key, str) or not key:
            raise ValueError("missing operation id")
        elif op == "write":
            if key not in confirmed:
                pending.add(key)
        elif op == "conflict":
            if key not in pending or key in resolved or key in server:
                raise ValueError("unexpected conflict")
            blocked.add(key)
            detailed = True
        elif op == "resolve":
            if key not in blocked:
                raise ValueError("no open conflict")
            blocked.remove(key)
            resolved.add(key)
        elif op == "send":
            if online and key in pending and key not in blocked:
                server.add(key)
        elif op == "ack":
            if online and key in server:
                pending.discard(key)
                confirmed.add(key)
        else:
            raise ValueError("unknown event")
    result = dict(pending=sorted(pending), server=sorted(server))
    if detailed:
        result.update(blocked=sorted(blocked), confirmed=sorted(confirmed),
                      resolved=sorted(resolved), consistent=not pending and confirmed == server)
    return result


TOOLS = {
    281: (485, "Create network profiles for test runs", network, "{\"seed\":7,\"requests\":5,\"jitter\":30,\"drop\":0.1}"),
    282: (486, "Check start without connection", boot, "{\"online\":false,\"cache\":[]}"),
    283: (487, "Buffer offline writing processes", outbox, "{\"pending\":[[\"a\",\"first\"]],\"events\":[[\"b\",\"next\"],[\"a\",\"first\"]],\"acks\":[\"a\"]}"),
    284: (488, "Prevent multiple delivery", replay, "{\"deliveries\":[[\"a\",7],[\"a\",7],[\"b\",2]]}"),
    285: (489, "Explaining Conflicts of Simultaneous Change", conflict, "{\"base\":{\"a\":1},\"local\":{\"a\":2},\"remote\":{\"a\":3}}"),
    286: (490, "Test conflict strategies per data type", merge, "{\"base\":{\"a\":1,\"b\":1,\"c\":1},\"local\":{\"a\":2,\"b\":1},\"remote\":{\"a\":1,\"b\":2,\"c\":3}}"),
    287: (491, "Time limitation of repetitions", retry, "{\"start\":0,\"hints\":[10,0,0],\"limit\":3}"),
    288: (492, "Make Cache Validity Visible", cache, "{\"stored\":20,\"now\":90,\"ttl\":60,\"source\":\"db\"}"),
    289: (494, "Detach synchronization when changing users", account, "{\"user\":\"a\",\"events\":[[\"b\",\"other\"],[\"a\",\"mine\"]]}"),
    290: (495, "Offline travel completely lose weight", journey, "{\"events\":[[\"write\",\"1\"],[\"restart\",\"\"],[\"send\",\"1\"],[\"send\",\"1\"],[\"ack\",\"1\"]]}"),
}
