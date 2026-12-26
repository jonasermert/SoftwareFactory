"""Review protocol for the shared operations panel."""

BLOCKS = {
    601: ("Alias imports and multiline declarations are resolved correctly in the test project. Non-analyzable files remain visible.", "Match character positions including emoji and line breaks against the output of the dart analyzer."),
    611: ("A new forbidden dependency is reported along with the path. A justified exception ends on the agreed date.", "Document prohibited transitive path, expiration date and reference to an approved exception."),
    621: ("For two overlapping searches, the younger result remains visible. After closing, no listener remains active.", "Complete searches in reverse order and count the active listeners by dispose."),
    631: ("A protected detail page can be opened via a valid link. After logging off, the private history remains blocked.", "Check protected deep link before registration and after logging-off including return."),
    641: ("A form retains focus and input during size changes, screen rotation, and switching between single- and two-column views.", "Measure input, focus, scroll position and overflows during rotation and changed column number."),
    651: ("A changed color value reaches React and Flutter via the same source. The comparison shows exactly the affected conditions.", "Compare the changed token on both platforms and name affected states."),
    661: ("A second person does the core task by keyboard and screen reader. Blocking findings receive reproducible steps.", "Log keyboard sequence and screen reader result of an independent person."),
    671: ("German, English and an Arabic RTL view go through the same order with correct values and intact layout.", "Check amounts in smallest currency unit and the text direction in three languages."),
    681: ("Two real Flutter clients change the same dataset offline. The chosen conflict resolution is maintained after a restart.", "Compare both offline versions and the saved result after restart."),
    691: ("An Incompatible Contract Update Fails Before the Merge. After adjustment, old and new clients run against the test server.", "Link remote enum values to dependent clients and record the fallback test."),
}

