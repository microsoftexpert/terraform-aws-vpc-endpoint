###############################################################################
# Local derivations
###############################################################################

locals {
 # Only Interface endpoints honor private_dns_enabled, dns_options and
 # service_region; the module passes null for the other types so a caller's
 # Interface-oriented defaults never leak onto a Gateway / GWLB endpoint.
 is_interface = var.vpc_endpoint_type == "Interface"

 # var.name, when set, is surfaced as the Name tag and wins over any Name key
 # the caller passed in var.tags.
 tags = var.name != null ? merge(var.tags, { Name = var.name }): var.tags
}

###############################################################################
# VPC endpoint (keystone)
#
# vpc_id, service_name and vpc_endpoint_type are FORCE-NEW. The inline
# subnet_ids / route_table_ids / security_group_ids / policy arguments are
# intentionally NOT set here — those are managed as the standalone association
# and policy resources below, so this resource owns only the endpoint itself.
# Mixing the inline form with the standalone resources makes the provider fight
# over ownership of the same associations.
###############################################################################

resource "aws_vpc_endpoint" "this" {
 vpc_id = var.vpc_id
 service_name = var.service_name
 vpc_endpoint_type = var.vpc_endpoint_type

 auto_accept = var.auto_accept
 ip_address_type = var.ip_address_type

 # Interface-only knobs — null on Gateway / GatewayLoadBalancer endpoints.
 private_dns_enabled = local.is_interface ? var.private_dns_enabled: null
 service_region = local.is_interface ? var.service_region: null

 dynamic "dns_options" {
 for_each = local.is_interface && var.dns_options != null ? [var.dns_options]: []
 content {
 dns_record_ip_type = try(dns_options.value.dns_record_ip_type, null)
 private_dns_only_for_inbound_resolver_endpoint = try(dns_options.value.private_dns_only_for_inbound_resolver_endpoint, null)
 }
 }

 dynamic "subnet_configuration" {
 for_each = var.subnet_configuration
 content {
 subnet_id = subnet_configuration.value.subnet_id
 ipv4 = try(subnet_configuration.value.ipv4, null)
 ipv6 = try(subnet_configuration.value.ipv6, null)
 }
 }

 tags = local.tags

 timeouts {
 create = var.timeouts.create
 update = var.timeouts.update
 delete = var.timeouts.delete
 }
}

###############################################################################
# Subnet associations (Interface / GatewayLoadBalancer)
#
# Each places an endpoint network interface in one subnet. for_each is keyed by
# the caller's stable label so re-pointing one subnet never churns the others.
###############################################################################

resource "aws_vpc_endpoint_subnet_association" "this" {
 for_each = var.subnet_ids

 vpc_endpoint_id = aws_vpc_endpoint.this.id
 subnet_id = each.value
}

###############################################################################
# Security-group associations (Interface)
#
# When this collection is empty AWS leaves the VPC default security group on the
# endpoint; supply explicit groups (tf_mod_aws_security_group) for least privilege.
###############################################################################

resource "aws_vpc_endpoint_security_group_association" "this" {
 for_each = var.security_group_ids

 vpc_endpoint_id = aws_vpc_endpoint.this.id
 security_group_id = each.value
}

###############################################################################
# Route-table associations (Gateway)
#
# Propagates the service's managed prefix-list route into each route table so
# subnets using that table reach S3 / DynamoDB privately via the gateway endpoint.
###############################################################################

resource "aws_vpc_endpoint_route_table_association" "this" {
 for_each = var.route_table_ids

 vpc_endpoint_id = aws_vpc_endpoint.this.id
 route_table_id = each.value
}

###############################################################################
# Access policy
#
# Rendered as a separate resource (not the inline policy argument) and only when
# the caller supplies one. Null leaves the AWS default full-access policy; # expects a least-privilege policy on PII-bearing paths. for_each (not count)
# keeps the resource address stable.
###############################################################################

resource "aws_vpc_endpoint_policy" "this" {
 for_each = var.policy != null ? { this = var.policy }: {}

 vpc_endpoint_id = aws_vpc_endpoint.this.id
 policy = each.value
}
