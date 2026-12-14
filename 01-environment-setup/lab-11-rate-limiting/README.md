
# Lab 11 - Global and Local Rate Limiting

## Objective

Implement local token-bucket rate limiting and
distributed global rate limiting using Envoy,
Rate Limit Service and Redis.

## Environment

- Minikube: envoy-labs
- Namespace: envoy-labs
- Envoy: v1.35.0
- Redis: 7.4
- Rate Limit Service: Envoy reference implementation

## Architecture

Client -> Envoy -> Backend

Envoy -> Rate Limit Service -> Redis

## Endpoints

| Endpoint | Policy |
|----------|--------|
| / | Unlimited |
| /health | Direct response |
| /local | 5 tokens per 10 seconds |
| /global | 10 requests/minute |
| /client | 5 requests/minute per client |
| /ip | 5 requests/minute per IP |
| /login | 3 requests/minute per client |
| /plan | Plan-based shared quotas |

## Deployment

kubectl apply -f backend/
kubectl apply -f redis/
kubectl apply -f ratelimit/
kubectl apply -f envoy/

kubectl rollout restart deployment/envoy
kubectl rollout status deployment/envoy

## Port Forwarding

kubectl port-forward svc/envoy-service 8080:80

kubectl port-forward deployment/envoy 9901:9901

## Testing

bash tests/smoke-test.sh

## Monitoring

curl http://localhost:9901/stats
curl http://localhost:9901/stats/prometheus

## Concepts Covered

- Token bucket algorithm
- Local rate limiting
- Global rate limiting
- Rate limit descriptors and actions
- Redis-backed quotas
- Runtime filter control
- Fail-open and fail-closed
- Distributed rate limiting
- HTTP 429 monitoring
