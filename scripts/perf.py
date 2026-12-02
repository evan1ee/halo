#!/usr/bin/env python3
"""Runs the performance suite and judges it: budget / measured / baseline / pass (TEST_STRATEGY §7, ROADMAP M17-5).

    scripts/perf.py                         # a simulator of its own ("Halo Perf"), accounts of the M17-3 scale fixture
    scripts/perf.py --accounts scale300     # only some of them (scale300, scale1000, scalebig, scaleim)
    scripts/perf.py --device <udid>         # a physical device, with the account it is signed in to (label it: --label small)
    scripts/perf.py --save-baseline         # accept these values as the baseline of this device
    scripts/perf.py --device <udid> --tests test2RoomOpen   # only some tests (to bisect one number); the others show "not measured"
    scripts/perf.py --device <udid> --tests test6aPlainRoomOpen test6bInteractiveRoomOpen   # IMV-4 (rooms: infra/dev/interactive-rooms.py)

Optimised code in the Debug app (its Info.plist may reach local servers): -O, whole module, no DEBUG flag. Exit status 1 when a value is more
than 20 % (and the noise floor) worse than the baseline of the same device, or, on a physical device, over its budget. A simulator shows trends only: two runs on
the same code differed by up to 28 %, so there the limit is 50 %, and a missed budget is printed but doesn't fail. Baselines: docs/testing/perf-baseline.json.
The scale fixture must be up (`infra/dev/scale-fixtures.py up`) unless --device is given.
"""
import argparse, glob, json, os, re, shutil, statistics, subprocess, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BASELINE = os.path.join(ROOT, "docs/testing/perf-baseline.json")
SCALE = os.environ.get("HALO_SCALE_DIR", os.path.expanduser("~/.config/halo-dev/scale"))
SIMULATOR, SIMULATOR_TYPE = "Halo Perf", "iPhone 17"
SETTLE = {"scale300": 60, "scale1000": 150, "scalebig": 45, "scaleim": 60}
# Which tests each account is for; a physical device runs all of them on its own account.
TESTS = {"scale300": ["test1Launch", "test1ColdStart", "test2RoomOpen", "test5Idle"], "scale1000": ["test1Launch", "test1ColdStart", "test5Idle"],
         "scalebig": ["test3Scroll", "test4Cycles"], "scaleim": ["test6aPlainRoomOpen", "test6bInteractiveRoomOpen"]}


ROOM_NAMES = {"TEST_RUNNER_HALO_PERF_MEDIA_ROOM": "Twenty thousand events", "TEST_RUNNER_HALO_PERF_INTERACTIVE_ROOM": "Interactive hundred",
              "TEST_RUNNER_HALO_PERF_PLAIN_ROOM": "Plain three hundred"}


