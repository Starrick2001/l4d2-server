data "vultr_os" "selected" {
  filter {
    name   = "name"
    values = [var.os_name]
  }
}

resource "vultr_ssh_key" "admin" {
  name    = "${var.hostname}-key"
  ssh_key = trimspace(file(pathexpand(var.ssh_public_key_path)))
}

resource "vultr_firewall_group" "l4d2" {
  description = "${var.hostname} firewall"
}

locals {
  admin_ip   = split("/", var.admin_cidr)[0]
  admin_mask = tonumber(split("/", var.admin_cidr)[1])
}

resource "vultr_firewall_rule" "ssh" {
  firewall_group_id = vultr_firewall_group.l4d2.id
  protocol          = "tcp"
  ip_type           = "v4"
  subnet            = local.admin_ip
  subnet_size       = local.admin_mask
  port              = "22"
  notes             = "SSH"
}

resource "vultr_firewall_rule" "game" {
  for_each = toset(["tcp", "udp"])

  firewall_group_id = vultr_firewall_group.l4d2.id
  protocol          = each.key
  ip_type           = "v4"
  subnet            = "0.0.0.0"
  subnet_size       = 0
  port              = tostring(var.game_port)
  notes             = "L4D2 ${upper(each.key)}"
}

resource "vultr_instance" "l4d2" {
  region            = var.region
  plan              = var.plan
  os_id             = data.vultr_os.selected.id
  label             = var.hostname
  hostname          = var.hostname
  ssh_key_ids       = [vultr_ssh_key.admin.id]
  firewall_group_id = vultr_firewall_group.l4d2.id
  enable_ipv6       = false
  backups           = "disabled"
  activation_email  = false
  tags              = ["l4d2"]
}
