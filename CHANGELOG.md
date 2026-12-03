# Changelog

## v0.6.0

- Add `user_assigned_identity` to accept a caller-created control-plane identity,
  allowing permissions such as Reader on a Disk Encryption Set to be granted
  before cluster creation.
- Add `identity_type` (`UserAssigned` or `SystemAssigned`), defaulting to
  `UserAssigned` independently of public/private networking. Create an identity
  only when `UserAssigned` is selected and none is supplied.
- Add `cluster_identity_principal_id`; deprecate `aks_system_managed_identity`.
- Keep private DNS and network role assignments on the selected user-assigned
  identity, and ensure they complete before cluster creation.
- Grant a user-assigned cluster identity Network Contributor on the VNet when
  the module creates that VNet. Role assignments on existing networks remain the
  caller's responsibility.

### Upgrade notes

Existing public clusters default to a user-assigned identity on upgrade. Set
`identity_type = "SystemAssigned"` to preserve their current identity type.
Migrating from system-assigned to user-assigned is an in-place AKS update, not a
cluster replacement. Grant required roles to the new identity before switching;
control-plane components may use the old identity for several hours until tokens
refresh. A custom private DNS zone requires `UserAssigned`.
