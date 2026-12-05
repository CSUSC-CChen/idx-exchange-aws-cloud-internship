# Week 11: Well-Architected Review of PropertyLite (pre-capstone)

## What I measured this week

- Setup: one ECS Fargate task (0.25 vCPU, 512 MB) in a public subnet, reached by its public IP on port 8080. No load balancer.
- Load test: ApacheBench, 50 concurrent connections against /properties. 50,000 requests in 193 seconds, about 260 requests per second, 0 failed.
- Latency: median 193 ms, 99th percentile 279 ms, slowest 2.2 s.
- CPU: rose to 99.7% (06:56 and 06:57 UTC). The alarm high-cpu-property-api went from OK to ALARM at 07:00:57 UTC and sent the SNS email. It went back to OK after the load stopped.

## Cost check

My account is on the AWS free plan, where credits cover the charges. Because of this, the Bills page and Cost Explorer show USD 0.00 for each service after credits, and the console does not show the dollar amount per service. The Billing home page shows about USD 0.40 of usage in October and USD 0.43 in November, almost all grouped under "Others". The Top trends panel still shows the percentage change per service from October to November, which tells me where real cost came from.

Top cost drivers:

1. EC2 - Other. This group covers NAT Gateway hours, EBS volumes and snapshots, and some data transfer. It dropped 98% from October to November. October had the Week 5 VPC with a NAT Gateway and the Week 6 Auto Scaling Group, which ran several EC2 instances with EBS volumes at once.
2. Relational Database Service. The Week 4 training-db instance cost money in October. It dropped 100% in November because I deleted it during cleanup.
3. Elastic Container Service (Fargate). The Week 9 to 11 tasks bill for vCPU and memory every second they run. The console places this inside "Others", so I could not see its amount, but it is the main resource that ran in November and December.

Lesson: even with credits, the hourly resources (NAT Gateway, RDS, running tasks) are what cost money, which is why I tear everything down at the end of each session.

## Review by pillar

### 1. Operational Excellence
- Gap: The task definition has no log configuration, so the container's output is not saved anywhere. If the app crashes, the only clue is the stopped reason in ECS.
- Fix: Add the awslogs log driver to the task definition and send logs to a CloudWatch log group, such as /ecs/property-api.

### 2. Security
- Gap: github-actions-deploy-role uses two broad managed policies, AmazonECS_FullAccess and AmazonEC2ContainerRegistryPowerUser. They allow far more than this pipeline needs.
- Fix: Replace them with one custom policy that only allows pushing to the property-api repository and updating property-api-service in training-cluster.

### 3. Reliability
- Gap: The service runs a single task in one Availability Zone with no load balancer. If that task or its zone fails, the app is down until ECS starts a new task. The public IP also changes after every deploy.
- Fix: Put an Application Load Balancer in front, run at least two tasks, and spread them across both Availability Zones. This is part of the Week 12 capstone.

### 4. Performance Efficiency
- Gap: The app runs on Flask's built-in development server (Werkzeug), which handles one request at a time. At about 260 requests per second, the 0.25 vCPU task hit 99.7% CPU and the slowest request took 2.2 s.
- Fix: Run the app with a production server such as gunicorn with several workers, then add ECS service auto scaling with a CPU target of about 50%.

### 5. Cost Optimization
- Gap: The NAT Gateway exists, but nothing uses it. The ECS task sits in a public subnet with its own public IP, so its traffic never goes through the NAT. I am paying for an unused resource every hour the stack is up.
- Fix: Set enable_nat_gateway = false while tasks run in public subnets. For the capstone, move tasks to private subnets behind the load balancer so the NAT Gateway does real work.

### 6. Sustainability
- Gap: The task runs on x86 even though the app is plain Python and does not need x86.
- Fix: Switch the task to ARM64 (Graviton) with runtime_platform in the task definition and build the image for linux/arm64. Graviton uses less energy for the same work and costs less on Fargate. Tearing down after each session, which I already do, also avoids idle resources.
