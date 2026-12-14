# The load generator on its own server, so bots do not take CPU from the game they measure (ADR-0013).
resource "aws_security_group" "load" {
  name        = "crash-game-dev-load"
  description = "No inbound traffic except the test dashboard proxied by the game server"
  vpc_id      = aws_vpc.main.id
}

resource "aws_vpc_security_group_egress_rule" "load_all" {
  security_group_id = aws_security_group.load.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

# The bots talk to the game server directly, past nginx.
resource "aws_vpc_security_group_ingress_rule" "game_from_load" {
  security_group_id            = aws_security_group.server.id
  referenced_security_group_id = aws_security_group.load.id
  ip_protocol                  = "tcp"
  from_port                    = 3000
  to_port                      = 3000
}

# nginx on the game server proxies the test dashboard's /generator requests.
resource "aws_vpc_security_group_ingress_rule" "load_from_game" {
  security_group_id            = aws_security_group.load.id
  referenced_security_group_id = aws_security_group.server.id
  ip_protocol                  = "tcp"
  from_port                    = 3100
  to_port                      = 3100
}

resource "aws_instance" "load" {
  count = var.load_generator_enabled ? 1 : 0

  ami           = data.aws_ssm_parameter.ubuntu.insecure_value
  instance_type = "t4g.small"
  # eu-central-1a ran out of t4g.small on 2026-12-14; the bots add about a millisecond crossing zones.
  subnet_id              = aws_subnet.public_b.id
  vpc_security_group_ids = [aws_security_group.load.id]
  # Same needs as the game server: pull images, write logs, take commands through SSM.
  iam_instance_profile = aws_iam_instance_profile.server.name

  user_data                   = file("${path.module}/user-data.sh")
  user_data_replace_on_change = true

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 16
    encrypted   = true
  }

  tags = {
    Name = "crash-game-dev-load"
  }

  depends_on = [aws_route_table_association.public_b, aws_vpc_security_group_egress_rule.load_all]

  lifecycle {
    ignore_changes = [ami]
  }
}
