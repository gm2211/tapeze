#!/usr/bin/env python3
"""Injects taps, swipes and circles around the backspace rail and compares
every sample the keyboard logged (TouchProbe, debug builds) with what was sent.

  RAILREPRO_DIR  folder shared with the running driver (see README.md)
  SIMD           simulator UDID

  rail.py matrix --display 1 --native portrait --off 0 --x 370 --ys 540 610 680 --maxx 399
"""
import argparse, collections, json, math, os, subprocess, sys, time

DIR = os.environ.get("RAILREPRO_DIR", "")
SIM = os.environ.get("SIMD", "booted")
SPEEDS = {"slow": .4, "normal": .12, "fast": .03}
display, to_native, log_path = 1, list, None


def send(steps, timeout=120):
    """Hands steps to the driver and waits for its answers."""
    n = 0
    while os.path.exists(f"{DIR}/out-{n}.json") or os.path.exists(f"{DIR}/cmd-{n}.json"): n += 1
    with open(f"{DIR}/.tmp", "w") as f: json.dump(steps, f)
    os.rename(f"{DIR}/.tmp", f"{DIR}/cmd-{n}.json")
    end = time.time() + timeout
    while not os.path.exists(f"{DIR}/out-{n}.json"):
        if time.time() > end: raise SystemExit("driver timeout (XCUITest may be waiting for an app to go idle)")
        time.sleep(.02)
    with open(f"{DIR}/out-{n}.json") as f: return json.load(f)


def lines():
    if not os.path.exists(log_path): return []
    with open(log_path) as f: return [json.loads(l) for l in f if l.strip()]


def play(strokes, gap=.12):
    """Plays strokes; returns the log slice of each touch that was heard."""
    n, steps = len(lines()), []
    for s in strokes:
        steps += [{"do": "stroke", "o": 1, "display": display, "fingers": [[[*to_native(p[:2]), p[2]] for p in s]]},
                  {"do": "sleep", "s": gap}]
    send(steps, 600); time.sleep(.3)
    out = []
    for l in lines()[n:]:
        if l["e"] == "touch" and l["phase"] == "began": out.append([])
        if out: out[-1].append(l)
    return out


# Points closer together than a frame collapse into one instant, so the steps
# stay long and XCTest interpolates between them.
def stroke(x0, y0, x1, y1, T, step=.04):
    n = max(1, round(T / step))
    return [[x0 + (x1 - x0) * k / n, y0 + (y1 - y0) * k / n, T * k / n] for k in range(n + 1)]


def circle(cx, cy, r, T):
    n = round(T / .04)
    return [[cx + r * math.cos(2 * math.pi * k / n) - r, cy + r * math.sin(2 * math.pi * k / n), T * k / n] for k in range(n + 1)]


def geometry(off, x, y):
    """Rails (screen x of their inner edge) and key width, from the keyboard's own log."""
    read = next(l for l in play([[[x, y, 0], [x, y, .05]]])[0] if l["e"] == "read")
    g, m = read["drawnGrid"], read.get("drawnMirror")
    rails = [("left" if m else "only", g[0] + g[2] + off)] + ([("right", m[0] + m[2] + off)] if m else [])
    return rails, g[2] / 3, read["canvas"]


def run(items, off):
    out = []
    for label, p in items:          # one at a time, so a lost stroke can't shift the pairing
        heard = play([p])
        if len(heard) != 1: out.append(dict(label=label, lost=True)); continue
        t = [l for l in heard[0] if l["e"] == "touch"]
        out.append(dict(label=label, lost=False, samples=len(t),
                        start=abs(t[0]["win"][0] + off - p[0][0]), end=abs(t[-1]["win"][0] + off - p[-1][0]),
                        did="+".join(l["do"] + (":" + l["char"] if "char" in l else "") for l in heard[0] if l["e"] == "action") or "-"))
    return out


def summary(name, out):
    ok = [o for o in out if not o["lost"]]
    err = lambda k: f"{max((o[k] for o in ok), default=float('nan')):.1f}pt"
    print(f"{name:22s} sent {len(out):4d} heard {len(ok):4d} start error {err('start')} end error {err('end')}", flush=True)


def matrix(a):
    rails, w, canvas = geometry(a.off, a.x, a.ys[0]); y = a.ys[len(a.ys) // 2]
    print("rails", rails, "key width", round(w, 1), "keyboard", canvas)
    for name, x in rails:
        summary(f"{name} tap grid", run([((d, yy), [[x + d, yy, 0], [x + d, yy, .06]]) for yy in a.ys for d in range(-int(w), int(w), 10)], a.off))
        summary(f"{name} leaving", run([((d, l, k), stroke(x + d, y, x + d - l, y, T)) for k, T in SPEEDS.items() for d in (5, w / 2, w - 5) for l in (20, 40, 60, 100)], a.off))
        summary(f"{name} circles", run([((c, r, T), circle(x - c, y, r, T)) for T in (.5, .25) for c in (45, 30, 15) for r in (12, 20, 28)], a.off))
        for k, T in SPEEDS.items():
            out = run([((s, l), stroke(x - s, y, min(a.maxx, x - s + l), y, T)) for s in (60, 50, 40, 33, 20, 10, 0, -10, -30) for l in (10, 20, 40, 60, 80, 100)], a.off)
            summary(f"{name} toward, {k}", out); rows = collections.OrderedDict()
            for o in out: rows.setdefault(o["label"][0], []).append(f"{o['label'][1]}:{'lost' if o['lost'] else o['did']}")
            for s, r in rows.items(): print(f"   from {s}pt before the rail, by length  {'  '.join(r)}")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("what", choices=["matrix", "send"]); p.add_argument("json", nargs="?")
    p.add_argument("--display", type=int, default=1)
    p.add_argument("--native", choices=["portrait", "landscape3", "landscape4"], default="portrait", help="landscape* = the Duo's inner display, by interface orientation")
    p.add_argument("--off", type=float, default=0, help="screen x of the keyboard view's left edge")
    p.add_argument("--x", type=float, help="any x on the (right) backspace rail"); p.add_argument("--ys", type=float, nargs="+")
    p.add_argument("--maxx", type=float, default=1e9)
    a = p.parse_args(); display = a.display
    to_native = {"portrait": lambda q: list(q), "landscape3": lambda q: [669 - q[1], q[0]], "landscape4": lambda q: [q[1], 951 - q[0]]}[a.native]
    if not DIR: sys.exit("set RAILREPRO_DIR")
    if a.what == "send": print(json.dumps(send(json.loads(a.json)), indent=1)); sys.exit()
    group = subprocess.run(["xcrun", "simctl", "get_app_container", SIM, "com.gm2211.tapeze", "groups"], capture_output=True, text=True, check=True).stdout.split("\t")[1].strip()
    log_path = group + "/touchprobe.jsonl"; matrix(a)
