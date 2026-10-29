#!/usr/bin/env bash
# Tworzy bazę, użytkownika i sekret <serwis>-db-secret dla serwisu.
# Ponowne uruchomienie ROTUJE hasło użytkownika i nadpisuje sekret
# (po rotacji zrestartuj serwis, żeby pobrał nowe hasło).
set -euo pipefail

NS="${NAMESPACE:-bogunoz-services-thermo}"
SVC="${1:?Użycie: create-db.sh <serwis>}"

if [[ ! "$SVC" =~ ^[a-z][a-z0-9-]{1,30}$ ]]; then
  echo "Nieprawidłowa nazwa serwisu: małe litery, cyfry i myślniki, 2-31 znaków, zaczyna się od litery." >&2
  exit 1
fi

DB="${SVC//-/_}"
DB_USER="$DB"
PASS="$(openssl rand -hex 16)"
ROOT_PASS="$(kubectl get secret mysql-root -n "$NS" -o jsonpath='{.data.MYSQL_ROOT_PASSWORD}' | base64 -d)"

kubectl exec -i -n "$NS" mysql-0 -- env MYSQL_PWD="$ROOT_PASS" mysql -uroot <<SQL
CREATE DATABASE IF NOT EXISTS \`${DB}\`;
CREATE USER IF NOT EXISTS '${DB_USER}'@'%' IDENTIFIED BY '${PASS}';
ALTER USER '${DB_USER}'@'%' IDENTIFIED BY '${PASS}';
GRANT ALL PRIVILEGES ON \`${DB}\`.* TO '${DB_USER}'@'%';
FLUSH PRIVILEGES;
SQL

kubectl create secret generic "${SVC}-db-secret" -n "$NS" \
  --from-literal=DB_NAME="$DB" \
  --from-literal=DB_USER="$DB_USER" \
  --from-literal=DB_PASSWORD="$PASS" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "OK: baza ${DB}, użytkownik ${DB_USER}, sekret ${SVC}-db-secret w namespace ${NS}"
