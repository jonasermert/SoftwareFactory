"""Review protocol for the shared operations panel."""

BLOCKS = {
    701: ("A small change saves test time. A deliberately hidden error forces the wider suite and remains visible.", "Measure comparison run and shortened run. If there is a hidden error, re-run the full suite."),
    711: ("A sporadic test is repeated, gets a cause and can only be removed from observation after stable runs.", "Failed attempts and subsequent uninterrupted success series with cause."),
    721: ("An intentionally shifted button creates a localized image difference. An unauthorized change of reference remains blocked.", "Compare limits of image difference with the target widget and write privileges for the template."),
    731: ("An installed deceleration is detected under the same measuring conditions. After the correction, the app reaches its budget again.", "Record the measuring device, measurement profile and p95 before and after the correction to the budget."),
    741: ("An update on a reserved Android test device preserves sample data. After a runner failure, the device is checked again.", "Match reservation time, data checksums and re-checking of devices after runner failure."),
    751: ("An app runs on two simulator sizes and an approved device. A broken run does not leave a temporary simulator.", "Name simulator sizes, device release and remaining temporary simulators."),
    761: ("An existing session is updated to a new status under a subpath. No browser loads outdated assets.", "Check subpath and loaded asset versions of an existing browser session."),
    771: ("A fresh Windows VM installs, updates and removes the factory. An optional secured user profile remains recoverable.", "Check installation order and recovery of the optionally secured Windows profile."),
    781: ("On both desktops, two people open and save the same file and can cancel the dialog without side effects.", "file content before and after cancellation in Linux and macOS abgleichen."),
    791: ("A user journey runs with identical data set on all agreed platforms. Any missing platform remains explicitly open.", "Compare mandatory platforms, data status and results of the same user journey."),
}

