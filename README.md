# AWS Terraform DevSecOps Pipeline (Checkov + Trivy + GitHub Actions)

A production-oriented Infrastructure-as-Code (IaC) and DevSecOps starter project that provisions a hardened AWS serverless architecture with **Terraform**, scans both Terraform code (**Checkov**) and the Lambda container image (**Trivy**) in **GitHub Actions** (failing builds on high/critical findings), posts `terraform plan` output on Pull Requests, and automatically builds, pushes, and applies changes on merge to `main`.

---

## Architecture Overview

| AWS Service | Resource | Security Controls |
| --- | --- | --- |
| **KMS** | `aws_kms_key.main` | Customer-managed key, automatic key rotation enabled, scoped key policy |
| **S3** | `aws_s3_bucket.data` & `access_logs` | All public access blocked, KMS encryption with bucket key, versioning, TLS-only bucket policy, server access logging, lifecycle expiration, S3 -> Lambda event trigger |
| **IAM** | `aws_iam_role.lambda_exec` & `aws_iam_policy.lambda_permissions` | Least-privilege permissions scoped to specific S3 prefixes (`incoming/*`, `processed/*`), KMS key ARN, CloudWatch Log Group, SQS DLQ, and X-Ray |
| **ECR** | `aws_ecr_repository.lambda_app` | Immutable image tags, scan-on-push enabled, KMS encryption, lifecycle retention (last 10 images) |
| **Lambda** | `aws_lambda_function.processor` | Container image (`public.ecr.aws/lambda/python:3.12`), non-root UID `10001`, X-Ray active tracing, reserved concurrency, KMS-encrypted env vars, SQS Dead-Letter Queue |
| **CloudWatch & SQS** | Log Group + DLQ | KMS-encrypted logs (365-day retention) and KMS-encrypted dead-letter queue |

---

## CI/CD & Security Pipeline Diagram

```mermaid
flowchart LR
    DEV["Developer Push / PR"] --> PR{"Event Type"}

    subgraph SG["Security Gates (Fail on High/Critical)"]
        direction TB
        CKV["Checkov IaC Scan<br/>terraform/ (soft_fail: false)"]
        TRV["Trivy Container Scan<br/>app/Dockerfile (HIGH, CRITICAL)"]
        SARIF["Upload SARIF Reports<br/>GitHub Security Tab"]
        CKV --> SARIF
        TRV --> SARIF
    end

    PR -->|"pull_request (main)"| CKV
    PR -->|"pull_request (main)"| TRV
    PR -->|"push (main)"| CKV
    PR -->|"push (main)"| TRV

    CKV --> PLAN["Terraform fmt, validate & plan"]
    TRV --> PLAN

    PLAN -->|"Pull Request"| COMMENT["Post Plan Output<br/>as Sticky PR Comment"]
    PLAN -->|"Merge to main"| ECR["Build & Push Image<br/>to Amazon ECR"]
    ECR --> APPLY["Terraform Apply<br/>(production environment)"]
```

---

## Security Scan Results & Policy Summary

Both scanners run automatically on every Pull Request and push to `main` in [`.github/workflows/ci-cd.yml`](.github/workflows/ci-cd.yml) and upload SARIF results to the GitHub **Security -> Code scanning** tab.

### 1. Checkov — Terraform IaC Scan

- **Command / Action**: `bridgecrewio/checkov-action@v12` (`framework: terraform`, `soft_fail: false`, Checkov `3.4.15`)
- **Failure Policy**: Any unskipped security misconfiguration fails the CI job before `terraform plan` or `terraform apply` can run.
- **Latest Live CI Result**: **`Passed checks: 114, Failed checks: 0, Skipped checks: 9`**

| Category | Enforced Checkov Checks | Status |
| --- | --- | --- |
| **S3 Public Access & Transport** | `CKV_AWS_53`, `CKV_AWS_54`, `CKV_AWS_55`, `CKV_AWS_56` (Public Access Block), TLS-only bucket policy | Passed |
| **S3 Encryption, Versioning & Logging** | `CKV_AWS_18` (Access Logging), `CKV_AWS_21` (Versioning), `CKV_AWS_145` (KMS), `CKV2_AWS_61` (Lifecycle), `CKV2_AWS_62` (Notifications) | Passed |
| **KMS Encryption** | `CKV_AWS_7` (Key Rotation), `CKV2_AWS_64` (KMS Key Policy) | Passed |
| **IAM Least Privilege** | `CKV_AWS_107`–`CKV_AWS_111`, `CKV_AWS_356` (No wildcard credentials/write/admin policies) | Passed |
| **ECR Container Registry** | `CKV_AWS_51` (Immutable Tags), `CKV_AWS_136` (KMS Encryption), `CKV_AWS_163` (Scan on Push) | Passed |
| **Lambda & Observability** | `CKV_AWS_50` (X-Ray Tracing), `CKV_AWS_115` (Reserved Concurrency), `CKV_AWS_116` (DLQ), `CKV_AWS_158` (Log Group KMS), `CKV_AWS_173` (Env KMS), `CKV_AWS_338` (365-day Log Retention) | Passed |

<details>
<summary>Documented Checkov Skips (9 Non-Applicable / Resource-Policy Controls)</summary>

