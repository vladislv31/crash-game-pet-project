resource "aws_ecr_repository" "app" {
  for_each = toset(["game-server", "load-generator", "web"])

  name = "crash-game/${each.key}"
  # Lets terraform destroy remove the repositories together with their images.
  force_delete = true
}
