# Recording Runbook (Technical)

This is the technical runbook for recording the demo video, segment by segment. It is
not a script. It defines starting state, branches, files, changes, commands, expected
Doco-CD and app behavior, verification, and resets for each of the 15 segments.

## Conventions and placeholders

Fill these in before recording:

| Placeholder | Meaning |
|---|---|
| `<HOST1_IP>` | IP or hostname of `docker-01` (local engine / controller host target) |
| `<HOST2_IP>` | IP or hostname of `docker-02` (SSH-managed remote host) |
| `<REPO_URL>` | Clone URL of the deployment repo |
| `<SSH_USER>` | SSH user on `docker-02` for the Docker context |
| `<OP_VAULT>/<OP_ITEM>` | Disposable 1Password demo secret item |

Standing facts:

- Controller image: `ghcr.io/kimdre/doco-cd:0.139.0`. Controller runs from
  `bootstrap/` on the controller host.
- Watched branch for segments 3 through 14 is **`recording/initial`** (deployments
  empty at seed). `main` is the reference branch and is only shown, never watched.
- Segment 15 switches the controller's poll `reference` to **`recording/dependabot`**.
  This is an explicit, on-camera config change, not something to hide.
- Version/color mapping: v1.0.0 blue, v1.1.0 green, v1.2.0 purple, v1.3.0 amber.
- Poll interval used in the demo: `<POLL_INTERVAL>` seconds (keep it short, like 30,
  so waits are watchable). After every push, the expected deploy latency is up to one
  interval plus clone/pull time.
- All app checks use `http://<host>:8080`, `/healthz`, and `/info`.

Segment version plan (agreed sequence):

| Segment | docker-01 | docker-02 |
|---|---|---|
| 4 first deploy | v1.0.0 blue | not deployed |
| 5 image update | v1.1.0 green | not deployed |
| 6 revert | v1.0.0 blue | not deployed |
| 7 env change | v1.0.0 blue, "Hello Universe" | not deployed |
| 10 second host | v1.0.0 blue, "Hello Universe" | v1.0.0 blue, "Hello World" |
| 11 independent update | v1.1.0 green | v1.0.0 blue (untouched) |
| 12 both-host update | v1.2.0 purple | v1.2.0 purple |
| 13 1Password rotation | v1.2.0 purple + secret | unchanged |
| 14 native secrets | v1.2.0 purple + file secret | unchanged |
| 15 Dependabot merge | v1.3.0 amber | unchanged |

## Pre-recording verification (blocking)

These contract items must be confirmed against v0.139.0 before shooting, because
segments depend on them:

1. Graceful no-op when a deployment's `working_dir` is empty/absent. **VERIFIED**
   (tests/RESEARCH.md sec.7 row 7): error logged, retried next poll, no crash, no
   destructive action. Segment 2 is safe.
2. Reconciliation restores a removed/stopped container without a Git change.
   **VERIFIED** (tests/RESEARCH.md sec.7 rows 6a-6e): `docker rm` -> redeploy
   ~1.2-1.5s via the `destroy`/`kill` events; `docker stop` -> restart ~11s. The
   shipped config uses `events: [destroy, kill, unhealthy]`; `die`/`stop` were
   dropped because they race normal git redeploys. Segment 8 is safe.
3. The SSH context to `<HOST2_IP>` works from inside the controller container.
   **PENDING live host**: SSH transport and a passphrase-free key are reachable, and
   the full run is staged in `tests/second-engine.sh` / `tests/scenario_multi_host.sh`,
   but the end-to-end deploy through a named `ssh://` context must be run against the
   real `docker-02` VM (or the dind helper) before recording.

Log results in [verification.md](../verification.md).

---

## Segment 1: Cold open

- **Starting state:** everything already running (from a previous take or the
  reference `main` setup). Both apps up, docker-01 purple v1.2.0 with a secret,
  docker-02 purple v1.2.0. This is a "result first" teaser, recorded out of
  chronological order.
- **Branch watched:** none. Do not touch Git here.
- **Files to open:** none on screen yet. Optionally the live app tabs.
- **Changes/commands:** none.
- **Expected app state:** `<HOST1_IP>:8080` and `<HOST2_IP>:8080` both purple v1.2.0,
  distinct host identities in `/info`.
- **Verify:** both UIs load, colors and versions match the table.
- **Reset:** none needed, this is a preview take.

## Segment 2: Clean state

