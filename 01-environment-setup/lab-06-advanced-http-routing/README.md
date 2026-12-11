
# Lab 06 - Advanced HTTP Routing

## Objective

Implement advanced HTTP routing using Envoy Proxy
on a Kubernetes Minikube cluster.

## Environment

- Minikube profile: envoy-labs
- Namespace: envoy-labs
- Envoy version: v1.35.0
- Backends: NGINX

## Concepts Covered

- Exact path matching
- Prefix matching
- Path-separated prefix matching
- Safe regex matching
- Header-based routing
- HTTP method routing
- Query parameter routing
- Multiple matching conditions
- URL prefix rewriting
- Host rewriting
- HTTP redirects
- Route priority
- Monitoring and automated testing

## Deployment

kubectl apply -f backend/
kubectl apply -f envoy/
kubectl rollout restart deployment/envoy
kubectl rollout status deployment/envoy

## Access

kubectl port-forward svc/envoy-service 8080:80

## Example Requests

curl -H "Host: gateway.lab.test" http://localhost:8080/health

curl -H "Host: gateway.lab.test" http://localhost:8080/api/users

curl -H "Host: gateway.lab.test" http://localhost:8080/admin/dashboard

## Automated Tests

bash tests/smoke-test.sh

## Monitoring

kubectl logs -f deployment/envoy

kubectl port-forward deployment/envoy 9901:9901

## Outcome

Implemented advanced request matching, routing,
rewriting and redirects using Envoy HTTP Connection
Manager on Kubernetes.
