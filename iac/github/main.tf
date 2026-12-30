# Branch protection of the app repo as code. See README.md in this folder.

terraform {
  required_version = ">= 1.7"
  required_providers {
    github = {
      source  = "integrations/github"
      version = "~> 6.0"
    }
  }
}

# The token comes from the GITHUB_TOKEN environment variable.
provider "github" {
  owner = "SeatSnap"
}

locals {
  repository = "seat-snap"
  devops     = "/ClauPan" # the provider wants a slash before user names
  pm         = "/TeoDoraA11"

  ci_checks = ["lint", "test", "contract", "build", "smoke"]

  branches = {
    dev = {
      approvals   = 1
      code_owners = true
      up_to_date  = true
      checks      = local.ci_checks
      who_merges  = [] # anyone with write access
    }
    # "Up to date" is off below: promotions are merge commits, so staging and master always have commits
    # that the branch before them does not have.
    staging = {
      approvals   = 1
      code_owners = false
      up_to_date  = false
      checks      = concat(local.ci_checks, ["validate-source"])
      who_merges  = [local.devops, local.pm]
    }
    master = {
      approvals   = 2
      code_owners = false
      up_to_date  = false
      checks      = concat(local.ci_checks, ["validate-source"])
      who_merges  = [local.devops, local.pm]
    }
  }
}

# The rules were first made by hand, so adopt them instead of creating duplicates.
import {
  for_each = local.branches
  to       = github_branch_protection.branch[each.key]
  id       = "${local.repository}:${each.key}"
}

resource "github_branch_protection" "branch" {
  for_each = local.branches

  repository_id = local.repository
  pattern       = each.key

  enforce_admins      = true
  allows_force_pushes = false
  allows_deletions    = false

  required_pull_request_reviews {
    required_approving_review_count = each.value.approvals
    require_code_owner_reviews      = each.value.code_owners
    dismiss_stale_reviews           = true
  }

  required_status_checks {
    strict   = each.value.up_to_date
    contexts = each.value.checks
  }

  dynamic "restrict_pushes" {
    for_each = length(each.value.who_merges) > 0 ? [1] : []
    content {
      push_allowances = each.value.who_merges
    }
  }
}