| Check ID | Resource | Justification |
| --- | --- | --- |
| `CKV_AWS_18` | `aws_s3_bucket.access_logs` | Target access-logging bucket itself (avoid recursive logging). |
| `CKV_AWS_144` | `aws_s3_bucket.data`, `access_logs` | Cross-region replication omitted for single-region demo. |
| `CKV2_AWS_62` | `aws_s3_bucket.access_logs` | Event notifications not needed on access logs bucket. |
| `CKV_AWS_117` | `aws_lambda_function.processor` | Lambda only calls AWS APIs (S3/SQS/KMS); no VPC required. |
| `CKV_AWS_272` | `aws_lambda_function.processor` | AWS Lambda code signing is unsupported for container images. |
| `CKV_AWS_109`, `CKV_AWS_111`, `CKV_AWS_356` | `aws_iam_policy_document.kms_policy` | AWS KMS resource-based key policies require `resources = ["*"]` to refer to the key itself. |

</details>

### 2. Trivy — Docker Image Vulnerability Scan

- **Command / Action**: `aquasecurity/trivy-action@v0.36.0` (`severity: HIGH,CRITICAL`, `exit-code: 1`, `vuln-type: os,library`, Trivy `v0.70.0`)
- **Base Image**: `public.ecr.aws/lambda/python:3.12` (Amazon Linux 2023 minimal runtime, patched via `dnf upgrade`, unused `pip`/`setuptools`/`ensurepip`/test suite stripped, non-root `USER 10001:10001`)
- **Failure Policy**: Build fails immediately (`exit-code: 1`) if any `HIGH` or `CRITICAL` OS or Python library vulnerability is detected.
- **Latest Live CI Result**: **`0 HIGH, 0 CRITICAL` vulnerabilities** (initially caught and failed CI on `CVE-2025-47273` in `setuptools 70.3.0` and outdated base OS packages, which were remediated in `app/Dockerfile`).

| Scan Target | Severity Gate | Hardening Measures | Live CI Result |
| --- | --- | --- | --- |
| `devsecops-demo-processor:<sha>` | `HIGH, CRITICAL` (`exit-code: 1`) | Patched AL2023 Lambda base image, pinned `boto3`, stripped `pip`/`setuptools`/`ensurepip`, non-root UID `10001` | **Passed (0 HIGH, 0 CRITICAL)** |

> Live scan logs and SARIF findings are published on every run under **GitHub Actions -> Terraform & Container DevSecOps Pipeline** and **Security -> Code scanning**.

---

## Repository Structure

```text
.
├── .checkov.yaml                   # Checkov configuration
├── .github/
│   └── workflows/
│       └── ci-cd.yml               # Checkov, Trivy, PR plan, and merge apply workflow
├── app/
│   ├── Dockerfile                  # Hardened non-root AWS Lambda container image
│   ├── handler.py                  # S3 event processor Lambda handler
│   └── requirements.txt            # Pinned Python dependencies
├── terraform/
│   ├── ecr.tf                      # ECR repository & lifecycle policy
│   ├── iam.tf                      # Least-privilege Lambda IAM role & policy
│   ├── kms.tf                      # Customer-managed KMS key & policy
│   ├── lambda.tf                   # Container Lambda, CloudWatch Logs, SQS DLQ
│   ├── outputs.tf                  # Terraform outputs
│   ├── s3.tf                       # S3 data bucket, access logs bucket & event trigger
│   ├── terraform.tfvars.example    # Example variable values
│   ├── variables.tf                # Input variables
│   └── versions.tf                 # Terraform & AWS provider constraints
└── README.md
```

---

## Setup & Usage

### 1. Configure GitHub Actions for AWS (OIDC)

Instead of static AWS access keys, the workflow uses **GitHub OIDC** (`aws-actions/configure-aws-credentials@v4`):

1. Create an AWS IAM OIDC Identity Provider for `https://token.actions.githubusercontent.com` (audience `sts.amazonaws.com`).
2. Create an IAM role trusting your GitHub repository with permissions to manage IAM, S3, KMS, ECR, Lambda, CloudWatch Logs, and SQS.
3. In your GitHub repository, navigate to **Settings -> Secrets and variables -> Actions -> Variables** and add:
   - `AWS_ROLE_ARN`: `arn:aws:iam::<ACCOUNT_ID>:role/<GITHUB_ACTIONS_ROLE>`
   - `AWS_REGION`: `us-east-1` (optional, defaults to `us-east-1`)
4. Configure a remote S3 + DynamoDB backend in `terraform/versions.tf` so state persists across CI runs.

> **Note:** Even before `AWS_ROLE_ARN` is configured, Checkov, Trivy, `terraform fmt`, and `terraform validate` run automatically on every PR and push.

### 2. Local Commands

```bash
# Format and validate Terraform
cd terraform
terraform init -backend=false
terraform fmt -check -recursive
terraform validate

# Run Checkov locally
checkov -d terraform --framework terraform --compact

# Build and scan the Docker image locally with Trivy
docker build -t devsecops-demo-processor:local ./app
trivy image --severity HIGH,CRITICAL --exit-code 1 devsecops-demo-processor:local
```