- **Starting state:** controller container from a previous take is **stopped or
  removed**, repo checked out at `recording/initial` with empty `deployments/`.
- **Branch watched:** `recording/initial` (will be configured in segment 3).
- **Files to open:** repo root, `git branch --show-current`, `ls deployments/` (empty),
  root `.doco-cd.yml` (two deployments defined, nothing to deploy yet).
- **Changes/commands:**

  ```sh
  git checkout recording/initial
  git pull
  ls deployments/docker-01 deployments/docker-02   # empty
  docker ps --filter name=gitops-demo              # show nothing running
  ```

- **Expected behavior:** no controller running yet, so nothing happens. This segment
  sells "clean slate".
- **Verify:** empty deployments dir, no demo containers on either host, `docker ps`
  clean.
- **Reset:** `git checkout recording/initial && git reset --hard <SEED_COMMIT>`
  (see Repeatable reset below).

## Segment 3: Config and startup

- **Starting state:** clean state from segment 2.
- **Branch watched:** `recording/initial`, configured now.
- **Files to open:** `bootstrap/compose.yaml` (controller Compose), `bootstrap/poll.yaml`
  (poll config), `bootstrap/.env.example`, root `.doco-cd.yml`.
- **Changes/commands:**

  1. Confirm `bootstrap/poll.yaml` has `url: <REPO_URL>`, `reference: recording/initial`,
     `interval: <POLL_INTERVAL>`.
  2. Copy `bootstrap/.env.example` to `bootstrap/.env` and fill values.
  3. `docker compose -f bootstrap/compose.yaml up -d`
  4. `docker logs -f doco-cd`

- **Expected log behavior:** startup lines, poll job registered for
  `recording/initial`, first poll runs, and because `deployments/` is empty the
  deployments are a **graceful no-op** (contract item to verify). No errors, no
  deploys.
- **Verify:** `docker ps` shows only the controller, logs show the poll job and the
  no-op, no `gitops-demo` containers.
- **Reset:** `docker compose -f bootstrap/compose.yaml down`.

## Segment 4: First deploy

- **Starting state:** controller running, watching `recording/initial`, nothing deployed.
- **Branch watched:** `recording/initial`.
- **Files to open:** `deployments/docker-01/compose.yaml` (being created).
- **Changes/commands:**

  1. Create `deployments/docker-01/compose.yaml` pinned to
     `ghcr.io/timothystewart6/doco-cd-demo:v1.0.0`, `DOCKER_HOST_NAME: docker-01`,
     `WELCOME_MESSAGE: Hello World`, port 8080, `restart: unless-stopped`.
  2. `git add -A && git commit -m "feat(deploy): add docker-01 compose file" && git push`
  3. `docker logs -f doco-cd` and watch.

- **Expected log behavior:** next poll detects the change, clones/pulls, discovers the
  `gitops-demo` deployment for `docker-01`, pulls the image, creates the container.
- **Expected app state:** `http://<HOST1_IP>:8080` shows **blue v1.0.0**, welcome
  message "Hello World", host identity `docker-01`.
- **Verify:** `curl http://<HOST1_IP>:8080/healthz` prints `ok`. `/info` shows
  version `v1.0.0` and `docker_host_name: docker-01`.
- **Reset:** `git revert` the commit, or reset the branch to the seed commit.

## Segment 5: Image update

- **Starting state:** segment 4 complete, blue v1.0.0 running.
- **Branch watched:** `recording/initial`.
- **Files to open:** `deployments/docker-01/compose.yaml`.
- **Changes/commands:**

  1. Edit the image tag `v1.0.0` to `v1.1.0`. Commit and push.
  2. Watch `docker logs -f doco-cd`.

- **Expected log behavior:** change detected, image pulled, container recreated
  (recreate, not restart).
- **Expected app state:** **green v1.1.0**. Hard refresh the page (the app sends
  `Cache-Control: no-store`, so a normal reload is fine).
- **Verify:** `/info` shows `v1.1.0` and a fresh `started_at`.
- **Reset:** `git revert HEAD && git push` returns to blue v1.0.0.

## Segment 6: Git revert

- **Starting state:** green v1.1.0 running.
- **Branch watched:** `recording/initial`.
- **Files to open:** none beyond the terminal.
- **Changes/commands:**

  1. `git revert HEAD --no-edit && git push`
  2. Watch the logs, same deploy path as any push.

- **Expected log behavior:** revert commit detected, image tag back to v1.0.0,
  container recreated.
