#!/usr/bin/env bash
# Instalacja i aktualizacja części serwerowej DAQS (Linux albo macOS z Dockerem).
#
#   ./install.sh            pierwsza instalacja: pyta o adres i dostęp, tworzy .env, uruchamia
#   ./install.sh            z .env z poprzedniej instalacji: aktualizacja do wersji z pliku VERSION
#
# Dane (MySQL, certyfikaty) są w wolumenach Dockera i przetrwają ponowne uruchomienie.
set -euo pipefail
cd "$(dirname "$0")"

info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mWarning:\033[0m %s\n' "$*"; }
die() { printf '\033[1;31mError:\033[0m %s\n' "$*" >&2; exit 1; }

command -v docker >/dev/null || die "Docker is not installed: https://docs.docker.com/engine/install/"
docker compose version >/dev/null 2>&1 || die "Docker Compose v2 is required (docker compose)"
docker info >/dev/null 2>&1 || die "Cannot talk to Docker. Is it running, and is this user allowed to use it (sudo / docker group)?"

VERSION="$(cat VERSION)"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "invalid VERSION file"

random_secret() { LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 32; }

if [[ ! -f .env ]]; then
    info "First installation"
    echo "Server address that users will enter in the DAQS application:"
    echo "  - a domain pointing to this server, e.g. daqs.example.edu (HTTPS certificate is obtained automatically;"
    echo "    ports 80 and 443 must be reachable from the internet)"
    echo "  - or http://<IP address> for a trusted local network only (no encryption)"
    read -rp "Address: " site
    [[ -n "$site" ]] || die "The address is required"

    read -rp "Firebase project ID [daqqs-f3087]: " firebase
    firebase="${firebase:-daqqs-f3087}"

    echo
    echo "Who may store data on this server? Anyone can sign in with a Google account,"
    echo "so restrict access by e-mail domain and/or a list of e-mail addresses (comma separated)."
    read -rp "Allowed e-mail domains (e.g. example.edu): " domains
    read -rp "Allowed e-mail addresses: " emails
    if [[ -z "$domains" && -z "$emails" ]]; then
        warn "no restriction set: every signed-in user will be able to read and write data on this server"
        read -rp "Continue anyway? [y/N] " answer
        [[ "$answer" =~ ^[Yy]$ ]] || die "Aborted"
    fi

    umask 077
    cat > .env <<EOF
DAQS_SITE_ADDRESS=$site
FIREBASE_PROJECT_ID=$firebase
AUTH_ALLOWED_DOMAINS=$domains
AUTH_ALLOWED_EMAILS=$emails
DB_ROOT_PASSWORD=$(random_secret)
DAQS_DB_PASSWORD=$(random_secret)
PTR_DB_PASSWORD=$(random_secret)
SERVICES_REF=v$VERSION
HTTP_PORT=80
HTTPS_PORT=443
EOF
    info "Configuration saved to $(pwd)/.env (keep it private, it contains database passwords)"
fi

# wersja platform zawsze zgodna z tą paczką (aktualizacja = nowa paczka + stary .env)
if grep -q '^SERVICES_REF=' .env; then
    sed -i.bak "s/^SERVICES_REF=.*/SERVICES_REF=v$VERSION/" .env && rm -f .env.bak
else
    echo "SERVICES_REF=v$VERSION" >> .env
fi

info "DAQS server $VERSION: building and starting (the first build downloads and builds images, it may take a few minutes)"
docker compose up -d --build --remove-orphans

info "Waiting for the services"
for service in data-platform-service ptr-platform-service; do
    for _ in $(seq 1 90); do
        status="$(docker inspect -f '{{.State.Health.Status}}' "$(docker compose ps -q "$service")" 2>/dev/null || true)"
        [[ "$status" == "healthy" ]] && break
        sleep 2
    done
    [[ "$status" == "healthy" ]] || die "$service did not start. Logs: docker compose logs $service"
done

site="$(grep '^DAQS_SITE_ADDRESS=' .env | cut -d= -f2-)"
[[ "$site" == *"://"* ]] || site="https://$site"
info "DAQS server is running"
echo "In the DAQS application choose \"Connect to a server\" and enter: $site"
echo "Logs: docker compose logs -f    Stop: docker compose down    (data is kept in Docker volumes)"
