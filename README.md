# The Jaffle Shop

A dbt learning project based on a fictional restaurant called the Jaffle Shop. This fork runs entirely locally using **dbt Core** + **Postgres in Podman** — no dbt Cloud required.

## Architecture

```
┌─────────────────────────────────────────────────────────────┐
│  Podman (podman compose)                                    │
│                                                             │
│  ┌──────────────────┐     ┌──────────────────────────────┐  │
│  │  jaffle-postgres │     │       jaffle-runner          │  │
│  │  Postgres 15     │◄────│  GitHub Actions self-hosted  │  │
│  │  port 5432       │     │  runner (linux-arm64)        │  │
│  └──────────────────┘     └──────────────────────────────┘  │
│          jaffle-net (bridge)                                │
└─────────────────────────────────────────────────────────────┘
```

### Schema layout (single database: `jaffle_shop`)

| Schema | Purpose | Populated by |
|---|---|---|
| `raw` | Raw seed data | `dbt seed` (manual, one-time) |
| `dev` | Local development | `dbt build` on your machine |
| `pr_<N>` | Per-PR isolation | CI workflow, dropped after run |
| `staging` | Staging environment | CD workflow on `staging` branch |
| `prod` | Production | CD workflow on `main` branch |

### Branch / environment model (Write-Audit-Publish)

```
feature/* ──► PR ──► staging ──► main
                │         │         │
              pr_<N>   staging     prod
           (dropped)
```

## Prerequisites

- [Podman](https://podman.io/) with `podman compose` (or `docker-compose` as a backend)
- Python 3.11 or 3.12 (Python 3.13+ is not yet compatible with dbt)
- A GitHub repository with Actions enabled
- A fine-grained GitHub PAT with **Repository → Administration → Read and write** permission (required to register self-hosted runners)

## Local setup

### 1. Clone and create a virtual environment

```bash
git clone https://github.com/svobop/example-dbt-project.git
cd jaffle-shop
/usr/local/bin/python3.12 -m venv .venv   # use 3.11 or 3.12 explicitly
source .venv/bin/activate
pip install dbt-core dbt-postgres
```

### 2. Create `profiles.yml`

`profiles.yml` is gitignored. Copy the template and leave it as-is for local dev (the `dev` target uses hardcoded defaults that match the Podman Postgres service):

```bash
cp profiles.yml.template profiles.yml
```

### 3. Start the Podman stack

```bash
cp .env.example .env
# Edit .env — fill in GITHUB_PAT and GITHUB_REPO
podman compose up -d --build
```

This starts:
- `jaffle-postgres` — Postgres 15, database `jaffle_shop`, user/password `dbt/dbt`, port `5432`
- `jaffle-runner` — GitHub Actions self-hosted runner registered to your repo

### 4. Install dbt packages

```bash
dbt deps
```

### 5. Load raw seed data (one-time)

The CI/CD pipelines assume the `raw` schema already contains source data. Load it once manually:

```bash
dbt seed --full-refresh --vars '{"load_source_data": true}'
```

This loads ~5.1M rows from `seeds/jaffle-data/` (CSVs downloaded from S3 — see below) into the `raw` schema. This step does **not** run in CI/CD.

### 6. Build the project locally

```bash
dbt build
```

Models are built into the `dev` schema by default.

## CI/CD setup

### GitHub Actions secrets

Go to **Settings → Secrets and variables → Actions** in your GitHub repo and add:

| Secret | Value |
|---|---|
| `DBT_HOST` | `jaffle-postgres` (the compose service name — not `localhost`) |
| `DBT_PORT` | `5432` |
| `DBT_USER` | `dbt` |
| `DBT_PASSWORD` | `dbt` |
| `DBT_DBNAME` | `jaffle_shop` |

`DBT_HOST` must be `jaffle-postgres` because the runner container resolves Postgres by its Docker Compose service name on the shared `jaffle-net` bridge network.

### Workflows

| File | Trigger | Target | Schema |
|---|---|---|---|
| `.github/workflows/ci.yml` | PR to `staging` | `ci` | `pr_<N>` (dropped after run) |
| `.github/workflows/cd_staging.yml` | Push to `staging` | `staging` | `staging` |
| `.github/workflows/cd_prod.yml` | Push to `main` | `prod` | `prod` |

All workflows run on the self-hosted runner (`runs-on: self-hosted`) and use `profiles.yml.template` copied to `profiles.yml` at runtime, with credentials injected from GitHub secrets as environment variables.

## Working with the larger dataset

The default `seeds/` directory contains a small sample. For the full 6-year dataset (~5.1M rows, ~520 MB), download the CSVs from S3 into `seeds/jaffle-data/`:

| Table | Download |
|---|---|
| `raw_customers` | [raw_customers.csv](https://dbt-tutorial-public.s3.us-west-2.amazonaws.com/long_term_dataset/raw_customers.csv) |
| `raw_orders` | [raw_orders.csv](https://dbt-tutorial-public.s3.us-west-2.amazonaws.com/long_term_dataset/raw_orders.csv) |
| `raw_items` | [raw_order_items.csv](https://dbt-tutorial-public.s3.us-west-2.amazonaws.com/long_term_dataset/raw_order_items.csv) (rename to `raw_items.csv`) |
| `raw_products` | [raw_products.csv](https://dbt-tutorial-public.s3.us-west-2.amazonaws.com/long_term_dataset/raw_products.csv) |
| `raw_supplies` | [raw_supplies.csv](https://dbt-tutorial-public.s3.us-west-2.amazonaws.com/long_term_dataset/raw_supplies.csv) |
| `raw_stores` | [raw_stores.csv](https://dbt-tutorial-public.s3.us-west-2.amazonaws.com/long_term_dataset/raw_stores.csv) |

> Note: the S3 file is named `raw_order_items.csv` but the dbt models expect the table to be called `raw_items` — rename it before seeding.

The `seeds/jaffle-data/` directory is gitignored. After downloading, seed with:

```bash
dbt seed --full-refresh --vars '{"load_source_data": true}'
```

## Key files

```
jaffle-shop/
├── compose.yml                  # Podman Compose — Postgres + GitHub Actions runner
├── Containerfile                # Runner image (python:3.12-slim, linux-arm64)
├── runner-entrypoint.sh         # Runner registration + graceful deregistration
├── .env.example                 # Template for required runner env vars
├── profiles.yml.template        # Committed — dbt connection profiles using env_var()
├── profiles.yml                 # Gitignored — your local copy
├── dbt_project.yml
├── packages.yml
├── macros/
│   └── generate_schema_name.sql # Custom schema routing for all environments
├── models/
│   └── staging/
│       └── __sources.yml        # Sources always read from the shared `raw` schema
├── seeds/
│   └── jaffle-data/             # Gitignored — large CSVs from S3
└── .github/
    └── workflows/
        ├── ci.yml               # PR isolation build
        ├── cd_staging.yml       # Staging deployment
        └── cd_prod.yml          # Production deployment
```

## Pre-commit and SQLFluff

The project includes optional `pre-commit` hooks. Install them with:

```bash
pre-commit install
```

Active checks: `ruff` (Python linting), `check-yaml`, `end-of-file-fixer`, `trailing-whitespace`.

SQLFluff is configured in `.sqlfluff` with `templater = dbt` and `dialect = postgres`.
