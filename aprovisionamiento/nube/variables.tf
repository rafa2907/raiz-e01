variable "equipo" {
  description = "Identificador del equipo (Ficha Maestra 6.6)"
  type        = string
  default     = "e01"
}

variable "responsable" {
  description = "Identificador o matrícula del responsable"
  type        = string
  default     = "rgarcia"
}

variable "fecha_expiracion" {
  description = "Fecha de expiración de los recursos en nube (AAAA-MM-DD)"
  type        = string
  default     = "2026-12-15"
}

variable "location" {
  description = "Región de Azure for Students"
  type        = string
  default     = "eastus"
}

variable "vm_size" {
  description = "Tamaño de la máquina virtual en Azure"
  type        = string
  default     = "Standard_B1s"
}

variable "ssh_public_key_path" {
  description = "Ruta a la llave pública SSH generada localmente"
  type        = string
  default     = "../../.secrets/ssh/raiz_nube_ed25519.pub"
}

variable "ssh_allowed_cidr" {
  description = "CIDR permitido para administración SSH (idealmente IP/32 del operador)"
  type        = string
  default     = "0.0.0.0/0"
}

variable "vpn_allowed_cidr" {
  description = "CIDR permitido para el túnel WireGuard UDP 51820"
  type        = string
  default     = "0.0.0.0/0"
}

variable "vm_image_publisher" {
  description = "Publisher de la imagen Linux"
  type        = string
  default     = "Debian"
}

variable "vm_image_offer" {
  description = "Offer de la imagen Linux"
  type        = string
  default     = "debian-12"
}

variable "vm_image_sku" {
  description = "SKU de la imagen Linux"
  type        = string
  default     = "12-gen2"
}

variable "vm_image_version" {
  description = "Versión de la imagen Linux"
  type        = string
  default     = "latest"
}