def p95(values): return sorted(values)[max(0, -(-95 * len(values) // 100) - 1)]


# name, test, pattern of the metric's identifier, how to reduce its values, unit, budget, differences below this are noise
MEASURES = [
    ("NFR-1 launch → first frame", "test1Launch", r"ApplicationLaunch", statistics.median, "s", 1.0, 0.1),
    ("NFR-1 launch → rows", "test1ColdStart", r"cold-start", statistics.median, "s", 1.0, 0.1),
    ("NFR-11 room open, p95", "test2RoomOpen", r"room-open", p95, "s", 0.25, 0.05),
    ("IMV-4 room open, control: 300 plain messages, p95", "test6aPlainRoomOpen", r"room-open", p95, "s", 0.25, 0.05),
    ("IMV-4 room open with 100 interactive objects, p95", "test6bInteractiveRoomOpen", r"room-open", p95, "s", 0.25, 0.05),
    ("IMV-4 peak memory, interactive room", "test6bInteractiveRoomOpen", r"(?i)memory.*peak", max, "MB", 200.0, 10.0),
    ("NFR-2 scroll hitch time ratio", "test3Scroll", r"(?i)hitch.*ratio|hitchTimeRatio", statistics.median, "ms/s", 5.0, 1.0),
    ("NFR-12 peak memory, media scrolling", "test3Scroll", r"(?i)memory.*peak", max, "MB", 200.0, 10.0),
    ("NFR-12 peak memory, 50 cycles", "test4Cycles", r"(?i)memory.*peak", max, "MB", 300.0, 10.0),
    ("NFR-12 growth over 50 cycles", "test4Cycles", r"Memory-.*\.physical$", sum, "MB", None, 5.0),
    ("NFR-13 launches with a hang ≥ 250 ms (of 5)", "test1ColdStart", r"main-thread-hang", len, "", 0, 1),
    ("NFR-13 scrolls with a hang ≥ 250 ms (of 5)", "test3Scroll", r"main-thread-hang", len, "", 0, 1),
    ("NFR-13 hangs ≥ 250 ms over 50 cycles", "test4Cycles", r"main-thread-hang", len, "", 0, 1),
    ("M23-5 hitches while an effect plays (each of 5)", "test7EffectHitches", r"Hitch.*\.number$", max, "", 2, 1),
    ("D158 hitches, epic fireworks from Express (each of 5)", "test7bEpicEffectHitches", r"Hitch.*\.number$", max, "", 2, 1),
    ("D159 hitches, epic Fired Up from Express (each of 5)", "test7cEpicExpressHitches", r"Hitch.*\.number$", max, "", 2, 1),
    ("NFR-15 CPU in an idle minute", "test5Idle", r"CPU-.*\.time$", statistics.median, "s", None, 0.3),
]


def run(command, **options): return subprocess.run(command, check=True, text=True, capture_output=True, **options).stdout


# The device's thermal state at the start and end of each test (`halo-perf-thermal <test> <start|end> <state>` lines in the test log).
# A hot phone slows itself down, so a number measured at "serious" or "critical" says more about the phone than about Halo.
THERMAL_ORDER = ["nominal", "fair", "serious", "critical"]
THERMAL = {}


def read_thermal(lines):
    """{test: [states in log order]} from the test log's `halo-perf-thermal` lines."""
    found = {}
    for line in lines:
        match = re.search(r"halo-perf-thermal (\w+) (start|end) (\w+)", line)
        if match:
            found.setdefault(match.group(1), []).append(match.group(3))
    return found


def hottest(states):
    known = [s for s in states if s in THERMAL_ORDER]
    return max(known, key=THERMAL_ORDER.index) if known else None


def thermal_report(found):
    """One line for the report, and whether the run was too hot to be a baseline (serious or critical)."""
    if not found:
        return "Thermal state: not recorded.", False
    worst = hottest([s for states in found.values() for s in states])
    parts = ", ".join(f"{test} {'→'.join(states)}" for test, states in sorted(found.items()))
    hot = worst in ("serious", "critical")
    flag = " **The phone was hot: these numbers say more about it than about Halo.**" if hot else (
        " (warm: compare with care)" if worst == "fair" else "")
    return f"Thermal state: {parts}.{flag}", hot


def simulator():
    devices = [d for group in json.loads(run(["xcrun", "simctl", "list", "devices", "available", "-j"]))["devices"].values() for d in group]
    found = next((d["udid"] for d in devices if d["name"] == SIMULATOR), None)
    return found or run(["xcrun", "simctl", "create", SIMULATOR, SIMULATOR_TYPE]).strip()


def measure(destination, tests, env, bundle):
    only = [f"-only-testing:HaloUITests/HaloPerformanceTests/{test}" for test in ["test0SignIn", *tests]]
    # Build products of its own (other settings), but the packages Xcode already has: they can be large and the network may be away.
    checkouts = sorted(glob.glob(os.path.expanduser("~/Library/Developer/Xcode/DerivedData/Halo-*/SourcePackages")), key=os.path.getmtime)
    packages = ["-clonedSourcePackagesDirPath", checkouts[-1], "-disableAutomaticPackageResolution"] if checkouts else []
    version = re.search(r"MARKETING_VERSION = (\S+)", open(os.path.join(ROOT, "ios/Config/Base.xcconfig")).read()).group(1)
    result = subprocess.run(
        ["xcodebuild", "-project", "ios/Halo.xcodeproj", "-scheme", "Halo-Debug", "-destination", destination, "-resultBundlePath", bundle, *only,
         "SWIFT_OPTIMIZATION_LEVEL=-O", "SWIFT_COMPILATION_MODE=wholemodule", "GCC_OPTIMIZATION_LEVEL=s", "SWIFT_ACTIVE_COMPILATION_CONDITIONS=",
         "ENABLE_TESTABILITY=NO", "-derivedDataPath", os.path.expanduser("~/Library/Caches/halo-perf"), *packages, "test"],
        cwd=ROOT, env=dict(os.environ, TEST_RUNNER_HALO_RUN_PERF_TESTS="1", TEST_RUNNER_HALO_PERF_VERSION=version, **env), text=True, capture_output=True)
    for line in result.stdout.splitlines():
        if re.search(r"error:|Test Case .*(failed|skipped)", line):
            print("  " + line[:220], file=sys.stderr)
    if result.returncode:
        print(f"  xcodebuild exit {result.returncode}", file=sys.stderr)
    for test, states in read_thermal(result.stdout.splitlines()).items():
        THERMAL.setdefault(test, []).extend(states)
    values = {}
    for test in json.loads(run(["xcrun", "xcresulttool", "get", "test-results", "metrics", "--path", bundle, "--compact"])):
        name = re.sub(r"\(\)$", "", test["testIdentifier"].split("/")[-1])
        for one in test["testRuns"]:
            for metric in one["metrics"]:
                values.setdefault(name, {})[metric["identifier"]] = (metric["unitOfMeasurement"], metric["measurements"])
    return values, result.returncode == 0


def evaluate(values):
    """{measure: value}; missing when the test didn't produce it."""
    found = {}
    for name, test, pattern, reduce, unit, _, _ in MEASURES:
        metrics = values.get(test)
        if not metrics:
            continue
        matching = [v for key, v in metrics.items() if re.search(pattern, key)]
        if not matching:
            if reduce is len:
                found[name] = 0  # no interval: no hang
            continue
        source, numbers = matching[0]
        scale = {("kB", "MB"): 1 / 1000, ("ms", "s"): 1 / 1000}.get((source, unit), 1)
        found[name] = reduce(numbers) if reduce is len else reduce([n * scale for n in numbers])
    return found


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--accounts", nargs="*", choices=list(TESTS), default=list(TESTS))
    parser.add_argument("--device")
    parser.add_argument("--label", default="signed-in account")
    parser.add_argument("--save-baseline", action="store_true")
    parser.add_argument("--tests", nargs="*", help="device only: run just these tests (e.g. test2RoomOpen)")
    parser.add_argument("--keep", action="store_true", help="keep the result bundles and print where they are")
    options = parser.parse_args()
    work = tempfile.mkdtemp(prefix="halo-perf-")
    results, ok = {}, True
    if options.device:
        key = f"device {options.device[:8]}"
        tests = options.tests or sorted({t for ts in TESTS.values() for t in ts})
        # IMV-4's rooms: on infra/dev, infra/dev/interactive-rooms.py adds them to the contract account the phone is signed in to.
        values, passed = measure(f"platform=iOS,id={options.device}", tests, ROOM_NAMES, os.path.join(work, "device.xcresult"))
        results[options.label], ok = evaluate(values), passed
    else:
        udid, passwords = simulator(), json.load(open(os.path.join(SCALE, "passwords.json")))
        key = f"simulator {SIMULATOR_TYPE}"
        for account in options.accounts:
            print(f"measuring {account} …", file=sys.stderr, flush=True)
            subprocess.run(["xcrun", "simctl", "shutdown", udid], capture_output=True)
            run(["xcrun", "simctl", "erase", udid])  # a simulator of this script's own: nothing else is signed in there
            values, passed = measure(f"platform=iOS Simulator,id={udid}", TESTS[account], {
                "TEST_RUNNER_HALO_PERF_SERVER": f"http://localhost:{os.environ.get('HALO_SCALE_PORT', '8108')}", "TEST_RUNNER_HALO_PERF_USER": account,
                "TEST_RUNNER_HALO_PERF_PASSWORD": passwords[account], "TEST_RUNNER_HALO_PERF_SETTLE": str(SETTLE[account]),
                **ROOM_NAMES}, os.path.join(work, account + ".xcresult"))
            results[account], ok = evaluate(values), ok and passed
        subprocess.run(["xcrun", "simctl", "shutdown", udid], capture_output=True)

    baselines = json.load(open(BASELINE)) if os.path.exists(BASELINE) else {}
    known = baselines.get(key, {})
    print(f"| Budget | Account | Target | Measured | Baseline | Result |\n|---|---|---|---|---|---|")
    for account, found in results.items():
        for name, test, _, _, unit, budget, noise in MEASURES:
            if not options.device and test not in TESTS[account]:
                continue
            if options.tests and test not in options.tests:
                continue
            value, before = found.get(name), known.get(account, {}).get(name)
            show = lambda v: "—" if v is None else f"{v:.3g} {unit}".strip()
            if value is None:
                simulator_cannot = not options.device and "hitch" in name  # hitches come from the device's display
                verdict = "device only" if simulator_cannot else "**not measured**"
                ok = ok and simulator_cannot
            elif before is not None and value > before * (1.2 if options.device else 1.5) and value - before > noise:
                verdict, ok = "**worse**", False
            elif budget is not None and value > budget:
                verdict = "**over**" if options.device else "over (simulator)"
                ok = ok and not options.device
            else:
                verdict = "pass"
            print(f"| {name} | {account} | {'record' if budget is None else '≤ ' + show(budget)} | {show(value)} | {show(before)} | {verdict} |")
    line, hot = thermal_report(THERMAL)
    print("\n" + line)
    if options.save_baseline and hot:
        print("perf: not saving a baseline measured on a hot phone (thermal state serious or critical)", file=sys.stderr)
        options.save_baseline = False
        ok = False
    if options.save_baseline:
        for account, found in results.items():
            baselines.setdefault(key, {}).setdefault(account, {}).update({k: round(v, 4) for k, v in found.items()})
        with open(BASELINE, "w") as f:
            json.dump(baselines, f, indent=1, sort_keys=True, ensure_ascii=False)
            f.write("\n")
    if options.keep:
        print(work, file=sys.stderr)
    else:
        shutil.rmtree(work, ignore_errors=True)
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
