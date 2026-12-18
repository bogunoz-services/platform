# DAQS server

The server part of DAQS: a shared database for measurements and fittings. Install it when several people should work on the same data. The DAQS desktop application can also run without a server, with all data stored on the user's computer.

What runs on the server:

- **MySQL 8.4** with two databases (measurements and fittings)
- **data-platform-service** and **ptr-platform-service**, built from the public repositories [daqs](https://github.com/bogunoz-services/daqs) and [ptr-analysis](https://github.com/bogunoz-services/ptr-analysis)
- **Caddy**, the only public entry point (ports 80/443), with an automatic HTTPS certificate

The instrument is never connected to the server. It stays connected to the user's computer, where the DAQS application runs.

## Requirements

- Linux (amd64 or arm64) or macOS with [Docker Engine](https://docs.docker.com/engine/install/) and Docker Compose v2
- About 2 GB of disk space for images, plus space for data
- For HTTPS: a domain name pointing to the server, with ports 80 and 443 reachable from the internet. Without a domain, the server can run over plain `http://` in a trusted local network only.
- The Firebase project used by the application (default `daqqs-f3087`)

## Installation

Download `daqs-server-<version>.tar.gz` from the [latest release](https://github.com/bogunoz-services/platform/releases/latest) and run:

```bash
tar xzf daqs-server-0.1.0.tar.gz
cd daqs-server
./install.sh
```

The installer asks for:

- **Server address**, e.g. `daqs.example.edu`, or `http://192.168.1.20` in a local network
- **Firebase project ID**, or accept the default
- **Who may store data**: allowed e-mail domains and/or addresses. Anyone can sign in with a Google account, so set at least one restriction.

The installer then generates database passwords, saves everything to `.env`, builds the images and starts the services. At the end it prints the address that users enter in the application under **Connect to a server**. They can check it with **Test connection**.

## Operation

| Task | Command |
|---|---|
| Status | `docker compose ps` |
| Logs | `docker compose logs -f` |
| Stop | `docker compose down` (data is kept) |
| Start again | `docker compose up -d` |
| Update to a new version | extract the new release package, copy `.env` from the current installation into it, run `./install.sh` |
| Change who has access | edit `AUTH_ALLOWED_DOMAINS` / `AUTH_ALLOWED_EMAILS` in `.env` and run `./install.sh` |
| Database backup | `docker compose exec mysql sh -c 'mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" --all-databases' > backup.sql` |

Data is stored in Docker volumes (`daqs-server_mysql_data`, plus the certificates in `daqs-server_caddy_data`). `docker compose down -v` **deletes all data**.

## Security

- Only Caddy is reachable from outside. MySQL and the platform services are not.
- Every API request must carry a valid Firebase ID token for the configured project. Tokens are verified on the server, and access can be limited to e-mail domains and addresses.
- The API documentation (`/docs`, `/openapi.json`) is not exposed.
- `.env` contains the database passwords. It is created readable only by its owner and must not be shared.

## Address layout

The application expects this layout under the server address:

| Path | Service |
|---|---|
| `/data-platform/...` | data-platform-service |
| `/ptr-platform/...` | ptr-platform-service |

If the server already runs another reverse proxy, you can point these two paths at the services instead of using Caddy. The prefix must be stripped before forwarding.
