output "instance_id" {
  value = vultr_instance.l4d2.id
}

output "public_ip" {
  value = vultr_instance.l4d2.main_ip
}

output "ssh_command" {
  value = "ssh root@${vultr_instance.l4d2.main_ip}"
}

output "root_password" {
  value     = vultr_instance.l4d2.default_password
  sensitive = true
}