PHASES = [
    (701, 958, "Read test identifiers from real runs"),
    (702, 959, "Normalize Coverage with Source Paths"),
    (703, 960, "Update test dependencies per commit"),
    (704, 961, "Recognize altered public symbols"),
    (705, 962, "Identify affected consumers recursively"),
    (706, 963, "Mark Dynamic Calls as Unsafe"),
    (707, 964, "Complete Run for Force Critical Paths"),
    (708, 965, "Measure selection against full suite"),
    (709, 966, "Reduction of missed errors to selection rule"),
    (710, 967, "Calibrate thresholds per project"),
    (711, 968, "Record test order and seed"),
    (712, 969, "Repeat with identical inputs"),
    (713, 970, "Order systematic variation"),
    (714, 971, "Identify shared file accesses"),
    (715, 972, "Log Unsolved timers and streams"),
    (716, 973, "Grouping timeouts by host"),
    (717, 974, "Distinguishing Infrastructure Errors from Assertion Errors"),
    (718, 975, "Represent instability with sample size"),
    (719, 976, "Manage quarantine with expiration date"),
    (720, 977, "Confirm repair over multiple runs"),
    (721, 978, "Record reference profile with fonts and renderers"),
    (722, 979, "Trigger widget recordings after a stable frame"),
    (723, 980, "Put animated content on a fixed time"),
    (724, 981, "Delimit masks with justification and area"),
    (725, 982, "Spatially grouping pixel deviations"),
    (726, 984, "Detect layout shifts separately"),
    (727, 983, "Before and after synchronously zooming"),
    (728, 985, "Create reference changes as your own patch"),
    (729, 986, "Capture consent of a second person"),
    (730, 987, "Repeat reference status on new runner"),
    (731, 988, "Prepare Profilebuild for Measurements"),
    (732, 989, "Separately capture cold start and hot start"),
    (733, 990, "Measure time until first interaction"),
    (734, 991, "Import frame times of a scroll route"),
    (735, 992, "Separating grid and UI work"),
    (736, 993, "Compare memory after ten navigations"),
    (737, 994, "Watch image cache under load"),
    (738, 995, "Calculate the variation of several measurement series"),
    (739, 996, "Limiting Budget Violations on Commit"),
    (740, 997, "Repeat correction on the same device"),
    (741, 998, "Register ADB devices with test release"),
    (742, 999, "Compare API Level and ABI with Order"),
    (743, 1000, "Reserve test device for time windows"),
    (744, 1001, "Starting the emulator from a known snapshot"),
    (745, 1002, "Check APK identity before installation"),
    (746, 1003, "Perform initial installation with synthetic accounts"),
    (747, 1004, "Executing an update on existing data"),
    (748, 1005, "Provoke withdrawal of authorization and end of the process"),
    (749, 1006, "Exporting diagnoses without device identifier"),
    (750, 1007, "Re-release device after cleaning"),
    (751, 1008, "Check Xcode Selection and Runtime"),
    (752, 1009, "Validate Xcode Project and Scheme"),
    (753, 1010, "Resolve Swift Packages and Pods from Lock Files"),
    (754, 1011, "Create a simulator with its own identifier"),
    (755, 1012, "Set language and region specifications"),
    (756, 1013, "Test bundle on iPhone and iPad Execution"),
    (757, 1014, "Reset permission dialog in the simulator"),
    (758, 1015, "Start instrument sample with existing test profile"),
    (759, 1016, "Connect XCResult findings with widget testing"),
    (760, 1017, "Cleaning up temporary equipment after termination"),
    (761, 1018, "Build JavaScript and Wasm output"),
    (762, 1019, "Map subpath with local web server"),
    (763, 1020, "Managing browser profiles separately"),
    (764, 1021, "First visit without cache measurement"),
    (765, 1022, "Reload dynamic route entry"),
    (766, 1023, "Simulate network loss during form shipping"),
    (767, 1024, "Provide second version in the same profile"),
    (768, 1025, "Recognize obsolete assets by checksum"),
    (769, 1026, "Compare keyboard flow in three engines"),
    (770, 1027, "Switch to the last consistent version"),
    (771, 1028, "Selecting a clean VM image"),
    (772, 1029, "Checking architecture and runtime dependencies"),
    (773, 1030, "Launch Portable Package Without Admin Rights"),
    (774, 1031, "Run installers with test profile"),
    (775, 1032, "Compare Desktop Engine and React View"),
    (776, 1033, "Check window position when changing monitors"),
    (777, 1034, "Move the update when the order is running"),
    (778, 1035, "Rolling back incorrect installation"),
    (779, 1036, "Test uninstallation with explicit profile selection"),
    (780, 1037, "Verify reinstall from backup"),
    (781, 1038, "Check Linux bundles on libraries"),
    (782, 1039, "Test desktop entry against start path"),
    (783, 1040, "Compare Wayland and X11 profiles"),
    (784, 1042, "Serving file dialog via portal"),
    (785, 1041, "macOS-Reading sandbox rights"),
    (786, 1043, "Reopen shared folders"),
    (787, 1044, "Check multi-window focus and menu shortcuts"),
    (788, 1045, "Test drag-and-drop with Unicode paths"),
    (789, 1046, "Sleep mode during writing rehearsal"),
    (790, 1047, "Acceptance Desktop Behavior in Comparison Table"),
    (791, 1048, "Defining Journey Together as Steps"),
    (792, 1049, "Isolate test account per destination"),
    (793, 1050, "Fixing the local API status"),
    (794, 1051, "Assign smartphone and desktop actions"),
    (795, 1052, "Distribute execution via runners"),
    (796, 1053, "Intermediate results after step comparison"),
    (797, 1054, "Marking lack of platform capabilities"),
    (798, 1055, "Isolate first deviant step"),
    (799, 1056, "Repeat failed target sample"),
    (800, 1057, "Confirming comparison by an independent person"),
]


def checks(number, title):
    trial, evidence = BLOCKS[number - (number - 1) % 10]
    return [f"{title} · Initial state and observed result", evidence, trial]