PHASES = [
    (601, 859, "Import Analyzer Results as Structured Data"),
    (602, 861, "Source ranges on UTF-16-Represent positions"),
    (603, 863, "Connecting Libraries and Part Files"),
    (604, 865, "Dissolve conditional imports per platform"),
    (605, 858, "Export lists with show and hide"),
    (606, 860, "Connecting Obsolete APIs with Use Points"),
    (607, 862, "Counting Generated Findings Separately"),
    (608, 864, "Compare diagnoses between commits"),
    (609, 866, "Prioritize new warnings in the diff"),
    (610, 867, "Compare line-based detection against analyzer"),
    (611, 868, "Derive modules from packet boundaries"),
    (612, 869, "Declare layers per feature"),
    (613, 870, "Graphically editing permitted access directions"),
    (614, 872, "Recognizing Transitive Bypasses"),
    (615, 874, "Group cycles by affected packets"),
    (616, 876, "Modeling platform-specific exceptions"),
    (617, 878, "Exceptions provided with owner and expiration"),
    (618, 881, "Save existing violations as a baseline"),
    (619, 871, "Representing Change of the Modular Graph"),
    (620, 873, "Reproduction of rule checks in PR"),
    (621, 875, "Visualize Provider Dependencies"),
    (622, 877, "Measure the lifetime of provider containers"),
    (623, 879, "Control charge levels in the widget test"),
    (624, 880, "Run time-dependent providers with test clock"),
    (625, 882, "Delayed outdated responses"),
    (626, 883, "Detecting the breakdown of the side change"),
    (627, 884, "Testing disability after write access"),
    (628, 885, "Separate family parameters between accounts"),
    (629, 886, "Check scope overrides for leaks"),
    (630, 887, "Test restart with restored condition"),
    (631, 888, "Read route definitions from GoRouter"),
    (632, 889, "Linking Path Parameters to Types"),
    (633, 890, "Redirections as a graph"),
    (634, 891, "Recognizing Cyclical Guards"),
    (635, 892, "Check login return with destination route"),
    (636, 893, "Deliver Deep Link at Cold Start"),
    (637, 894, "Testing back navigation via nested tabs"),
    (638, 895, "Check browser reload on subroute"),
    (639, 896, "Try Desktop Link with Second Instance"),
    (640, 897, "Delete private history when logging out"),
    (641, 898, "Catalog layout boundaries per page"),
    (642, 899, "Small Smartphone View render"),
    (643, 900, "Simulate foldable displays with separation area"),
    (644, 902, "Check the tablet in the split window"),
    (645, 904, "Acceptance Desktop Windows Insteplessly"),
    (646, 906, "Combining text scaling with minimum widths"),
    (647, 908, "Get focus on changing layout"),
    (648, 901, "Maintain inputs during rotation"),
    (649, 903, "Check scroll position after size change"),
    (650, 905, "Report overflow with widget path"),
    (651, 907, "Separating brand colors and semantic roles"),
    (652, 909, "Capture typography scale and font weights"),
    (653, 910, "Versioning Distances and Radii"),
    (654, 911, "Flutter ThemeExtension ableiten"),
    (655, 912, "Generate CSS variables for tailwind"),
    (656, 913, "Document status of buttons and inputs"),
    (657, 914, "Compare dark and bright scheme"),
    (658, 915, "Checking contrasts before taking over"),
    (659, 916, "Tracking Token Changes to the Widget"),
    (660, 917, "Remove component gallery on web and Windows"),
    (661, 918, "Export Semantic Tree by Route"),
    (662, 919, "Localize duplicate action names"),
    (663, 920, "Compare Tab sequence with target sequence"),
    (664, 921, "Focus in dialogues and check after closure"),
    (665, 922, "Reading errors"),
    (666, 923, "Testing reduced movement to system specifications"),
    (667, 924, "Logging with TalkBack"),
    (668, 925, "VoiceOver rotor am iPhone check"),
    (669, 926, "Test Windows Voice Output with Keyboard"),
    (670, 927, "Re-engagement of core travel independently"),
    (671, 928, "Determine translation sources per package"),
    (672, 929, "Typing ICU placeholders"),
    (673, 931, "Testing plural forms with boundary values"),
    (674, 933, "Check the date change between time zones"),
    (675, 935, "Separate Currency Rounding from Presentation"),
    (676, 937, "Testing right-to-left navigation"),
    (677, 930, "Checking mixed numbers and texts"),
    (678, 932, "Taking Long Pseudotexts as Golden"),
    (679, 934, "Report missing translations before publication"),
    (680, 936, "Change of language without data loss"),
    (681, 938, "Take reference database from the app"),
    (682, 939, "Testing migration chain on old profiles"),
    (683, 940, "Permanently store local queues"),
    (684, 941, "Marking write processes idempotent"),
    (685, 942, "Reconcile Deleted Records Between Clients"),
    (686, 943, "Offer conflict view with both versions"),
    (687, 944, "Log field-by-field merging"),
    (688, 945, "Blocking account changes with open changes"),
    (689, 946, "Provoke cancellation before server receipt"),
    (690, 947, "Verify conflict decision after restart"),
    (691, 948, "Version OpenAPI contracts per environment"),
    (692, 949, "Resolve local schema references recursively"),
    (693, 950, "Compare Optionality and Zero Values"),
    (694, 951, "Linking Removed Enum Values to Users"),
    (695, 952, "Create a Dart Client with Fixed Version"),
    (696, 953, "Create compatibility fixtures for two versions"),
    (697, 954, "Testing Pagination with Parallel Changes"),
    (698, 955, "Check repetition after time-out"),
    (699, 956, "Make error responses visible in the widget"),
    (700, 957, "Change of contract with relapse version sample"),
]


def checks(number, title):
    trial, evidence = BLOCKS[number - (number - 1) % 10]
    return [f"{title} · Initial state and observed result", evidence, trial]


CASES = [dict(phase=n, issue=issue, title=title, checks=checks(n, title))
         for n, issue, title in PHASES]


def analyzer(source, offset, line, column, expected, resolved, unparsed, reported):
    prefix = source[:offset]
    return dict(range=offset <= len(source), line=line == prefix.count("\n")+1,
                column=column == 1+len(prefix.split("\n")[-1].encode("utf-16-le"))//2,
                aliases=bool(expected) and set(expected)==set(resolved),
                errors_visible=bool(unparsed) and set(unparsed)<=set(reported))


