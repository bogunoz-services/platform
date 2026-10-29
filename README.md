# platform

Wspólna infrastruktura dla serwisów w namespace `bogunoz-services-thermo` na klastrze Kubernetes (Raspberry Pi 5).

Repo zawiera **tylko to, co współdzielone**: namespace, MySQL, workflow do zakładania baz dla serwisów oraz dokumentację konwencji. Manifesty konkretnego serwisu (`Deployment`, `Service`, `Ingress`) leżą w repo tego serwisu, w katalogu `deploy/`.

**Żadnych sekretów w repo.** Hasła tworzy się komendami z sekcji Bootstrap albo workflow `Create service database`.

## Konwencje

| Element | Zasada |
|---|---|
| Namespace | `bogunoz-services-thermo` (wszystkie serwisy platformy) |
| Nazwa serwisu | taka sama dla repo, obrazu GHCR i zasobów k8s (`daqs`, `ptr-fitting`, `auth`, `portal`) |
| Obraz | `ghcr.io/bogunoz-services/<serwis>` (publiczny, klaster nie ma `imagePullSecrets`) |
| Baza danych | każdy serwis ma własną bazę i użytkownika (`<serwis>`, myślniki zamieniane na `_`), sekret `<serwis>-db-secret` |
| Adres MySQL | `mysql` (w namespace) |
| Trasy (Ingress Traefik) | `/` → `portal`, `/ws` → `daqs`, `/api/ptr` → `ptr-fitting`, `/auth` → `auth`. Każdy serwis deklaruje własny `Ingress` |

## Bootstrap (jednorazowo, na Pi)

Najpierw namespace i hasło roota MySQL. Reszta zrobi się z CI.

```bash
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: Namespace
metadata:
  name: bogunoz-services-thermo
EOF

kubectl create secret generic mysql-root -n bogunoz-services-thermo \
  --from-literal=MYSQL_ROOT_PASSWORD="$(openssl rand -hex 16)"
```

Potem wypchnij repo na `main` (albo uruchom ręcznie workflow `Apply platform`). Workflow zastosuje `manifests/` i poczeka na gotowość MySQL.

## Workflowy

- **Apply platform**: na push do `main` (i ręcznie) robi `kubectl apply -k manifests/` i czeka na MySQL. Kończy się czytelnym błędem, jeśli nie ma sekretu `mysql-root`.
- **Create service database**: uruchamiany ręcznie z zakładki Actions z nazwą serwisu. Tworzy bazę, użytkownika i sekret `<serwis>-db-secret`. Ponowne uruchomienie rotuje hasło tego serwisu, więc po nim zrestartuj serwis.

Oba działają na self-hosted runnerze organizacji (`runs-on: self-hosted`), więc repo musi być dodane do grupy runnerów w *Organization → Settings → Actions → Runner groups*.

## Dodawanie nowego serwisu (checklista)

1. Utwórz repo w organizacji i dodaj je do grupy runnerów.
2. Uruchom workflow **Create service database** z nazwą serwisu.
3. W repo serwisu dodaj `deploy/` (`Deployment`, `Service`, `Ingress`, `kustomization.yaml`) w namespace `bogunoz-services-thermo`, z zmiennymi `DB_*` z sekretu `<serwis>-db-secret` i `DB_HOST=mysql`.
4. W CI serwisu: build obrazu → `kubectl apply -k deploy/` → `kubectl rollout restart` → `kubectl rollout status`.
5. Po pierwszym buildzie sprawdź, że paczka w GHCR jest **Public**.
6. Dopisz trasę do tabeli konwencji powyżej.
