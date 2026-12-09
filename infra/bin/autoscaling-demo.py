#!/usr/bin/env python3
"""Send bounded read-only catalog traffic through the local presentation route."""

import argparse
import collections
import concurrent.futures
import statistics
import time
from pathlib import Path
from urllib.request import urlopen

URL = "http://127.0.0.1:8081/api/products?limit=30"
WORKERS = 6


def ample_memory():
    with Path("/proc/meminfo").open() as meminfo:
        available = next(line for line in meminfo if line.startswith("MemAvailable:"))
    with Path("/proc/pressure/memory").open() as pressure:
        stalled = pressure.readline().split()[1].split("=")[1]
    return int(available.split()[1]) >= 1_500_000 and float(stalled) < 15


def probe():
    start = time.monotonic()
    try:
        with urlopen(URL, timeout=3) as response:
            response.read()
            return response.status, time.monotonic() - start
    except OSError as error:
        return getattr(error, "code", "failed"), time.monotonic() - start


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rps", type=int, default=10)
    parser.add_argument("--seconds", type=int, default=60)
    args = parser.parse_args()
    if not 1 <= args.rps <= 45 or not 5 <= args.seconds <= 180:
        parser.error("use 1–45 requests/second for 5–180 seconds")
    initial, _ = probe()
    if initial != 200:
        parser.error(f"Traefik catalog preflight returned {initial}")
    results = []
    pending = set()
    start = time.monotonic()
    reason = "duration complete"
    with concurrent.futures.ThreadPoolExecutor(max_workers=WORKERS) as workers:
        for i in range(args.rps * args.seconds):
            if i % args.rps == 0:
                if not ample_memory():
                    reason = "stopped for VM memory pressure"
                    break
                recent = results[-20:]
                if len(recent) >= 10 and sum(code != 200 for code, _ in recent) / len(recent) > 0.1:
                    reason = "stopped for HTTP errors"
                    break
            deadline = start + i / args.rps
            time.sleep(max(0, deadline - time.monotonic()))
            done = {future for future in pending if future.done()}
            results.extend(future.result() for future in done)
            pending -= done
            if len(pending) < WORKERS and time.monotonic() - deadline < 1 / args.rps:
                pending.add(workers.submit(probe))
        results.extend(future.result() for future in concurrent.futures.as_completed(pending))

    counts = collections.Counter(str(code) for code, _ in results)
    print(f"target_rps={args.rps} elapsed_seconds={time.monotonic() - start:.1f} "
          f"responses={dict(counts)} reason={reason}")
    if len(results) >= 2:
        p95 = statistics.quantiles([elapsed for _, elapsed in results], n=20, method="inclusive")[-1]
        print(f"p95_ms={1000 * p95:.1f}")
    return 0 if reason == "duration complete" and results and counts["200"] == len(results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
