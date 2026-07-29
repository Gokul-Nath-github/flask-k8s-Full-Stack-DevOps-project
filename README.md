# flask-k8s — Production-Pattern DevOps on a Free Tier

> A Python Flask app deployed on Kubernetes (k3s) running on a single AWS EC2 t2.micro instance — provisioned with Terraform, shipped via GitHub Actions CI/CD, and monitored with Prometheus & Grafana.

![CI](https://github.com/YOUR_GITHUB_USERNAME/flask-k8s/actions/workflows/ci.yml/badge.svg)
![CD](https://github.com/YOUR_GITHUB_USERNAME/flask-k8s/actions/workflows/cd.yml/badge.svg)

---

## Overview

This project is a learning-focused but production-pattern DevOps implementation. The goal was to touch every layer of the modern DevOps stack — infrastructure as code, containerisation, Kubernetes, CI/CD pipelines, and observability — without spending a cent.

The app itself is intentionally trivial: a Flask endpoint that returns `Hello from K8s!` and the pod hostname. What matters is everything around it.

**What this project demonstrates:**
- Infrastructure provisioned reproducibly from zero using Terraform
- Kubernetes running on a self-managed k3s cluster (no expensive managed services)
- Immutable Docker images tagged per commit SHA, not just `latest`
- Automated test → build → deploy pipeline with rollout verification
- Live cluster monitoring with alerting rules

---

## Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                        Developer Machine                        │
│  terraform apply ──────────────────┐                            │
│  git push ─────────────────────┐   │                            │
└────────────────────────────────│───│────────────────────────────┘
                                 │   │
                                 ▼   ▼
┌─────────────────────────────────────────────────────────────────┐
│                          GitHub                                 │
│                                                                 │
│  ┌──────────────┐    push (any branch)    ┌─────────────────┐  │
│  │   Source     │ ──────────────────────► │   CI Workflow   │  │
│  │   Code       │                         │  test → build   │  │
│  │   Repo       │    push to main         │  → push image   │  │
│  │              │ ──────────────────────► │   CD Workflow   │  │
│  └──────────────┘                         │  kubectl apply  │  │
│                                           └────────┬────────┘  │
│  ┌───────────────────┐                            │            │
│  │   GitHub Secrets  │◄── KUBECONFIG ─────────────┘            │
│  │  DOCKER_USERNAME  │◄── DOCKER creds                         │
│  │  DOCKER_PASSWORD  │                                          │
│  │  KUBECONFIG       │                                          │
│  └───────────────────┘                                          │
└─────────────────────────────────────────────────────────────────┘
         │ docker push                    │ kubectl apply
         ▼                               ▼
┌─────────────────┐          ┌───────────────────────────────────┐
│   Docker Hub    │          │         AWS EC2 t2.micro          │
│                 │          │                                    │
│  flask-hello:   │          │  ┌─────────────────────────────┐  │
│  <commit-sha>   │          │  │     k3s (Kubernetes)        │  │
│  flask-hello:   │          │  │                             │  │
│  latest         │          │  │  namespace: production      │  │
│                 │          │  │  ┌──────────┐ ┌──────────┐  │  │
└─────────────────┘          │  │  │  Flask   │ │  Flask   │  │  │
         │                   │  │  │  Pod 1   │ │  Pod 2   │  │  │
         │ image pull        │  │  └──────────┘ └──────────┘  │  │
         └──────────────────►│  │       │ NodePort :30080      │  │
                             │  │                             │  │
                             │  │  namespace: monitoring      │  │
                             │  │  ┌──────────┐ ┌──────────┐  │  │
                             │  │  │Prometheus│ │ Grafana  │  │  │
                             │  │  └──────────┘ └──────────┘  │  │
                             │  └─────────────────────────────┘  │
                             │                                    │
                             │  Security Group                    │
                             │  :22    ← your IP only            │
                             │  :6443  ← k3s API (GitHub Actions)│
                             │  :30080 ← app (public)            │
                             └───────────────────────────────────┘
```

---

## Tech Stack

| Layer | Tool | Why |
|---|---|---|
| **App** | Python + Flask | Minimal, readable, widely understood |
| **Container** | Docker (multi-stage) | Lean image, no build tools in production |
| **Registry** | Docker Hub (public) | Free, zero config |
| **Infrastructure** | Terraform | Reproducible, version-controlled infra |
| **Cloud** | AWS EC2 t2.micro | Free tier (750 hrs/month) |
| **Kubernetes** | k3s | Full k8s API, <512MB RAM, single binary |
| **CI/CD** | GitHub Actions | Free for public repos, native GitHub integration |
| **Monitoring** | Prometheus + Grafana | Industry standard, runs in-cluster for free |

---

## Prerequisites

Before running anything, make sure you have these installed and configured:

```bash
# Verify each one
terraform --version    # >= 1.6
kubectl version        # >= 1.29
helm version           # >= 3.0
docker --version       # any recent version
aws --version          # AWS CLI v2
git --version
```

**Accounts needed (all free):**
- [AWS account](https://aws.amazon.com/free/) — free tier active
- [Docker Hub account](https://hub.docker.com/) — create one public repo named `flask-hello`
- [GitHub account](https://github.com/) — repo with Actions enabled

**AWS setup:**
```bash
aws configure
# AWS Access Key ID: <from IAM → Users → Security credentials>
# AWS Secret Access Key: <same>
# Default region: us-east-1
# Default output format: json
```

---

## Project Structure

```
flask-k8s/
├── app.py                          # Flask application
├── test_app.py                     # pytest tests
├── requirements.txt                # Python dependencies
├── Dockerfile                      # Multi-stage Docker build
├── .dockerignore
├── .github/
│   └── workflows/
│       ├── ci.yml                  # Test → Build → Push on every push
│       └── cd.yml                  # Deploy to k3s on push to main
├── terraform/
│   ├── main.tf                     # EC2, security group, k3s bootstrap
│   ├── variables.tf
│   ├── outputs.tf
│   └── example.tfvars              # Copy to terraform.tfvars and fill in
└── k8s/
    ├── namespace.yaml
    ├── configmap.yaml
    ├── secret.yaml
    ├── deployment.yaml             # 2 replicas, probes, resource limits
    ├── service.yaml                # NodePort :30080
    └── monitoring/
        ├── prometheus-values.yaml  # Helm values (trimmed for t2.micro)
        ├── alert-rules.yaml        # PrometheusRule: pod restart alerting
        └── service-monitor.yaml    # Optional: scrape /metrics from Flask
```

---

## Step-by-Step Deployment

### Phase 1 — Build and test the app locally

```bash
# Install deps
pip install -r requirements.txt

# Run tests
pytest test_app.py -v

# Run the app
python app.py
curl http://localhost:5000/        # Hello from K8s! Host: your-machine
curl http://localhost:5000/health  # {"status": "ok"}
```

### Phase 2 — Build and push the Docker image

```bash
# Build
docker build -t flask-hello:local .

# Test the container
docker run -p 5000:5000 flask-hello:local
curl http://localhost:5000/

# Tag and push to Docker Hub
docker login
docker tag flask-hello:local $DOCKERHUB_USERNAME/flask-hello:v1.0.0
docker push $DOCKERHUB_USERNAME/flask-hello:v1.0.0
```

### Phase 3 — Provision EC2 + k3s with Terraform

```bash
cd terraform/

# 1. Copy and fill in your variables
cp example.tfvars terraform.tfvars
# Edit: key_name, private_key_path, ami_id, my_ip

# 2. Set your public IP (SSH firewall rule)
export TF_VAR_my_ip="$(curl -s ifconfig.me)/32"

# 3. Set AWS credentials
export AWS_ACCESS_KEY_ID="..."
export AWS_SECRET_ACCESS_KEY="..."

# 4. Provision
terraform init
terraform plan    # read this — it shows exactly what gets created
terraform apply   # ~3 minutes

# 5. Verify cluster
export KUBECONFIG=$(pwd)/kubeconfig.yaml
kubectl get nodes
# NAME       STATUS   ROLES                  AGE   VERSION
# ip-...     Ready    control-plane,master   2m    v1.29.x+k3s1
```

### Phase 4 — Deploy the app to Kubernetes

```bash
export KUBECONFIG=./terraform/kubeconfig.yaml

# Edit deployment.yaml: replace YOUR_DOCKERHUB_USERNAME with your username
kubectl apply -f k8s/

# Watch pods come up
kubectl get pods -n production -w

# Hit the app
curl http://<EC2_PUBLIC_IP>:30080/
# Hello from K8s! Host: flask-hello-6d7f9c8b4-xk2pj
```

### Phase 5 — Set up GitHub Actions CI/CD

1. Push this repo to GitHub.

2. Create three repository secrets (`Settings → Secrets and variables → Actions`):

| Secret name | Value |
|---|---|
| `DOCKER_USERNAME` | Your Docker Hub username |
| `DOCKER_PASSWORD` | Docker Hub access token (not your password) |
| `KUBECONFIG` | `cat terraform/kubeconfig.yaml \| base64 -w 0` |

3. Push to any branch → CI runs (test + build + push).
   Push to `main` → CD runs (deploy + smoke test).

### Phase 6 — Set up monitoring

```bash
# Install Helm
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

# Add Prometheus community repo
helm repo add prometheus-community \
  https://prometheus-community.github.io/helm-charts
helm repo update

# Create namespace and install the stack
kubectl create namespace monitoring
helm install kube-prometheus-stack \
  prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --values k8s/monitoring/prometheus-values.yaml \
  --wait --timeout 5m

# Apply alert rules
kubectl apply -f k8s/monitoring/alert-rules.yaml
```

---

## Accessing the App

```bash
# Get the EC2 public IP
terraform -chdir=terraform output instance_public_ip

# App endpoint
curl http://<EC2_PUBLIC_IP>:30080/

# Health check
curl http://<EC2_PUBLIC_IP>:30080/health

# Run multiple requests to see load balancing across pods
for i in {1..6}; do curl -s http://<EC2_PUBLIC_IP>:30080/; done
```

**Screenshot placeholder:**
```
[ screenshot: browser showing "Hello from K8s! Host: flask-hello-6d7f9c8b4-xk2pj" ]
```

---

## Monitoring

### Access Grafana

```bash
# Get the admin password
kubectl get secret kube-prometheus-stack-grafana \
  -n monitoring \
  -o jsonpath="{.data.admin-password}" | base64 -d; echo

# Port-forward to your machine
kubectl port-forward svc/kube-prometheus-stack-grafana \
  -n monitoring 3000:80

# Open http://localhost:3000
# Login: admin / <password above>
```

### Import dashboards

Inside Grafana: **Dashboards → Import**

| Dashboard ID | Description |
|---|---|
| `315` | Kubernetes cluster monitoring (nodes, pods, namespaces) |
| `6417` | Pod and container resource usage |
| `1860` | Node Exporter Full (raw EC2 CPU/RAM/disk/network) |

### View alerts

```bash
# Port-forward Prometheus UI
kubectl port-forward svc/kube-prometheus-stack-prometheus \
  -n monitoring 9090:9090

# Open http://localhost:9090/alerts
# Active alert rules: PodRestartingTooOften, PodNotReady, DeploymentReplicasMismatch
```

**Screenshot placeholder:**
```
[ screenshot: Grafana dashboard ID 315 showing cluster CPU, RAM, pod count ]
```

---

## Cleanup

**Don't leave the EC2 running when you're not using it** — t2.micro is free for 750 hrs/month, which is only free if it's your only instance.

```bash
# Destroy everything Terraform created (EC2, security group, EBS volume)
cd terraform/
terraform destroy

# Verify in AWS Console → EC2 → Instances: should show "terminated"
```

Local files to clean up:
```bash
rm terraform/kubeconfig.yaml    # cluster credentials, don't leave lying around
rm terraform/terraform.tfvars   # your actual variable values
```

---

## Lessons Learned

**Kubernetes is operational overhead, not magic.** Two pods, a ConfigMap, and a NodePort service require five YAML files and a mental model of how labels wire everything together. For a simple app, this is overkill — the value is understanding the pattern, not the app.

**`latest` is a lie.** It's a moving target. Every image in this project gets tagged with the git commit SHA so any running pod can be traced back to an exact line of code.

**Readiness and liveness probes are different things with different consequences.** Getting this wrong causes either silent dropped traffic (readiness misconfigured) or restart loops (liveness too aggressive). Read the distinction before copying probe configs from the internet.

**Secrets in Kubernetes aren't secret by default.** `kubectl get secret -o yaml` shows everything base64-encoded, which anyone with cluster access can decode in two seconds. This project demonstrates the pattern — in production, you'd back secrets with AWS Secrets Manager, HashiCorp Vault, or Sealed Secrets.

**Terraform `destroy` is as important as `apply`.** Cloud costs accumulate fast. Infrastructure that's managed as code is infrastructure you can confidently tear down and rebuild.

**t2.micro is genuinely tight for a full monitoring stack.** The default `kube-prometheus-stack` install uses 1.5GB RAM. The trimmed values in this repo cut that to ~400MB. If pods get OOM-killed, check `kubectl describe nodes` first.

---

## Future Enhancements

**GitOps with ArgoCD**
Replace the CD pipeline's `kubectl apply` with an ArgoCD Application that watches the `k8s/` directory. Any git commit to `main` automatically syncs to the cluster with drift detection and rollback built in. This is how production teams do continuous delivery.

**Ingress + TLS with cert-manager**
Replace the NodePort service with an Ingress resource backed by k3s's built-in Traefik ingress controller. Add `cert-manager` with a Let's Encrypt `ClusterIssuer` for automatic HTTPS. Zero cost, production-grade TLS.

**Horizontal Pod Autoscaler (HPA)**
Add an HPA that scales Flask pods from 2 to 5 based on CPU utilisation. Pairs with the `prometheus-adapter` to scale on custom metrics (request rate, latency).

**Persistent Grafana dashboards**
Use Grafana's dashboard provisioning (a ConfigMap with JSON dashboard definitions) so dashboards survive pod restarts and are version-controlled in git.

**Multi-environment branches**
Add a `staging` branch that deploys to a separate Kubernetes namespace with a different NodePort. Promotes from `staging` → `main` via pull request, matching a real team workflow.

**Slack alerting via Alertmanager**
Wire Alertmanager to a Slack webhook so the `PodRestartingTooOften` alert sends a real message to a channel instead of just appearing in the Prometheus UI.

**Terraform remote state**
Move `terraform.tfstate` to an S3 bucket with DynamoDB state locking. Necessary the moment more than one person runs `terraform apply`.

---

## Resources

- [k3s Documentation](https://docs.k3s.io/)
- [Terraform AWS Provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [kube-prometheus-stack Chart](https://github.com/prometheus-community/helm-charts/tree/main/charts/kube-prometheus-stack)
- [GitHub Actions Documentation](https://docs.github.com/en/actions)
- [Kubernetes Patterns (book)](https://www.oreilly.com/library/view/kubernetes-patterns/9781098131678/) — the concepts behind what this project implements

---

## Author

Built as a learning project to demonstrate end-to-end DevOps on AWS free tier.  
Feel free to fork, break things, and rebuild them.
