"""Validate a scoped release with fresh per-pod Prometheus samples and GET traffic."""

import argparse
import math
import os
import re
import sys
import time
from dataclasses import dataclass

import requests

BACKENDS = {"user-service", "product-service", "cart-service", "order-service"}
PROBE_PATHS = ("/api/products", "/api/categories")
PROBE_COUNT = 12
MAX_ERROR_RATE = 0.05
MAX_SAMPLE_AGE = 18
WAIT_SECONDS = 55
WINDOW_ATTEMPTS = 2


class ProductTargetsChanged(RuntimeError):
    """Product replicas changed during a valid scrape window."""


@dataclass
class Sample:
    labels: dict[str, str]
    value: float


def query(url, expression):
    response = requests.get(url, params={"query": expression}, timeout=5)
    response.raise_for_status()
    payload = response.json()
    if payload["status"] != "success" or payload["data"]["resultType"] != "vector":
        raise ValueError("Prometheus did not return a successful instant vector")
    samples = []
    for series in payload["data"]["result"]:
        value = float(series["value"][1])
        if not math.isfinite(value):
            raise ValueError("Prometheus returned a non-finite value")
        samples.append(Sample(series["metric"], value))
    return samples


def wait_for_snapshot(url, release, after=0, baseline=None):
    selector = f'job="adaptiveops-services",release="{release}"'
    fresh = f'timestamp(up{{{selector}}})'
    up = f'(up{{{selector}}} == 1) and ({fresh} > time() - {MAX_SAMPLE_AGE})'
    started = f'process_start_time_seconds{{{selector}}}'
    counters = (
        'sum by (pod, status) (http_requests_total{'
        f'{selector},component="product-service",method="GET",route=~"/api/(products|categories)"'
        '})'
    )
    deadline = time.monotonic() + WAIT_SECONDS
    reason = "no fresh observations"
    while time.monotonic() < deadline:
        try:
            targets = query(url, f'{fresh} and ({up})')
            if {sample.labels["component"] for sample in targets} != BACKENDS:
                raise ValueError("waiting for fresh ready targets for all four backend services")
            if any(sample.value < after for sample in targets):
                raise ValueError("waiting for every ready target to be scraped after the probes")
            pods = {sample.labels["pod"] for sample in targets}
            processes = {
                sample.labels["pod"]: sample.value
                for sample in query(url, f'{started} and (timestamp({started}) >= {after:.3f})')
                if sample.labels["pod"] in pods
            }
            if processes.keys() != pods:
                raise ValueError("waiting for backend process metrics")
            product_processes = {
                sample.labels["pod"]: processes[sample.labels["pod"]]
                for sample in targets
                if sample.labels["component"] == "product-service"
            }
            counts = {
                (sample.labels["pod"], sample.labels["status"]): sample.value
                for sample in query(url, counters)
                if sample.labels["pod"] in product_processes
            }
            if baseline is None:
                return product_processes, counts
            previous_processes, previous_counts = baseline
            shared_pods = product_processes.keys() & previous_processes.keys()
            if any(product_processes[pod] != previous_processes[pod] for pod in shared_pods):
                raise RuntimeError("a product process restarted in the observation window")
            if product_processes.keys() != previous_processes.keys():
                raise ProductTargetsChanged("product replica membership changed in the observation window")
            if any(counts.get(key, -1) < value for key, value in previous_counts.items()):
                raise RuntimeError("product request counters reset or disappeared in the observation window")
            deltas = {key: value - previous_counts.get(key, 0) for key, value in counts.items()}
            total = sum(deltas.values())
            if total < PROBE_COUNT:
                raise ValueError(f"waiting for observed requests ({total:.0f}/{PROBE_COUNT})")
            errors = sum(delta for (_, status), delta in deltas.items() if status.startswith("5"))
            active = sum(
                any(pod == name and delta > 0 for (pod, _), delta in deltas.items())
                for name in product_processes
            )
            return total, errors, active
        except (requests.RequestException, KeyError, TypeError, ValueError) as exc:
            reason = str(exc)
        time.sleep(2)
    raise RuntimeError(f"Prometheus observations unavailable after {WAIT_SECONDS}s ({reason})")


def send_probes(base_url):
    failures = 0
    for sequence in range(PROBE_COUNT):
        path = PROBE_PATHS[sequence % len(PROBE_PATHS)]
        try:
            response = requests.get(f"{base_url.rstrip('/')}{path}", timeout=4)
            response.raise_for_status()
            payload = response.json()
            if path == "/api/products":
                payload = payload.get("products") if isinstance(payload, dict) else None
            if response.status_code != 200 or not isinstance(payload, list):
                failures += 1
        except (requests.RequestException, ValueError):
            failures += 1
    if failures:
        raise RuntimeError(f"{failures}/{PROBE_COUNT} controlled HTTP probes failed")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--release", required=True)
    parser.add_argument("--base-url", required=True)
    args = parser.parse_args()
    if not re.fullmatch(r"[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}", args.release):
        parser.error("release must be a valid Docker tag")
    url = os.environ.get("PROMETHEUS_URL", "http://127.0.0.1:19090/api/v1/query")

    for attempt in range(WINDOW_ATTEMPTS):
        baseline = wait_for_snapshot(url, args.release)
        send_probes(args.base_url)
        try:
            total, errors, active = wait_for_snapshot(url, args.release, time.time(), baseline)
            break
        except ProductTargetsChanged:
            if attempt + 1 == WINDOW_ATTEMPTS:
                raise
            print("Product replica membership changed. Starting a new observation window.")

    print(f"release={args.release} requests={total:.0f} errors_5xx={errors:.0f} "
          f"error_rate={errors / total:.2%} active_product_pods={active}")
    if errors / total > MAX_ERROR_RATE:
        raise RuntimeError("release exceeds the HTTP verification failure threshold")
    print("[PASS] Fresh release metrics verified")


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as error:
        print(f"[FAIL] {error}", file=sys.stderr)
        sys.exit(1)
