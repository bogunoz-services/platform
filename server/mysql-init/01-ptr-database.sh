#!/bin/bash
# Uruchamiany przez obraz mysql tylko przy pierwszej inicjalizacji wolumenu.
# Baza DAQS powstaje z MYSQL_DATABASE/MYSQL_USER, tu dokładamy bazę PTR.
set -euo pipefail

mysql -u root -p"${MYSQL_ROOT_PASSWORD}" <<-SQL
    CREATE DATABASE IF NOT EXISTS \`${PTR_DB_NAME}\`;
    CREATE USER IF NOT EXISTS '${PTR_DB_USER}'@'%' IDENTIFIED BY '${PTR_DB_PASSWORD}';
    GRANT ALL PRIVILEGES ON \`${PTR_DB_NAME}\`.* TO '${PTR_DB_USER}'@'%';
    FLUSH PRIVILEGES;
SQL
