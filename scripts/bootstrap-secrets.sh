#!/usr/bin/env bash
# Jednorazowo na każdym klastrze, PRZED bootstrapem Flux:
# tworzy namespace i hasło roota MySQL. Sekretów nie trzymamy w gicie.
# Jeśli sekret już istnieje, skrypt go nie nadpisuje.
set -euo pipefail

NS="${NAMESPACE:-bogunoz-services-thermo}"

kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply -f -

if kubectl get secret mysql-root -n "$NS" >/dev/null 2>&1; then
  echo "Sekret mysql-root już istnieje w $NS, pomijam."
else
  kubectl create secret generic mysql-root -n "$NS" \
    --from-literal=MYSQL_ROOT_PASSWORD="$(openssl rand -hex 16)"
  echo "Utworzono sekret mysql-root w $NS."
fi
