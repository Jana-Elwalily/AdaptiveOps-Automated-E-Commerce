import os
import sys
import requests

PROM_URL = os.getenv("PROMETHEUS_URL", "http://127.0.0.1:19090/api/v1/query")
MIN_REQUESTS = int(os.getenv("MIN_REQUESTS", "5"))
MAX_ERROR_RATE = float(os.getenv("MAX_ERROR_RATE", "0.05"))  # 5%

TOTAL_QUERY = 'sum(increase(http_requests_total[2m]))'
ERROR_QUERY = 'sum(increase(http_requests_total{status=~"5.."}[2m]))'

def query_prom(promql):
    try:
        resp = requests.get(PROM_URL, params={"query": promql}, timeout=5)
        resp.raise_for_status()
        data = resp.json()
        if data.get("status") != "success":
            return None
        results = data["data"]["result"]
        if not results:
            return None  # Missing or stale data
        return float(results[0]["value"][1])
    except Exception as exc:
        print(f"[METRICS-CHECK][ERROR] Prometheus unreachable at {PROM_URL}: {exc}")
        return None

def main():
    total = query_prom(TOTAL_QUERY)

    # Safety Guard: missing, stale, or low-count data must NOT pass as healthy
    if total is None or total < MIN_REQUESTS:
        print(f"[METRICS-CHECK][FAIL] Missing, stale, or low-count traffic (requests={total}, min={MIN_REQUESTS}).")
        sys.exit(1)

    errors = query_prom(ERROR_QUERY)
    if errors is None:
        errors = 0.0

    error_rate = errors / total
    print(f"[METRICS-CHECK][INFO] Requests (2m): {total:.0f} | 5xx Errors: {errors:.0f} | Error Rate: {error_rate:.2%}")

    if error_rate > MAX_ERROR_RATE:
        print(f"[METRICS-CHECK][FAIL] Error rate {error_rate:.2%} exceeded threshold {MAX_ERROR_RATE:.2%}.")
        sys.exit(1)

    print("[METRICS-CHECK][PASS] Candidate deployment metrics are healthy.")
    sys.exit(0)

if __name__ == "__main__":
    main()