- **Expected app state:** **blue v1.0.0** again.
- **Verify:** `/info` version `v1.0.0`, new `started_at`.
- **Verify the story:** "rollback is just another commit, no special tooling."
- **Reset:** keep this revert commit, segment 7 builds on it.

## Segment 7: Env change

- **Starting state:** blue v1.0.0, "Hello World".
- **Branch watched:** `recording/initial`.
- **Files to open:** `deployments/docker-01/compose.yaml`.
- **Changes/commands:**

  1. Change `WELCOME_MESSAGE: Hello World` to `WELCOME_MESSAGE: Hello Universe`.
     Commit and push. **Do not touch the image tag.**

- **Expected log behavior:** config change detected, container recreated with the new
  environment.
- **Expected app state:** still **blue v1.0.0**, welcome message now "Hello Universe".
  Same version, different config, which is the teaching point.
- **Verify:** UI message and `/info` confirm. Version unchanged.
- **Reset:** revert the commit for a later take, or keep it.

## Segment 8: Reconciliation

- **Starting state:** blue v1.0.0 "Hello Universe" running, no pending Git changes.
  Deployment config must have reconciliation events enabled that cover this demo
  (pre-recording verification item 2).
- **Branch watched:** `recording/initial`, but **no Git change is made in this
  segment**. That is the point.
- **Files to open:** the root `.doco-cd.yml` or `deployments/docker-01/compose.yaml`
  reconciliation settings, to show what is enabled.
- **Changes/commands:** on `<HOST1_IP>`:

  ```sh
  docker stop <gitops-demo-container>     # or: docker kill / docker rm -f
  ```

  then `docker logs -f doco-cd` on the controller.
- **Expected log behavior:** the container event (`stop`, `die`, or `destroy`) is
  seen, and Doco-CD restarts or redeploys the container with **no repo change**.
- **Expected app state:** blue v1.0.0 back up. If the event was `stop`, `/info`
  `started_at` changes but the container may keep its hostname. If redeployed, expect
  a fresh container.
- **Verify:** app responds again, `/healthz` ok, controller log names the event.
- **Reset:** nothing to reset in Git. Just confirm the app is healthy for the next
  segment.

## Segment 9: Native context demo

- **Starting state:** controller running on the controller host. `<HOST2_IP>` reachable
  over SSH with a passphrase-free key.
- **Branch watched:** `recording/initial` (idle during this segment).
- **Files to open:** `bootstrap/compose.yaml` volumes section (the `~/.docker` and
  `~/.ssh` mounts), `~/.ssh/config` if used.
- **Changes/commands:** on the controller host:

  ```sh
  docker context create docker-02 --docker "host=ssh://<SSH_USER>@<HOST2_IP>"
  docker context ls
  docker --context docker-02 info
  docker exec doco-cd ssh -l <SSH_USER> -o ConnectTimeout=30 -T -- <HOST2_IP> docker system dial-stdio
  ```

- **Expected behavior:** `docker-02` appears in the context list, `info` prints the
  **remote** engine details (different container/host counts than local), and the
  in-container SSH check connects.
- **Verify:** show that the controller container has `~/.docker` and `~/.ssh` mounted
  read-only, and that the context works from both the host CLI and inside the
  container.
- **Reset:** `docker context rm docker-02` if a re-take is needed.

## Segment 10: Second host

- **Starting state:** docker-01 blue v1.0.0 "Hello Universe", `docker-02` context
  working, `deployments/docker-02/` still empty in the repo.
- **Branch watched:** `recording/initial`.
- **Files to open:** root `.doco-cd.yml` (the `docker-02` deployment with
  `context: docker-02`), `deployments/docker-02/compose.yaml` (being created).
- **Changes/commands:**

  1. Create `deployments/docker-02/compose.yaml` at `v1.0.0`,
     `DOCKER_HOST_NAME: docker-02`, `WELCOME_MESSAGE: Hello World`, port 8080.
  2. Commit and push. Watch the logs.

- **Expected log behavior:** the `docker-02` deployment (previously a no-op) now
  finds its compose file and deploys **through the SSH context**. The log should make
  clear which context it targeted.
- **Expected app state:** `http://<HOST2_IP>:8080` shows **blue v1.0.0** with host
  identity `docker-02`, while docker-01 still says `docker-01`.
- **Verify:** `/info` on both hosts, different `container_hostname`,
  `docker_host_name` correct on each.
