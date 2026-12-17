# DR runbook: losing one Availability Zone

## What happens

PropertyLite runs one Fargate task in each of us-east-1a and us-east-1b. If one AZ goes down:

- The ALB marks the targets in that AZ unhealthy and sends all traffic to the other AZ
- ECS starts replacement tasks to get back to 2. It places them wherever there is capacity
- The other AZ keeps its own NAT gateway, so new tasks can still pull images and write logs
- DynamoDB is a regional service with copies in several AZs, so no data is lost

## Targets

| | Target | Measured in the drill |
|---|---|---|
| RTO (back to 2 healthy targets) | 5 minutes | 29 s |
| RPO (data lost) | 0 | 0 |
| Failed requests | 0 | 0 |

## How I tested it

Stopped every task in us-east-1a with `aws ecs stop-task` while a loop sent one request per second to `/health`. Logged each response and timed recovery with the `property-api-healthy-hosts-low` alarm emails.

What the drill does not cover: it removes the tasks, not the AZ's network. In a real outage, ECS might take longer to find capacity.

## What to check during a real outage

1. Dashboard: healthy targets in blue plus green, and 5xx count
2. `aws ecs describe-services --cluster training-cluster --services property-api-service --query 'services[0].events[:5]'`
3. If tasks keep failing to start in the bad AZ, the service still serves from the other one. Raise the minimum in auto scaling to 3 so the healthy AZ carries the load

## Timeline from the drill (UTC)

| Event | Time |
|---|---|
| Stopped the us-east-1a task (target deregistered, draining) | 23:39:56 |
| ECS started a replacement task | 23:39:57 |
| Replacement registered in the target group | 23:40:16 |
| Service back at steady state | 23:40:25 |
| Alarm email: ALARM | 23:42 |
| Alarm email: OK | 23:43 |

Times come from the ECS service events. The alarm emails came about two minutes after ECS had already recovered, because CloudWatch metrics arrive with a short delay. So the RTO comes from the ECS events, and the alarm shows the alert path works. The us-east-1b task served every request in the meantime. ECS placed the replacement back in us-east-1a, since the drill stops the task but leaves the AZ itself working.
