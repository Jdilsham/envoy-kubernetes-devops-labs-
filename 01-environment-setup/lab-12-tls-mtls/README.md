
# Lab 12 - TLS, HTTPS and Mutual TLS

## Objective

Implement secure downstream and upstream
communication using Envoy TLS and mTLS.

## Environment

- Minikube profile: envoy-labs
- Namespace: envoy-labs
- Envoy version: v1.35.0
- Backend: NGINX
- Certificate generation: OpenSSL

## Concepts

- TLS handshake
- Certificate Authorities
- Certificate signing requests
- Certificate SAN validation
- Downstream TLS termination
- Upstream TLS origination
- TLS on both connections
- Mutual TLS
- SNI and TLS Inspector
- Kubernetes TLS Secrets
- Certificate expiration and rotation

## Certificate Generation

bash scripts/generate-certs.sh

Create Kubernetes TLS Secrets and the CA
ConfigMap using the commands in the lab.

## Deployment

kubectl apply -f backend/
kubectl rollout status deployment/tls-backend

kubectl apply -f envoy/
kubectl rollout restart deployment/envoy
kubectl rollout status deployment/envoy

## Port Forwarding

kubectl port-forward svc/envoy-service \
  8080:80 8443:443 9443:9443

kubectl port-forward deployment/envoy 9901:9901

## Testing

bash tests/smoke-test.sh

## Monitoring

curl http://localhost:9901/certs
curl http://localhost:9901/stats
curl http://localhost:9901/stats/prometheus

## Security

Never commit private keys or generated
certificates to the repository.

The certificates and private CA used here
are intended for local lab testing only.
