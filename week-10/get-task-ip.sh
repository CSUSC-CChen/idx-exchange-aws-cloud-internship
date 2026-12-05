#!/bin/bash
TASK_ARN=$(aws ecs list-tasks --cluster training-cluster --query "taskArns[0]" --output text)
ENI_ID=$(aws ecs describe-tasks --cluster training-cluster --tasks $TASK_ARN \
  --query "tasks[0].attachments[0].details[?name=='networkInterfaceId'].value" --output text)
aws ec2 describe-network-interfaces --network-interface-ids $ENI_ID \
  --query "NetworkInterfaces[0].Association.PublicIp" --output text
