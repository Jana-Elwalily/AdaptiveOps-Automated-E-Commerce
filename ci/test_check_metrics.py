from unittest import TestCase, main
from unittest.mock import patch

from check_metrics import BACKENDS, Sample, wait_for_snapshot


class MetricsObservationTest(TestCase):
    processes = {f"{service}-pod": 123 for service in BACKENDS}
    product = "product-service-pod"
    targets = [Sample({"component": service, "pod": f"{service}-pod"}, 1100) for service in BACKENDS]
    starts = [Sample({"pod": pod}, start) for pod, start in processes.items()]

    def samples(self, success_count, error_count=0):
        labels = {"pod": self.product}
        return [
            Sample({**labels, "status": "200"}, success_count),
            Sample({**labels, "status": "500"}, error_count),
        ]

    @patch("check_metrics.query")
    def test_baseline_excludes_other_pods_and_uses_fresh_release_selector(self, query):
        query.side_effect = [
            self.targets,
            self.starts,
            self.samples(5) + [Sample({"pod": "other-release", "status": "200"}, 99)],
        ]
        processes, counts = wait_for_snapshot("prometheus", "build-123")
        self.assertEqual(processes, {self.product: 123})
        self.assertEqual(counts, {(self.product, "200"): 5, (self.product, "500"): 0})
        self.assertIn('release="build-123"', query.call_args_list[0].args[1])
        self.assertIn("timestamp(up", query.call_args_list[0].args[1])

    @patch("check_metrics.query")
    def test_delta_counts_requests_and_errors_inside_window(self, query):
        query.side_effect = [self.targets, self.starts, self.samples(111, 1)]
        baseline = ({self.product: 123}, {(self.product, "200"): 100})
        self.assertEqual(wait_for_snapshot("prometheus", "build-123", 1000, baseline), (12, 1, 1))

    @patch("check_metrics.time.sleep", return_value=None)
    @patch("check_metrics.query")
    def test_waits_for_lagging_target_instead_of_comparing_a_subset(self, query, _sleep):
        other_pod = "product-second-pod"
        labels = {"component": "product-service", "pod": other_pod}
        query.side_effect = [
            self.targets + [Sample(labels, 999)],
            self.targets + [Sample(labels, 1100)],
            self.starts + [Sample({"pod": other_pod}, 123)],
            self.samples(112),
        ]
        baseline = ({self.product: 123, other_pod: 123}, {(self.product, "200"): 100})
        result = wait_for_snapshot("prometheus", "build-123", 1000, baseline)
        self.assertEqual(result, (12, 0, 1))

    @patch("check_metrics.query")
    def test_counter_reset_rejects_window(self, query):
        query.side_effect = [self.targets, self.starts, self.samples(5)]
        baseline = ({self.product: 123}, {(self.product, "200"): 100})
        with self.assertRaisesRegex(RuntimeError, "counters reset"):
            wait_for_snapshot("prometheus", "build-123", 1000, baseline)

    @patch("check_metrics.query", return_value=[])
    @patch("check_metrics.time")
    def test_no_fresh_samples_fails_closed(self, clock, query):
        clock.monotonic.side_effect = [0, 0, 56]
        with self.assertRaisesRegex(RuntimeError, "observations unavailable"):
            wait_for_snapshot("prometheus", "build-123")
        self.assertIn('time() - 18', query.call_args.args[1])


if __name__ == "__main__":
    main()
