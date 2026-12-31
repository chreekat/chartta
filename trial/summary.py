"""Sums up what compare measured: how long each frame stayed on the screen
while a move went on, from its first frame."""
import collections
import pathlib
import sys

REFRESH = 1000 / 60


def moves(text):
    """Each move's name, its start and end, and when its frames were shown."""
    name, start, end, frames = None, 0, 0, []
    for line in text.splitlines():
        words = line.split()
        if words[:1] == ["move"]:
            if name:
                yield name, start, end, frames
            name, start, end, frames = words[1], int(words[2]), int(words[3]), []
        elif name and len(words) == 3 and all(w.isdigit() for w in words):
            shown = int(words[1])
            if 0 < shown < 9e18:
                frames.append(shown)
    if name:
        yield name, start, end, frames


class Tally:
    def __init__(self):
        self.stays, self.delays = [], []

    def add(self, start, end, frames, flung):
        # A flung map goes on moving for a while after the fingers.
        until = end + (600e6 if flung else 0)
        # Android was asked several times a move, and repeats itself.
        shown = sorted({f for f in frames if start <= f <= until})
        if not shown:
            self.delays.append(float("inf"))
            return
        self.delays.append((shown[0] - start) / 1e6)
        self.stays += [(b - a) / 1e6 for a, b in zip(shown, shown[1:])]

    def line(self):
        n = len(self.stays)
        if not n:
            return "no frames"
        # Of the refreshes that went by, those that brought no new frame.
        missed = sum(max(0, round(s / REFRESH) - 1) for s in self.stays)
        on_time = sum(s < 1.5 * REFRESH for s in self.stays)
        ordered = sorted(self.stays)
        return (
            f"{n:5} frames, {100 * on_time / n:5.1f}% on time, "
            f"{100 * missed / (n + missed):5.1f}% of refreshes missed, "
            f"99th {ordered[int(0.99 * (n - 1))]:4.0f} ms, longest {ordered[-1]:4.0f} ms, "
            f"first after {sorted(self.delays)[len(self.delays) // 2]:4.0f} ms"
        )


def main():
    whole, parts = collections.defaultdict(Tally), collections.defaultdict(Tally)
    for path in sorted(pathlib.Path(sys.argv[1]).glob("*-*-*.txt")):
        maps, app, _ = path.stem.rsplit("-", 2)
        text = path.read_text()
        print(path.stem, "; ".join(text.splitlines()[:2]))
        for name, start, end, frames in moves(text):
            for tally in whole[maps, app], parts[maps, name, app]:
                tally.add(start, end, frames, "fling" in name)
    for tallies in whole, parts:
        print()
        for key, tally in sorted(tallies.items()):
            print(f"{' '.join(key):34} {tally.line()}")


main()
