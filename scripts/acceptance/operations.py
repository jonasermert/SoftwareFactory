"""Review protocol for the shared operations panel."""

BLOCKS = {
    901: ("A simulated error rate stops the next test group. The previous version still opens the data stock correctly.", "Evidence error rate, stop limit and opening the current data stock with the pre-version."),
    911: ("A synthetic crash is assigned to the correct build and backed up by a previously failed test.", "Build ID, record affected sessions and regression test before and after the fix."),
    921: ("An internal failure appears only after release on the public side. Internal error messages remain private.", "Compare release time and public reporting with internal disruption."),
    931: ("Two roles see only permitted projects. Buzz and detail views match the visible data.", "Compare per role allowed and visible projects as well as sums of detailed values."),
    941: ("A comparison shows time gain and follow-up costs for identical tasks. Missing data is not counted as savings.", "Time savings for identical tasks including rework and waiting time."),
    951: ("A new person finds from the failed run to the verified solution all the necessary steps without internal help.", "Accompany new users from error message to verified solution and record need for help."),
    961: ("After a simulated computer loss, a fresh profile starts with the same open jobs. No action is triggered twice.", "Compare open orders before and after restoration as well as multiple actions."),
    971: ("A long mixed operation with failures remains in the agreed resource budget. After restart, queue and reports match.", "Match peak values for memory and waiting time as well as the queue after restart."),
    981: ("A second person operates a fresh system and documents unresolved blockers. A missing mandatory document prevents the recommendation.", "Document the identity of the independent audit, lack of evidence and impact on the recommendation."),
    991: ("Phase 1000 ends with a documented human decision including evidence, limits and return path for each released target platform.", "Human decision and for each released platform record proof, limits and return."),
}

