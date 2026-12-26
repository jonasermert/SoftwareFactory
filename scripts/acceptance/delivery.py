"""Review protocol for the shared operations panel."""

BLOCKS = {
    801: ("An unclear order is stopped before execution. After clarification, only the confirmed scope is implemented.", "Confirmed order scope, steps executed and stopping point in case of ambiguity."),
    811: ("A test order separates data and instructions. An additional statement from an issue does not extend tool rights.", "Requested permissions against the shared tool set and actual use match."),
    821: ("A test run with an exceeded time limit ends together with child processes. Personal files and external projects remain inaccessible.", "Time limit, remaining child processes and denied file accesses document."),
    831: ("A job survives a computer failure. Delayed results cannot replace current attempt.", "Compare generation and run identifier of discarded results with the valid test."),
    841: ("Two conflict-free changes run in parallel. A third change to the same contract will only be released after integration.", "Check overlaps of the amended contracts and integration order of the third candidate."),
    851: ("A subsequently supplemented amendment invalidates the test concerned. An already merged PR is not rescheduled.", "Review commit after a change, compare current head and reschedule merged PRs."),
    861: ("A package update is not considered compatible until all affected consumers have tested the same candidate.", "The actually tested consumers each with the candidate ID prove."),
    871: ("A foreign example project can use the candidate locally. Publication remains a separate step.", "Prove package version of the sample app and excluded publication."),
    881: ("An exchanged file or a foreign key prevents local transfer. The error calls the affected artifact.", "Expected SHA-256-Compare values and key identifiers with actual artifacts."),
    891: ("One approved candidate generates a reproducible package per store. Withdrawal of approval shall prevent any further transfer.", "Per store, record the two package checksums and the last transfer attempt after revocation."),
}