- **Reset:** `git revert` the commit and remove the project on the remote with
  `docker --context docker-02 compose down` (or let the next reset handle it).

## Segment 11: Independent update

- **Starting state:** both hosts blue v1.0.0.
- **Branch watched:** `recording/initial`.
- **Files to open:** `deployments/docker-01/compose.yaml` only.
- **Changes/commands:**

  1. Bump only `deployments/docker-01/compose.yaml` to `v1.1.0`. Commit and push.

- **Expected log behavior:** only the `docker-01` deployment is redeployed. No
  activity against the `docker-02` context.
- **Expected app state:** docker-01 **green v1.1.0**, docker-02 still **blue
  v1.0.0**. Side-by-side browser windows sell this.
- **Verify:** `/info` on both hosts, versions differ.
- **Reset:** revert for another take.

## Segment 12: Both-host update

- **Starting state:** docker-01 green v1.1.0, docker-02 blue v1.0.0.
- **Branch watched:** `recording/initial`.
- **Files to open:** both `deployments/*/compose.yaml` in one diff view.
- **Changes/commands:**

  1. Bump **both** compose files to `v1.2.0` in one commit. Push.

- **Expected log behavior:** both deployments deploy from the same revision, one
  over the local socket, one over SSH.
- **Expected app state:** both hosts **purple v1.2.0**.
- **Verify:** both `/info` endpoints report `v1.2.0`, hostnames still distinct.
- **Reset:** revert both files for a re-take.

## Segment 13: 1Password rotation

- **Starting state:** both hosts purple v1.2.0. Controller has 1Password provider env
  configured (`SECRET_PROVIDER=1password` plus service account token or Connect
  host/token). Disposable item exists at `op://<OP_VAULT>/<OP_ITEM>`.
- **Branch watched:** `recording/initial`.
- **Files to open:** root `.doco-cd.yml` (`external_secrets:` mapping
  `DEMO_SECRET: "op://<OP_VAULT>/<OP_ITEM>/<field>"`), `deployments/docker-01/compose.yaml`
  (`DEMO_SECRET: ${DEMO_SECRET}` interpolation).
- **Changes/commands:**

  1. Commit the `external_secrets` wiring, push, let it deploy. Show the `/info`
     `secret_fingerprint` on docker-01.
  2. **Rotation moment:** change the password/value of the item in 1Password.
  3. Trigger a redeploy without waiting for randomness, e.g. `git commit --allow-empty`
     and push. Explain that rotation is not instant and the app only sees the new
     value at the next deployment.

- **Expected log behavior:** provider fetch during deploy. If client-side caching is
  enabled with a TTL, the new value lands after the cache expires, so keep TTL short
  for recording or disable it.
- **Expected app state:** still purple v1.2.0, but `secret_fingerprint` on docker-01
  changes after the redeploy. Never show plaintext.
- **Verify:** fingerprints before vs after differ. docker-02 unchanged (no
  `external_secrets` there).
- **Reset:** revert the external secrets commit, redeploy without the secret, and
  restore the vault item to its original value if needed.
- **Note:** if the provider env changed, the controller container needs a restart to
  pick it up. Do that before rolling, not on camera if possible.

## Segment 14: Native compose secrets

- **Starting state:** segment 13 state or reverted to plain purple v1.2.0.
- **Branch watched:** `recording/initial`.
- **Files to open:** `examples/secrets/env-var/` and
  `examples/secrets/native-compose-secret/` for the two shapes, then the live
  `deployments/docker-01/compose.yaml`.
- **Changes/commands:**

  1. Replace the external secret with a **native compose secret**: a `secrets:` entry
     with `environment: DEMO_SECRET` so Docker materializes `/run/secrets/demo_secret`,
     and the app reads it via `DEMO_SECRET_FILE`. Commit and push.
  2. Show the fingerprint changing again.
  3. Optional contrast beat: show why env-var secrets (`docker inspect` env output)
     are worse than file secrets, without printing any real secret.

- **Expected log behavior:** normal redeploy, no provider involved.
- **Expected app state:** purple v1.2.0, secret now delivered as a file under
  `/run/secrets/`, new fingerprint.
- **Verify:** `/info` fingerprint changed, `docker exec` shows the secret file exists
  at `/run/secrets/demo_secret` (do not cat it on camera).
- **Reset:** revert to the pre-secrets compose file for a re-take.

## Segment 15: Dependabot PR review and merge