def layers(edges, source, forbidden, reported, expiry, observed, blocked):
    from datetime import date
    from collections import deque
    graph = {}
    for pair in edges:
        a,b = pair.split(">")
        graph.setdefault(a, []).append(b)
    queue = deque([[source]])
    seen = {source}
    while queue:
        path = queue.popleft()
        for target in graph.get(path[-1], []):
            if target not in seen:
                seen.add(target)
                queue.append(path + [target])
    return dict(reachable=forbidden in seen and forbidden != source,
                path=bool(reported) and reported[0]==source and reported[-1]==forbidden and
                all(b in graph.get(a,[]) for a,b in zip(reported,reported[1:])),
                expired=date.fromisoformat(observed)>=date.fromisoformat(expiry) and blocked)


def lifecycle(sent, received, visible, listeners):
    return dict(overlap=len(sent)>=2 and len(sent)==len(set(sent)) and sorted(sent)==sorted(received)
                and sent[-1]!=received[-1], latest=bool(sent) and visible==sent[-1], disposed=listeners==0)


def navigation(link, after_login, private_routes, after_logout, guarded):
    return dict(restored=link==after_login and link in private_routes,
                history=not set(private_routes).intersection(after_logout), protected=guarded)


def resize(frames):
    stable = {(f["focus"], f["value"], f["scroll"]) for f in frames}
    return dict(retained=len(stable)==1, orientations={f["rotation"] for f in frames}>={0,90},
                layout={f["columns"] for f in frames}>={1,2}, overflow=not any(f["overflow"] for f in frames))


def design(previous, source, flutter, react, expected, actual):
    return dict(changed=source!=previous, shared=source==flutter==react,
                impact=bool(expected) and set(expected)==set(actual))


def accessible(author, tester, expected, actual, reader, blockers):
    return dict(independent=author.strip().casefold()!=tester.strip().casefold(),
                keyboard=bool(expected) and expected==actual, spoken=reader, resolved=blockers==0)


def locales(orders):
    return dict(languages=sorted(o["lang"] for o in orders)==["ar","de","en"],
                amount=len({o["minor"] for o in orders})==1,
                direction=all(o["rtl"]==(o["lang"]=="ar") for o in orders),
                layout=not any(o["overflow"] for o in orders))


def conflict(left, right, chosen, restarted, clients):
    return dict(devices=len(set(clients))==2, conflict=left!=right, durable=chosen==restarted)


def contract(before, after, detected, blocked, clients):
    removed = set(before)-set(after)
    return dict(incompatible=bool(removed) and removed==set(detected), blocked=blocked,
                compatible=set(clients)>={"old","new"})


TRIALS = {
    601:(analyzer,dict(source="a\n😀b",offset=3,line=2,column=3,expected=["u.Item"],resolved=["u.Item"],
                       unparsed=["broken.dart"],reported=["broken.dart"])),
    611:(layers,dict(edges=["ui>domain","domain>sql"],source="ui",forbidden="sql",
                     reported=["ui","domain","sql"],expiry="2026-03-01",observed="2026-03-02",blocked=True)),
    621:(lifecycle,dict(sent=[1,2],received=[2,1],visible=2,listeners=0)),
    631:(navigation,dict(link="/a",after_login="/a",private_routes=["/a"],after_logout=["/login"],guarded=True)),
    641:(resize,dict(frames=[dict(focus="city",value="Test",scroll=10,rotation=r,columns=c,overflow=False)
                             for r,c in [(0,1),(90,2)]])),
    651:(design,dict(previous="#000",source="#fff",flutter="#fff",react="#fff",expected=["hover"],actual=["hover"])),
    661:(accessible,dict(author="a",tester="b",expected=["a","b"],actual=["a","b"],reader=True,blockers=0)),
    671:(locales,dict(orders=[dict(lang=k,minor=199,rtl=k=="ar",overflow=False) for k in ("ar","de","en")])),
    681:(conflict,dict(left="a",right="b",chosen="ab",restarted="ab",clients=["a","b"])),
    691:(contract,dict(before=["a","b"],after=["b"],detected=["a"],blocked=True,clients=["old","new"])),
}