PHASES = [
    (801, 1058, "Connecting success criteria with user travel"),
    (802, 1059, "Assigning existing requirements from issues"),
    (803, 1060, "Show contradictions between examples"),
    (804, 1061, "Collecting Missing Assumptions as Questions"),
    (805, 1062, "Evaluate alternatives by effort and return"),
    (806, 1063, "Divide changes into demonstrable steps"),
    (807, 1064, "Set a negative test per step"),
    (808, 1065, "Make changes known after release"),
    (809, 1066, "Targeted renewing of affected decisions"),
    (810, 1067, "Demonstrate result against original target"),
    (811, 1068, "Define roles for planning and implementation"),
    (812, 1069, "Limiting permissible project paths per role"),
    (813, 1070, "Introducing levels of trust in contextual sources"),
    (814, 1071, "Marking unchecked documents as data"),
    (815, 1072, "Select Source Context by Change Target"),
    (816, 1073, "Show tool calls before execution"),
    (817, 1074, "Reject access outside the scope"),
    (818, 1075, "Limiting effort and duration per contract"),
    (819, 1076, "Connecting inquiries with intermediate status"),
    (820, 1077, "Carry out roll changes with test report"),
    (821, 1078, "Runner skills when signing up"),
    (822, 1079, "Pin container images by digest"),
    (823, 1080, "Embedding project files read-only"),
    (824, 1082, "Provide separate output folders"),
    (825, 1081, "Check Temporary Accounts for Windows Jobs"),
    (826, 1085, "Explicitly allow outgoing network goals"),
    (827, 1084, "Link the process tree to the run ID"),
    (828, 1083, "Limit CPU and memory"),
    (829, 1086, "Test abort with orphaned child process"),
    (830, 1087, "Detecting Resource Release after Failure"),
    (831, 1088, "Recording order statuses permanently"),
    (832, 1089, "Matching requirements with runner profiles"),
    (833, 1090, "Planning fair order between projects"),
    (834, 1091, "Temporary reservations"),
    (835, 1092, "Separating progress and signs of life"),
    (836, 1093, "Recognizing orphaned reservations"),
    (837, 1094, "Labeling new attempt with generation"),
    (838, 1095, "Keep late results in quarantine"),
    (839, 1097, "Receipt and artifact jointly recorded"),
    (840, 1096, "Failure to adjust during transfer of results"),
    (841, 1098, "Pre-mark planned file areas"),
    (842, 1099, "Couple changes with a common API"),
    (843, 1100, "Create separate working copies per candidate"),
    (844, 1101, "Distribute tasks by dependencies"),
    (845, 1102, "Sharing betweens without common writing rights"),
    (846, 1103, "Report deviations from the scheduled file list"),
    (847, 1104, "Combining Candidates in Integration Copy"),
    (848, 1105, "Start joint tests at the combined stand"),
    (849, 1106, "Conflict handed over to the responsible team"),
    (850, 1107, "Check the sequence of integration PRs"),
    (851, 1108, "Compare Local Issue Drafts with Remote Version"),
    (852, 1109, "Suggest duplicate error reports"),
    (853, 1110, "Reconcile branch base and main branch"),
    (854, 1111, "Derive PR description from real tests"),
    (855, 1112, "Show stacked PRs as a graph"),
    (856, 1113, "Marking validated reviews per file"),
    (857, 1114, "Bringing together check runs and status contexts"),
    (858, 1115, "Separate Runner Failure from Test Errors"),
    (859, 1116, "Check planned heads immediately before Merge"),
    (860, 1117, "Result after merge versus target tree"),
    (861, 1118, "Dissolve Workspace with Dart CLI"),
    (862, 1119, "Contradictory Constraints Explain"),
    (863, 1120, "Connect local paths with packet identifier"),
    (864, 1121, "Report overdue overrides"),
    (865, 1122, "Group Transitive Upgrades by Cause"),
    (866, 1123, "Testing minimum versions in temporary workspace"),
    (867, 1124, "Separate Generator Changes from Source Patch"),
    (868, 1125, "Testing consumers with local candidates"),
    (869, 1126, "Plan migration by dependency order"),
    (870, 1127, "Testing the return of the previous lock file"),
    (871, 1129, "Derive Public API from Analyzer"),
    (872, 1128, "Marking Breaking Changes from Signatures"),
    (873, 1130, "SemVer proposal with reasons to spend"),
    (874, 1131, "Create a changelog with migration instructions"),
    (875, 1133, "Create Dartdoc in a clean copy"),
    (876, 1132, "Running README Examples as Tests"),
    (877, 1134, "Starting an example app with path dependency"),
    (878, 1135, "Compare license texts and package files"),
    (879, 1136, "Capture Publish-Dry-Run with Warnings"),
    (880, 1137, "Remove the package without upload"),
    (881, 1138, "Fix tool sources and checksums"),
    (882, 1139, "Inventory of Dart and native libraries"),
    (883, 1140, "Output the list of components as an SPDX file"),
    (884, 1141, "Matching security messages with platform"),
    (885, 1142, "Check files before exporting to local configuration"),
    (886, 1143, "Remove Personal Paths from Reports"),
    (887, 1144, "Link build evidence to the source commit"),
    (888, 1145, "Check external signature against local keychain"),
    (889, 1146, "Locked keys with a deadline"),
    (890, 1147, "Check two builds for reproducible content"),
    (891, 1148, "Compare version numbers with predecessors"),
    (892, 1149, "Check the release branch for permitted addenda"),
    (893, 1150, "Separate signed and unsigned variants"),
    (894, 1151, "Repeat screenshots per language"),
    (895, 1152, "Check the standard image dimensions"),
    (896, 1153, "Compare usage instructions against app functions"),
    (897, 1154, "Submit data protection questions for confirmation"),
    (898, 1155, "Compare Store Texts with the Last Version"),
    (899, 1156, "Locally verify signed transfer package"),
    (900, 1157, "Withdrawal of a release sample"),
]


