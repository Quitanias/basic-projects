resource "aws_db_instance" "rds_instance" {
  allocated_storage         = var.allocated_storage
  db_name                   = var.db_name
  engine                    = var.engine
  engine_version            = var.engine_version
  instance_class            = var.instance_class
  parameter_group_name      = var.parameter_group_name
  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = var.replication_source_identifier != null ? "${var.db_name}-final-snapshot" : null
  username                  = var.db_username
  password_wo               = var.password_wo
  password_wo_version       = var.password_wo_version

  # Encryption at rest, Multi-AZ and automated minor upgrades are the three
  # settings whose absence shows up months later as an incident or an audit
  # finding, and none of them costs anything to declare up front.
  storage_encrypted         = true
  multi_az                  = true
  auto_minor_version_upgrade = true
  copy_tags_to_snapshot     = true

  performance_insights_enabled = true
  enabled_cloudwatch_logs_exports = ["error", "general", "slowquery"]

  iam_database_authentication_enabled = false
}
