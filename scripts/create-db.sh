#!/usr/bin/env bash
# Tworzy bazę, użytkownika i sekret <serwis>-db-secret dla serwisu.
# Ponowne uruchomienie ROTUJE hasło użytkownika i nadpisuje sekret
# (po rotacji zrestartuj serwis, żeby pobrał nowe hasło).
# Użycie: scripts/create-db.sh daqs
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

# Czekaj, aż root przyjmie hasło (po świeżej inicjalizacji MySQL potrzebuje chwili)
for i in $(seq 1 30); do
  if kubectl exec -n "$NS" mysql-0 -- env MYSQL_PWD="$ROOT_PASS" \
       mysql -h127.0.0.1 -uroot -e "SELECT 1" >/dev/null 2>&1; then
    break
  fi
  if [[ "$i" -eq 30 ]]; then
    echo "MySQL nie przyjmuje hasła roota po 150 s." >&2
    exit 1
  fi
  sleep 5
done

kubectl exec -i -n "$NS" mysql-0 -- env MYSQL_PWD="$ROOT_PASS" mysql -h127.0.0.1 -uroot <<SQL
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
