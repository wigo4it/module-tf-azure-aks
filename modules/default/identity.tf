locals {
  private_cluster_with_dns = var.private_cluster_enabled && var.private_dns_zone_id != null

  cluster_identity = var.user_assigned_identity != null ? var.user_assigned_identity : {
    id           = one(azurerm_user_assigned_identity.aks_identity[*].id)
    principal_id = one(azurerm_user_assigned_identity.aks_identity[*].principal_id)
  }
}

resource "azurerm_user_assigned_identity" "aks_identity" {
  count = var.identity_type == "UserAssigned" && var.user_assigned_identity == null ? 1 : 0

  name                = coalesce(var.identity_name, "id-${var.name}")
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_role_assignment" "aks_identity_private_dns_zone_contributor" {
  count = local.private_cluster_with_dns && var.identity_type == "UserAssigned" ? 1 : 0

  scope                = var.private_dns_zone_id
  role_definition_name = "Private DNS Zone Contributor"
  principal_id         = local.cluster_identity.principal_id
}

resource "azurerm_role_assignment" "aks_identity_network_contributor" {
  count = local.private_cluster_with_dns && var.identity_type == "UserAssigned" ? 1 : 0

  scope                = var.virtual_network.id
  role_definition_name = "Network Contributor"
  principal_id         = local.cluster_identity.principal_id
}

# Grants access to a module-created VNet in the cases the private DNS grant above does not cover.
# Permissions on existing networks are the caller's responsibility.
resource "azurerm_role_assignment" "aks_identity_managed_vnet_network_contributor" {
  count = !var.virtual_network.is_existing && !local.private_cluster_with_dns && var.identity_type == "UserAssigned" ? 1 : 0

  scope                = azurerm_virtual_network.default[0].id
  role_definition_name = "Network Contributor"
  principal_id         = local.cluster_identity.principal_id
}
