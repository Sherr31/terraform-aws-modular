# terraform-aws-modular

Modular AWS infrastructure for two demo applications sharing a VPC and an Application Load Balancer.

| Application | Compute | Image source | Extra services |
| --- | --- | --- | --- |
| App One | Standalone EC2 instance in a public subnet | ECR repository `app-one` | S3, ALB target group, SSM |
| App Two | Auto Scaling Group (public subnets of the App One VPC) | ECR repository `app-two` | RDS PostgreSQL, S3, SSM, Secrets Manager |

Region: `us-east-1`. Terraform: `1.17.1` (minimum `1.10.0`, required for S3 native state locking).

## Layout

```
apps/app-one        Root module: VPC, ALB, EC2, S3, ECR, IAM role/instance profile
apps/app-two        Root module: ASG, RDS, S3, ECR, shared-ALB listener rule
bootstrap           One-time S3 state bucket and GitHub OIDC lookups
modules/            Reusable modules: vpc, ec2, s3, iam-role, security-group,
                    alb, autoscale, ecr, rds
iam/                Trust and permission policy documents applied manually
.github/workflows/  CI, plan, deploy/destroy, and container publish pipelines
```

## Deployment order

1. `bootstrap` (already applied in this account; it creates the state bucket and
   only reads the GitHub OIDC provider and role). Do not re-run it against an
   existing bucket unless you import the bucket first.
2. `apps/app-one` – creates the VPC, ALB, and the EC2 instance. App Two discovers
   these resources through data sources, so App One must exist first.
3. Publish images with the **Build and Push Docker Images** workflow (pushes
   `app-one:<commit-sha>` and `app-two:<commit-sha>`). ECR repositories use
   immutable tags, so no `latest` tag is produced.
4. Set `ecr_image_tag` in `apps/app-one/variables.tf` / `apps/app-two/variables.tf`
   (or with `-var`) to the SHA published in step 3, then run the
   **Terraform Infrastructure** workflow for the chosen app.

Destroy App Two before App One (`/app-two` routing and the ASG live in App Two,
but its VPC and ALB belong to App One).

## GitHub Actions IAM

Three roles are assumed through GitHub OIDC (no long-lived keys):

| Workflow | Role | Trust condition |
| --- | --- | --- |
| `terraform-plan.yml` | `github-actions-terraform-plan` | environment `terraform-deployment` |
| `terraform-deploy.yml` (plan) | `github-actions-terraform-plan` | environment `terraform-deployment` |
| `terraform-deploy.yml` (apply/destroy) | `github-actions-terraform-deploy` | environment `production` (approval gate) |
| `docker-publish.yml` | `github-actions-ecr-publisher` | branch `main` |

Trust documents in `iam/` accept both GitHub subject formats
(`repo:owner/repo:...` and the immutable-ID form
`repo:owner@id/repo@id:...`). Apply them with:

```bash
aws iam update-assume-role-policy \
  --role-name github-actions-terraform-plan \
  --policy-document file://iam/plan-trust.json
aws iam update-assume-role-policy \
  --role-name github-actions-terraform-deploy \
  --policy-document file://iam/deploy-trust.json
aws iam update-assume-role-policy \
  --role-name github-actions-ecr-publisher \
  --policy-document file://iam/ecr-publisher-trust.json
```

`iam/terraform-state-access.json` is the state-bucket policy required by the plan
and deploy roles (`apps/*` state objects plus `.tflock` objects). The deploy role
also needs permission to manage the resources defined in `apps/`; the plan role
needs read-only access to the same services.

### Application IAM role management

`PowerUserAccess` does not include `iam:*`, so the deploy role also needs
`iam/terraform-deploy-iam-policy.json`. It allows only the role and instance
profile names that the two apps create (`app-one-ec2-role`, `app-two-ecr-role`,
and their instance profiles), plus `iam:PassRole` to EC2 for those roles.

Committing this file does not change AWS. Create it in the account as an inline
policy on the deploy role (admin credentials required):

```bash
aws iam put-role-policy \
  --role-name github-actions-terraform-deploy \
  --policy-name AppInstanceRoleManagement \
  --policy-document file://iam/terraform-deploy-iam-policy.json
```

The older `AppTwoIAMPermissions` inline policy is narrower but no longer needed
once the new policy is attached. Remove it after a successful deploy of each
app:

```bash
aws iam delete-role-policy \
  --role-name github-actions-terraform-deploy \
  --policy-name AppTwoIAMPermissions
```

## State and locking

Each root module uses an S3 backend with `use_lockfile = true` (no DynamoDB
table). State is encrypted and the bucket blocks public access and non-TLS
requests. The bootstrap bucket has `prevent_destroy`.

## Health and routing

* ALB listener: HTTP/80. Default action forwards to the App One target group.
* `/app-two` and `/app-two/*` are forwarded to the App Two target group by a
  listener rule created in the App Two root module (priority 20).
* ALB health checks: `GET /health` on port 5000 for both target groups.
* App One listens on 5000 and allows inbound 5000 only from the ALB security
  group. Both apps also allow inbound 22 from `ssh_allowed_cidr` (default
  `0.0.0.0/0`; set it to your own address) and use `ssh_key_name` for the key
  pair. Leaving `ssh_key_name` null keeps SSM Session Manager as the only way in.

## Application containers

Both images run gunicorn as a non-root user with a Docker `HEALTHCHECK` against
`/health`. App Two reads `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, and
`DB_PASSWORD` from the environment; the instance user data retrieves the RDS
managed master password from Secrets Manager (the instance role has
`secretsmanager:GetSecretValue` only for that secret).

## Local checks

```bash
terraform fmt -check -recursive
for d in modules/* apps/* bootstrap; do
  (cd "$d" && terraform init -backend=false -input=false && terraform validate)
done
docker build -t app-one:local apps/app-one
docker run --rm -p 5000:5000 app-one:local
```

## Known limitations

* App Two depends on App One already being deployed (data sources for the VPC,
  subnets, ALB, and ALB security group).
* Deploying a new image requires updating `ecr_image_tag` and running the
  deploy workflow; image publication does not trigger a deployment.
* The instance user data pulls the image on boot. If the tag has not been
  published yet, the pull retries for about five minutes and then the instance
  fails the ELB health check and is replaced.
* RDS is single-AZ `db.t3.micro` with one-day backup retention for cost reasons;
  `deletion_protection` and `skip_final_snapshot` default to destroy-friendly
  values for this dev environment.
* No HTTPS listener or custom domain is configured; HTTP only.
* S3 buckets use `force_destroy = false`; empty the bucket (and delete
  noncurrent versions) before destroying its stack.
