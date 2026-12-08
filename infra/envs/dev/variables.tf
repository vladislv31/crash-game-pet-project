variable "allowed_cidr" {
  description = "The only address range that can open the game, e.g. 203.0.113.7/32. Set in the git-ignored terraform.tfvars."
  type        = string
}

variable "alert_email" {
  description = "Receives the alarm emails. Set in the git-ignored terraform.tfvars."
  type        = string
}