CASES = [dict(phase=n, issue=issue, title=title, checks=checks(n, title))
         for n, issue, title in PHASES]


def selection(full_ms, selected_ms, critical, ran_full, injected, detected):
    return dict(time=0<selected_ms<full_ms, escalated=(critical or injected) and ran_full,
                detected=injected and detected)


def flaky(attempts, required, cause):
    tail = 0
    for status in reversed(attempts):
        if status != "pass":
            break
        tail += 1
    return dict(reproduced="fail" in attempts, classified=cause in ("assertion","infrastructure","timing"),
                stable=required>0 and tail>=required)


def visual(box, pixels, authorized, updated):
    return dict(changed=bool(pixels), localized=all(box["left"]<=p["x"]<box["right"] and
                box["top"]<=p["y"]<box["bottom"] for p in pixels), protected=not authorized and not updated)


def speed(budget_ms, regression, repaired):
    def p95(values):
        return sorted(values)[(95*len(values)+99)//100 - 1]
    return dict(comparable=len(regression)==len(repaired) and len(repaired)>=20,
                over=bool(regression) and p95(regression)>budget_ms,
                recovered=bool(repaired) and 0<p95(repaired)<=budget_ms)


def android(start, end, update, failure, rechecked, before, after):
    return dict(lease=start<=update<end, data=before==after, recovery=failure<rechecked<end and failure>=start)


def apple(sizes, approved, device_ok, temporary_remaining):
    return dict(sizes=len(set(sizes))>=2, device=approved and device_ok, cleanup=temporary_remaining==0)


def web(prefix, old, target, assets):
    return dict(prefix=prefix.startswith("/") and prefix.endswith("/") and ".." not in prefix.split("/"),
                updated=old!=target, fresh=bool(assets) and all(
                    a["path"].startswith(prefix) and ".." not in a["path"].split("/") and
                    a["version"]==target for a in assets))


def windows(steps, backup, restored):
    return dict(lifecycle=steps==["install","update","uninstall","restore"], profile=backup==restored)


def desktops(runs):
    return dict(platforms={r["os"] for r in runs}=={"linux","macos"},
                users=all(len({r["user"] for r in runs if r["os"]==os})>=2 for os in ("linux","macos")),
                shared=len({r["file"] for r in runs})==1,
                cancelled=all(r["before"]==r["after"] for r in runs))


def journey(required, results):
    platforms = [r["platform"] for r in results]
    return dict(complete=bool(required) and sorted(set(required))==sorted(platforms),
                dataset=len({r["fixture"] for r in results})==1, passed=all(r["passed"] for r in results))


TRIALS = {
    701:(selection,dict(full_ms=100,selected_ms=30,critical=False,ran_full=True,injected=True,detected=True)),
    711:(flaky,dict(attempts=["fail","pass","pass","pass"],required=3,cause="timing")),
    721:(visual,dict(box=dict(left=5,right=15,top=3,bottom=12),pixels=[dict(x=6,y=4)],authorized=False,updated=False)),
    731:(speed,dict(budget_ms=16,regression=[12]*18+[20,22],repaired=[12]*20)),
    741:(android,dict(start=10,end=100,update=20,failure=30,rechecked=50,before="a",after="a")),
    751:(apple,dict(sizes=["small","large"],approved=True,device_ok=True,temporary_remaining=0)),
    761:(web,dict(prefix="/demo/",old="a",target="b",assets=[dict(path="/demo/main.js",version="b")])),
    771:(windows,dict(steps=["install","update","uninstall","restore"],backup="x",restored="x")),
    781:(desktops,dict(runs=[dict(os=os,user=u,file="notes",before="a",after="a")
                            for os in ("linux","macos") for u in ("alice","bob")])),
    791:(journey,dict(required=["web","windows"],results=[
        dict(platform=p,fixture="notes",passed=True) for p in ("web","windows")])),
}
