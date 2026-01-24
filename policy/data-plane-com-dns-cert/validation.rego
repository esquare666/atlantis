package terraform

# Data-Plane DNS Record Set and Certificate Validation
#
# This policy prevents data-plane tenants from creating DNS recordsets in public .com zones
# or SSL certificates that end with .com (except for allowed *.sre.*.com subdomains).
#
# Rationale: Tenant information should not be exposed via public .com domains.
# Only control-plane should manage public .com DNS records.
#
# Authors: SRE Team

####################################################################################
# Helper Functions
####################################################################################

# Check if the workspace/path contains "data-plane"
# The workspace name is passed via Conftest --data flag
is_data_plane = result if {
    # Access workspace from metadata passed via --data flag
    workspace := data.workspace
    contains(workspace, "data-plane")
    result = true
}

# Check if domain ends with .com but is NOT a sre subdomain
# BLOCKS: test.example.com., example.com., tenant.example.com.
# ALLOWS: sre.example.com., monitoring.sre.example.com. (SRE tooling only)
is_forbidden_com_domain(domain) = result if {
    endswith(domain, ".com.")
    not contains(domain, ".sre.")
    not startswith(domain, "sre.")
    result = true
}

####################################################################################
# Policy Rules - DNS Record Sets
####################################################################################

# Helper: Find the DNS zone resource for a given DNS record set
# This searches through all resources to find the zone that this record belongs to
get_zone_for_record(record_resource) = zone if {
    # Extract the managed_zone reference from the record
    # This is the actual zone name (e.g., "ch-raja-com")
    managed_zone_ref := record_resource.change.after.managed_zone

    # Find the zone resource in the same plan
    zone := input.resource_changes[_]
    zone.type == "google_dns_managed_zone"
    # Match against the zone's 'name' attribute, not the resource name
    zone.change.after.name == managed_zone_ref
}

# Helper: Check if a DNS zone has public visibility
is_public_zone(zone_resource) = result if {
    visibility := zone_resource.change.after.visibility
    visibility == "public"
    result = true
}

# VIOLATION: Creating DNS records in public .com zones (data-plane only, excluding sre zones)
deny contains msg if {
    resource := input.resource_changes[_]
    resource.type == "google_dns_record_set"
    resource.change.actions[_] == "create"

    # Check if this is in a data-plane workspace
    is_data_plane

    # Find the zone this record belongs to
    zone := get_zone_for_record(resource)

    # Check if the zone is public
    is_public_zone(zone)

    # Get the zone's DNS name
    zone_dns_name := zone.change.after.dns_name

    # Check if it's a forbidden .com domain (excludes .sre. domains)
    is_forbidden_com_domain(zone_dns_name)

    # Get the FQDN of the DNS record being created
    record_name := resource.change.after.name

    msg := sprintf(
        "❌ POLICY VIOLATION: DNS record '%s' cannot be created in public .com zone in data-plane\n   Resource: %s\n   Record Name: %s\n   Zone: %s (visibility: public)\n   Reason: Data-plane cannot create DNS records in public .com zones\n   Allowed: Only *.sre.*.com subdomains are permitted for SRE tooling\n   Action: Use private DNS zone or .internal zone, or contact SRE for *.sre.*.com",
        [resource.name, resource.address, record_name, zone_dns_name]
    )
}

# VIOLATION: Updating DNS records in public .com zones (data-plane only, excluding sre zones)
# NOTE: Currently disabled to avoid blocking updates to existing recordsets created before this policy.
#       Only CREATE actions are blocked to prevent new violations.
#       Uncomment below if you need to enforce updates as well.
#
# deny contains msg if {
#     resource := input.resource_changes[_]
#     resource.type == "google_dns_record_set"
#     resource.change.actions[_] == "update"
#
#     # Check if this is in a data-plane workspace
#     is_data_plane
#
#     # Find the zone this record belongs to
#     zone := get_zone_for_record(resource)
#
#     # Check if the zone is public
#     is_public_zone(zone)
#
#     # Get the zone's DNS name
#     zone_dns_name := zone.change.after.dns_name
#
#     # Check if it's a forbidden .com domain (excludes .sre. domains)
#     is_forbidden_com_domain(zone_dns_name)
#
#     # Get the FQDN of the DNS record
#     record_name := resource.change.after.name
#
#     msg := sprintf(
#         "❌ POLICY VIOLATION: DNS record '%s' cannot be updated in public .com zone in data-plane\n   Resource: %s\n   Record Name: %s\n   Zone: %s (visibility: public)\n   Reason: Data-plane cannot update DNS records in public .com zones",
#         [resource.name, resource.address, record_name, zone_dns_name]
#     )
# }

####################################################################################
# Policy Rules - SSL Certificates
####################################################################################

# VIOLATION: Data-plane creating managed SSL certificates for .com domains
deny contains msg if {
    resource := input.resource_changes[_]
    resource.type == "google_compute_managed_ssl_certificate"
    resource.change.actions[_] == "create"

    is_data_plane

    # Check managed SSL certificate domains
    domain := resource.change.after.managed[_].domains[_]
    is_forbidden_com_domain(concat("", [domain, "."]))

    msg := sprintf(
        "❌ POLICY VIOLATION: SSL certificate '%s' in data-plane cannot use .com domains\n   Resource: %s\n   Domain: %s\n   Reason: Tenant information must not be exposed via public .com SSL certificates\n   Allowed: Only *.sre.*.com subdomains are permitted for SRE tooling",
        [resource.name, resource.address, domain]
    )
}

# VIOLATION: Data-plane creating self-signed SSL certificates for .com domains
deny contains msg if {
    resource := input.resource_changes[_]
    resource.type == "google_compute_ssl_certificate"
    resource.change.actions[_] == "create"

    is_data_plane

    # Check if certificate field contains .com domain (self-signed certs)
    certificate := resource.change.after.certificate
    certificate != null
    contains(certificate, ".com")
    not contains(certificate, ".sre.")
    not contains(certificate, "sre.")

    msg := sprintf(
        "❌ POLICY VIOLATION: SSL certificate '%s' in data-plane appears to use .com domain\n   Resource: %s\n   Reason: Tenant information must not be exposed via public .com SSL certificates",
        [resource.name, resource.address]
    )
}
