
# Lab 07 - Traffic Splitting and Request Mirroring

## Objective

Implement advanced traffic management using Envoy
Proxy on a Kubernetes Minikube cluster.

## Environment

- Minikube profile: envoy-labs
- Namespace: envoy-labs
- Envoy version: v1.35.0
- Backend: NGINX

## Concepts Covered

- Runtime fraction-based routing
- Weighted clusters
- Canary deployments
- Blue-green deployments
- Header-based A/B testing
- Request mirroring
- Sampled shadow traffic
- Runtime configuration overrides
- Statistical smoke testing
- Traffic monitoring

## Deployment

kubectl apply -f backend/
kubectl apply -f envoy/
kubectl rollout restart deployment/envoy
kubectl rollout status deployment/envoy

## Port Forwarding

kubectl port-forward svc/envoy-service 8080:80

kubectl port-forward deployment/envoy 9901:9901

## Routing Endpoints

- /fraction: 70/30 traffic splitting
- /weighted: 50/30/20 weighted routing
- /canary: 90/10 canary routing
- /ab-test: Header-based A/B testing
- /mirror: Full request mirroring
- /mirror-sample: 10% request mirroring
- /blue-green: Runtime traffic switching

## Example

curl -H "Host: release.lab.test" \
  http://localhost:8080/canary

## Automated Tests

bash tests/smoke-test.sh

## Monitoring

kubectl logs -f deployment/envoy

curl http://localhost:9901/stats

curl http://localhost:9901/runtime

## Outcome

Implemented traffic distribution, progressive
delivery, shadow testing and runtime traffic
switching using Envoy Proxy on Kubernetes.
