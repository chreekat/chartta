"""Says what the threads of the trial did while a frame came late: from what
moves printed, and simpleperf's samples. Beside it, the same for the rest of
the moves, to tell what is unusual."""
import collections
import re
import sys

from summary import moves

LATE = 25e6


def samples(path):
    """Each sample's time in ns, its thread's name, and its calls, the innermost first."""
    time, thread, calls = 0, "", []
    for line in open(path, errors="replace"):
        line = line.strip()
        if line == "sample:":
            if calls:
                yield time, thread, calls
            time, thread, calls = 0, "", []
        elif line.startswith("time:"):
            time = int(line.split()[1])
        elif line.startswith("thread_name:"):
            thread = line.split(":", 1)[1].strip()
        elif line.startswith("symbol:"):
            calls.append(re.sub(r"\(.*", "", line.split(":", 1)[1].strip()))
        elif line.startswith("file:"):
            calls.append("[" + line.rsplit("/", 1)[-1] + "]")
    if calls:
        yield time, thread, calls


def main():
    gaps, spans = [], []
    for name, start, end, frames in moves(open(sys.argv[1]).read()):
        if name != "pinch-out-again":
            continue
        shown = [f for f in frames if start <= f <= end]
        spans.append((start, end))
        gaps += [(a, b) for a, b in zip(shown, shown[1:]) if b - a > LATE]
    late_ms = sum(b - a for a, b in gaps) / 1e6
    all_ms = sum(b - a for a, b in spans) / 1e6
    print(f"{len(gaps)} late frames, {late_ms:.0f} ms of {all_ms:.0f} ms of zooming out")
    late, rest = collections.defaultdict(collections.Counter), collections.defaultdict(collections.Counter)
    for time, thread, calls in samples(sys.argv[2]):
        if any(a <= time < b for a, b in gaps):
            into = late
        elif any(a <= time < b for a, b in spans):
            into = rest
        else:
            continue
        into[thread]["busy"] += 1
        for call in set(calls):
            into[thread][call] += 1
    # Samples come twice a ms of a thread's running.
    share = lambda table, thread, call, ms: 100 * table[thread][call] / 2 / max(ms, 1)
    for thread in sorted(late, key=lambda t: -late[t]["busy"])[:8]:
        print(f"\n{thread}: ran {share(late, thread, 'busy', late_ms):.0f}% of the late time, {share(rest, thread, 'busy', all_ms - late_ms):.0f}% of the rest")
        for call, _ in late[thread].most_common(45)[1:]:
            print(f"  {share(late, thread, call, late_ms):4.0f}% {share(rest, thread, call, all_ms - late_ms):4.0f}%  {call[:140]}")


main()
