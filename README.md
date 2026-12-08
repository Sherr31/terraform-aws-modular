# Terraform AWS Modular

> **A Terraform and GitHub Actions project that deploys four AWS demo applications using 18 reusable Terraform modules.**
>
> - **Purpose:** demonstrate reusable infrastructure, CI/CD, container deployment, shared ingress, and event-driven processing.
> - **Apps:** three HTTP applications behind one Application Load Balancer, plus one S3 → SQS → Lambda → DynamoDB pipeline.
> - **Region:** `us-east-1`.
> - **Infrastructure:** Terraform `>= 1.10`; CI uses Terraform `1.17.1`.
> - **Deployment:** GitHub Actions with GitHub OIDC; no long-lived AWS credentials in workflows.

[![Terraform CI](https://github.com/Sherr31/terraform-aws-modular/actions/workflows/terraform-ci.yml/badge.svg?branch=main)](https://github.com/Sherr31/terraform-aws-modular/actions/workflows/terraform-ci.yml)
[![Terraform Plan](https://github.com/Sherr31/terraform-aws-modular/actions/workflows/terraform-plan.yml/badge.svg?branch=main)](https://github.com/Sherr31/terraform-aws-modular/actions/workflows/terraform-plan.yml)
[![Build and Push Docker Images](https://github.com/Sherr31/terraform-aws-modular/actions/workflows/docker-publish.yml/badge.svg?branch=main)](https://github.com/Sherr31/terraform-aws-modular/actions/workflows/docker-publish.yml)

## Architecture

```mermaid
flowchart LR
    Browser([Browser]) --> ALB

    subgraph Shared["Shared network · us-east-1"]
        subgraph VPC["app-one-vpc · two public and two private subnets"]
            ALB["Internet-facing ALB<br/>app-one-alb"]
            TG1["App One target group"]
            TG2["App Two target group"]
            TG3["App Three target group"]
            EC2["App One<br/>EC2"]
            ASG["App Two<br/>Auto Scaling Group"]
            ECS["App Three<br/>ECS Fargate"]
            RDS[("App Two<br/>private PostgreSQL")]

            ALB -->|default route| TG1 --> EC2
            ALB -->|/app-two/*| TG2 --> ASG
            ALB -->|/app-three/*| TG3 --> ECS
            ASG --> RDS
        end
        ECR1[("ECR app-one")] -. image .-> EC2
        ECR2[("ECR app-two")] -. image .-> ASG
        ECR3[("ECR app-three")] -. image .-> ECS
        Secrets["Secrets Manager"] -. DB credentials .-> ASG
    end

    subgraph Pipeline["App Four · independent event pipeline"]
        S3["S3 landing bucket"] -->|object-created event| SQS["SQS app-four-events"]
        SQS -->|poll| Lambda["Lambda app-four"]
        Lambda -->|write record| DDB[("DynamoDB app-four-records")]
        SQS -->|failed after retries| DLQ["SQS app-four-events-dlq"]
        DLQ --> Alarm["CloudWatch alarm"]
        Alarm --> SNS["SNS app-four-alarms"]
        Lambda --> Logs["CloudWatch Logs"]
    end

    subgraph Delivery["GitHub Actions"]
        CI["Terraform CI + app tests"]
        Publish["Build and push SHA-tagged images"]
        Plan["Plan selected app"]
        Approve["Production approval"]
        Apply["Apply reviewed plan"]
        Plan --> Approve --> Apply
    end
```

- App One creates the shared VPC, ALB, and its own EC2 service.
- App Two and App Three discover that network and add their own target groups and ALB path rules.
- App Four is independent of the VPC and has no web URL or ALB route.
- Terraform and application changes are validated by GitHub Actions; production changes use a reviewed plan and approval.

## Applications and URLs

| App | What it demonstrates | Live endpoint |
| --- | --- | --- |
| **App One** | Flask dashboard on a standalone EC2 instance | [Dashboard](http://app-one-alb-764639509.us-east-1.elb.amazonaws.com/app-one/ui/) · [Health](http://app-one-alb-764639509.us-east-1.elb.amazonaws.com/app-one/health) |
| **App Two** | Flask dashboard on an Auto Scaling Group, connected to private PostgreSQL | [Dashboard](http://app-one-alb-764639509.us-east-1.elb.amazonaws.com/app-two/ui/) · [Health](http://app-one-alb-764639509.us-east-1.elb.amazonaws.com/app-two/health) · [Database check](http://app-one-alb-764639509.us-east-1.elb.amazonaws.com/app-two/db-health) |
| **App Three** | JSON service on ECS Fargate behind the shared ALB | [App response](http://app-one-alb-764639509.us-east-1.elb.amazonaws.com/app-three/) · [Health](http://app-one-alb-764639509.us-east-1.elb.amazonaws.com/app-three/health) |
| **App Four** | Object processing pipeline: S3 → SQS → Lambda → DynamoDB | No browser endpoint; verify the resulting DynamoDB record |

- These HTTP routes were checked and returned `200` during documentation work.
- If the ALB DNS name changes, copy its current value from **EC2 → Load Balancers → `app-one-alb`** and update the links.
- HTTPS and a custom DNS name are optional; the URLs above use the current ALB DNS name over HTTP.

## AWS Resources by Application

- **Shared networking — App One**
  - VPC, two public subnets, two private subnets, route tables, and an internet gateway.
  - Application Load Balancer, listeners, target group, and security groups.
  - ECR repository, EC2 instance, IAM instance role, S3 bucket, and Systems Manager access.
- **App Two**
  - Auto Scaling Group, launch template, EC2 instances, ECR repository, and ALB target group/rule.
  - Private PostgreSQL RDS instance, managed credentials in Secrets Manager, security groups, S3 bucket, and CloudWatch/SNS alarms.
- **App Three**
  - ECS cluster, Fargate service/task, ECR repository, CloudWatch log group, security group, and ALB target group/rule.
- **App Four**
  - S3 landing bucket and object-created notification, SQS event queue and DLQ, Lambda function and execution role, DynamoDB table, CloudWatch logs/alarms, and SNS topic.
- **Shared platform**
  - Five GitHub Actions workflows, GitHub OIDC roles, and an S3 Terraform state backend with native state locking.

## Terraform Modules

- The repository has **18 reusable modules** under [`modules/`](modules/).
- **Networking and ingress:** `vpc`, `security-group`, `alb`, `acm`, `route53`, `waf`.
- **Compute and identity:** `ec2`, `autoscale`, `ecs-service`, `lambda`, `iam-role`, `app-role`, `iam-policy`.
- **Storage and data:** `s3`, `ecr`, `rds`, `sqs`, `dynamodb`.
- Application roots live under [`apps/`](apps/); [`bootstrap/`](bootstrap/) manages the Terraform state bucket and shared bootstrap resources.

## Workflows

- [`terraform-ci.yml`](.github/workflows/terraform-ci.yml) — format, discover Terraform directories, validate, and run Checkov.
- [`app-tests.yml`](.github/workflows/app-tests.yml) — discover the applications and run their Python tests.
- [`terraform-plan.yml`](.github/workflows/terraform-plan.yml) — create plans for the application roots.
- [`docker-publish.yml`](.github/workflows/docker-publish.yml) — build and push changed app images to ECR using commit-SHA tags.
- [`terraform-deploy.yml`](.github/workflows/terraform-deploy.yml) — manually plan, request production approval, and apply or destroy the selected stack.

### Deployment order

- **App One:** bootstrap its ECR repository, publish an image, then deploy; it creates the shared VPC and ALB.
- **App Two and App Three:** publish their images and deploy after App One, because they attach to its VPC and ALB.
- **App Four:** deploy independently; it needs no image, VPC, or ALB.
- Set the deploy workflow confirmation to `yes` only when ready to apply the reviewed plan.
- App Four’s Lambda ZIP is carried from the plan job to the apply job as a workflow artifact.

## Screenshots

- Screenshots document the AWS Console, deployed apps, and GitHub Actions runs. Console values such as account IDs, public IPs, ARNs, and database endpoints may be visible; redact them before sharing publicly.

### Network and ingress

- ![VPC resource details and resource map](docs/app-one-vpc-resource-map.png)
  - The shared App One VPC, subnets, route tables, and internet gateway.
- ![Subnet list](docs/app-one-subnets.png)
  - Public and private subnets across the project’s Availability Zones.
- ![Route table details](docs/app-one-route-tables.png)
  - Public and private route-table associations.
- ![Internet gateway](docs/app-one-internet-gateway.png)
  - The internet gateway attached to the shared VPC.
- ![Security groups](docs/application-security-groups.png)
  - Application, database, task, and ALB security groups.
- ![Load balancer target groups](docs/shared-alb-target-groups.png)
  - Target groups associated with the shared load balancer.

### Compute, identity, and storage

- ![EC2 instances](docs/app-one-two-ec2-instances.png)
  - App One’s EC2 instance and App Two’s running Auto Scaling instance.
- ![App Two Auto Scaling Group](docs/app-two-auto-scaling-group.png)
  - Desired capacity, scaling limits, launch template, and subnet placement.
- ![Systems Manager managed nodes](docs/systems-manager-managed-nodes.png)
  - EC2 instances registered as Systems Manager managed nodes.
- ![IAM roles](docs/iam-roles-overview.png)
  - Application execution roles and GitHub Actions OIDC roles.
- ![ECR repositories](docs/ecr-repositories-overview.png)
  - The App One, App Two, and App Three image repositories.
- ![S3 bucket inventory](docs/s3-buckets.png)
  - Account bucket inventory; project buckets are named with the application prefix.
- ![App Two PostgreSQL database](docs/app-two-postgres-database.png)
  - App Two’s private PostgreSQL instance; redact the endpoint and secret ARN before public sharing.

### App Four event pipeline

- ![App Four S3 object](docs/app-four-s3-test-object.png)
  - The uploaded test object in the App Four landing bucket.
- ![S3 event notification](docs/app-four-s3-event-notification.png)
  - The S3 object-created event notification with SQS as its destination.
- ![App Four Lambda and SQS trigger](docs/app-four-lambda-sqs-trigger.png)
  - The Lambda function overview and its SQS trigger.
- ![App Four SQS queues](docs/app-four-sqs-queues.png)
  - The event queue and dead-letter queue.
- ![DynamoDB tables](docs/app-four-dynamodb-tables.png)
  - The App Four records table and Terraform state-lock table.
- ![CloudWatch alarms](docs/cloudwatch-alarms.png)
  - App Four error and dead-letter-queue alarms alongside App Two alarms.
- ![CloudWatch App Four metrics](docs/app-four-lambda-metrics.png)
  - Lambda invocation, duration, error, and throttle metrics.
- ![CloudWatch overview](docs/cloudwatch-overview.png)
  - Service-level monitoring and recent alarms.
- ![SNS topics](docs/app-four-sns-topics.png)
  - The topics used for application alarm notifications.

### Live applications and GitHub Actions

- ![App One dashboard](docs/app-one-dashboard.png)
  - App One’s live dashboard through the shared ALB.
- ![App Two dashboard and database check](docs/app-two-dashboard.png)
  - App Two’s live dashboard and PostgreSQL connectivity status.
- ![App Three response](docs/app-three-json-response.png)
  - App Three’s JSON response from ECS Fargate.
- ![Terraform Infrastructure dispatch](docs/terraform-infra-workflow.png)
  - Manual inputs for selecting an application, environment, and infrastructure action.
- ![Successful Terraform Infrastructure run](docs/terraform-infra-workflow-run.png)
  - Successful validation, plan, approval, and apply jobs.
- ![Terraform plan workflow](docs/terraform-plan.png)
  - A successful plan matrix for all four application roots.
- ![Terraform CI workflow](docs/terraform-ci.png)
  - Formatting, Terraform validation, and Checkov results.
- ![Application test workflow](docs/application-tests-workflow.png)
  - Successful test jobs for all four applications.
- ![Docker image publishing workflow](docs/docker-image-publish-workflow.png)
  - Successful build and publish of the selected application image.

## Test the Deployments

- Check the HTTP applications:

  ```bash
  ALB_DNS=app-one-alb-764639509.us-east-1.elb.amazonaws.com
  curl -i "http://${ALB_DNS}/app-one/health"
  curl -i "http://${ALB_DNS}/app-two/health"
  curl -i "http://${ALB_DNS}/app-two/db-health"
  curl -i "http://${ALB_DNS}/app-three/health"
  ```

- Test App Four by uploading an object and checking DynamoDB after the asynchronous SQS/Lambda processing:

  ```bash
  aws s3 cp README.md \
    s3://terraform-aws-modular-app-four-055111817997/test/readme.md \
    --region us-east-1

  aws dynamodb scan \
    --table-name app-four-records \
    --region us-east-1
  ```

- If the item does not appear, inspect the Lambda log group `/aws/lambda/app-four` and the `app-four-events-dlq` queue.
- Run the App Four unit tests locally with `cd apps/app-four && pytest -q`.

## Repository Layout

```text
.
├── .github/workflows/  # Five CI, test, plan, deploy, and image-publish workflows
├── apps/
│   ├── app-one/        # EC2 + shared VPC/ALB
│   ├── app-two/        # Auto Scaling + PostgreSQL
│   ├── app-three/      # ECS Fargate
│   └── app-four/       # S3 → SQS → Lambda → DynamoDB
├── bootstrap/          # Terraform state bucket and shared bootstrap resources
├── docs/               # Architecture and deployment screenshots
├── iam/                # OIDC trust and deployment policies
└── modules/            # 18 reusable Terraform modules
```

## Requirements and Cost

- **Tools:** Terraform `>= 1.10`, AWS CLI v2, and Docker for local image builds.
- **Access:** an AWS account, or the configured GitHub OIDC roles and deployment environments.
- **Cost:** deployed EC2, RDS, ECS, ALB, and monitoring resources can incur charges; review the AWS billing console and destroy stacks when no longer needed.
- **Safety:** do not publish secret values, credentials, Terraform state, or unredacted sensitive console details.
