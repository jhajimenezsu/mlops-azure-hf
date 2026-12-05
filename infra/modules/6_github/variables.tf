variable "github_owner" { type = string }
variable "github_repo" { type = string }
variable "app_name" { type = string }

# Numeric GitHub IDs. When both are set, the OIDC subject uses GitHub's
# immutable format repo:owner@ownerId/repo@repoId:..., which newer repositories
# present; otherwise the classic repo:owner/repo:... format is used.
variable "github_owner_id" {
  type    = number
  default = null
}

variable "github_repo_id" {
  type    = number
  default = null
}
variable "resource_group_id" { type = string }

variable "branch" {
  type    = string
  default = "main"
}

variable "role_name" {
  type    = string
  default = "Contributor"
}
