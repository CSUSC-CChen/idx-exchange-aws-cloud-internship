# Week 12: Capstone

PropertyLite runs on ECS Fargate behind an ALB, reads its listings from DynamoDB, and deploys through GitHub Actions with blue/green. Everything is in this one Terraform config. Nothing is clicked by hand.

**Walkthrough video:** made Dec 17, 2026 from this build's screenshots, with recorded narration, and submitted through the IDX form.

## Architecture

```mermaid
flowchart LR
    U[Client] -->|HTTP 80| ALB[ALB in public subnets<br/>us-east-1a and 1b]
    ALB -->|production rule<br/>blue or green| T1[Fargate task<br/>private subnet 1a]
    ALB --> T2[Fargate task<br/>private subnet 1b]
    T1 -->|gateway endpoint| D[(DynamoDB<br/>Properties)]
    T2 -->|gateway endpoint| D
    T1 -->|NAT 1a| ECR[ECR and CloudWatch Logs]
    T2 -->|NAT 1b| ECR
    GH[GitHub Actions<br/>OIDC role] -->|push image, update service| ECR
    CW[CloudWatch dashboard and alarms] -->|SNS email| E[Me]
```

## What changed since Week 11

| Week 11 review gap | Week 12 fix |
|---|---|
| Single task, no load balancer | ALB with 2 tasks in 2 AZs, auto scaling from 2 to 4 at 60% CPU |
| Flask dev server | gunicorn with 2 workers |
| Tasks in public subnets with public IPs | Private subnets, NAT gateway per AZ, only the ALB is public |
| App read a CSV baked into the image | App reads the Week 7 Properties table |
| Unused NAT | NAT now carries image pulls and logs |
| Deploy role and ECR made by hand | Both managed in Terraform |

## Setup

1. `cp terraform.tfvars.example terraform.tfvars` and add the alert email
2. `terraform init && terraform apply`
3. Confirm the SNS email
4. `python3 week-12/seed_properties.py` from the repo root
5. Push to main to deploy the app

## Teardown

`terraform destroy` in this folder. It removes everything, including the ECR repo and the Properties table.

## Depth item 1: Blue/green deployments

ECS built-in blue/green with two target groups. Green tasks start next to blue, the ALB rule moves traffic once green passes health checks, and blue stays up for a 5-minute bake time so a rollback is instant.

Drill on Dec 17, 2026, with a loop sending one request per second to `/health` (times in UTC).

| Measurement | Result |
|---|---|
| Push of 1.3 | 22:54:34 |
| Last 1.2 response | 22:57:04 |
| First 1.3 response | 22:57:06 |
| Push to first 1.3 response | 152 s (build, image push, green tasks healthy) |
| Gap between versions | 2 s, one request interval |
| Whole deployment, including 5-minute bake | 7 min 19 s |
| Failed requests during the deploy | 0 of 623 requests |
| 1.4 first served (rollback test) | 23:06:55 |
| Rollback command (`stop-service-deployment --stop-type ROLLBACK`) | 23:07:16 |
| Last 1.4 response | 23:07:34 |
| First 1.3 response after rollback | 23:07:35 |
| Rollback: stop command to 1.3 again | 19 s |
| Failed requests during the rollback | 0 |
| ECS deployment status | Rollback successful |

## Depth item 2: AZ failure drill

See `dr-runbook.md`.

| Measurement | Result |
|---|---|
| Failed requests while 1a was down | 0 |
| RTO (stop to steady state, 2 tasks serving) | 29 s |
| RPO | 0 (DynamoDB replicates across AZs) |

## Cost

| Item | Cost |
|---|---|
| December to date (Dec 1 to 17, includes earlier December weeks) | $5.10 |
| December forecast if the stack kept running | $11.25 |
| Paid by | AWS credits |

## Screenshots

`plan.png`, `apply-complete.png`, `vpc.png`, `ecs-service.png`, `target-group.png`, `actions-run.png`, `blue-green.png`, `dashboard.png`, `alarm.png`, `az-drill.png`, `billing-screenshot.png`, `destroy.png`
