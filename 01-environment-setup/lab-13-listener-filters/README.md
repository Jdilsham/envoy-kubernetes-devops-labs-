
# Lab 13 - Listener Filters and TLS Passthrough

## Objective

Implement connection-level protocol detection,
SNI-based routing and TLS passthrough using Envoy.

## Environment

- Minikube profile: envoy-labs
- Namespace: envoy-labs
- Envoy version: v1.35.0
- Backend: NGINX

## Concepts

- Listener filters
- TLS Inspector
- HTTP Inspector
- Filter chain matching
- SNI-based routing
- TLS passthrough
- Mixed HTTP and HTTPS listener
- PROXY protocol
- Original destination concepts

## Certificates

Reuse the Root CA from Lab 12.

bash scripts/generate-certs.sh

Create the API and Web Kubernetes TLS Secrets.

## Deployment

kubectl apply -f backend/
kubectl apply -f envoy/
kubectl rollout restart deployment/envoy
kubectl rollout status deployment/envoy

## Port Forwarding

kubectl port-forward svc/envoy-service \
  8080:80 8443:443 8081:8081

kubectl port-forward deployment/envoy \
  9901:9901 8082:10002

## Testing

bash tests/smoke-test.sh

## Monitoring

curl http://localhost:9901/listeners
curl http://localhost:9901/stats
curl http://localhost:9901/stats/prometheus

## Security

TLS terminates at the backend applications.

Private keys must never be committed.

PROXY protocol must only be accepted from
trusted upstream load balancers.
