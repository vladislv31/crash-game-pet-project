resource "aws_cloudwatch_log_group" "app" {
  name              = "/crash-game/dev"
  retention_in_days = 7
}

# Docker on the server writes the container logs with the instance role.
resource "aws_iam_role_policy" "server_logs" {
  name = "write-logs"
  role = aws_iam_role.server.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = "${aws_cloudwatch_log_group.app.arn}:*"
    }]
  })
}

resource "aws_cloudwatch_log_metric_filter" "errors" {
  name           = "crash-game-dev-errors"
  log_group_name = aws_cloudwatch_log_group.app.name
  pattern        = "{ $.level = \"error\" }"

  metric_transformation {
    namespace = "CrashGame"
    name      = "ErrorLogs"
    value     = "1"
  }
}

resource "aws_sns_topic" "alerts" {
  name = "crash-game-dev-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_cloudwatch_metric_alarm" "errors" {
  alarm_name          = "crash-game-dev-errors"
  alarm_description   = "An application logged an error"
  namespace           = "CrashGame"
  metric_name         = "ErrorLogs"
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = 1
  # No error lines means no data points, which is the healthy state.
  treat_missing_data = "notBreaching"
  alarm_actions      = [aws_sns_topic.alerts.arn]
}
