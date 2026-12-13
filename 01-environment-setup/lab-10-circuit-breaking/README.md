
# Lab 10 - Circuit Breaking and Overload Protection

## Objective

Protect upstream services and Envoy Proxy
from excessive concurrent traffic and resource
exhaustion.

## Environment

- Minikube profile: envoy-labs
- Namespace: envoy-labs
- Envoy version: v1.35.0
- Backend: Python 3.12

## Concepts Covered

- Circuit breaking
- Connection limits
- Pending request limits
- Active request limits
- Connection pool limits
- Resource priorities
- Retry budgets
- Runtime configuration
- Overload Manager
- Resource monitors
- Load shedding

## Deploy Backend

kubectl create configmap cb-app-code \
  --from-file=app.py=backend/app.py \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl apply -f backend/deployment.yaml
kubectl apply -f backend/service.yaml

## Deploy Envoy

kubectl create configmap overload-pressure \
  --from-literal=pressure=0.0 \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl apply -f envoy/
kubectl rollout restart deployment/envoy
kubectl rollout status deployment/envoy

## Port Forwarding

kubectl port-forward svc/envoy-service 8080:80

kubectl port-forward deployment/envoy 9901:9901

## Load Testing

python3 tests/load-test.py \
  --requests 20 \
  --concurrency 20

## Automated Tests

bash tests/smoke-test.sh

## Monitoring

curl http://localhost:9901/stats
curl http://localhost:9901/runtime
curl http://localhost:9901/stats/prometheus

## Outcome

Implemented upstream resource protection,
concurrent request testing, retry protection
and simulated Envoy overload recovery.
