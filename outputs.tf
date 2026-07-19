###############################################################################
# Primary outputs (id + arn)
###############################################################################

output "id" {
 description = "The ID of the VPC endpoint."
 value = aws_vpc_endpoint.this.id
}

output "arn" {
 description = <<EOT
The ARN of the VPC endpoint (cross-resource reference type:
arn:aws:ec2:<region>:<account>:vpc-endpoint/<id>). Used in IAM/SCP policy
resource references that scope actions to this endpoint.
EOT
 value = aws_vpc_endpoint.this.arn
}

output "vpc_endpoint_id" {
 description = "Alias of id, for explicit cross-module wiring and audit documentation."
 value = aws_vpc_endpoint.this.id
}

###############################################################################
# Endpoint attributes
###############################################################################

output "vpc_id" {
 description = "The ID of the VPC the endpoint belongs to."
 value = aws_vpc_endpoint.this.vpc_id
}

output "service_name" {
 description = "The service name the endpoint connects to."
 value = aws_vpc_endpoint.this.service_name
}

output "vpc_endpoint_type" {
 description = "The endpoint type (Interface, Gateway, or GatewayLoadBalancer)."
 value = aws_vpc_endpoint.this.vpc_endpoint_type
}

output "state" {
 description = "Lifecycle state of the endpoint (e.g. \"available\", \"pendingAcceptance\"). Useful for wiring checks on PrivateLink services that require acceptance."
 value = aws_vpc_endpoint.this.state
}

output "owner_id" {
 description = "The ID of the AWS account that owns the VPC endpoint."
 value = aws_vpc_endpoint.this.owner_id
}

output "requester_managed" {
 description = "Whether the endpoint is managed by its service (true) rather than directly by the account."
 value = aws_vpc_endpoint.this.requester_managed
}

###############################################################################
# Interface-endpoint attributes
###############################################################################

output "dns_entry" {
 description = <<EOT
List of DNS entries for an Interface endpoint, each a map of { dns_name,
hosted_zone_id }. Empty for Gateway endpoints. These are the private regional
and zonal names service clients resolve to when private DNS is not in use.
EOT
 value = aws_vpc_endpoint.this.dns_entry
}

output "dns_names" {
 description = "Convenience list of just the private DNS names from dns_entry (Interface endpoints)."
 value = [for e in aws_vpc_endpoint.this.dns_entry: e.dns_name]
}

output "network_interface_ids" {
 description = "IDs of the elastic network interfaces created for an Interface endpoint (one per associated subnet). Empty for Gateway endpoints; useful for troubleshooting and destroy-ordering."
 value = aws_vpc_endpoint.this.network_interface_ids
}

###############################################################################
# Gateway-endpoint attributes
###############################################################################

output "prefix_list_id" {
 description = "The managed prefix-list ID of the exposed service for a Gateway endpoint (S3 / DynamoDB). Reference it in security-group egress rules and route design. Empty for Interface endpoints."
 value = aws_vpc_endpoint.this.prefix_list_id
}

output "cidr_blocks" {
 description = "CIDR blocks for the exposed AWS service (Gateway endpoints). Empty for Interface endpoints."
 value = aws_vpc_endpoint.this.cidr_blocks
}

###############################################################################
# Association ids
###############################################################################

output "subnet_association_ids" {
 description = "Map of caller subnet label => aws_vpc_endpoint_subnet_association id."
 value = { for k, a in aws_vpc_endpoint_subnet_association.this: k => a.id }
}

output "security_group_association_ids" {
 description = "Map of caller security-group label => aws_vpc_endpoint_security_group_association id."
 value = { for k, a in aws_vpc_endpoint_security_group_association.this: k => a.id }
}

output "route_table_association_ids" {
 description = "Map of caller route-table label => aws_vpc_endpoint_route_table_association id."
 value = { for k, a in aws_vpc_endpoint_route_table_association.this: k => a.id }
}

output "policy_id" {
 description = "The id of the aws_vpc_endpoint_policy resource, or null when no policy was supplied (the AWS default full-access policy is in effect)."
 value = try(aws_vpc_endpoint_policy.this["this"].id, null)
}

###############################################################################
# Tags
###############################################################################

output "tags_all" {
 description = "All tags on the VPC endpoint, including those inherited from provider default_tags (resource tags win on key conflict)."
 value = aws_vpc_endpoint.this.tags_all
}