PHASES = [
    (901, 1158, "Manage internal test groups with expiration date"),
    (902, 1159, "Create installation aid per platform"),
    (903, 1160, "Connect Build and feedback channel"),
    (904, 1161, "Capture feedback with user travel"),
    (905, 1162, "Define minimum sample per test group"),
    (906, 1163, "Observe observation windows before expansion"),
    (907, 1164, "Test termination criteria for real measurements"),
    (908, 1165, "Prepare for a previous build"),
    (909, 1166, "Checking compatibility of older data readers"),
    (910, 1167, "Replaying stopped distribution with checklist"),
    (911, 1168, "Importing local Flutter error exports"),
    (912, 1169, "Classify untreated asynchronous errors"),
    (913, 1170, "Connect Build ID with Debug Symbols"),
    (914, 1171, "Dart-Stacktrace symbolize locally"),
    (915, 1172, "Remove Personal Data from Frames"),
    (916, 1173, "Form stable error signatures per component"),
    (917, 1174, "Affected sessions instead of raw events count"),
    (918, 1175, "Defining New Regression vs Pre-version"),
    (919, 1176, "Creating a minimal reproduction project"),
    (920, 1177, "Link the failure group to a passing regression test"),
    (921, 1178, "Capture components with responsible team"),
    (922, 1179, "Calculate availability from measurement points"),
    (923, 1180, "Unknown periods separately"),
    (924, 1181, "Group disturbances by affected functions"),
    (925, 1182, "Review the editorial review of a public short report"),
    (926, 1183, "Show maintenance windows in local time zone"),
    (927, 1184, "Visibly mark outdated status data"),
    (928, 1185, "Calculate Remediation Time from Event Sequence"),
    (929, 1186, "Link follow-up with follow-up"),
    (930, 1187, "Check status page without internal project data"),
    (931, 1188, "Maintain product groups for apps and packages"),
    (932, 1189, "Deposit responsibilities and representations"),
    (933, 1190, "Record available test times per platform"),
    (934, 1191, "Take over active task load from queue"),
    (935, 1192, "Connecting delivery dates with dependencies"),
    (936, 1193, "Calculate critical path with buffers"),
    (937, 1194, "Evaluate additional runner as a scenario"),
    (938, 1195, "Split costs for shared builds"),
    (939, 1196, "Create project transfer with open reviews"),
    (940, 1197, "Testing key figures against role rights"),
    (941, 1198, "Select fixed-size settlement contracts"),
    (942, 1199, "Measure manual processing time separately"),
    (943, 1200, "Record waiting time before runner start"),
    (944, 1201, "Import tool costs per attempt"),
    (945, 1202, "Include rework and repetition"),
    (946, 1203, "Classify found errors by severity"),
    (947, 1204, "Marking false reports by review"),
    (948, 1205, "Marking measurement series with small samples"),
    (949, 1206, "Triggering a budget warning before further running"),
    (950, 1207, "Calculate benefits over initial measurement"),
    (951, 1208, "Link error types to manuals"),
    (952, 1209, "Versioning proven repair steps"),
    (953, 1210, "Instructions for binding to suitable SDK stands"),
    (954, 1211, "Automatically highlight outdated examples"),
    (955, 1212, "Search for stackframes and diagnostic codes"),
    (956, 1213, "Filter hits by platform and project"),
    (957, 1214, "Showing Stepwise Troubleshooting in the Dashboard"),
    (958, 1215, "Accepting success or discontinuation of instructions"),
    (959, 1216, "Adopt recurring questions in templates"),
    (960, 1217, "Performing Unaccompanied Entry with Test Person"),
    (961, 1218, "Classify profile stock by protection need"),
    (962, 1219, "Exclude local access data of exports"),
    (963, 1220, "Create a consistent SQLite backup in operation"),
    (964, 1221, "Assign artifacts by manifest"),
    (965, 1222, "Adjust retention to the storage limit"),
    (966, 1223, "Starting recovery in a separate profile"),
    (967, 1224, "Testing the change of scheme on backup copy"),
    (968, 1225, "Compare Open Receipts with Runners"),
    (969, 1226, "Measure recovery time and data loss"),
    (970, 1227, "Repeat the reversal independently"),
    (971, 1228, "Form load profile from anonymized order sizes"),
    (972, 1229, "Run multiple web sessions in parallel"),
    (973, 1230, "Windows Engine repeatedly start and stop"),
    (974, 1231, "Loading large git histories gradually"),
    (975, 1232, "Scarce storage space during export simulating"),
    (976, 1233, "Reset network interruption during upload"),
    (977, 1234, "Detecting time delay between computers"),
    (978, 1235, "Overloaded runners in controlled relief"),
    (979, 1236, "Check restart after forced process end"),
    (980, 1237, "Evaluate long-term measurement with error protocol"),
    (981, 1238, "Re-fixing representative projects"),
    (982, 1239, "Setting up a new Windows test profile"),
    (983, 1240, "Start browser profiles without an existing session"),
    (984, 1244, "Create starters with local memory"),
    (985, 1245, "Feature in bestehende App integrate"),
    (986, 1243, "Executing Packet Migration via Two Consumers"),
    (987, 1242, "Runners canceled during the removal"),
    (988, 1241, "Board from backup restore"),
    (989, 1246, "Checking transfer package with full origin"),
    (990, 1247, "Independent verification report with residual deficiencies"),
    (991, 1248, "Consolidate acceptance criteria from all stages"),
    (992, 1249, "Compare evidence with current source status"),
    (993, 1250, "Marking missing or obsolete tests"),
    (994, 1251, "Operating expenses compared to phase 500 vergleichen"),
    (995, 1252, "Limiting platforms with residual problems"),
    (996, 1253, "Linking open risks with decision makers"),
    (997, 1254, "Confirming the way back for each target platform"),
    (998, 1255, "Final check the installation and operation manual"),
    (999, 1256, "Recommendation for release independently"),
    (1000, 1257, "Deciding on release, rework or stopping"),
]


def checks(number, title):
    trial, evidence = BLOCKS[number - (number - 1) % 10]
    return [f"{title} · Initial state and observed result", evidence, trial]


CASES = [dict(phase=n, issue=issue, title=title, checks=checks(n, title))
         for n, issue, title in PHASES]


def rollout(errors, sessions, threshold_percent, stopped, previous_reads):
    return dict(sample=0<=errors<=sessions and sessions>0,
                threshold=0<threshold_percent<=100 and 100*errors>=threshold_percent*sessions,
                paused=stopped, rollback=previous_reads)


