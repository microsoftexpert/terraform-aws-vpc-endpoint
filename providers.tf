terraform {
 required_version = ">= 1.12.0"

 required_providers {
 aws = {
 source = "hashicorp/aws"
 version = ">= 6.0, < 7.0"
 }
 }
}

###############################################################################
# Region / provider wiring (read before use)
#
# This module does NOT declare a `region` variable (region model) and does
# NOT hard-code a provider. The VPC endpoint, its subnet / route-table /
# security-group associations and its optional access policy are all created
# with the single inherited `aws` provider, so the *caller* decides the Region
# by choosing which provider configuration to pass into the `aws` slot.
#
# A VPC endpoint is a REGIONAL, VPC-scoped resource: it must be created in the
# same Region as the VPC, subnets, route tables and security groups it wires
# into, and the target `service_name` must be offered in that Region. Wire
# `vpc_id`, `subnet_ids` and `route_table_ids` from a tf_mod_aws_vpc call, and
# `security_group_ids` from a tf_mod_aws_security_group call, all made against
# the same provider / Region as this module.
#
# module "s3_endpoint" {
# source = "git::https://github.com/microsoftexpert/tf_mod_aws_vpc_endpoint?ref=v1.0.0"
# # inherits the default `aws` provider (whatever Region it points at)
# vpc_id = module.vpc.vpc_id
# service_name = "com.amazonaws.us-east-1.s3"
# vpc_endpoint_type = "Gateway"
# route_table_ids = { private = module.vpc.private_route_table_id }
#...
# }
#
# This module is NOT a us-east-1 global-service module (unlike CloudFront /
# WAFv2-CLOUDFRONT / ACM-for-CloudFront), so it declares no provider alias.
# Provider credentials, default_tags and assume_role all live in the caller's
# provider block — never in this module.
###############################################################################