- **Starting state:** `recording/dependabot` branch exists with
  `deployments/docker-01/compose.yaml` pinned to `v1.2.0` and Dependabot configured
  (`.github/dependabot.yml`, target branch `recording/dependabot`). A real Dependabot
  PR v1.2.0 to v1.3.0 exists or is opened by a fresh tag push.
- **Branch watched:** **`recording/dependabot`** via an explicit poll reference
  switch. Call this out on camera.
- **Files to open:** `.github/dependabot.yml`, the Dependabot PR diff (one-line image
  bump), `bootstrap/poll.yaml` (or the controller env) showing `reference`.
- **Changes/commands:**

  1. Change the controller's poll config `reference` from `recording/initial` to
     `recording/dependabot`. Apply it (controller restart or reload per how
     `bootstrap/` wires the poll config). Confirm in logs that the poll job now
     targets `recording/dependabot`.
  2. Open the Dependabot PR, walk the one-line diff, note CI passing.
  3. Merge the PR.
  4. Watch the controller poll, detect, and deploy.

- **Expected log behavior:** after the reference switch, the controller may redeploy
  `recording/dependabot` content once. After the merge, a normal update cycle for the
  `docker-01` deployment.
- **Expected app state:** docker-01 **amber v1.3.0**. docker-02 stays at whatever
  `recording/dependabot` pins for it. **Ambiguity to settle before recording:** keep
  docker-02 at v1.2.0 on `recording/dependabot` so only docker-01 visibly changes, or
  accept a docker-02 redeploy on the reference switch. Decide and pin the branch
  content accordingly.
- **Verify:** docker-01 `/info` shows `v1.3.0`, the PR page shows merged, controller
  log shows the deploy triggered by the merged commit.
- **Reset:** revert or close the PR, switch the poll reference back to
  `recording/initial`, redeploy.

---

## Repeatable reset

To re-shoot any segment from a clean base:

1. **Reset the watched branch.** Recreate `recording/initial` from the seed commit:

   ```sh
   git checkout -B recording/initial <SEED_COMMIT>
   git push --force-with-lease origin recording/initial
   ```

   Force-push here is acceptable because `recording/initial` is a recording scratch
   branch, not shared history. Never force-push `main`.
2. **Reset the controllers/apps.**

   ```sh
   # stop everything the demo deployed
   docker compose -f bootstrap/compose.yaml down          # controller (also re-stops orchestration)
   docker --context docker-02 compose -f <checkout>/deployments/docker-02/compose.yaml down   # if present
   ```

   Or simply `docker compose down` inside each deployment's checked-out directory on
   its host. Named volumes persist by design. Remove them only if a take needs truly
   fresh state.
3. **Reset branch switches.** If a take ended on `recording/dependabot`, point the
   poll `reference` back to `recording/initial` and restart the controller.
4. **Reset secrets.** Restore the 1Password demo item to a known value and note the
   expected fingerprint in the timing table below.
5. **Confirm the baseline** with `docker logs doco-cd --tail 20` (quiet, no-op) and
   empty `/info` expectations before calling "action".

## Timing data (append after verified takes)

Record measured values here as takes are verified. Do not fill in estimates.

Measured locally against a real controller (tests/RESEARCH.md sec.7, local git
polling with `watch: true`). With GitHub polling add up to one poll interval for
detection. Values are from clean sequenced takes on the shared local engine.

| Segment | Push to log detection | Detection to healthy app | Notes |
|---|---|---|---|
| 4 first deploy | ~1s (local watch) | ~1-2s to pulling, container healthy shortly after | interval-bound on GitHub |
| 5 image update | ~1s | new container ~12-18s, job ~19s incl. healthy wait | |
| 6 revert | ~1s | new container ~12.5s | |
| 7 env change | ~1s | new container ~12.4s | new container id, version unchanged |
| 8 reconciliation | n/a (no git change) | `docker rm` -> redeploy ~1.2-1.5s (`destroy`/`kill`); `docker stop` -> restart ~11s | event type used: destroy/kill |
| 10 second host | TBD | TBD | SSH overhead vs local, live host pending |
| 11 independent update | TBD | TBD | |
| 12 both-host update | TBD | TBD | |
| 13 rotation redeploy | TBD | TBD | Cache TTL in effect |
| 14 native secret redeploy | TBD | TBD | |
| 15 Dependabot merge | TBD | TBD | Includes reference switch time |
