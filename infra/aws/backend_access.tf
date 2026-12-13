resource "aws_iam_user" "backend" {
  name          = "cloud-photo-gallery-backend"
  force_destroy = true
}

resource "aws_iam_user_policy" "backend" {
  name = "cloud-photo-gallery-backend-policy"
  user = aws_iam_user.backend.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:GetObject",
          "s3:DeleteObject"
        ]
        Resource = "${aws_s3_bucket.photos.arn}/uploads/*"
      },
      {
        Effect = "Allow"
        Action = [
          "dynamodb:PutItem",
          "dynamodb:GetItem",
          "dynamodb:Query",
          "dynamodb:DeleteItem"
        ]
        Resource = aws_dynamodb_table.photos.arn
      }
    ]
  })
}
