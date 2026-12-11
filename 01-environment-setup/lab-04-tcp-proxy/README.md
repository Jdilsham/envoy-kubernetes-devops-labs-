
# Lab 04 - Envoy TCP Proxy on Kubernetes

## Objective

Deploy Envoy as a Layer 4 TCP proxy for Redis
while maintaining the existing HTTP reverse proxy.

## Architecture

HTTP Client -> Envoy HTTP Listener -> NGINX

Redis Client -> Envoy TCP Listener -> Redis

## Technologies

- Envoy Proxy
- Kubernetes
- Minikube
- Redis
- NGINX
- CoreDNS
- Bash

## Concepts Covered

- Layer 4 vs Layer 7 proxying
- TCP Proxy network filter
- Multiple listeners
- Multiple upstream clusters
- STRICT_DNS discovery
- TCP connection lifecycle
- Connection-based load balancing
- TCP idle timeout
- TCP access logging
- Connection metrics
- Kubernetes multi-port Services
- Readiness and liveness probes
- Failure testing
- Automated smoke testing

## Deployment

kubectl apply -f backend/
kubectl apply -f redis/
kubectl apply -f envoy/configmap.yaml
kubectl apply -f envoy/deployment.yaml
kubectl apply -f envoy/service.yaml
kubectl rollout restart deployment/envoy

## Testing

kubectl port-forward svc/envoy-service 8080:80 6379:6379

./tests/test.sh

## Security Notice

Redis is unauthenticated and non-persistent.
This configuration is for local learning only.
Do not expose it publicly.
