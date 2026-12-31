"""Sums up what compare measured: how long each frame stayed on the screen
while a move went on, and each frame that came late, with what the trial's
log says of that time. Today's app shows its map through a texture, so for
it the map's own images count too, as the app's log has them."""
import bisect
import collections
import pathlib
import re
import sys

REFRESH = 1000 / 60


def moves(text):
    """Each move's name, its start and end, and when its frames were shown."""
    name, start, end, frames = None, 0, 0, set()
    for line in text.splitlines():
        words = line.split()
        if words[:1] == ["move"]:
            if name:
                yield name, start, end, sorted(frames)
            name, start, end, frames = words[1], int(words[2]), int(words[3]), set()
        elif name and len(words) == 3 and all(w.isdigit() for w in words):
            # Android is asked several times a move, and repeats itself.
            if 0 < int(words[1]) < 9e18:
                frames.add(int(words[1]))
    if name:
        yield name, start, end, sorted(frames)


def images(log):
    """When the map's images were ready, in today's app, in ns."""
    return [int(float(t) * 1e9) for t in re.findall(r"^\s*(\d+\.\d+).*map frame", log, re.M)]


def pinches(log):
    """When MapLibre's own gestures began, went on and ended a pinch, in ns."""
    return [(int(t) * 1000, what) for what, t in re.findall(r"a pinch (begins|goes on|ends) at us: (\d+)", log)]


def drawn(log):
    """The trial's frames: when Haskell heard of each, in ns, the times its
    encoding and drawing took, in ms, and then the map's zoom, if logged."""
    found = []
    for line in re.findall(r"frames (\d[\d: ]*)", log):
        for frame in line.split():
            end, *took = map(int, frame.split(":"))
            found.append((end * 1000, [t / 1000 for t in took[:2]], took[2] / 1e6 if len(took) > 2 else None))
    return sorted(found)


def collections_of(path):
    """GHC's garbage collections: when each began and ended, in ns, with the
    wait before it, its generation, and the bytes copied and live."""
    found = []
    if path.exists():
        for line in path.read_text().splitlines():
            end, took, waited, generation, copied, live, _ = map(int, line.split())
            found.append((end - took - waited, end, generation, copied, live))
    return found


class Tally:
    def __init__(self):
        self.stays, self.delays, self.went_on = [], [], []

    def add(self, start, end, frames, flung):
        shown = [f for f in frames if start <= f]
        if flung:
            # A flung map goes on moving until a rest, or a lone frame of the
            # position's.
            last = next((a for a, b in zip(shown, shown[1:]) if a > end and b - a > 150e6), shown[-1] if shown else 0)
            shown = [f for f in shown if f <= last]
            self.went_on.append((last - end) / 1e6)
        else:
            shown = [f for f in shown if f <= end]
        if not shown:
            self.delays.append(float("inf"))
            return []
        self.delays.append((shown[0] - start) / 1e6)
        gaps = list(zip(shown, shown[1:]))
        self.stays += [(b - a) / 1e6 for a, b in gaps]
        return [(a, b) for a, b in gaps if (b - a) / 1e6 > 1.5 * REFRESH]

    def line(self):
        n = len(self.stays)
        if not n:
            return "no frames"
        # Of the refreshes that went by, those that brought no new frame.
        missed = sum(max(0, round(s / REFRESH) - 1) for s in self.stays)
        on_time = sum(s < 1.5 * REFRESH for s in self.stays)
        ordered = sorted(self.stays)
        rest = f", went on {sorted(self.went_on)[len(self.went_on) // 2]:4.0f} ms" if self.went_on else ""
        return (
            f"{n:5} frames, {100 * on_time / n:5.1f}% on time, "
            f"{100 * missed / (n + missed):5.1f}% of refreshes missed, "
            f"99th {ordered[int(0.99 * (n - 1))]:4.0f} ms, longest {ordered[-1]:4.0f} ms, "
            f"first after {sorted(self.delays)[len(self.delays) // 2]:4.0f} ms{rest}"
        )


