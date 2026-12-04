# Vultr VPS for the L4D2 server (Terraform)

These files create one Vultr VPS for the L4D2 dedicated server:

- **Region:** Singapore (`sgp`)
- **Plan:** `vc2-1c-1gb` (1 vCPU, 1 GB RAM)
- **OS:** Ubuntu 24.04 LTS x64
- **SSH:** your public key is installed for `root`
- **Firewall:** SSH on 22/tcp (limited to `admin_cidr`) and the game port 27015 on TCP and UDP (open to everyone)

## Before you start

1. Install [Terraform](https://developer.hashicorp.com/terraform/install) 1.5 or later:
   ```powershell
   winget install Hashicorp.Terraform
   ```
2. Create a Vultr API key: **Account → API → Enable API**.
3. On the same page, add your public IP to the API **Access Control** list. Vultr rejects API calls from any other address.
4. Have an SSH key pair. To create one:
   ```powershell
   ssh-keygen -t ed25519
   ```

## Configure

Run these commands from this `terraform/` folder:

```powershell
copy terraform.tfvars.example terraform.tfvars
```

Then edit `terraform.tfvars`:

| Variable              | Default                 | Notes                                    |
|-----------------------|-------------------------|------------------------------------------|
| `region`              | `sgp`                   | Vultr region ID                          |
| `plan`                | `vc2-1c-1gb`            | Vultr plan ID                            |
| `os_name`             | `Ubuntu 24.04 LTS x64`  | Must match a Vultr OS name exactly       |
| `hostname`            | `l4d2-server`           | Server hostname and its Vultr label      |
| `ssh_public_key_path` | `~/.ssh/id_ed25519.pub` | Public key installed for root            |
| `admin_cidr`          | `0.0.0.0/0`             | **Set to `<your-ip>/32`** to limit SSH   |
| `game_port`           | `27015`                 | L4D2 port (TCP and UDP)                  |

`terraform.tfvars` is git-ignored.

Set the API key in your shell. Terraform reads it from this environment variable:

```powershell
# PowerShell
$env:VULTR_API_KEY = "your-api-key"
```
```bash
# bash
export VULTR_API_KEY="your-api-key"
```

## Create the server

```powershell
terraform init     # first time only: downloads the Vultr provider
terraform plan     # shows what will be created
terraform apply    # type "yes" to confirm
```

When it finishes, Terraform prints these outputs:

- `public_ip`: the server's IPv4 address
- `ssh_command`: for example `ssh root@1.2.3.4`
- `root_password`: hidden. To show it, run `terraform output -raw root_password`

The server can take a minute or two after `apply` finishes before it accepts SSH connections.

## Change the server

Edit `terraform.tfvars` or the `.tf` files, then run:

```powershell
terraform plan
terraform apply
```

Check the plan before you confirm. Changing `region` or `os_name` deletes the server and creates a new one, and everything on the old server is lost.

## Delete the server

To see what would be deleted without deleting anything:

```powershell
terraform plan -destroy
```

To delete everything these files created (the server, the firewall and the uploaded SSH key):

```powershell
terraform destroy  # type "yes" to confirm
```

Vultr bills by the hour, so charges stop once the server is deleted. All data on the server is lost.

To delete only the server and keep the firewall and SSH key:

```powershell
terraform destroy -target="vultr_instance.l4d2"
```

## Stop a running command

Press **Ctrl+C** once and wait. Terraform finishes the current step and stops cleanly. If you press it twice, Terraform quits immediately, and the state file may no longer match what exists on Vultr.

## State file

Terraform keeps track of what it created in `terraform.tfstate`, in this folder. The file is git-ignored.
**Do not delete it while the server exists.** Without it, Terraform no longer knows about the server, and you would have to delete it by hand in the Vultr dashboard.

## Notes

- 1 GB of RAM is tight for L4D2 running in Docker. If the server runs out of memory, add swap or set `plan = "vc2-1c-2gb"`.
- To see what you have on your account, list your instances at <https://my.vultr.com/>.
