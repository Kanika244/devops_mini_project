# DevOps mini project: CI/CD, Kubernetes and monitoring on Killercoda

Build a small Python HTTP API. Every application push to `master` runs tests, builds and smoke-tests a Docker image, publishes a commit-tagged image to Docker Hub, and updates the desired image in Git. Flux running inside Killercoda pulls that change and rolls out the app. Prometheus collects metrics from each app pod; Grafana displays a provisioned dashboard.

```text
Code push -> GitHub Actions -> tests + Docker build -> Docker Hub
                    |
                    +-> commit image tag to Git
                                  |
                         Flux polls GitHub
                                  |
                         Kubernetes on Killercoda
                                  |
                         App pods -> Prometheus -> Grafana
```

Allow roughly 60-90 minutes the first time. Complete steps 1-4 before starting the playground. Killercoda's free scenario sessions currently last up to one hour; their environments are deleted when the session expires. A new session can be rebuilt from the same Git repository.

## 1. Understand the components

| Component | Purpose | Where it runs |
|---|---|---|
| GitHub | Source code and Kubernetes configuration | GitHub |
| GitHub Actions | Tests, container build, publish, image promotion | GitHub hosted runner |
| Docker Hub | Public container image registry | Docker Hub |
| Flux | Continuous deployment from Git | Killercoda cluster |
| Kubernetes | Two app replicas, probes and rolling updates | Killercoda |
| Prometheus | Application metrics and alert evaluation | Killercoda |
| Grafana | Request rate, error ratio, p95 latency and instance count | Killercoda |

Flux pulls Git over outbound HTTPS. The workflow needs no Killercoda kubeconfig or inbound connection to its Kubernetes API. Only the source and kustomize Flux controllers are installed to keep this lab small.

Monitoring covers application health and HTTP metrics. Cluster CPU/memory dashboards would require additional exporters and are outside this starter. Alerts are visible in Prometheus; email/Slack notification delivery is not configured.

## 2. Create accounts and repositories

1. Create a GitHub account, Docker Hub account and Killercoda account if needed.
2. In GitHub, create an **empty public repository** named `devops-mini-project`. Do not initialize a README or license; the project already contains files.
3. In Docker Hub, create a **public repository** named `devops-mini` under your own username.
4. Create a Docker Hub personal access token with Read and Write permissions. Keep it for the next step.

Use public repositories for this walkthrough so Flux can read Git and Kubernetes can pull images without extra credentials. GitHub and Docker Hub usernames can differ. Use your Docker Hub username in lowercase.

## 3. Configure GitHub Actions before pushing

Open the GitHub repository's **Settings -> Secrets and variables -> Actions**.

In the **Variables** tab, add this repository variable:

| Name | Value |
|---|---|
| `DOCKERHUB_USERNAME` | Your lowercase Docker Hub username |

In the **Secrets** tab, add this repository secret:

| Name | Value |
|---|---|
| `DOCKERHUB_TOKEN` | The Docker Hub token from step 2 |

The workflow requests `contents: write` for the publish job so it can commit the release image to `master`. The demo repository must permit this bot push. If account/organization policy blocks write permissions or branch rules require pull requests, adapt promotion to a pull request workflow before using that repository. A new personal demo repository without branch restrictions is the easiest setup.

## 4. Push the project and complete the first CI run

Extract the downloaded ZIP. Open **Git Bash** on your computer in the extracted `devops-mini-project` directory. On Linux/macOS, use your normal shell. Run:

```bash
git init -b master
git add .
git commit -m "Add DevOps mini project"
git remote add origin https://github.com/YOUR_GITHUB_USERNAME/devops-mini-project.git
git push -u origin master
```

Replace `YOUR_GITHUB_USERNAME` in the remote URL. Authenticate using your normal GitHub sign-in method. GitHub passwords are not used as Git HTTPS passwords. If Git requests your identity first, configure `git config user.name` and `git config user.email`, then repeat the commit.

Make sure the `.github/workflows/ci-cd.yml` file was included. It is inside a hidden folder on some computers. Commit the extracted contents, not the ZIP itself.