def main():
    whole, parts = collections.defaultdict(Tally), collections.defaultdict(Tally)
    late = []
    for path in sorted(pathlib.Path(sys.argv[1]).glob("*-*-*.txt")):
        maps, app, _ = path.stem.split("-")
        text, log = path.read_text(), path.with_suffix(".log").read_text(errors="replace")
        print(path.stem, "; ".join(text.splitlines()[:2]))
        of_map, frames_of_trial = images(log), drawn(log)
        ends = [end for end, _, _ in frames_of_trial]
        pinched = pinches(log)
        gcs = collections_of(path.with_suffix(".gc"))
        moving = gcs_moving = gaps = gaps_with_gc = 0
        for name, start, end, frames in moves(text):
            moving += end - start
            if pinched and "pinch" in name:
                mine = [((t - start) / 1e6, what) for t, what in pinched if start <= t <= end + 400e6]
                ons = [t for t, what in mine if what == "goes on"]
                rests = [f"{a:.0f}+{b - a:.0f}" for a, b in zip(ons, ons[1:]) if b - a > 25]
                bounds = " ".join(f"{what} {t:.0f}" for t, what in mine if what != "goes on")
                print(f"  {name}: {bounds}; {len(ons)} steps, with gaps {' '.join(rests) or 'none'}")
            gcs_moving += sum(start <= g[0] <= end for g in gcs)
            zooms = [(t, z) for t, _, z in frames_of_trial if z is not None and start <= t <= end + 100e6]
            if zooms and "pinch" in name:
                # A frame may be drawn while the map does not move.
                steps = [(t, z) for (_, before), (t, z) in zip(zooms, zooms[1:]) if z != before]
                waits = [(b - a) / 1e6 for (a, _), (b, _) in zip(steps, steps[1:])]
                print(f"  {name}: zoom {zooms[0][1]:.2f} to {zooms[-1][1]:.2f} in {len(steps)} steps, at most {max(waits, default=0):.0f} ms apart")
            for a, b in whole[maps, app].add(start, end, frames, "fling" in name):
                during = [g for g in gcs if g[0] < b and g[1] > a]
                gaps += 1
                gaps_with_gc += bool(during)
                # Those Haskell heard of from the frame before the gap to just after it.
                near = frames_of_trial[max(0, bisect.bisect(ends, a - 40e6)) : bisect.bisect(ends, b + 20e6)]
                said = " ".join(f"{(t - start) / 1e6:.0f}:{'+'.join(f'{p:.0f}' for p in took)}" for t, took, _ in near)
                gc = "".join(f" GC {(g[0] - start) / 1e6:.0f} for {(g[1] - g[0]) / 1e6:.1f}" for g in during)
                late.append(f"{path.stem} {name} at {(a - start) / 1e6:.0f} for {(b - a) / 1e6:.0f} ms | {said}{gc}")
            parts[maps, name, app].add(start, end, frames, "fling" in name)
            if of_map:
                whole[maps, app + "'s map"].add(start, end, of_map, "fling" in name)
                parts[maps, name, app + "'s map"].add(start, end, of_map, "fling" in name)
        if gcs:
            took = sorted((g[1] - g[0]) / 1e6 for g in gcs)
            print(
                f"  GC: {len(gcs)}, {sum(g[2] > 0 for g in gcs)} of them major, median {took[len(took) // 2]:.2f} ms, "
                f"longest {took[-1]:.2f} ms, most live {max(g[4] for g in gcs) / 1e6:.1f} MB; "
                f"{gcs_moving} during {moving / 1e9:.0f} s of moves; {gaps_with_gc} of {gaps} late frames had one"
            )
    for tallies in whole, parts:
        print()
        for key, tally in sorted(tallies.items()):
            print(f"{' '.join(key):40} {tally.line()}")
    print("\nlate frames, and what MapLibre drew about then, as ms from the move's start:encoding+drawing")
    print("\n".join(late))


if __name__ == "__main__":
    main()
