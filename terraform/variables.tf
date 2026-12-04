variable "region" {
  description = "Vultr region ID (sgp = Singapore)"
  type        = string
  default     = "sgp"
}

variable "plan" {
  description = "Vultr plan ID"
  type        = string
  default     = "vc2-1c-1gb"
}

variable "os_name" {
  description = "Exact Vultr OS name to install"
  type        = string
  default     = "Ubuntu 26.04 LTS x64"
}

variable "hostname" {
  description = "Instance hostname and label"
  type        = string
  default     = "l4d2-server"
}

variable "ssh_public_key_path" {
  description = "Path to the SSH public key to install on the instance"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "admin_cidr" {
  description = "CIDR allowed to SSH in (e.g. your.ip/32). Defaults to anywhere."
  type        = string
  default     = "0.0.0.0/0"
}

variable "game_port" {
  description = "L4D2 server port (TCP + UDP)"
  type        = number
  default     = 27015
}
