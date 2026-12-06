# terraform-aws-modular

**Modular AWS infrastructure for four applications** deployed with Terraform and GitHub Actions: three containerised services sharing one VPC and one Application Load Balancer — EC2, an Auto Scaling Group, and ECS Fargate behind the same ingress — plus an event-driven S3 → SQS → Lambda → DynamoDB pipeline.

[![Terraform CI](https://github.com/Sherr31/terraform-aws-modular/actions/workflows/terraform-ci.yml/badge.svg?branch=main)](https://github.com/Sherr31/terraform-aws-modular/actions/workflows/terraform-ci.yml)
[![Terraform Plan](https://github.com/Sherr31/terraform-aws-modular/actions/workflows/terraform-plan.yml/badge.svg?branch=main)](https://github.com/Sherr31/terraform-aws-modular/actions/workflows/terraform-plan.yml)
[![Terraform Infrastructure](https://img.shields.io/badge/Terraform%20Infrastructure-passing-brightgreen?logo=github-actions&logoColor=white)](https://github.com/Sherr31/terraform-aws-modular/actions/workflows/terraform-deploy.yml)
[![Build and Push Docker Images](https://github.com/Sherr31/terraform-aws-modular/actions/workflows/docker-publish.yml/badge.svg?branch=main)](https://github.com/Sherr31/terraform-aws-modular/actions/workflows/docker-publish.yml)


![Terraform](https://img.shields.io/badge/Terraform-%3E%3D%201.10.0-7B42BC?logo=terraform&logoColor=white)
![AWS](https://img.shields.io/badge/AWS-us--east--1-FF9900?logo=amazonwebservices&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-containerised-2496ED?logo=docker&logoColor=white)

> [!NOTE]
> App One and App Two have been deployed from this repository and verified end to end.
> See [Deployment Status](#deployment-status) for the recorded checks and screenshots.

---

## Contents

| Get started | Infrastructure | Operations |
| :-- | :-- | :-- |
| [Overview](#overview) | [Terraform Modules](#terraform-modules) | [CI/CD](#cicd) |
| [Deployment Status](#deployment-status) | [AWS Infrastructure](#aws-infrastructure) | [Remote State](#remote-state) |
| [Architecture](#architecture) | [Applications](#applications) | [Deployment](#deployment) |
| [Technology Stack](#technology-stack) | [Repository Structure](#repository-structure) | [Testing](#testing) |
| [Key Features](#key-features) | [Prerequisites](#prerequisites) | [Destruction Order](#destruction-order) |
| [Future Improvements](#future-improvements) | [Security and Cost](#security-and-cost) | [Author](#author) |

---

## Overview

`terraform-aws-modular` is a hands-on reference for building and operating a small, production-shaped AWS environment with Terraform. Four independently deployed root modules: three sit on a shared network, and the fourth is a self-contained event pipeline with no HTTP surface at all:

| Application | Compute | Image source | Data and supporting services |
| :-- | :-- | :-- | :-- |
| **App One** | Single EC2 instance in a public subnet | ECR repository `app-one` | Owns the VPC, ALB, S3 bucket, IAM role, SSM access |
| **App Two** | Auto Scaling Group (1–2 instances) across both public subnets | ECR repository `app-two` | RDS PostgreSQL 16, Secrets Manager, S3, IAM role, SSM access |
| **App Three** | ECS Fargate service (one 0.25 vCPU task) in the public subnets | ECR repository `app-three` | Owns a target group and listener rule; no database |
| **App Four** | Lambda function polling an SQS queue | Zip package built from `src/` | S3 landing bucket, SQS queue with dead-letter queue, DynamoDB table |

App One owns the shared networking and load balancer. App Two and App Three are deliberately dependent on it: they discover the VPC, subnets, ALB, and ALB security group through Terraform data sources, then register their own target group behind the shared ALB using a path-based listener rule. This mirrors a common platform pattern where one stack provides shared ingress and other stacks attach to it.

App Three attaches the same way but with Fargate tasks behind an IP target group, so the same ingress pattern is demonstrated for instance-based and serverless compute. It needed no workflow change to be built, tested, planned and deployed: every CI matrix is discovered from the filesystem.

App Four is deliberately independent: it owns its bucket, queue, function and table, registers nothing with the ALB, and exposes no `app_url`. It demonstrates a different integration shape — work triggered by an object landing in S3 rather than by an HTTP request — with SQS between the bucket and the function so a message that keeps failing ends up in a dead-letter queue instead of vanishing.

The repository demonstrates reusable modules, environment-agnostic inputs with validations, S3-backed remote state with native locking, GitHub OIDC authentication, gated deployments, immutable container images, and automated validation in CI.

---

## Deployment Status

The **Terraform Infrastructure** workflow completed successfully for both stacks. App One was planned, approved through the `production` environment, and applied against the S3 remote backend; App Two was then planned, approved, and applied against the same shared VPC, ALB, and state bucket.

> [!NOTE]
> App Three and App Four were added afterwards and have **not** been applied to AWS, so they are absent from the checks below. CI discovers them like every other root, so they are format-checked, validated, planned and tested without any workflow edit.


| Check | Result |
| :-- | :-- |
| `Terraform Infrastructure` — saved plan, production approval, `terraform apply` | Passed for `app-one`, then `app-two` |
| `app-one-alb` DNS — `/`, `/app-one`, `/app-one/health` | `200 OK` from App One |
| `app-one-alb` DNS — `/app-two`, `/app-two/health` | `200 OK` from App Two through the priority-`20` listener rule |
| `app-two-asg` | At desired capacity with healthy targets in `app-two-tg` |
| `app-two-postgres` | Available, private, encrypted |
| ECR image tags | Commit-SHA tags pinned in each stack's `ecr_image_tag` |
| Terraform CI, Terraform Plan, Build and Push Docker Images | Passing |

App Two's `/db-health` endpoint is served on the container only (see [Testing](#testing)); the ALB does not rewrite paths, so it is not reachable at `/app-two/db-health`.

<details>
<summary><b>Deployment evidence</b> — workflow run, production approval, and live endpoint checks</summary>

<br/>

![Terraform deploy run](docs/terraform-deploy-run.png)
*The `Terraform Infrastructure` workflow: plan, gated execution, and the recorded `production` approval.*

![Terraform apply in production](docs/terraform-apply-production.png)
*A second successful deploy run applying a reviewed saved plan after approval.*

![ALB endpoint tests](docs/alb-endpoint-tests.png)
*Both applications answering through the live ALB DNS name after deployment.*

</details>

> [!WARNING]
> The stack is still deployed in this AWS account and incurs the charges listed in [Security and Cost](#security-and-cost).
> Run the destroy workflow when it is no longer needed.

---

## Architecture

```mermaid
flowchart TB
    Client([Internet client]) -->|"HTTPS :443 · HTTP :80 redirects"| WAF["AWS WAF app-one-web-acl<br/>managed rule groups · optional"]
    WAF --> ALB

    subgraph AWS["AWS account 055111817997 · us-east-1"]
        subgraph VPC["VPC app-one-vpc · 10.10.0.0/16"]
            ALB["Application Load Balancer app-one-alb<br/>public subnets · HTTPS :443 + HTTP→HTTPS"]

            subgraph Public["Public subnets · us-east-1a / us-east-1b"]
                EC2["EC2 app-one-web-server<br/>Docker container :5000"]
                ASG["Auto Scaling Group app-two-asg<br/>1–2 instances · Docker :5000"]
                FARGATE["ECS Fargate service app-three<br/>1 task · Docker :5000"]
            end

            subgraph Private["Private subnets · us-east-1a / us-east-1b"]
                RDS[("RDS PostgreSQL 16<br/>app-two-postgres · db.t3.micro")]
            end
        end

        ECR1[("ECR app-one<br/>immutable tags")]
        ECR2[("ECR app-two<br/>immutable tags")]
        ECR3[("ECR app-three<br/>immutable tags")]
        SM["Secrets Manager<br/>RDS master credentials"]
        S31[("S3 app-one bucket")]
        S32[("S3 app-two bucket")]
        CW["CloudWatch<br/>CPU alarm + logs"]
    end

    ALB -->|"default action: / and /app-one"| TG1["Target group app-one"]
    ALB -->|"priority 20: /app-two, /app-two/*"| TG2["Target group app-two-tg"]
    ALB -->|"priority 30: /app-three, /app-three/*"| TG3["Target group app-three-tg"]
    TG1 --> EC2
    TG2 --> ASG
    TG3 -->|"IP targets"| FARGATE
    ASG -->|":5432 from app SG only"| RDS
    ASG -.->|GetSecretValue| SM
    EC2 -.->|pull image| ECR1
    ASG -.->|pull image| ECR2
    FARGATE -.->|pull image| ECR3
    EC2 -.-> S31
    ASG -.-> S32
    ASG -.-> CW
```

### Request flow

| Path | Routed to | Mechanism |
| :-- | :-- | :-- |
| `/`, `/app-one`, `/app-one/health`, `/app-one/ui` | App One target group | ALB default action (forward) |
| `/app-two`, `/app-two/*` (including `/app-two/ui`) | App Two target group | Listener rule, priority `20` |
| `/app-three`, `/app-three/*` | App Three target group (Fargate task IPs) | Listener rule, priority `30` |
| Any other unmatched path | App One target group | ALB default action |

The ALB does not rewrite paths, so each Flask application exposes its own prefixed routes (`/app-one/...`, `/app-two/...`, `/app-three/...`) plus unprefixed routes on the container port. The unprefixed `/health` seen through the ALB always belongs to App One, which owns the default action.

---

## Technology Stack

| Layer | Technology |
| :-- | :-- |
| Infrastructure as code | Terraform `>= 1.10.0` (CI pins `1.17.1`), AWS provider `>= 5.0, < 6.0` |
| Cloud platform | AWS: VPC, EC2, Auto Scaling, ECS on Fargate, Lambda, SQS, DynamoDB, ALB, ECR, RDS, S3, IAM, Secrets Manager, CloudWatch, SNS, SSM |
| Edge and TLS | ACM certificate validated through Route 53, HTTPS listener with `ELBSecurityPolicy-TLS13-1-2-2021-06`, HTTP→HTTPS `301`, WAFv2 managed rule groups (TLS and WAF are opt-in per stack) |
| Applications | Python 3.12, Flask `3.1.1`, Gunicorn `23.0.0`, psycopg2 `2.9.10` (App Two) |
| Containers | `python:3.12-slim`, non-root `appuser`, Docker `HEALTHCHECK`, Gunicorn with 2 workers |
| CI/CD | GitHub Actions, GitHub OIDC, `aws-actions/*`, Docker Buildx, filesystem-based matrix discovery |
| Security scanning | Checkov in blocking mode, with a reviewed baseline in `.checkov.yaml` that excuses only findings listed with a reason |
| State | Amazon S3 backend with `use_lockfile = true` (native S3 locking, no DynamoDB) |

---

## Key Features

- **Fifteen reusable Terraform modules** with typed inputs, defaults, and `validation`/`precondition` guards.
- **Opt-in TLS with no half state** — setting `domain_name` and `hosted_zone_id` creates the certificate, its Route 53 validation records, an alias record, a 443 listener and a redirect on port 80 in one apply; leaving them null keeps the stack exactly as it was.
- **Shared ALB, independent stacks** — App Two and App Three attach to App One's ALB through path-based listener rules instead of creating a second load balancer, and App Three does it with Fargate tasks behind an IP target group.
- **One platform, two compute models** — the same shared VPC and ingress host a standalone instance, an Auto Scaling Group, and an ECS Fargate service, each in its own state file.
- **Per-application dashboards** — App One and App Two each serve a dependency-free HTML/CSS/JS page (`/app-one/ui`, `/app-two/ui`) that polls its own JSON routes, so verifying a deployment needs no external tooling.
- **Immutable, commit-addressed images** — ECR tag immutability plus `ecr_image_tag` validation that rejects `latest`.
- **No static AWS credentials** — three IAM roles assumed through GitHub OIDC, separated by environment and workflow purpose.
- **Plan/apply separation** — the deploy workflow uploads a saved plan, applies exactly that plan, and refuses to run if the plan targets a different application.
- **Manual production gate** — the `execute` job uses the `production` GitHub environment with required reviewers.
- **Bootstrapped EC2 instances** — user data installs Docker from Ubuntu's `docker.io`, installs AWS CLI v2 from the official installer, retries ECR login and image pulls, and logs everything to `/var/log/user-data.log`.
- **Secrets kept out of logs** — database credentials are read from Secrets Manager with shell tracing disabled around retrieval, parsing, and `docker run`.
- **Hardened defaults** — IMDSv2 required, encrypted EBS/RDS/S3, S3 public access blocked with a TLS-only bucket policy, private RDS, ALB-restricted application ports.
- **Operational visibility** — ALB health checks, ASG ELB health checks with a 300-second grace period, rolling instance refresh, CloudWatch CPU alarm, enhanced monitoring, and dead-letter-queue plus function-error alarms on App Four's pipeline, both publishing to SNS.

---

## Terraform Modules

The repository contains eighteen reusable modules under `modules/`. Each is consumed by at least one application root module.

| Module | Purpose | Primary resources |
| :-- | :-- | :-- |
| [`vpc`](modules/vpc) | VPC with paired public/private subnets across availability zones, internet gateway, optional NAT gateway | `aws_vpc`, `aws_subnet`, `aws_internet_gateway`, `aws_nat_gateway`, `aws_route_table` |
| [`security-group`](modules/security-group) | Security group from declarative ingress/egress rule objects, with CIDR or source-SG rules | `aws_security_group` |
| [`ec2`](modules/ec2) | Single EC2 instance with encrypted gp3 root volume and IMDSv2 enforcement | `aws_instance` |
| [`s3`](modules/s3) | Versioned, encrypted, private bucket with noncurrent-version expiry and TLS-only policy | `aws_s3_bucket`, `aws_s3_bucket_versioning`, `aws_s3_bucket_policy` |
| [`iam-role`](modules/iam-role) | IAM role with managed policy attachments, inline policies, and optional instance profile | `aws_iam_role`, `aws_iam_role_policy`, `aws_iam_instance_profile` |
| [`app-role`](modules/app-role) | Application runtime role with service trust, managed policy attachments, optional permissions boundary and EC2 instance profile | `aws_iam_role`, `aws_iam_role_policy_attachment`, `aws_iam_instance_profile` |
| [`iam-policy`](modules/iam-policy) | Customer-managed IAM policy from a validated JSON document | `aws_iam_policy` |
| [`alb`](modules/alb) | Internet-facing or internal ALB, HTTP listener, optional HTTPS listener with redirect, health-checked target group, path rules | `aws_lb`, `aws_lb_listener`, `aws_lb_target_group`, `aws_lb_listener_rule` |
| [`acm`](modules/acm) | Certificate with DNS validation records in Route 53 and a validation wait | `aws_acm_certificate`, `aws_acm_certificate_validation`, `aws_route53_record` |
| [`route53`](modules/route53) | Alias `A` record from a domain to the load balancer | `aws_route53_record` |
| [`waf`](modules/waf) | Regional WebACL with AWS managed rule groups, associated with the ALB | `aws_wafv2_web_acl`, `aws_wafv2_web_acl_association` |
| [`ecr`](modules/ecr) | Immutable, scan-on-push repository with lifecycle rules | `aws_ecr_repository`, `aws_ecr_lifecycle_policy` |
| [`rds`](modules/rds) | PostgreSQL instance with a managed master password and private DB subnet group | `aws_db_instance`, `aws_db_subnet_group` |
| [`autoscale`](modules/autoscale) | Launch template, Auto Scaling Group, target-tracking policy, CloudWatch alarm, instance IAM role | `aws_launch_template`, `aws_autoscaling_group`, `aws_autoscaling_policy`, `aws_cloudwatch_metric_alarm` |
| [`ecs-service`](modules/ecs-service) | Fargate cluster with Container Insights, task definition, service, and a log group; registers with a target group when one is supplied | `aws_ecs_cluster`, `aws_ecs_task_definition`, `aws_ecs_service`, `aws_cloudwatch_log_group` |
| [`lambda`](modules/lambda) | Function from a zip package or container image, execution role, bounded log group, and an optional SQS event source mapping | `aws_lambda_function`, `aws_iam_role`, `aws_cloudwatch_log_group`, `aws_lambda_event_source_mapping` |
| [`sqs`](modules/sqs) | Queue with an optional dead-letter queue, redrive policy, and an optional policy allowing one bucket to deliver notifications | `aws_sqs_queue`, `aws_sqs_queue_policy` |
| [`dynamodb`](modules/dynamodb) | Table with point-in-time recovery, encryption at rest, optional TTL, and configurable billing mode | `aws_dynamodb_table` |

**Implementation details worth noting**

- **Deterministic target group names.** `modules/alb` derives the target group name from a hash of `target_port` and `vpc_id`. Those inputs force replacement, and a fixed name would collide with the old group during `create_before_destroy`. The hash lets the new group, listener move, and old group deletion complete in order.
- **Validated inputs.** The VPC module enforces matching public/private subnet counts; the security-group module rejects rules without a CIDR or source SG and inverted port ranges; the RDS module requires a final snapshot identifier when snapshots are not skipped; `ecr_image_tag` rejects empty values and `latest`.
- **Reusable runtime IAM.** The `app-role` module owns the App Two EC2 role and instance profile; `iam-policy` creates its scoped ECR/Secrets Manager policy. The legacy `iam-role` interface remains available.
- **Purchasing options kept minimal.** App One disables NAT gateways, so private subnets host only the database and have no outbound internet path.
- **The queue is the retry buffer.** S3 cannot invoke a function directly, so `modules/sqs` gives the pipeline a queue whose redrive policy moves a message to `<name>-dlq` after `max_receive_count` failed deliveries, retaining it there for 14 days.
- **One artifact type per function.** `modules/lambda` accepts either a zip package or an image URI and nulls the other's attributes, so the same module serves a source-only handler and a containerised one.

---

## AWS Infrastructure

### Networking

`app-one-vpc` uses `10.10.0.0/16` with two public subnets (`10.10.1.0/24`, `10.10.2.0/24`) and two private subnets (`10.10.11.0/24`, `10.10.12.0/24`), spread across the first two available AZs. Public subnets route to an internet gateway; private subnets have their own route tables but no NAT gateway in this deployment.

![VPC resource map](docs/vpc-resource-map.png)
*The `app-one-vpc` resource map: four subnets across two AZs, three route tables, and the `app-one-igw` internet gateway.*

### Compute

App One runs a single `t3.micro` Ubuntu 24.04 instance (`app-one-web-server`) in `app-one-public-1`, with a public IP, an encrypted 20 GiB gp3 root volume, and IMDSv2 required. It is registered directly with the App One target group.

App Two instances are created by the Auto Scaling Group from a launch template, use the same Ubuntu 24.04 AMI, and run in both public subnets. Instances receive an IAM instance profile created by the `autoscale` module (`app-two-ecr-role` / `app-two-instance-profile`) with ECR pull, SSM, and the scoped Secrets Manager permission.

App Three runs on ECS Fargate: one task with `0.25` vCPU and `512` MiB, registered with `app-three-tg` as an IP target. The task is placed in a public subnet because App One has no NAT gateway, so its ENI needs a public IP to pull the image from ECR and ship logs to CloudWatch. Its security group admits only the shared ALB's security group on port `5000`, and the task assumes an execution role with the AWS-managed `AmazonECSTaskExecutionRolePolicy` — no task role is created, because the application calls no AWS APIs.

<details>
<summary><b>Compute screenshots</b> — instance status checks and both stacks' instances</summary>

<br/>

![EC2 instance and status checks](docs/ec2-instance-health-checks.png)
*EC2 console after deployment, showing the application instance and its passing status checks.*

![App One EC2 instance](docs/app-one-ec2-instance.png)
*App One's standalone instance in a public subnet, attached to `app-one-ec2-role`.*

![App Two EC2 instance](docs/app-two-ec2-instance.png)
*An App Two instance launched by `app-two-asg` in the shared VPC, attached to the App Two instance profile.*

</details>

### Load Balancing

App One creates the internet-facing `app-one-alb` in both public subnets with an HTTP/80 listener, plus a 443 listener once a domain is configured. The default action forwards to the App One target group. App Two adds a second target group (`app-two-tg`) and a listener rule at priority `20` matching `/app-two` and `/app-two/*`; App Three adds `app-three-tg` at priority `30` matching `/app-three` and `/app-three/*`.

All three target groups use `GET /health` with a `200-399` matcher, 30-second interval, 5-second timeout, two healthy and three unhealthy thresholds, and a 30-second deregistration delay. The two EC2 groups use `instance` targets; the Fargate group uses `ip` targets.

#### HTTPS and WAF

Setting `domain_name` and `hosted_zone_id` in `apps/app-one` gives the ALB a 443 listener with `ELBSecurityPolicy-TLS13-1-2-2021-06`, moves every routing rule onto it, turns port 80 into a `301`, opens 443 in the ALB security group, and creates the alias `A` record plus the certificate's validation records. The four changes land in one apply, so there is never a state where a certificate exists but nothing serves it.

The routing rules live on the HTTPS listener, and App Two and App Three find it through `alb_listener_port = 443` instead of a hardcoded port 80. Their old port-80 rules are destroyed when the new ones are created, so an HTTP request either reaches the redirect (for App One's default action) or the moved rule.

`enable_waf = true` attaches a regional WAFv2 WebACL to the ALB with the AWS managed common, known-bad-inputs and IP-reputation rule groups, evaluated before the listener action. It is independent of TLS and defaults to off because a WebACL is billed per rule and per request.

![ALB endpoint tests](docs/alb-endpoint-tests.png)
*Both applications answering through the ALB DNS name: `/app-one`, `/app-one/health`, `/app-two`, and `/app-two/health` all return `200 OK`.*

<details>
<summary><b>Load balancer screenshots</b> — listener rules and repeated route testing</summary>

<br/>

![ALB overview](docs/alb-overview.png)
*`app-one-alb` is internet-facing, spans both AZs, and forwards HTTP/80 to its target group by default.*

![ALB listener rules](docs/alb-listener-rules.png)
*Listener and routing rules on the shared ALB, including the App Two path rule.*

![ALB route testing](docs/alb-route-testing.png)
*Repeated requests through the shared ALB, confirming both path prefixes route to the correct target group.*

</details>

### Event Pipeline

App Four is a chain of four services with no request/response path:

```text
upload  ->  S3 bucket  --notification-->  SQS queue  --poll-->  Lambda  -->  DynamoDB table
                                              |
                                              +--redrive--> SQS dead-letter queue
```

`app-four-<bucket>` receives uploads. Every `s3:ObjectCreated:*` event is delivered to the `app-four-events` queue, whose policy allows only the S3 service and only for that bucket. The `app-four` function polls the queue in batches of ten with a maximum concurrency of two, reads each object, hashes it, and writes one item per object to `app-four-records`, keyed `"<bucket>/<key>"` so reprocessing replaces rather than duplicates an item.

Failures are bounded at both layers. A slow or failing batch is retried, and after `max_receive_count` (default five) deliveries SQS moves the message to `app-four-events-dlq`, which keeps it for 14 days — the message is preserved for inspection instead of disappearing. Objects larger than 1 MiB are acknowledged without being read, so one oversized upload cannot cycle through the queue.

A preserved message nobody looks at is still a silent failure, so two CloudWatch alarms publish to the stack's own SNS topic, `app-four-alarms` (SSE with the AWS-managed `alias/aws/sns` key):

| Alarm | Metric | Fires when |
| :-- | :-- | :-- |
| `app-four-dlq-not-empty` | `AWS/SQS ApproximateNumberOfMessagesVisible` on `app-four-events-dlq` | One message reached the dead-letter queue, so an object failed every retry |
| `app-four-errors` | `AWS/Lambda Errors` on `app-four` | An invocation threw; the queue retries it, and the alarm above reports the ones that never succeed |

Missing data is treated as not breaching, so an idle pipeline stays `OK`. Set `alarm_email` to subscribe an address, or leave it `null` and attach subscribers to `alarm_topic_arn` yourself.

The function's role is scoped to `dynamodb:PutItem`/`UpdateItem` on that one table, `s3:GetObject` on that one bucket, and receive/delete on that one queue, plus the AWS-managed basic execution policy for logs.

### Auto Scaling

`app-two-asg` has a desired capacity of 1, minimum 1, and maximum 2, with ELB health checks, a 300-second health-check grace period, a 300-second default cooldown, and a rolling `instance_refresh` (`min_healthy_percentage = 50`, `instance_warmup = 300`) so launch template changes replace instances without dropping below capacity. A target-tracking policy keeps average ASG CPU near the configured threshold, and a CloudWatch alarm reports sustained high CPU.

The alarm had no actions, so it recorded state without telling anyone. It now publishes to the stack's own SNS topic (`app-two-alarms`), created with SSE using the AWS-managed `alias/aws/sns` key; set `alarm_email` to subscribe an address, or leave it `null` and attach subscribers to the topic ARN in `alarm_topic_arn` yourself.

<details>
<summary><b>Auto Scaling screenshots</b> — capacity, launch template version, and AZ spread</summary>

<br/>

![App Two ASG capacity](docs/app-two-asg-capacity.png)
*App Two's Auto Scaling Group at desired capacity 1, scaling limits 1–2, with the launch template and public subnet.*

![App Two ASG launch template version 2](docs/app-two-asg-launch-template-v2.png)
*The same group after a launch template update: version 2 is in use and instances are distributed across both AZs.*

</details>

### Database

App Two provisions `app-two-postgres`, a PostgreSQL 16 `db.t3.micro` instance in the private subnets. Storage is encrypted, 20 GiB gp3 with autoscaling to 100 GiB, backups are retained for one day, `publicly_accessible` is false, and the root module sets `deletion_protection = false` and `skip_final_snapshot = true` so repeat create/destroy cycles succeed.

The master password is generated and stored by RDS in Secrets Manager (`manage_master_user_password = true`); no password is written to Terraform variables or state inputs.

![RDS PostgreSQL instance](docs/rds-postgresql.png)
*`app-two-postgres` is available, private, and exposes its master credentials ARN from Secrets Manager.*

### Object Storage

Each application creates its own S3 bucket with versioning, AES256 default encryption, all public access blocked, bucket-owner-enforced ownership, a TLS-only bucket policy, and a lifecycle rule that expires noncurrent versions after 30 days. `force_destroy = false` protects objects from accidental deletion.

The Terraform state bucket is created by `bootstrap` with versioning, AES256 default encryption, a full public access block, a TLS-only bucket policy, and `prevent_destroy`; it does not use the application bucket's lifecycle or ownership-control settings.

![S3 buckets](docs/s3-buckets.png)
*S3 buckets in the account, including the Terraform state bucket and the per-application buckets.*

### Container Registry

Each application owns an ECR repository (`app-one`, `app-two`, `app-three`) with immutable tags, scan-on-push enabled, AES256 encryption, and a lifecycle policy that expires untagged images after one day and keeps the ten most recent tagged images. Images are always tagged with the Git commit SHA.

![ECR repositories](docs/ecr-repositories.png)
*Private ECR repositories for both applications; the application repositories use immutable tags.*

---

## Applications

The three containerised applications are Flask services served by Gunicorn on port `5000`, built from `python:3.12-slim`, and run as a non-root `appuser`. Each image defines a Docker `HEALTHCHECK` against `/health`.

### App One

A stateless service that proves the EC2-and-ALB path. It exposes:

| Endpoint | Response |
| :-- | :-- |
| `/` | Application name, status, version, environment |
| `/app-one`, `/app-one/` | Same payload as `/`, for requests forwarded with the path intact |
| `/health` | `{"status": "healthy", "application": "App One"}` |
| `/app-one/health` | Same payload as `/health` |
| `/app-one/ui`, `/app-one/ui/*` | Static dashboard (`index.html`, `styles.css`, `app.js`) served from `src/ui/` |
| `/ready` | Readiness payload |
| `/info` | Version, API version, environment, start time |
| `/version` | Version and API version |

### App Two

Runs in the Auto Scaling Group and adds a PostgreSQL dependency. It exposes `/app-two`, `/app-two/`, `/app-two/health`, `/app-two/info`, and `/app-two/db-health`, plus the unprefixed `/`, `/health`, `/ready`, and `/info` on the container port. It also serves a static console at `/app-two/ui` (assets under `/app-two/ui/*`).

`/db-health` opens a short-lived `psycopg2` connection, runs `SELECT version()`, and returns the server version. Missing credentials return `503 degraded`; connection failures return `503 unhealthy` without leaking the exception.

Every prefixed route is what the console and any browser use, because the shared ALB does not rewrite paths: an unprefixed request such as `/info` would fall through the App Two listener rule to App One's default action, so the prefixed aliases keep requests on this application.

`/info` reports whether a database host and password are configured, without exposing either value.

### App Three

A stateless service that proves the same ingress pattern works for serverless compute: it runs as a single Fargate task, registered as an IP target behind the shared ALB. It exposes:

| Endpoint | Response |
| :-- | :-- |
| `/`, `/app-three`, `/app-three/` | Application name, compute platform, status, version, environment |
| `/health`, `/app-three/health` | `{"status": "healthy", "application": "App Three"}` |
| `/info`, `/app-three/info` | Version, API version, compute platform, environment, start time |
| `/version` | Version and API version |
| `/ready` | Readiness payload |

The target group's health check calls `/health` on the task directly; browsers reach the prefixed routes through the `/app-three/*` listener rule. App Three serves no dashboard — it exists to isolate the Fargate path from the EC2 ones.

### App Four

An event consumer, not a web service: it has no listener, no container and no ALB rule. Its behaviour is the handler in `apps/app-four/src/handler.py`:

1. Parse each SQS message body as an S3 event, URL-decoding the object key (`+` is a space, `%2F` is `/`).
2. Read the object through the Lambda runtime's `boto3` — the runtime provides it, so there is no `requirements.txt`.
3. Hash the bytes with SHA-256 and write one DynamoDB item describing the object.

The suite in `apps/app-four/tests` exercises the parsing and item building directly and monkeypatches the two I/O helpers, so it needs no credentials:

```bash
cd apps/app-four && pytest -q   # 16 tests
```

To exercise the deployed pipeline:

```bash
aws s3 cp README.md "s3://$(terraform -chdir=apps/app-four output -raw bucket_name)/uploads/readme.md"
aws dynamodb scan --table-name "$(terraform -chdir=apps/app-four output -raw table_name)"
aws sqs receive-message --queue-url "$(terraform -chdir=apps/app-four output -raw dlq_url)"   # empty unless something failed
aws cloudwatch describe-alarms --alarm-name-prefix app-four   # both alarms should be OK
```

### PostgreSQL Integration

1. Terraform creates RDS with `manage_master_user_password = true`, producing a Secrets Manager secret.
2. The `autoscale` module grants the App Two instance role `secretsmanager:GetSecretValue` on that secret's ARN only.
3. At boot, user data fetches the secret, parses `username` and `password` with `python3`, and passes `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, and `DB_PASSWORD` to the container.
4. Shell tracing is disabled around retrieval, parsing, and `docker run`, so credentials never reach `/var/log/user-data.log`.
5. The RDS security group accepts `5432` only from the App Two application security group.

### Running Locally

```bash
# App One
docker build -t app-one:local apps/app-one
docker run --rm -p 5000:5000 -e APP_ENV=development app-one:local

# App Two (compose starts PostgreSQL 16 alongside the app and waits for it)
docker compose -f apps/app-two/compose.yaml up --build
curl -s http://localhost:5002/db-health   # container-level database check

# App Three
docker compose -f apps/app-three/compose.yaml up --build
curl -s http://localhost:5003/app-three/health
```

---

## CI/CD

### Workflows

| Workflow | Trigger | Purpose |
| :-- | :-- | :-- |
| [`app-tests.yml`](.github/workflows/app-tests.yml) | Pull request or push to `main` touching `apps/**` | Installs each app's `requirements-dev.txt` and runs its `pytest` smoke suite on Python 3.12 |
| [`terraform-ci.yml`](.github/workflows/terraform-ci.yml) | Pull request or push to `main` | `terraform fmt -check -recursive -diff`, then `terraform init -backend=false` and `terraform validate` across every discovered directory, then a Checkov scan |
| [`terraform-plan.yml`](.github/workflows/terraform-plan.yml) | Push to `main` touching `modules/`, `apps/`, or `bootstrap/`; manual dispatch | Discovers the roots under `apps/` and plans them in parallel using the plan role |
| [`terraform-deploy.yml`](.github/workflows/terraform-deploy.yml) | Manual dispatch (`app`, `environment`, `action`, `confirm`) | Validates the `app` input against `apps/`, generates a saved plan from the selected environment's state key and variable file, gates execution on the `production` environment, verifies the plan's `app_name`, then applies the saved plan |
| [`docker-publish.yml`](.github/workflows/docker-publish.yml) | Push to `main` touching application source or Dockerfiles | Diffs the push to find changed applications, then builds and pushes `<app>:<sha>` for each in a matrix with Buildx and GitHub Actions cache |

### Validation in CI

Formatting runs first. A discovery job then builds the validate matrix from the filesystem: `bootstrap`, every `modules/*` and `apps/*` directory that contains a `main.tf`. Adding a module or an application root extends CI with no workflow edit.

Checkov runs blocking (`soft_fail: false`) against `.checkov.yaml`. Every finding that is intentional or an accepted, cost-driven risk is listed there with its reason — plain HTTP until a domain is configured, public compute because there is no NAT gateway, single-AZ RDS, disabled ALB access logs, and so on. Anything not in that baseline fails the build, so a new resource cannot quietly add findings. The baseline was produced by running the same Checkov version the action pins (`3.4.14`) against this repository, and the ALB's `drop_invalid_header_fields` setting was fixed rather than excused when it surfaced.

Application behaviour is validated separately: `app-tests.yml` runs each app's `pytest` suite, which exercises every route the ALB and Docker `HEALTHCHECK` depend on, including App Two's credential-missing `/db-health` response. The suite needs no database.

<details>
<summary><b>CI screenshots</b> — Terraform CI, validation matrix, plans, and Docker publishing</summary>

<br/>

![Terraform CI run](docs/terraform-ci-run.png)
*Terraform CI: formatting, the validation matrix, and the Checkov scan completing successfully.*

![Terraform validation matrix](docs/terraform-validate-matrix.png)
*A later CI run with the validate matrix covering every module and both application stacks.*

![Terraform Plan run](docs/terraform-plan-run.png)
*Both application plans completing successfully in one matrix run.*

![Terraform plan annotations](docs/terraform-plan-warnings.png)
*Plan run annotations surfaced by GitHub; the warnings concern deprecated Node.js 20 action runtimes, not Terraform changes.*

![Docker publish change detection](docs/docker-publish-paths-filter.png)
*Change detection deciding which application image to build.*

![Docker publish run](docs/docker-publish-run.png)
*A successful publish run that records the commit SHA to use as `ecr_image_tag`.*

</details>

### Plans

`terraform-plan.yml` discovers the roots under `apps/` and plans each in a matrix on pushes that affect infrastructure. The deploy workflow generates a plan separately, uploads it as a short-lived artifact, and shows the plan in the job log.

### Docker Image Publishing

`docker-publish.yml` diffs the push against `github.event.before` (falling back to `HEAD~1`, or to building every application when there is no usable base) and rebuilds only applications whose `src/`, `Dockerfile`, or `requirements.txt` changed. A manual dispatch takes an `apps` input instead — comma-separated names, or `all` — so images can be rebuilt after a repository is recreated without committing an application change. Each selected application is then built by the same matrix job, so a new app with a `Dockerfile` needs no workflow edit. Authentication uses the `github-actions-ecr-publisher` role through OIDC, and images are pushed with the commit SHA as the only tag, matching the immutable repositories.

The repositories themselves are Terraform resources in each app stack, not something the workflow creates. A build job therefore checks `ecr:DescribeRepositories` for its repository before building and fails with an explicit "deploy that stack first" message instead of a buildx push error. The publisher policy grants push and pull-layer actions on `repository/app-*`, so a new application needs no IAM edit either.

### Infrastructure Deployment

The deploy workflow separates planning from execution:

1. The `plan` job assumes `github-actions-terraform-plan` in the `terraform-deployment` environment and saves `tfplan`. It plans the dispatched environment: `prod` keeps the key in `backend.tf`, while `staging` and `dev` are redirected with `-backend-config=key=envs/<environment>/apps/<app>/terraform.tfstate`.
2. The `execute` job only runs when `confirm` is `yes`, uses the `production` environment with required reviewers, and assumes `github-actions-terraform-deploy`.
3. Before applying, it renders the saved plan as JSON and compares the planned `app_name` with the dispatch input, refusing to apply a plan for the wrong application.
4. `terraform apply tfplan` runs against exactly the reviewed plan.
5. On a deploy, a smoke test polls `/app-one/health` or `/app-two/health` through the shared ALB for up to five minutes and fails the run if the endpoint never returns `200`. Destroy runs skip the check.

<details>
<summary><b>Deployment screenshots</b> — dispatch inputs, approval gate, and destroy path</summary>

<br/>

![Terraform deploy run](docs/terraform-deploy-run.png)
*A completed infrastructure run: plan, gated execution, and the production approval recorded on the run.*

![Terraform apply in production](docs/terraform-apply-production.png)
*A second deploy run applying a saved plan after production approval.*

![Deploy workflow dispatch](docs/workflow-deploy-dispatch.png)
*Manual dispatch inputs for a deploy: application, action, and explicit confirmation. The application field is now free text, validated against `apps/` at run time.*

![Production approval](docs/github-production-approval.png)
*The `production` environment holding the `execute` job until a reviewer approves it.*

![Destroy workflow dispatch](docs/workflow-destroy-dispatch.png)
*The same workflow supports `destroy`; the plan is generated with `-destroy` and applied after approval.*

</details>

---

## Remote State

All root modules use the S3 backend `terraform-aws-modular-state-sherry-2026` in `us-east-1`, with server-side encryption enabled and `use_lockfile = true` for native S3 state locking (Terraform `>= 1.10`, no DynamoDB table).

| Root module | State key |
| :-- | :-- |
| `bootstrap` | `bootstrap/terraform.tfstate` |
| `apps/app-one` | `apps/app-one/terraform.tfstate` |
| `apps/app-two` | `apps/app-two/terraform.tfstate` |
| `apps/app-three` | `apps/app-three/terraform.tfstate` |
| `apps/app-four` | `apps/app-four/terraform.tfstate` |

Those keys are the `prod` environment. The deploy workflow can also target `staging` or `dev`, which move to `envs/<environment>/apps/<app>/terraform.tfstate`.

The bucket is created by `bootstrap` with versioning, AES256 default encryption, a full public access block, a TLS-only bucket policy, and `prevent_destroy`.

> [!IMPORTANT]
> `bootstrap` stores its own state in that bucket. Apply it once with care; it is not part of routine deployments and should not be re-run blindly against an existing bucket.

Remote state means local `terraform apply` requires AWS credentials and access to the state bucket. For format and validate checks without backend access, use `terraform init -backend=false`.

### Environments

`terraform-deploy.yml` requires an `environment` input (`prod`, `staging`, or `dev`, defaulting to `prod`). The choice selects both the state and the values:

| | `prod` | `staging`, `dev` |
| :-- | :-- | :-- |
| State key | `apps/<app>/terraform.tfstate`, from `backend.tf` | `envs/<environment>/apps/<app>/terraform.tfstate`, via `-backend-config` |
| Variables | `apps/<app>/envs/prod.tfvars` | `apps/<app>/envs/<environment>.tfvars` |
| Plan artifact | `terraform-plan-<app>-prod` | `terraform-plan-<app>-<environment>` |

Each variable file carries only the per-environment values — `tags`, so resources record the environment they belong to. Every other input keeps the default documented in `variables.tf`. Because `prod` reads the key committed in `backend.tf`, existing deployments are unaffected until a non-`prod` environment is planned.

> [!IMPORTANT]
> The stacks discover one another by name: App Two and App Three look up App One's VPC, subnets and ALB through `tag:Name` filters and the `app-one-alb` name. Applying a second environment to the same account would collide with those names, so run each environment in its own AWS account (or region) — the state key and variable file then keep the environments apart inside the shared bucket.

---

## Repository Structure

```text
terraform-aws-modular/
├── .github/workflows/
│   ├── app-tests.yml             # pytest smoke suite for every app
│   ├── docker-publish.yml        # Build and push SHA-tagged images to ECR
│   ├── terraform-ci.yml          # Format, validate matrix, Checkov
│   ├── terraform-deploy.yml      # Manual plan/apply/destroy with approval gate
│   └── terraform-plan.yml        # Plan every app root on infrastructure changes
├── apps/
│   ├── app-one/                  # Root module: VPC, ALB, EC2, ECR, S3, IAM
│   │   ├── Dockerfile
│   │   ├── compose.yaml
│   │   ├── main.tf
│   │   ├── requirements-dev.txt
│   │   ├── src/app.py
│   │   ├── src/ui/            # Static dashboard served at /app-one/ui
│   │   └── tests/test_app.py
│   ├── app-two/                  # Root module: ASG, RDS, ECR, S3, ALB rule
│   │   ├── Dockerfile
│   │   ├── compose.yaml          # App plus a local PostgreSQL 16 service
│   │   ├── main.tf
│   │   ├── requirements-dev.txt
│   │   ├── src/app.py
│   │   ├── src/ui/            # Static console served at /app-two/ui
│   │   └── tests/test_app.py
│   ├── app-three/                # Root module: ECS Fargate, ECR, ALB rule
│   │   ├── Dockerfile
│   │   ├── compose.yaml
│   │   ├── main.tf
│   │   ├── requirements-dev.txt
│   │   ├── src/app.py
│   │   └── tests/test_app.py
│   └── app-four/                 # Root module: S3 -> SQS -> Lambda -> DynamoDB
│       ├── envs/                 # Per-environment tags, like the other roots
│       ├── main.tf
│       ├── requirements-dev.txt
│       ├── src/handler.py
│       └── tests/test_handler.py
├── bootstrap/                    # State bucket and existing OIDC/role lookups
├── docs/                         # Architecture and deployment screenshots
├── iam/                          # Trust policies and deploy-role permissions
├── modules/
│   ├── acm/                      # Certificate with Route 53 DNS validation
│   ├── alb/
│   ├── autoscale/
│   ├── ec2/
│   ├── ecr/
│   ├── ecs-service/              # Fargate cluster, task definition, service
│   ├── dynamodb/                 # Table with PITR, encryption and optional TTL
│   ├── iam-role/
│   ├── lambda/                   # Function, role, log group, SQS trigger
│   ├── sqs/                      # Queue with dead-letter queue and redrive policy
│   ├── rds/
│   ├── route53/                  # Alias record for the custom domain
│   ├── s3/
│   ├── security-group/
│   ├── vpc/
│   └── waf/                      # Regional WebACL with managed rule groups
├── .checkov.yaml                 # Reviewed baseline for the blocking Checkov scan
├── ecr-push-policy.json          # ECR publisher permissions
└── README.md
```

---

## Prerequisites

- An AWS account and credentials with permission to create the resources above (or the existing GitHub OIDC roles).
- Terraform `>= 1.10.0`; CI uses `1.17.1`.
- AWS CLI v2 for bootstrap and manual verification.
- Docker, only for building images locally.
- A GitHub repository with OIDC configured and the three roles described below.
- Optional: an existing EC2 key pair *and* a restricted `ssh_allowed_cidr` if SSH access is required; otherwise SSM Session Manager is the only access path, because no `22/tcp` ingress rule is created by default.

The deployment workflows assume these roles through GitHub OIDC:

| Role | Used by | Trust condition |
| :-- | :-- | :-- |
| `github-actions-terraform-plan` | Plan job, standalone plan workflow | Environment `terraform-deployment` |
| `github-actions-terraform-deploy` | Apply/destroy job | Environment `production` |
| `github-actions-ecr-publisher` | Docker publish workflow | Branch `main` |

Trust documents live in `iam/` (`plan-trust.json`, `deploy-trust.json`, `ecr-publisher-trust.json`) and accept both GitHub subject formats. `iam/ecr-publisher-policy.json` scopes push and layer-pull actions to `repository/app-*`. `iam/terraform-state-access.json` grants state-object access, and `iam/terraform-deploy-iam-policy.json` allows the deploy role to manage only the application IAM roles and instance profiles. Apply them with the AWS CLI as documented in the files, using an administrator profile.

> [!TIP]
> **Porting to another account:** account-specific values are intentionally committed for this demo. Update the account ID in the workflow role ARNs, the three `bucket_name` defaults, the backend bucket name, and the OIDC trust subjects for your own repository before deploying elsewhere.

---

## Deployment

This is the sequence used for the successful deployment recorded in [Deployment Status](#deployment-status). Repeat it to rebuild the stack in another account, keeping App One ahead of the stacks that attach to it.

### 1. Configure inputs

Set `ssh_allowed_cidr` only if SSH is required. It defaults to `null`, so no `22/tcp` rule is created and instances are reached through SSM Session Manager. Variable validation rejects `0.0.0.0/0`, so an existing deployment that opened port 22 to the world loses that rule on its next apply. Set it to a single trusted CIDR, or leave `ssh_key_name` null and use SSM. Adjust `bucket_name` if the defaults are already taken globally.

To serve HTTPS, also set `domain_name` and `hosted_zone_id` in `apps/app-one` — both or neither, the validation enforces it — and optionally `enable_waf = true`. The zone must be authoritative for the name, because ACM validates through DNS. Then set `alb_listener_port = 443` and `public_url = "https://<domain>"` in `apps/app-two` and `apps/app-three`, which moves their path rules onto the HTTPS listener and points the deploy smoke test at the right scheme. Apply App One first: the 443 listener has to exist before the other stacks look it up.

### 2. Deploy App One

App One must exist first: it creates the VPC, ALB, subnets, and ALB security group that App Two discovers.

```bash
cd apps/app-one
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

Or run **Terraform Infrastructure** with `app=app-one`, `action=deploy`, `confirm=yes`, then approve the `production` deployment. The application field is free text and is validated against `apps/<app>/main.tf` before any AWS credential is assumed, so a new stack needs no workflow change.

### 3. Publish application images

Push a change under `apps/app-one/src/`, `apps/app-one/Dockerfile`, or `apps/app-one/requirements.txt` (and equivalently for App Two) to `main`, or dispatch **Build and Push Docker Images** with `apps=all`. The workflow publishes `app-one:<commit-sha>`, `app-two:<commit-sha>` and `app-three:<commit-sha>`, and the run summary prints the exact tag to use.

> [!IMPORTANT]
> The ECR repositories belong to the app stacks, so the stack has to be applied before its first image can be published. App One therefore needs one apply to create `app-one`'s repository, and its instance starts before any image exists — pin `ecr_image_tag` to the published SHA and apply App One again so the instance boots with the image present.

### 4. Pin the image tags

Set `ecr_image_tag` in `apps/app-one/variables.tf` or `apps/app-two/variables.tf` (or pass `-var="ecr_image_tag=<sha>"`) to the published SHA. The variable rejects empty tags and `latest`. Both stacks currently pin the commit-SHA tag `02f727c4e297fe1d68dba8feb9539e30cacec871`.

### 5. Deploy App Two

```bash
cd apps/app-two
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

Or dispatch **Terraform Infrastructure** with `app=app-two`. App Two creates its ASG, RDS instance, secret permissions, S3 bucket, ECR repository, target group, and the `/app-two` listener rule on the shared ALB.

New image tags for an existing stack update the launch template or EC2 user data; the ASG performs a rolling refresh and the standalone instance is replaced.

### 6. Deploy App Three

Publish first: App Three is pinned to a commit-SHA tag like the others, and its repository starts empty, so the first apply only succeeds once **Build and Push Docker Images** has published `app-three:<sha>`.

```bash
cd apps/app-three
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

Or dispatch **Terraform Infrastructure** with `app=app-three`; its smoke test polls `/app-three/health` through the shared ALB. Fargate replaces the task in place when the image tag changes, and `desired_count = 0` stops the task without destroying the service.

### 7. Deploy App Four

App Four is independent of the other stacks: it needs no image published, no VPC and no ALB, so it can be deployed before or after them.

```bash
cd apps/app-four
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

Or dispatch **Terraform Infrastructure** with `app=app-four`. It publishes no `app_url`, so the workflow skips the HTTP smoke test for this stack and reports that it did. The apply also creates `app-four-alarms`; pass `-var="alarm_email=<address>"` (or set `alarm_email` in a variable file) to subscribe it.

---

## Testing

```bash
# Resolve the shared ALB endpoint
ALB_DNS=$(terraform -chdir=apps/app-one output -raw alb_dns_name)

curl -s "http://$ALB_DNS/"                   # App One default route
curl -s "http://$ALB_DNS/app-one/health"     # App One health
curl -s "http://$ALB_DNS/app-one/ui"         # App One dashboard (HTML)
curl -s "http://$ALB_DNS/app-two/"           # App Two through the path rule
curl -s "http://$ALB_DNS/app-two/health"     # App Two health
curl -s "http://$ALB_DNS/app-two/ui"         # App Two console (HTML)
curl -s "http://$ALB_DNS/app-two/db-health"  # App Two PostgreSQL check
curl -s "http://$ALB_DNS/app-three/health"   # App Three through the path rule
curl -s "http://$ALB_DNS/app-three/info"     # App Three task details
```

> [!NOTE]
> With TLS enabled these routes are served over `https://<domain>/...` and port 80 answers with a `301`, so a plain `curl` returns the redirect instead of the payload.

The prefixed routes keep traffic on App Two, so `/app-two/db-health` is reachable through the ALB. To inspect the container directly instead, connect through SSM (no inbound SSH is required when `ssh_key_name` is null):

```bash
aws ssm start-session --target <app-two-instance-id>
sudo tail -f /var/log/user-data.log      # bootstrap output
docker ps                                # running container
curl -s localhost:5000/health            # container health
curl -s localhost:5000/db-health         # PostgreSQL connectivity
```

`/db-health` returns the PostgreSQL version when the container can reach RDS, `503 degraded` when credentials are missing, and `503 unhealthy` when the connection fails.

> [!NOTE]
> Prefixed routes are the only ALB-safe ones. An unprefixed path such as `http://<alb-dns>/info` does not match the `/app-two/*` listener rule, so the default action answers it with App One's payload rather than App Two's.

Application tests (what `app-tests.yml` runs):

```bash
for app in app-one app-two app-three app-four; do
  (cd "apps/$app" && pip install -r requirements-dev.txt && pytest -q)
done
```

Local checks used by CI:

```bash
terraform fmt -check -recursive
for d in modules/* apps/* bootstrap; do
  (cd "$d" && terraform init -backend=false -input=false && terraform validate)
done
```

---

## Destruction Order

App Two and App Three both depend on resources owned by App One, so they must be destroyed first.

1. **App Three** — run **Terraform Infrastructure** with `app=app-three`, `action=destroy`, `confirm=yes`, then approve the `production` deployment. This removes the `/app-three` listener rule, target group, Fargate service and cluster, log group, and App Three's ECR repository.
2. **App Two** — run **Terraform Infrastructure** with `app=app-two`, `action=destroy`, `confirm=yes`, then approve the `production` deployment. This removes the `/app-two` listener rule, target group, ASG, RDS instance, and App Two's S3 and ECR resources.
3. **Clean up retained data** — the destroy plan can fail while buckets contain objects and versions (`force_destroy = false`) or repositories contain images (`force_delete = false`). Empty the App Two S3 bucket including noncurrent versions and delete its ECR images, then re-run the destroy if needed.
4. **App One** — repeat the same workflow with `app=app-one`, after emptying its S3 bucket and deleting its ECR images.
5. **State bucket** — `bootstrap` uses `prevent_destroy`; the state bucket is intentionally not part of application teardown.

If `deletion_protection` was set to `true` on RDS, set it back to `false` and apply before destroying App Two. The default in `apps/app-two` is `false` for this reason.

---

## Security and Cost

### Security

- **OIDC instead of access keys.** No long-lived AWS credentials are stored in GitHub; roles are scoped by environment and branch.
- **Gated, verified applies.** Production requires a reviewer, and the saved plan's `app_name` is checked before apply.
- **Least-privilege instance roles.** App One can pull only from its repository; App Two can pull from its repository and read only its own database secret, plus SSM core access.
- **Instance metadata hardening.** IMDSv2 is required with a hop limit of 1 on both EC2 and the launch template.
- **Encryption at rest.** gp3 root volumes, RDS storage, S3 objects, and Terraform state are encrypted.
- **Private data tier.** RDS is not publicly accessible; port `5432` is open only to the App Two security group.
- **Fargate least privilege.** The App Three task assumes an execution role limited to the AWS-managed ECR-pull-and-logs policy and has no task role, so the container holds no AWS API permissions.
- **Restricted application ports.** Port `5000` accepts traffic only from the ALB security group; public ingress is limited to port `80` on the ALB. No `22/tcp` rule exists unless `ssh_allowed_cidr` is set, and `0.0.0.0/0` is rejected.
- **No secrets in logs.** Database credentials are retrieved with `set +x` active and are not expanded into traced commands.
- **Supply-chain basics.** ECR immutable tags, scan on push, commit-SHA tagging, and least-privilege publisher policy.
- **Bucket protections.** Public access blocked, TLS-only policy, versioning, and noncurrent-version expiry.

**Operational caveats**

> [!IMPORTANT]
> SSH ingress is opt-in. `ssh_allowed_cidr` defaults to `null`, variable validation rejects `0.0.0.0/0`, and with no CIDR set the security groups contain no `22/tcp` rule at all — access is through SSM Session Manager. A deployment that previously opened port 22 to the world has that rule removed by its next `terraform apply`.

- TLS and WAF are opt-in. With `domain_name` and `hosted_zone_id` unset the stack serves HTTP only, and `enable_waf` defaults to `false`. When enabled, the ALB presents a TLS 1.2+ certificate, redirects port 80, and evaluates three AWS managed rule groups before it forwards anything.
- App Three's tasks take public IPs because the VPC has no NAT gateway. Ingress is still restricted to the ALB security group, but the task ENI is internet-routable, so a NAT gateway or ECR/CloudWatch VPC endpoints would be the next hardening step.
- Checkov blocks. `.checkov.yaml` is the reviewed list of findings this demo accepts — plain HTTP until a domain exists, public compute without a NAT gateway, single-AZ RDS, no ALB access logs, and an App Four function outside a VPC with no function-level DLQ or code signing — each with the reason it is tolerated. A finding outside that list fails CI.
- The plan and deploy roles rely on broad managed policies for resource management; the application-role permissions are narrow, but the deployment role itself is not fully least privilege.

### Cost

The stack is sized for a demo account, but it is not free:

| Resource | Cost driver |
| :-- | :-- |
| **ALB** | Hourly charge plus LCU usage; the largest fixed cost. |
| **RDS** | `db.t3.micro` single-AZ with 20 GiB gp3 and one-day backups. |
| **EC2** | One `t3.micro` for App One and one to two for App Two. |
| **ECS Fargate** | One `0.25` vCPU / `512` MiB task, billed per second while it runs. |
| **Lambda, SQS, DynamoDB** | Per-invocation requests, a mostly idle queue, and one on-demand table — cents at this volume. |
| **NAT gateway** | None — App One sets `enable_nat_gateway = false`, avoiding the largest recurring networking charge. |
| **ECR and S3** | Small image and object storage, with lifecycle rules limiting growth. |
| **CloudWatch** | One metric alarm and optional enhanced monitoring. |

Destroy App Two and App One when the environment is not in use. RDS and the ALB dominate idle spend.

---

## Future Improvements

- Move compute into private subnets with NAT or VPC endpoints for ECR, S3, Secrets Manager, and SSM — including the Fargate task, which currently needs a public IP to reach ECR.
- Automate image tag updates: have the publish workflow open a pull request that bumps `ecr_image_tag` instead of requiring a manual edit.
- Retire baseline entries that are hardening gaps rather than cost decisions, starting with ALB access logs, WAF logging and VPC flow logs.
- Add Multi-AZ RDS, longer backup retention, and a final snapshot path for production-like use.
- Give each environment its own AWS account, so `staging` and `dev` no longer share the resource names App Two and App Three discover.
- Add automated integration tests against the ALB endpoints after deployment.
- Add WAF logging, ALB access logs, and deletion protection for internet-facing production use.

---

## Author

**Sherr31**

- GitHub: [github.com/Sherr31](https://github.com/Sherr31)
- Repository: [github.com/Sherr31/terraform-aws-modular](https://github.com/Sherr31/terraform-aws-modular)

---

## Project Summary

`terraform-aws-modular` provisions a four-application AWS environment entirely with Terraform, using eighteen reusable modules to build a shared VPC and Application Load Balancer — with optional ACM-issued TLS, Route 53 and a WAF — in one stack, an Auto Scaling Group with private RDS PostgreSQL, managed secrets, S3, and ECR in another, and an ECS Fargate service attached to the same ingress in a third. All three Flask applications run as non-root Gunicorn containers on port 5000, receive immutable commit-tagged images from ECR, and are reachable through path-based ALB routing. GitHub Actions handles formatting, validation, Checkov scanning, pull-request and mainline plans, SHA-tagged image publishing, and a manually approved deploy/destroy workflow that authenticates through OIDC and applies a reviewed saved plan against S3 remote state with native locking. The project demonstrates modular infrastructure design, secure credential handling, gated CI/CD, and operating a dependent multi-stack AWS deployment end to end.
