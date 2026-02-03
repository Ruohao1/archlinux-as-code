# archlinux-as-code
When Arch Linux breaks, this repository allows a fresh install to be restored automatically to a known-good state.  The playbooks codify system configuration, packages, services, users, and security settings so a machine can be rebuilt quickly and consistently with minimal manual work.

---
## Install Archlinux
```bash
curl -s https://raw.githubusercontent.com/Ruohao1/archlinux-as-code/main/install-arch.sh | bash
```

---
## Install configuration tool
```bash
git clone https://github.com/Ruohao1/archlinux-as-code.git
cd archlinux-as-code 
# to export ANSIBLE_CONFIG
source setup.sh
```

## Install configuration
```bash
ansible-playbook ansible/playbooks/main.yml --ask-become
```





