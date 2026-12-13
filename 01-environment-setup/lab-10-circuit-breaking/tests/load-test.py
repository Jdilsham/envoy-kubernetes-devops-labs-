
import argparse
import time

from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier
from urllib.request import Request, urlopen
from urllib.error import HTTPError, URLError


parser = argparse.ArgumentParser()

parser.add_argument(
    "--url",
    default="http://127.0.0.1:8080/slow"
)

parser.add_argument(
    "--requests",
    type=int,
    default=20
)

parser.add_argument(
    "--concurrency",
    type=int,
    default=20
)

parser.add_argument(
    "--host",
    default="cb.lab.test"
)

args = parser.parse_args()

if args.requests < 1 or args.concurrency < 1:
    parser.error("Requests and concurrency must be positive")

workers = min(args.requests, args.concurrency)

barrier = Barrier(workers)


def send_request(index):

    if index < workers:
        barrier.wait(timeout=30)

    start = time.monotonic()

    request = Request(
        args.url,
        headers={"Host": args.host}
    )

    try:
        with urlopen(request, timeout=20) as response:
            status = response.status
            response.read()

    except HTTPError as error:
        status = error.code
        error.read()
        error.close()

    except (URLError, TimeoutError, OSError):
        status = "ERROR"

    duration = time.monotonic() - start

    return status, duration


start = time.monotonic()

with ThreadPoolExecutor(max_workers=workers) as executor:

    results = list(
        executor.map(
            send_request,
            range(args.requests)
        )
    )

elapsed = time.monotonic() - start

counts = Counter(
    status for status, duration in results
)

latencies = sorted(
    duration for status, duration in results
)

p95_index = max(
    0,
    (95 * len(latencies) + 99) // 100 - 1
)

print("\n=== Load Test Results ===")

print(f"Requests: {args.requests}")
print(f"Concurrency: {workers}")
print(f"Duration: {elapsed:.2f}s")

for status, count in counts.items():
    print(f"Status {status}: {count}")

print(
    f"Average latency: "
    f"{sum(latencies) / len(latencies):.2f}s"
)

print(
    f"P95 latency: "
    f"{latencies[p95_index]:.2f}s"
)
