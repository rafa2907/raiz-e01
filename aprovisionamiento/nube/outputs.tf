output "resource_group_name" {
  value = azurerm_resource_group.nube.name
}

output "location" {
  value = azurerm_resource_group.nube.location
}

output "vm_name" {
  value = azurerm_linux_virtual_machine.app01.name
}

output "vm_public_ip" {
  value = azurerm_public_ip.app01.ip_address
}

output "vm_private_ip" {
  value = azurerm_network_interface.app01.private_ip_address
}

output "portal_domain" {
  value = "trazabilidad.${replace(azurerm_public_ip.app01.ip_address, ".", "-")}.sslip.io"
}

output "portal_https_url" {
  value = "https://trazabilidad.${replace(azurerm_public_ip.app01.ip_address, ".", "-")}.sslip.io"
}

output "tienda_domain" {
  value = "tienda.${replace(azurerm_public_ip.app01.ip_address, ".", "-")}.sslip.io"
}

output "tienda_https_url" {
  value = "https://tienda.${replace(azurerm_public_ip.app01.ip_address, ".", "-")}.sslip.io"
}

output "azure_fqdn" {
  value = azurerm_public_ip.app01.fqdn
}

output "vpn_endpoint" {
  value = "${azurerm_public_ip.app01.ip_address}:51820"
}

output "vpn_cloud_tunnel_ip" {
  value = "10.10.240.1"
}

output "vpn_lab_tunnel_ip" {
  value = "10.10.240.2"
}

output "storage_account_name" {
  value = azurerm_storage_account.respaldos.name
}

output "storage_container_name" {
  value = azurerm_storage_container.respaldos_trazabilidad.name
}
