# PropertyLite Week 12: build steps

Choices: DynamoDB for the data store, and ECS built-in blue/green plus an AZ-failure drill as the two depth items.

Rough time: core deploy 4 to 5 hours, each drill about 1 hour. Shot numbers like (shot 3) match the video shot list (`shot-list-and-narration.md`, attached in the app).

Run everything from WSL Ubuntu in the repo folder unless a step says otherwise. AWS prints times in UTC.

## What is on this branch

Everything is on the `week-12-capstone` branch. Main is unchanged until you merge.

| File | What changed |
|---|---|
| `week-12/*.tf` | New. One Terraform config for the whole stack |
| `week-12/imports.tf` | Adopts the ECR repo, the Properties table and the deploy role from earlier weeks |
| `week-12/seed_properties.py` | Loads the CSV rows into DynamoDB |
| `week-12/terraform.tfvars.example` | Copy to `terraform.tfvars` and add your alert email |
| `week-12/README.md`, `week-12/dr-runbook.md` | Write-up templates with blanks for your measurements |
| `propertylite/app.py` | Reads DynamoDB when `TABLE_NAME` is set, CSV otherwise. Health version 1.2 |
| `propertylite/requirements.txt` | Adds gunicorn and boto3 |
| `propertylite/Dockerfile` | Runs gunicorn instead of the Flask dev server |
| `.github/workflows/deploy.yml` | Also pushes a git-SHA image tag. Same deploy command |

## Step 0. Check the starting point (15 min)

```bash
aws --version            # needs AWS CLI v2; update it if step 9's commands are missing
terraform version        # needs 1.5 or newer for import blocks
aws sts get-caller-identity
```

Old stacks would clash with the new names (cluster, service, log group) or keep costing money. In each folder that had Terraform:

```bash
cd week-09 && terraform state list ; cd ..
cd week-08 && terraform state list ; cd ..
```

If either lists anything, run `terraform destroy` in that folder first and read the plan before typing yes.

Check the three things `imports.tf` adopts:

```bash
aws ecr describe-images --repository-name property-api --query 'imageDetails[].imageTags'
aws dynamodb describe-table --table-name Properties --query 'Table.KeySchema'
aws iam get-role --role-name github-actions-deploy-role --query 'Role.Path'
```

- **ECR:** should list a `latest` image. If the repo is missing, delete its block in `imports.tf`.
- **Properties table:** if it says ResourceNotFoundException, delete its block in `imports.tf` and Terraform creates the table.
- **Deploy role:** the path should be `"/"`. If the role is missing, delete its block and Terraform creates it.

## Step 1. Get the branch (5 min)

```bash
git fetch origin
git checkout week-12-capstone
cp week-12/terraform.tfvars.example week-12/terraform.tfvars
nano week-12/terraform.tfvars    # put your email in
```

Don't merge into main yet. The pipeline only runs on pushes to main, and the service doesn't exist until step 2.

## Step 2. Terraform apply (30 to 45 min, NAT gateways are slow)

```bash
cd week-12
terraform init
terraform plan -out=tfplan
```

Read the plan before applying (shot 2). It should show 3 to import, a few dozen to add, a few to change, and **0 to destroy**. Stop and send me the output if it says anything must be destroyed or replaced, above all the deploy role.

```bash
terraform apply tfplan
terraform output          # note alb_url (shot 3)
```

If apply fails on `deployment_circuit_breaker` for the blue/green service, delete that block in `ecs.tf` and apply again.

## Step 3. Confirm the alert email (2 min)

AWS sends "AWS Notification - Subscription Confirmation" to the email in tfvars. Click Confirm subscription, or alarms send nothing. You may get one ALARM email from `property-api-healthy-hosts-low` right after apply, before the tasks register. It turns OK on its own.

## Step 4. Load the listings into DynamoDB (5 min)

From the repo root, in a virtual environment with boto3:

```bash
python3 -m venv .venv && source .venv/bin/activate && pip install boto3
python3 week-12/seed_properties.py      # should say: Wrote 3 items to Properties
```

## Step 5. Check the stack is serving (15 min)

```bash
ALB=$(terraform -chdir=week-12 output -raw alb_url)
curl -s $ALB/health
```

It still says version 1.1, because ECS is running the old `latest` image from Week 10. That is expected.

Console screenshots now: VPC subnets and NAT gateways (shot 4), the ECS service with 2 tasks in 2 AZs (shot 5), the target group with 2 healthy targets (shot 6).

