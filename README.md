# platform

**Wydania aplikacji DAQS** (instalator macOS, paczka aktualizacji i instalator serwera) są publikowane w [Releases](https://github.com/bogunoz-services/platform/releases) tego repozytorium. Instalacja części serwerowej przez Docker Compose: [server/README.md](server/README.md). Poniżej opisana jest konfiguracja klastra k8s (Flux).

Repozytorium konfiguracji (GitOps) dla serwisów w namespace `bogunoz-services-thermo`. Klastry synchronizuje **Flux**: każdy klaster obserwuje swój katalog w `clusters/` i sam stosuje to, co w nim jest. Nie ma CI/CD. Obrazy budujemy ręcznie.

Repo zawiera manifesty wszystkich serwisów (wersje obrazów też). Repa serwisów (`daqs`, `ptr-fitting`, `auth`, `portal`) mają tylko kod i Dockerfile.

**Żadnych sekretów w repo.** Sekrety tworzą skrypty z `scripts/`, bezpośrednio na klastrze.

## Struktura

```
clusters/
  pi5/                    to, co widzi Flux na Raspberry Pi 5 (środowisko testowe)
    flux-system/          tworzy `flux bootstrap`, nie edytuj ręcznie
    infrastructure.yaml   Kustomization: namespace + MySQL
    (apps.yaml)           dojdzie razem z portal i daqs, z dependsOn: infrastructure
  prod/                   dojdzie, gdy będzie znana specyfikacja serwera
infrastructure/
  base/                   wspólna baza (namespace, MySQL)
  pi5/                    nakładka dla Pi 5 (patche specyficzne dla klastra)
scripts/
  bootstrap-secrets.sh    namespace + sekret mysql-root (raz na klaster)
  create-db.sh            baza, użytkownik i sekret <serwis>-db-secret dla serwisu
```

## Konwencje

| Element | Zasada |
|---|---|
| Namespace | `bogunoz-services-thermo` |
| Nazwa serwisu | taka sama dla repo, obrazu GHCR i zasobów k8s (`daqs`, `ptr-fitting`, `auth`, `portal`) |
| Obraz | `ghcr.io/bogunoz-services/<serwis>:<wersja>`, publiczny |
| Tagi | **niezmienne** (`0.2.1`, nigdy `latest`). Ten sam tag nie jest używany ponownie |
| Baza danych | osobna baza i użytkownik na serwis, sekret `<serwis>-db-secret`, adres `mysql` |
| Trasy (Traefik) | `/` → `portal`, `/ws` → `daqs`, `/api/ptr` → `ptr-fitting`, `/auth` → `auth` |

## Pierwsze uruchomienie na Pi 5

Zakładamy świeżego k3s (z Traefikiem) i działające `kubectl` dla użytkownika `bogus`.

**1. Czyszczenie starego stanu** (jeśli na Pi coś zostało):

```bash
sudo /usr/local/bin/k3s-uninstall.sh      # usuwa k3s razem ze wszystkimi danymi
curl -sfL https://get.k3s.io | sh -
mkdir -p ~/.kube && sudo cp /etc/rancher/k3s/k3s.yaml ~/.kube/config && sudo chown "$USER" ~/.kube/config
kubectl get nodes
```

**2. Narzędzia i sekrety:**

```bash
git clone https://github.com/bogunoz-services/platform.git && cd platform
bash scripts/bootstrap-secrets.sh
curl -s https://fluxcd.io/install.sh | sudo bash
```

**3. Bootstrap Flux** (tylko dwa kontrolery, interwał 5 min). Potrzebny token GitHuba (jednorazowo, nie jest zapisywany w klastrze):

```bash
export GITHUB_TOKEN=<token>
flux bootstrap github \
  --owner=bogunoz-services \
  --repository=platform \
  --branch=main \
  --path=clusters/pi5 \
  --components=source-controller,kustomize-controller \
  --interval=5m
unset GITHUB_TOKEN
```

Bootstrap dodaje do repo katalog `clusters/pi5/flux-system/` i klucz wdrożeniowy tylko do odczytu. **Po nim zrób `git pull`**, zanim cokolwiek wypchniesz.

**4. Kontrola:**

```bash
flux get kustomizations
kubectl get pods -n bogunoz-services-thermo
kubectl top pods -n flux-system
```

**5. Baza dla serwisu** (po tym, jak MySQL jest `Running`):

```bash
bash scripts/create-db.sh daqs
```

## Wydanie nowej wersji serwisu (po dodaniu apps)

1. Zbuduj i wypchnij obraz (na komputerze z Dockerem, najlepiej multi-arch):

   ```bash
   docker buildx build --platform linux/arm64 \
     --label org.opencontainers.image.source=https://github.com/bogunoz-services/<serwis> \
     -t ghcr.io/bogunoz-services/<serwis>:0.2.1 --push .
   ```

   Logowanie: `docker login ghcr.io` z tokenem z uprawnieniem `write:packages`. Po pierwszym pushu ustaw paczkę jako **Public**.

2. Zmień tag w `clusters/pi5/` (sekcja `images:` w nakładce) i zrób `git push`. Flux wdroży w ciągu interwału (`flux reconcile source git flux-system` przyspiesza).
3. Po teście zmień ten sam tag w `clusters/prod/`.
4. Wycofanie: `git revert` commita ze zmianą tagu.

## Do zrobienia

- Dodać `portal` i `daqs` (`apps/base`, `apps/pi5`, `clusters/pi5/apps.yaml` z `dependsOn: infrastructure`).
- Dodać `clusters/prod` po ustaleniu architektury serwera (arm64 lub amd64, wtedy obrazy multi-arch).
- Dodać `ptr-fitting` i `auth` (wraz z middleware ForwardAuth w Traefiku).
- Skrypty SQL dla baz (wersjonowane migracje, `db/<serwis>/`), uruchamiane skryptem lub Jobem.
- Opcjonalnie SOPS + age, żeby sekrety mogły leżeć zaszyfrowane w repo.