Open the repository's **Actions** tab. Wait for **Test, build and deliver** to turn green. Verify:

- The `test` job passed the six HTTP behavior tests and container smoke test.
- The `publish` job pushed `YOUR_DOCKERHUB_USERNAME/devops-mini:<40-character-commit-SHA>`.
- A bot commit starting with `deploy: release` updated `k8s/kustomization.yaml` with your real image name and SHA.

If credentials were added after the first push, use **Actions -> Test, build and deliver -> Run workflow -> master** to start another run.

**Do not deploy while `newTag` still says `not-built-yet`.** The workflow fills in the image automatically. You do not need to edit the placeholder yourself.

## 5. Start Killercoda and deploy

Open [Killercoda's Kubernetes playground](https://killercoda.com/playgrounds/scenario/kubernetes). Use the control-plane terminal. Commands from this step onward run in its Bash terminal unless explicitly marked local.

```bash
kubectl get nodes -o wide
kubectl version
```

Wait for nodes to become Ready. This starter expects Kubernetes 1.32 or later. The script chooses Flux 2.7.5 for Kubernetes 1.32-1.34 and Flux 2.10.1 for 1.35 or newer, then runs `flux check --pre`. Flux 2.7 requires at least 1.34.1 on the Kubernetes 1.34 line. If preflight fails, use a compatible playground version; do not ignore the error. You may override the chosen version with `export FLUX_VERSION=<compatible-version-without-v>` based on official release notes.

```bash
export GITHUB_USER=YOUR_GITHUB_USERNAME
export REPO=devops-mini-project

git clone "https://github.com/$GITHUB_USER/$REPO.git"
cd "$REPO"
bash scripts/bootstrap.sh
bash scripts/verify.sh
```

Replace the username before running. The bootstrap script downloads and checksum-verifies the Flux CLI, installs two controllers, generates a Grafana admin password as a Kubernetes Secret, and connects Flux to `master` and the `k8s/` directory. No GitHub token is needed inside Killercoda.

Expected workloads in namespace `demo`: two app pods, one Prometheus pod and one Grafana pod. Two Flux controller pods run separately in `flux-system`.

To understand the automation, inspect these commands from `scripts/bootstrap.sh`:

```bash
flux install --components=source-controller,kustomize-controller

flux create source git devops-mini \
  --url="https://github.com/$GITHUB_USER/$REPO.git" \
  --branch=master --interval=30s

flux create kustomization devops-mini \
  --source=GitRepository/devops-mini --path=./k8s \
  --prune=true --interval=30s --wait=true --health-check-timeout=5m
```

The script also creates the Grafana Secret and waits for healthy deployments. Run the full script for the initial setup.

## 6. Open the app and monitoring

In Killercoda's **Traffic / Ports** menu, open:

| Port | Page |
|---|---|
| `30080` | Application; append `/metrics` to see metrics |
| `30300` | Grafana |

Use the browser URL generated by Killercoda. Your computer's `localhost` points to your computer, not the playground.

Grafana username is `admin`. Read its generated password in the Killercoda terminal:

```bash
kubectl -n demo get secret grafana-admin -o jsonpath='{.data.password}' | base64 -d
echo
```

In Grafana, open **Dashboards -> DevOps Lab -> DevOps Mini Project**. The Prometheus data source and four panels are already provisioned. Metrics involving request rates need traffic and at least two scrapes before they appear.

For Prometheus, open a second Killercoda terminal and leave this running:

```bash
kubectl -n demo port-forward --address=0.0.0.0 svc/prometheus 9090:9090
```

Then open port `9090` through Killercoda Traffic / Ports. Check **Status -> Target health** (or Targets) for the two `devops-app` targets. **Alerts** shows the configured alert rules. Stop the forward with Ctrl+C when finished.

If a NodePort is unavailable through the browser, use a terminal forward instead and open that forwarded port through Traffic / Ports:

```bash
kubectl -n demo port-forward --address=0.0.0.0 svc/app 8080:8000
```

## 7. Generate traffic and inspect metrics

In a free Killercoda terminal, from the cloned repository:

```bash
bash scripts/load.sh normal 300
```

This calls `/work` for roughly 90 seconds. Watch the Grafana request rate and latency panels. Prometheus discovers each app pod through the headless `app-metrics` Service so metrics remain separate when there are multiple replicas.

Try these PromQL queries in Prometheus:

```promql
sum(up{job="devops-app"})
```

Expected value: `2` once both targets are discovered.

```promql
sum(rate(app_requests_total{job="devops-app"}[1m]))
```

This shows the total request rate across pods.

```promql
histogram_quantile(0.95, sum by (le) (rate(app_request_duration_seconds_bucket{job="devops-app"}[1m])))
```

This estimates p95 server response time in seconds. Probe requests and `/metrics` scrapes are excluded from application request metrics.

## 8. Prove automatic CI/CD

On your **local computer**, in the project directory:

```bash
git pull --ff-only
```

Edit `MESSAGE` in `app.py`, changing `v1` to `v2`. Then:

```bash
git add app.py
git commit -m "Update application message to v2"
git push
```

Watch GitHub Actions pass and create the deployment bot commit. Flux polls Git every 30 seconds and then reconciles the manifests, so allow roughly a minute plus image pull and startup time after promotion.

In Killercoda, observe:

```bash
kubectl -n demo get pods -w
```

Press Ctrl+C after the new pods are ready. Confirm the latest image and application response:

```bash
flux get kustomizations
kubectl -n demo get deployment app -o jsonpath='{.spec.template.spec.containers[0].image}'
echo
bash scripts/verify.sh
```

Refresh the app's browser page and confirm `v2`. The response's `version` field identifies the source commit embedded in the image. You did not need to run `kubectl apply` for this release.

## 9. Demonstrate Kubernetes recovery

Delete one app pod and watch the Deployment replace it:

```bash
pod="$(kubectl -n demo get pods -l app=app -o jsonpath='{.items[0].metadata.name}')"
kubectl -n demo delete pod "$pod"
kubectl -n demo get pods -w
```

Press Ctrl+C after two app pods are Ready. This demonstrates replica recovery; readiness and liveness probes check `/healthz`. The `/error` demo intentionally returns HTTP 500 without making the process unhealthy, so you can study errors independently of restarts.

## 10. Trigger and observe an alert

Keep Prometheus open on its Alerts page. In a free terminal:

```bash
bash scripts/load.sh error 600
```

This generates intentional HTTP 500s for roughly two minutes. `HighErrorRate` becomes pending and then firing when the one-minute error ratio exceeds 10% continuously for 30 seconds. With two pods it can take a few scrapes for both to have error series. After the loop stops, generate normal traffic:

```bash
bash scripts/load.sh normal 300
```

The error ratio falls and the alert returns to inactive as the lookback window fills with successful requests. These are Prometheus alerts; no notification receiver is installed.

## 11. Roll back through Git

An imperative `kubectl rollout undo` will be overwritten by Flux's desired Git state. Make the rollback in Git instead.

On your **local computer**, pull the bot commit, then open `k8s/kustomization.yaml` and replace only `newTag` with the previous successful application's image SHA from Docker Hub or Git history:

```bash
git pull --ff-only
# Edit k8s/kustomization.yaml: restore the previous successful newTag.
git add k8s/kustomization.yaml
git commit -m "deploy: roll back to previous release"
git push
```

This configuration-only change does not trigger a new image build; Flux deploys the old image. Confirm the previous message/version appears. A later application change will create and promote a new image again.

## 12. Save evidence and clean up

For a project submission, capture:

- GitHub Actions green test and publish jobs.
- Docker Hub's image with its commit tag.
- `kubectl -n demo get pods,svc` showing running workloads.
- The app response before and after the automatic update.
- Grafana with traffic visible.
- Prometheus showing `HighErrorRate` firing.
- The pod replacement and Git-based rollback results.

Stop port-forwards with Ctrl+C. To remove this project's workloads from the playground:

```bash
flux suspend kustomization devops-mini
kubectl -n flux-system delete kustomization devops-mini
kubectl -n flux-system delete gitrepository devops-mini
kubectl delete namespace demo
flux uninstall --silent
```

These cleanup commands remove the demo and its Flux installation. Use them only in this disposable playground. GitHub and Docker Hub repositories remain available for the next session. Prometheus data and Grafana's local changes use `emptyDir` volumes and are lost if those pods are replaced; the provisioned dashboard is recreated from Git.

## File map

```text
app.py                           HTTP app and metrics
requirements.txt                 Pinned Python metrics client
Dockerfile                       Non-root application container
tests/test_app.py                Six request behavior tests
.github/workflows/ci-cd.yml       CI, image publishing and Git promotion
k8s/kustomization.yaml           Resources and desired app image
k8s/app.yaml                     App Deployment and Services
k8s/monitoring.yaml              Prometheus/Grafana Deployments and Services
k8s/prometheus.yml               Scraping configuration
k8s/alerts.yml                   Availability and error-rate rules
k8s/datasource.yml               Grafana data source provisioning
k8s/dashboards.yml               Grafana dashboard provisioning
k8s/dashboard.json               Four-panel application dashboard
scripts/bootstrap.sh             Repeatable playground setup
scripts/load.sh                  Normal/error traffic generator
scripts/verify.sh                Workload and endpoint checks
```

## Troubleshooting

| Symptom | Check or fix |
|---|---|
| Action cannot log in to Docker Hub | Verify `DOCKERHUB_USERNAME` is a repository variable and `DOCKERHUB_TOKEN` is a repository secret; token needs write permission. |
| Bot cannot push the release commit | Check GitHub token policies and branch rules; the publish job requires permission to write `master`. |
| `git push` on your computer is rejected | Pull the workflow's bot commit with `git pull --rebase`, resolve any conflict, then push. |
| Flux is not Ready | Run `flux get sources git`, `flux get kustomizations`, and inspect the reported message; check the public Git URL and `master` branch. |
| `ImagePullBackOff` | Use `kubectl -n demo describe pod <pod>`; verify the first workflow completed, the image tag exists and the Docker Hub repository is public. Registry rate limits can also affect pulls. |
| Pods are Pending | Run `kubectl -n demo describe pod <pod>`; check node readiness and available resources in scheduling events. |
| Dashboard has no request data | Generate traffic, wait at least 15 seconds, and verify Prometheus targets are Up. An error-ratio panel can show no data until an error series exists. |
| Grafana asks for credentials | Username is `admin`; read the generated password from the `grafana-admin` Secret. |
| Browser page does not open | Use the correct Killercoda Traffic / Ports entry; use the documented port-forward fallback if needed. |
| Session expired | Start a fresh playground, clone the repository and rerun bootstrap. No new CI build is needed if the existing image is still available. |

## References

- [Killercoda session limits](https://killercoda.com/faq)
- [Killercoda browser traffic access](https://killercoda.com/creators)
- [GitHub Actions container publishing](https://docs.github.com/en/actions/tutorials/publish-packages/publish-docker-images)
- [Flux minimal components](https://fluxcd.io/flux/installation/configuration/optional-components/)
- [Flux installation and prerequisites](https://fluxcd.io/flux/installation/)
- [Flux 2.7 Kubernetes compatibility](https://github.com/fluxcd/flux2/releases/tag/v2.7.0)
- [Kubernetes headless Services](https://kubernetes.io/docs/concepts/services-networking/service/#headless-services)
- [Prometheus configuration](https://prometheus.io/docs/prometheus/latest/configuration/configuration/)
- [Grafana provisioning](https://grafana.com/docs/grafana/latest/administration/provisioning/)

## Validation of this starter

The deliverable was checked with six passing Python HTTP behavior tests and a successful local Kustomize build. The HTTP tests exercise the request parser using in-memory connections; the workflow additionally smoke-tests the running container on GitHub. Docker build, GitHub publishing and Killercoda rollout were not executed from the preparation environment, so follow the verification checkpoints above to validate those integrations in your accounts.
