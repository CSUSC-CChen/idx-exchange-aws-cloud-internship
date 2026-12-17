# The Week 7 Properties table, keyed on L_ListingID.
# imports.tf brings the existing table under Terraform. If the table no longer
# exists, delete that import block and Terraform creates it fresh.
resource "aws_dynamodb_table" "properties" {
  name         = "Properties"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "L_ListingID"

  attribute {
    name = "L_ListingID"
    type = "S"
  }

  point_in_time_recovery {
    enabled = true
  }
}

# Container images. Created by CLI in Week 9, imported in imports.tf.
resource "aws_ecr_repository" "property_api" {
  name                 = "property-api"
  image_tag_mutability = "MUTABLE"
  # Lets terraform destroy remove the repo even with images in it
  force_delete = true

  image_scanning_configuration {
    scan_on_push = true
  }
}

resource "aws_ecr_lifecycle_policy" "property_api" {
  repository = aws_ecr_repository.property_api.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the 10 newest images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}