## Step 6. Deploy the new app through the pipeline (20 min)

Now that the service exists, merge the branch into main:

```bash
git checkout main
git merge week-12-capstone
git push
```

The push starts the Actions run (shot 10). In ECS, open the service's Deployments tab to watch green come up and traffic move (shot 11). This is your first blue/green deployment.

When it finishes:

```bash
curl -s $ALB/health                          # version 1.2
curl -s "$ALB/properties?city=Sacramento"    # shot 7
curl -s $ALB/properties/R100234
```

Proof it reads DynamoDB and not the CSV: DynamoDB drops trailing zeros, so `LM_Dec_3` shows `"2"` where the CSV gave `"2.0"`. Same thing you noticed in Week 7.

DynamoDB Explore items view of the Properties table is shot 8.

## Step 7. Monitoring and a little load (20 min)

Open the `property-api-capstone` dashboard (shot 12). For something on the graphs, run light traffic for a few minutes:

```bash
for i in $(seq 1 600); do curl -s -o /dev/null "$ALB/properties?city=Fresno"; done
```

If you want the alarm to fire like Week 11, rerun your Week 6 load test against `$ALB`. Auto scaling may add tasks at 60% CPU, which is worth a screenshot too. Alarm state and email are shot 13.

**This is everything the video needs.** The drills can come later, before Dec 20.

## Step 8. Start a traffic log for the drills

Run this in a second terminal during both drills. It writes one line per second.

```bash
ALB=$(terraform -chdir=week-12 output -raw alb_url)
while true; do echo "$(date -u +%T) $(curl -s -m 2 -w ' %{http_code}' $ALB/health)"; sleep 1; done | tee drill.log
```

Count failed requests afterwards with `grep -vc ' 200$' drill.log`.

## Step 9. Depth drill A: blue/green deploy and rollback (1 hour)

**Deploy:**
1. In `propertylite/app.py`, change the health version to `"1.3"`, commit and push. Write down the push time.
2. Watch the traffic log. Note the time of the first `1.3` line and the last `1.2` line, and count non-200 lines.
3. Screenshot the Deployments tab showing the bake time (shot 14).

**Rollback during bake time:**
1. Change the version to `"1.4"` and push again.
2. Once the log shows `1.4`, while the 5-minute bake is still running:

```bash
aws ecs list-service-deployments --cluster training-cluster --service property-api-service \
  --status IN_PROGRESS --query 'serviceDeployments[0].serviceDeploymentArn' --output text
aws ecs stop-service-deployment --service-deployment-arn <ARN from above> --stop-type ROLLBACK
```

3. Note how many seconds until the log shows `1.3` again, and whether any request failed.

Fill the numbers into the blue/green section of `week-12/README.md`.

## Step 10. Depth drill B: losing the tasks in one AZ (1 hour)

This drill stops every task in us-east-1a, which is what an AZ outage looks like to the service.

```bash
aws ecs list-tasks --cluster training-cluster --service-name property-api-service --query taskArns --output text \
  | xargs aws ecs describe-tasks --cluster training-cluster --query 'tasks[].[availabilityZone,taskArn]' --output text --tasks
```

Stop the us-east-1a task(s) and note the time:

```bash
aws ecs stop-task --cluster training-cluster --task <taskArn in us-east-1a> --reason "AZ failure drill"
```

Measure:
- **Failed requests:** non-200 lines in `drill.log` (the goal is 0, since the us-east-1b task keeps serving)
- **RTO:** time until the target group shows 2 healthy targets again. The `property-api-healthy-hosts-low` alarm going to ALARM and back to OK gives you both timestamps by email
- **RPO:** 0 for the data, because DynamoDB keeps copies across AZs. Point-in-time recovery covers bad writes

Screenshot the healthy targets graph dropping and recovering (shot 15). Fill in `week-12/dr-runbook.md`.

## Step 11. Wrap up (1 hour)

- **Cost:** Cost Explorer for the capstone days (shot 16). NAT gateways are most of it, about $2.20 a day for the two
- **README:** fill in `week-12/README.md`, tick Week 12 in the main README, and replace the Capstone "TBD"
- **Practice exams:** add your SAA-C03 scores to the README
- **Teardown:** `cd week-12 && terraform destroy` (shot 17). It also deletes the ECR repo and the Properties table, so take your screenshots first

The OIDC deploy role is now in Terraform too, so destroy removes it. Run `terraform apply` again any time to rebuild everything.
