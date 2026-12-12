
# Lab 08 - Timeouts, Retries and Resilience

## Objective

Implement and test HTTP resilience mechanisms using
Envoy Proxy on a Kubernetes Minikube cluster.

## Environment

- Minikube profile: envoy-labs
- Namespace: envoy-labs
- Envoy version: v1.35.0
- Backend: Python 3.12

## Concepts Covered

- Upstream connection timeout
- HTTP route timeout
- Per-try timeout
- Stream idle timeout
- Retry conditions
- Retry exhaustion
- Exponential backoff and jitter
- Retry budgets
- Retry amplification
- Idempotency
- Resilience monitoring

## Deploy Backend

kubectl create configmap resilience-app-code \
  --from-file=app.py=backend/app.py \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl apply -f backend/deployment.yaml
kubectl apply -f backend/service.yaml

## Deploy Envoy

kubectl apply -f envoy/
kubectl rollout restart deployment/envoy
kubectl rollout status deployment/envoy

## Port Forwarding

kubectl port-forward svc/envoy-service 8080:80

kubectl port-forward deployment/envoy 9901:9901

## Test Endpoints

- /: Normal response
- /slow: Route timeout
- /slow-retry: Per-try timeout recovery
- /flaky: Successful retry
- /fail: Retry exhaustion
- /no-retry: Failure without retry
- /bad-request: Non-retryable error
- /idle: Stream idle timeout

## Automated Tests

bash tests/smoke-test.sh

## Monitoring

kubectl logs -f deployment/envoy

curl http://localhost:9901/stats

## Outcome

Implemented and tested timeout handling, retry
policies, failure recovery and upstream protection
using Envoy Proxy on Kubernetes.
