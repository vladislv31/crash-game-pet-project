resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

resource "aws_iam_role" "deploy" {
  name = "crash-game-dev-deploy"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          # Only workflows on main. The numbers are GitHub's immutable owner and repository IDs.
          "token.actions.githubusercontent.com:sub" = "repo:vladislv31@57686414/crash-game-pet-project@1418812891:ref:refs/heads/main"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "deploy" {
  name = "deploy"
  role = aws_iam_role.deploy.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "PushImages"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:CompleteLayerUpload",
          "ecr:GetDownloadUrlForLayer",
          "ecr:InitiateLayerUpload",
          "ecr:PutImage",
          "ecr:UploadLayerPart",
        ]
        Resource = [for repository in aws_ecr_repository.app : repository.arn]
      },
      {
        Sid    = "RunCommandOnServer"
        Effect = "Allow"
        Action = "ssm:SendCommand"
        Resource = concat(
          [aws_instance.server.arn, aws_instance.monitoring.arn, "arn:aws:ssm:eu-central-1::document/AWS-RunShellScript"],
          aws_instance.load[*].arn,
        )
      },
      {
        # These actions do not support resource-level permissions.
        Sid    = "LoginAndLookups"
        Effect = "Allow"
        Action = [
          "ec2:DescribeInstances",
          "ecr:GetAuthorizationToken",
          "ssm:GetCommandInvocation",
        ]
        Resource = "*"
      },
    ]
  })
}
