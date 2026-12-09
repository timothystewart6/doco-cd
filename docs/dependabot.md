# Dependabot: Automated Image Updates

GitOps gives you a deploy button. Dependabot gives you a proposal bot. Together they
close the loop where a new image version shows up as a pull request a human reviews.

## How it works in this demo

The repo's `.github/dependabot.yml` configures the `docker-compose` ecosystem for the
directory `/deployments/docker-01`, watching only the demo image
`ghcr.io/timothystewart6/doco-cd-demo`. When a new tag appears, Dependabot opens a PR
bumping the `image:` line in `deployments/docker-01/compose.yaml`.

Deliberate guardrails:

- **Target branch is `recording/dependabot`**, which pins the demo image to v1.2.0.
  The reserved recording PR moves it to v1.3.0 (amber).
- **`docker-02` and the controller are untouched.** Dependabot does not manage
  `deployments/docker-02/` and cannot touch the Doco-CD controller pin
  (`ghcr.io/kimdre/doco-cd:0.139.0`) or the controller image.

## Review and merge flow

1. Dependabot opens a PR against `recording/dependabot` with the version bump.
2. CI (`ci.yml`) validates the change, including `docker compose config` on the
   deployment files.
3. A human reviews the diff. It should be one line, the image tag.
4. Merge. If Doco-CD is polling that branch, the merged change deploys on the next
   poll like any other commit. In the recording, the controller's poll `reference` is
   switched to `recording/dependabot` for this segment, which the runbook calls out
   explicitly.

✅ **VERIFIED** the dependabot config file matches the contract (ecosystem, directory,
target branch, image scope).

[PR #4](https://github.com/timothystewart6/doco-cd/pull/4) is the genuine Dependabot proposal, from v1.2.0 to v1.3.0. The numbered checkpoint `recording/09-dependabot` polls the actual PR target, `recording/dependabot`. The merge-to-deployment behavior remains unverified until a live test; the recording PR is reserved unmerged.

## Renovate as an alternative

Renovate does the same job with more flexibility: more package ecosystems, richer
grouping and scheduling rules, and support for platforms beyond GitHub. Upstream
Doco-CD has its own [Renovate guide](https://github.com/kimdre/doco-cd/wiki/Renovate)
with a recommended `renovate.json`. This demo mentions it but does **not** install or
configure Renovate anywhere. If you prefer it, follow the upstream guide and point it
at your deployment repo.
