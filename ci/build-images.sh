#!/usr/bin/env bash
set -euo pipefail

: "${IMAGE_TAG:?IMAGE_TAG is required}"

for service in user-service product-service cart-service order-service; do
    docker build -t "adaptiveops/$service:$IMAGE_TAG" "backend/$service"
done

docker build \
    --build-arg REACT_APP_USER_SERVICE_URL=/ \
    --build-arg REACT_APP_PRODUCT_SERVICE_URL=/ \
    --build-arg REACT_APP_CART_SERVICE_URL=/ \
    --build-arg REACT_APP_ORDER_SERVICE_URL=/ \
    -t "adaptiveops/frontend:$IMAGE_TAG" frontend
