# FAQ

Quick answers to the questions that come up about this demo and Doco-CD in general.

## Does this replace Kubernetes?

No, and it is not trying to. Doco-CD is for people running Docker Compose on one or a
few hosts who want Git-driven deploys without standing up a cluster. If you need
scheduling, autoscaling, and multi-tenant orchestration, you want Kubernetes. If you
want "push to Git and my compose stacks update on my machines", Doco-CD is the right
shape of tool.

## Do I need a CI runner?

No. The Git push **is** the deploy trigger. The controller polls (or receives a
webhook) and applies the change itself. There is no pipeline to write, queue, or pay
for. This demo uses zero CI for deploys. (The repo does have a small CI workflow for
app tests and compose validation, but that is repo hygiene, not part of the deploy
path.)

## Does Doco-CD need to run on every host?

No. One controller can manage many hosts. Local hosts are reached through the Docker
socket, remote hosts through Docker contexts (SSH or TCP). That is exactly what the
multi-host part of this demo shows. See [multi-host.md](multi-host.md).

## Does Doco-CD need to be exposed to the internet?

No. With polling, the controller only makes **outbound** connections to your Git
provider and your Docker hosts. Nothing needs to listen inbound. Webhooks are an
option for faster triggers, but they require the controller to be reachable by your
Git provider, and this demo deliberately does not use them.

## How do I know it actually deployed?

Several signals, from slowest to fastest:

- `docker logs` on the controller shows clone, discovery, and deploy activity.
- The app's `/healthz` endpoint returns `ok` and `/info` reports the running version
  and host identity.
- In this demo the UI itself changes color per version, so a blue to green switch on
  screen is the deploy.
- Git stays the source of truth. What is in the repo is what should be running.

## What happens if the controller is offline?

Deployed apps keep running. The controller is not in the request path, and your
containers' `restart:` policies are enforced by each host's Docker daemon. You just
cannot deploy or update until it is back. When it restarts, the next poll
re-establishes state. One nuance, reconciliation's in-memory event state is lost on
controller restart and rebuilt on the next trigger.

## Can I migrate my existing stacks one at a time?

Yes, and that is the sane way to do it. Doco-CD does not import or take over running
projects automatically. You move a stack by adding its compose file to a deployment
repo and letting Doco-CD deploy it. Do one stack, confirm, move on. Upstream has a
detailed [migration guide](https://github.com/kimdre/doco-cd/wiki/Migrating-from-Docker-Compose).

## What about unrelated containers on the same host?

Doco-CD only manages the projects defined in your deployment configuration. It does
not touch containers it did not deploy. Keep unrelated stuff out of the same Compose
project name and you are fine. (Auto-discovery mode can pick up compose files
implicitly, but this demo uses explicit discovery so nothing is deployed by
accident.)

## If I revert, does my data roll back too?

No. A revert restores the **configuration** from the earlier commit. Named volumes
and bind-mounted data keep whatever state they have. If a newer version migrated a
database schema, reverting the image does not un-migrate it. Think of Git as
versioning your config, not your data.

## Does it work with Git providers other than GitHub?

Yes. Doco-CD clones over HTTPS or SSH from GitHub, GitLab, Gitea, Forgejo, or any
other Git server, and even supports local filesystem repos. GitHub-specific extras
like webhooks and Dependabot naturally need GitHub, but the core deploy loop does
not.

## What secrets providers are supported?

1Password (featured in this demo), Bitwarden Secrets Manager, Bitwarden Vault /
Vaultwarden, OpenBao, Infisical, AWS Secrets Manager, Azure Key Vault, plus a generic
webhook provider and SOPS-encrypted files. In this repo only the 1Password wiring and
provider mechanics via a local OpenBao instance were tested. Details in
[external-secrets.md](external-secrets.md).

## Can I use Renovate instead of Dependabot?

Yes. Renovate is more flexible and works across more platforms and package types.
Upstream has a [Renovate guide](https://github.com/kimdre/doco-cd/wiki/Renovate). This
demo uses Dependabot and does not install Renovate. See [dependabot.md](dependabot.md).

## Can an AI agent propose changes without Docker access?

Yes, and that is kind of the point of GitOps. Doco-CD deploys from Git, so anything
that can write a commit can propose a deployment. An AI agent without Docker access
can edit a compose file and open a pull request, and the change only reaches your
hosts after a human merges it. Your Docker credentials stay with the controller, and
the review step is your safety gate. That separation is a feature, not a limitation.

## What about TrueNAS and other NAS platforms?

This demo runs on standard standalone Docker hosts (Ubuntu VMs with Docker Engine).
Platforms that ship their own app management, like TrueNAS Apps or similar, manage
workloads their own way, and Doco-CD's behavior there can differ from a plain Docker
host. We have **not tested** Doco-CD against TrueNAS or any equivalent platform, so
we make no compatibility claims in either direction. If you run a homelab NAS, try it
on a scratch dataset first and check upstream issues for platform reports.
