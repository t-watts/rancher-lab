# Configure the AWS provider for the Rancher lab.
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = "rancher-lab"
      ManagedBy = "Terraform"
    }
  }
}
