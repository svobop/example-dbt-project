FROM python:3.12-slim

ARG RUNNER_VERSION=2.333.1

ENV DEBIAN_FRONTEND=noninteractive

# ── System dependencies ───────────────────────────────────────────────────────
# python3, pip already provided by the base image — only need runtime tools
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    git \
    jq \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# ── Pre-install dbt ───────────────────────────────────────────────────────────
# Baked into the image so workflow pip installs are instant cache hits.
RUN pip install --no-cache-dir dbt-core dbt-postgres

# ── GitHub Actions runner ─────────────────────────────────────────────────────
RUN useradd -m -s /bin/bash runner \
    && install -d -o runner -g runner /home/runner/actions-runner

WORKDIR /home/runner/actions-runner

RUN curl -fsSL \
    "https://github.com/actions/runner/releases/download/v${RUNNER_VERSION}/actions-runner-linux-arm64-${RUNNER_VERSION}.tar.gz" \
    | tar -xz \
    && ./bin/installdependencies.sh

# ── Entrypoint ────────────────────────────────────────────────────────────────
COPY runner-entrypoint.sh /home/runner/runner-entrypoint.sh
RUN chmod +x /home/runner/runner-entrypoint.sh \
    && chown runner:runner /home/runner/runner-entrypoint.sh \
    && chown -R runner:runner /home/runner/actions-runner

USER runner

ENTRYPOINT ["/home/runner/runner-entrypoint.sh"]