def crash(build, symbols, affected, sessions, before, after):
    return dict(mapping=build==symbols, counts=bool(affected) and len(set(affected))==sessions,
                regression=before>0 and after==0)


def status(approved, published, private_markers, public_message):
    return dict(approval=0<approved<=published, private=bool(private_markers) and
                not any(s.casefold() in public_message.casefold() for s in private_markers))


def portfolio(views):
    return dict(roles=len({v["role"] for v in views})>=2,
                scope=all(sorted(set(v["allowed"]))==sorted(r["project"] for r in v["rows"]) for v in views),
                totals=all(v["total"]==sum(r["value"] for r in v["rows"]) for v in views))


def costs(expected, rows, claimed_saving):
    actual = sum(r["baseline"]-r["work"]-r["wait"]-r["rework"] for r in rows)
    return dict(complete=bool(expected) and sorted(set(expected))==sorted(r["id"] for r in rows),
                measured=all(r["baseline"]>0 and r["work"]>0 for r in rows),
                net=actual==claimed_saving)


def knowledge(steps, sdk, guide_sdk, assistance):
    return dict(sequence=steps==["failure","guide","fix","verify"], compatible=sdk==guide_sdk, independent=assistance==0)


def recovery(pending, restored, triggered):
    return dict(restored=bool(pending) and sorted(pending)==sorted(restored),
                once=len(triggered)==len(set(triggered)), known=set(triggered)<=set(pending))


def endurance(samples, memory_limit, wait_limit, queue, reports):
    return dict(load=len(samples)>=2 and any(s["failure"] for s in samples),
                memory=all(s["mb"]<=memory_limit for s in samples),
                latency=all(s["wait"]<=wait_limit for s in samples),
                consistent=bool(queue) and sorted(queue)==sorted(reports))


def rehearsal(owner, reviewer, required, supplied, blockers, recommended):
    return dict(independent=owner.casefold().strip()!=reviewer.casefold().strip(),
                missing=bool(set(required)-set(supplied)), blocked=blockers>0 and not recommended)


def decision(actor, reviewer, outcome, approved, records, unresolved):
    return dict(review=actor.casefold().strip()!=reviewer.casefold().strip(),
                outcome=outcome in ("release","rework","stop"),
                coverage=sorted(set(approved))==sorted(r["platform"] for r in records),
                evidence=all(all(r[k].strip() for k in ("reference","limits","rollback")) for r in records),
                consistent=(bool(approved) and unresolved==0) if outcome=="release" else not approved)


TRIALS = {
    901:(rollout,dict(errors=3,sessions=100,threshold_percent=2,stopped=True,previous_reads=True)),
    911:(crash,dict(build="rc",symbols="rc",affected=["a","a","b"],sessions=2,before=1,after=0)),
    921:(status,dict(approved=10,published=11,private_markers=["internal"],public_message="maintenance")),
    931:(portfolio,dict(views=[dict(role=r,allowed=[p],rows=[dict(project=p,value=10)],total=10)
                               for r,p in [("reader","x"),("operator","y")]])),
    941:(costs,dict(expected=["a"],rows=[dict(id="a",baseline=50,work=20,wait=10,rework=5)],claimed_saving=15)),
    951:(knowledge,dict(steps=["failure","guide","fix","verify"],sdk="3.41",guide_sdk="3.41",assistance=0)),
    961:(recovery,dict(pending=["a","b"],restored=["b","a"],triggered=["a"])),
    971:(endurance,dict(samples=[dict(mb=40,wait=2,failure=True),dict(mb=30,wait=1,failure=False)],
                        memory_limit=50,wait_limit=3,queue=["a"],reports=["a"])),
    981:(rehearsal,dict(owner="a",reviewer="b",required=["one","two"],supplied=["one"],blockers=1,recommended=False)),
    991:(decision,dict(actor="a",reviewer="b",outcome="release",approved=["web"],
                       records=[dict(platform="web",reference="demo",limits="test only",rollback="previous")],
                       unresolved=0)),
}
