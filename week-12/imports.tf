# Things that already exist from earlier weeks. Terraform adopts them on the
# first apply instead of failing with "already exists".
# Run the checks in BUILD-STEPS.md step 2 first. Delete a block if that
# resource no longer exists in your account.

import {
  to = aws_ecr_repository.property_api
  id = "property-api"
}

import {
  to = aws_dynamodb_table.properties
  id = "Properties"
}

import {
  to = aws_iam_role.github_deploy
  id = "github-actions-deploy-role"
}
