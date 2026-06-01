resource "aws_lambda_function" "sensor_catalog_updater" {

  function_name = "sensor-catalog-updater"

  filename         = "${path.root}/lambda/sensor_catalog_updater.zip"
  source_code_hash = filebase64sha256("${path.root}/lambda/sensor_catalog_updater.zip")

  runtime = "python3.12"
  handler = "lambda_function.lambda_handler"

  role = var.lab_role_arn

  environment {
    variables = {
      SENSORS_TABLE = var.sensors_table_name
    }
  }
}

resource "aws_lambda_event_source_mapping" "sensor_stream" {

  event_source_arn = var.sensor_stream_arn

  function_name = aws_lambda_function.sensor_catalog_updater.arn

  starting_position = "LATEST"

  batch_size = 1
}

# Lambda para crear el catálogo de sensores en PostgreSQL
resource "aws_lambda_function" "history_ingestor" {

  function_name = "history-ingestor"

  filename = "${path.root}/lambda/history_ingestor.zip"

  source_code_hash = filebase64sha256(
    "${path.root}/lambda/history_ingestor.zip"
  )

  runtime = "python3.12"

  handler = "history_ingestor.lambda_handler"

  role = var.lab_role_arn

  timeout = 30

  environment {
    variables = {
      DB_HOST     = var.postgres_endpoint
      DB_NAME     = var.postgres_database
      DB_USER     = var.postgres_username
      DB_PASSWORD = var.postgres_password
    }
  }
}


resource "aws_lambda_permission" "allow_s3" {

  statement_id = "AllowExecutionFromS3"

  action = "lambda:InvokeFunction"

  function_name = aws_lambda_function.history_ingestor.function_name

  principal = "s3.amazonaws.com"

  source_arn = var.sensor_bucket_arn
}

resource "aws_s3_bucket_notification" "sensor_upload" {

  bucket = var.sensor_bucket_name

  lambda_function {

    lambda_function_arn = aws_lambda_function.history_ingestor.arn

    events = [
      "s3:ObjectCreated:*"
    ]
  }

  depends_on = [
    aws_lambda_permission.allow_s3
  ]
}