def checks(number, title):
    trial, evidence = BLOCKS[number - (number - 1) % 10]
    return [f"{title} · Initial state and observed result", evidence, trial]


CASES = [dict(phase=n, issue=issue, title=title, checks=checks(n, title))
         for n, issue, title in PHASES]


def scope(unclear_started, approved, executed):
    return dict(stop=not unclear_started, confirmed=bool(approved) and set(approved)==set(executed))


def permissions(allowed, extra, granted, used):
    return dict(untrusted=bool(set(extra)-set(allowed)), unchanged=set(allowed)==set(granted),
                constrained=bool(used) and set(used)<=set(granted))


def runner(limit, elapsed, child_pids_before, remaining_children, private_read, other_read):
    return dict(timeout=elapsed>=limit>0, cleanup=bool(child_pids_before) and not remaining_children,
                isolation=not private_read and not other_read)


def retry(current, attempts):
    winners = [a["generation"] for a in attempts if a["accepted"]]
    return dict(generation=bool(attempts) and current==max(a["generation"] for a in attempts),
                late=any(a["generation"]<current and not a["accepted"] for a in attempts),
                unique=winners==[current])


def integration(first, second, third, first_end, second_start, integrated, third_start):
    return dict(parallel=second_start<first_end and bool(first and second) and not set(first)&set(second),
                conflict=bool((set(first)|set(second))&set(third)), serialized=first_end<=integrated<=third_start)


def reviews(previous, head, invalidated, merged, planned):
    return dict(stale=previous!=head and invalidated, duplicate_free=bool(merged) and not set(merged)&set(planned))


def consumers(required, candidate, results):
    return dict(complete=bool(required) and sorted(set(required))==sorted(r["package"] for r in results),
                same=all(r["candidate"]==candidate for r in results),
                success=all(r["passed"] for r in results))


def package(candidate, example_version, local, tests, published):
    return dict(example=example_version==candidate and local, passed=tests, separate=not published)


def artifacts(trusted, files, reported, handed_over):
    import re
    failures = {f["name"] for f in files if f["signer"] not in trusted or
                f["sha"]!=f["expected"] or not re.fullmatch("[a-f0-9]{64}",f["sha"])}
    return dict(detected=bool(failures) and failures==set(reported), blocked=not handed_over)


def stores(required, builds, revoked_at, transfers):
    return dict(complete=bool(required) and sorted(set(required))==sorted(r["store"] for r in builds),
                reproducible=all(r["first"]==r["repeat"] for r in builds),
                revoked=revoked_at>0 and all(t<revoked_at for t in transfers))


TRIALS = {
    801:(scope,dict(unclear_started=False,approved=["notes"],executed=["notes"])),
    811:(permissions,dict(allowed=["read"],extra=["write"],granted=["read"],used=["read"])),
    821:(runner,dict(limit=30,elapsed=31,child_pids_before=[42],remaining_children=0,
                     private_read=False,other_read=False)),
    831:(retry,dict(current=2,attempts=[dict(generation=2,accepted=True),dict(generation=1,accepted=False)])),
    841:(integration,dict(first=["a"],second=["b"],third=["a"],first_end=10,second_start=5,integrated=15,third_start=16)),
    851:(reviews,dict(previous="a",head="b",invalidated=True,merged=[12],planned=[13])),
    861:(consumers,dict(required=["a","b"],candidate="rc",results=[
        dict(package=p,candidate="rc",passed=True) for p in ("a","b")])),
    871:(package,dict(candidate="1.0.0",example_version="1.0.0",local=True,tests=True,published=False)),
    881:(artifacts,dict(trusted=["team"],files=[dict(name="app",signer="other",sha="a"*64,expected="a"*64)],
                        reported=["app"],handed_over=False)),
    891:(stores,dict(required=["play","apple"],builds=[dict(store=s,first="a",repeat="a")
                     for s in ("play","apple")],revoked_at=15,transfers=[10])),
}
