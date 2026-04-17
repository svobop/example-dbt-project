#!/bin/bash
set -euo pipefail

RUNNER_DIR="/home/runner/actions-runner"
GITHUB_API="https://api.github.com"

# ── Validate required env vars ────────────────────────────────────────────────
: "${GITHUB_PAT:?GITHUB_PAT is required}"
: "${GITHUB_REPO:?GITHUB_REPO is required (e.g. your-org/your-repo)}"
RUNNER_NAME="${RUNNER_NAME:-jaffle-runner}"
RUNNER_LABELS="${RUNNER_LABELS:-self-hosted}"

# ── Fetch a fresh registration token from GitHub API ─────────────────────────
echo "Fetching runner registration token for ${GITHUB_REPO}..."
REG_TOKEN=$(curl -fsSL \
    -X POST \
    -H "Authorization: token ${GITHUB_PAT}" \
    -H "Accept: application/vnd.github.v3+json" \
    "${GITHUB_API}/repos/${GITHUB_REPO}/actions/runners/registration-token" \
    | jq -r '.token')

if [[ -z "${REG_TOKEN}" || "${REG_TOKEN}" == "null" ]]; then
    echo "ERROR: Failed to fetch registration token. Check GITHUB_PAT and GITHUB_REPO."
    exit 1
fi

# ── Register the runner ───────────────────────────────────────────────────────
echo "Registering runner '${RUNNER_NAME}' for https://github.com/${GITHUB_REPO}..."
cd "${RUNNER_DIR}"
./config.sh \
    --url "https://github.com/${GITHUB_REPO}" \
    --token "${REG_TOKEN}" \
    --name "${RUNNER_NAME}" \
    --labels "${RUNNER_LABELS}" \
    --unattended \
    --replace

# ── Graceful deregistration on container stop ─────────────────────────────────
# Called when podman sends SIGTERM (e.g. podman compose down)
deregister() {
    echo "Deregistering runner '${RUNNER_NAME}'..."
    REMOVE_TOKEN=$(curl -fsSL \
        -X POST \
        -H "Authorization: token ${GITHUB_PAT}" \
        -H "Accept: application/vnd.github.v3+json" \
        "${GITHUB_API}/repos/${GITHUB_REPO}/actions/runners/remove-token" \
        | jq -r '.token')
    ./config.sh remove --token "${REMOVE_TOKEN}" || true
    echo "Runner deregistered."
}
trap deregister SIGTERM SIGINT

# ── Start the runner ──────────────────────────────────────────────────────────
echo "Starting runner..."
./run.sh &
wait $!
