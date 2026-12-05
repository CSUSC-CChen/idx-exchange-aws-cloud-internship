# Week 10: CI/CD with GitHub Actions and OIDC

## Why OIDC is safer than storing AWS access keys as GitHub secrets

With access keys, I would create an IAM user, generate a key pair, and paste both values into GitHub secrets. Those keys never expire on their own. If they leak through a log, a fork, a compromised dependency, or a mistake in the workflow, anyone who has them can use my AWS account until I notice and delete them. I would also have to remember to rotate them by hand.

With OIDC, GitHub stores no AWS credentials at all. When the workflow runs, GitHub issues a signed token that says which repo and branch the run comes from. AWS checks that token against the OIDC provider I registered in IAM, then gives the workflow temporary credentials for github-actions-deploy-role. Those credentials expire after about an hour, so even if one leaked, it would stop working soon after.

The role's trust policy also limits who can use it. It only accepts tokens where the audience is sts.amazonaws.com and the subject matches my repo, idx-exchange-aws-cloud-internship. A workflow in any other repo cannot assume this role, even if it knows the role ARN.

I saw this check work for real. My first runs failed with "Not authorized to perform sts:AssumeRoleWithWebIdentity" even though the role, provider, and audience were all correct. I looked up the failed AssumeRoleWithWebIdentity events in CloudTrail and found that GitHub now sends the subject with numeric IDs added:

repo:CSUSC-CChen@173212024/idx-exchange-aws-cloud-internship@1377748763:ref:refs/heads/main

My trust policy only had the older pattern without the IDs, so AWS rejected the token. After I added the new pattern, the run succeeded. The IDs make the trust even tighter, because a different account or repo that later takes the same name would have different IDs and would still be rejected.

Finally, the role only has the permissions this pipeline needs for the lab: pushing images to ECR and updating the ECS service. Nothing in GitHub can be reused to log in to the console or to act as my admin user.
