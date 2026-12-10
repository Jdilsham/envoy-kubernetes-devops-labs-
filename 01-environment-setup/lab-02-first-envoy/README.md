
# Lab 02 - First Envoy Deployment on Kubernetes

## Objective

Deploy native Envoy Proxy on Minikube using
Kubernetes ConfigMap, Deployment and Service.

## Architecture

Client -> Kubernetes Service -> Envoy Pod
       -> HTTP Connection Manager
       -> Direct Response

## Components

- Envoy Proxy
- Kubernetes Deployment
- Kubernetes ConfigMap
- ClusterIP Service
- Readiness Probe
- Envoy Admin Interface

## Deployment

kubectl apply -f configmap.yaml
kubectl apply -f deployment.yaml
kubectl apply -f service.yaml

## Testing

kubectl port-forward svc/envoy-service 8080:80

curl http://localhost:8080

## Learning Outcomes

- Native Envoy configuration
- Listeners and filter chains
- HTTP Connection Manager
- Virtual hosts and route matching
- Direct responses
- ConfigMap volume mounts
- Kubernetes Service networking
- Resource requests and limits
- Readiness probes
- Configuration updates
- Rolling restarts
- Troubleshooting
- Horizontal scaling
