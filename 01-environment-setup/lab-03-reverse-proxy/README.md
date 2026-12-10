
# Lab 03 - Envoy HTTP Reverse Proxy on Kubernetes

## Objective

Configure Envoy as an HTTP reverse proxy for an
NGINX backend running inside a Minikube cluster.

## Architecture

Client -> Envoy Service -> Envoy Proxy
       -> Backend Service -> NGINX Pod

## Technologies

- Envoy Proxy
- Kubernetes
- Minikube
- NGINX
- CoreDNS
- POSIX shell

## Concepts Covered

- Upstream and downstream connections
- HTTP reverse proxy
- Envoy clusters
- STRICT_DNS service discovery
- Kubernetes Service DNS
- Load assignment and endpoints
- Round-robin load balancing
- Connection timeout
- Access logging
- Upstream metrics
- Kubernetes readiness probes
- Failure testing and troubleshooting
- Automated smoke testing

## Deployment

kubectl apply -f backend/
kubectl apply -f envoy/configmap.yaml
kubectl apply -f envoy/deployment.yaml
kubectl apply -f envoy/service.yaml
kubectl rollout restart deployment/envoy

## Testing

kubectl port-forward -n envoy-labs svc/envoy-service 8080:80

./tests/test.sh

## Learning Outcome

Understand how Envoy discovers upstream services,
establishes upstream connections, routes HTTP
requests and handles backend failures.
