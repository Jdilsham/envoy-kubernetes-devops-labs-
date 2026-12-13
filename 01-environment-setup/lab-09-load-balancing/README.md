
# Lab 09 - Load Balancing and Upstream Health Checks

## Objective

Implement and test upstream load balancing,
endpoint discovery and health checking using
Envoy Proxy on Kubernetes.

## Environment

- Minikube profile: envoy-labs
- Namespace: envoy-labs
- Envoy version: v1.35.0
- Backend: Python 3.12
- Backend replicas: 3

## Concepts Covered

- Kubernetes Headless Services
- STRICT_DNS endpoint discovery
- Round Robin
- Least Request
- Random
- Ring Hash
- Maglev
- Active health checking
- Passive health checking
- Outlier detection
- Healthy panic threshold
- Dynamic endpoint discovery

## Deploy Backend

kubectl create configmap lb-app-code \
  --from-file=app.py=backend/app.py \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl apply -f backend/deployment.yaml
kubectl apply -f backend/service.yaml
kubectl apply -f backend/headless-service.yaml

## Deploy Envoy

kubectl apply -f envoy/
kubectl rollout restart deployment/envoy
kubectl rollout status deployment/envoy

## Port Forwarding

kubectl port-forward svc/envoy-service 8080:80

kubectl port-forward deployment/envoy 9901:9901

## Test

curl -H "Host: lb.lab.test" http://localhost:8080/

## Automated Tests

bash tests/smoke-test.sh

## Monitoring

curl http://localhost:9901/clusters

curl http://localhost:9901/stats

## Outcome

Implemented endpoint-level load balancing,
health checking, unhealthy host ejection,
backend recovery and dynamic endpoint discovery.
