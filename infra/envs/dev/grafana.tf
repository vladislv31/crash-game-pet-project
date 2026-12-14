# Prometheus and Grafana on their own server (ADR-0014): they outlive load tests and keep watching when the game server is busy.
resource "aws_security_group" "monitoring" {
  name        = "crash-game-dev-monitoring"
  description = "Grafana for the allowed address and annotations from the load server"
  vpc_id      = aws_vpc.main.id
}

resource "aws_vpc_security_group_egress_rule" "monitoring_all" {
  security_group_id = aws_security_group.monitoring.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

resource "aws_vpc_security_group_ingress_rule" "grafana" {
  security_group_id = aws_security_group.monitoring.id
  cidr_ipv4         = var.allowed_cidr
  ip_protocol       = "tcp"
  from_port         = 3001
  to_port           = 3001
}

# The load generator marks its runs on the Grafana dashboards (ADR-0008).
resource "aws_vpc_security_group_ingress_rule" "grafana_from_load" {
  security_group_id            = aws_security_group.monitoring.id
  referenced_security_group_id = aws_security_group.load.id
  ip_protocol                  = "tcp"
  from_port                    = 3001
  to_port                      = 3001
}

resource "aws_vpc_security_group_ingress_rule" "game_metrics" {
  security_group_id            = aws_security_group.server.id
  referenced_security_group_id = aws_security_group.monitoring.id
  ip_protocol                  = "tcp"
  from_port                    = 3000
  to_port                      = 3000
}

resource "aws_vpc_security_group_ingress_rule" "load_metrics" {
  security_group_id            = aws_security_group.load.id
  referenced_security_group_id = aws_security_group.monitoring.id
  ip_protocol                  = "tcp"
  from_port                    = 3100
  to_port                      = 3100
}

resource "aws_iam_role" "monitoring" {
  name = "crash-game-dev-monitoring"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "monitoring_ssm" {
  role       = aws_iam_role.monitoring.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy" "monitoring" {
  name = "monitoring"
  role = aws_iam_role.monitoring.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # Prometheus finds the servers by their Name tag.
        Sid      = "DiscoverServers"
        Effect   = "Allow"
        Action   = "ec2:DescribeInstances"
        Resource = "*"
      },
      {
        Sid      = "SendAlerts"
        Effect   = "Allow"
        Action   = "sns:Publish"
        Resource = aws_sns_topic.alerts.arn
      },
      {
        Sid      = "WriteLogs"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.app.arn}:*"
      },
    ]
  })
}

resource "aws_iam_instance_profile" "monitoring" {
  name = "crash-game-dev-monitoring"
  role = aws_iam_role.monitoring.name
}

resource "aws_instance" "monitoring" {
  ami           = data.aws_ssm_parameter.ubuntu.insecure_value
  instance_type = "t4g.small"
  # eu-central-1a ran out of t4g.small on 2026-12-14.
  subnet_id              = aws_subnet.public_b.id
  vpc_security_group_ids = [aws_security_group.monitoring.id]
  iam_instance_profile   = aws_iam_instance_profile.monitoring.name

  user_data                   = file("${path.module}/user-data.sh")
  user_data_replace_on_change = true

  metadata_options {
    http_tokens = "required"
    # Unlike the other servers, the containers here need the role: Prometheus to find targets, Grafana to publish alerts.
    http_put_response_hop_limit = 2
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 16
    encrypted   = true
  }

  tags = {
    Name = "crash-game-dev-monitoring"
  }

  depends_on = [aws_route_table_association.public_b, aws_vpc_security_group_egress_rule.monitoring_all]

  lifecycle {
    ignore_changes = [ami]
  }
}
