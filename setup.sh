#!/bin/bash
set -e

# Install essential packages
sudo pacman -Syu --noconfirm
sudo pacman -S --noconfirm --needed ansible
# sudo pacman -S --noconfirm --needed python3 python-pip python-virtualenv

# Set up a Python virtual environment
# VENV_DIR="$PWD/.venv"
# python3 -m venv "$VENV_DIR"

# Activate the virtual environment if it exists
# # shellcheck disable=1091
# source "$VENV_DIR/bin/activate"

# pip install -r requirements.txt

# Initiate Ansible configuration
ANSIBLE_CONFIG="$PWD/ansible/ansible.cfg"
export ANSIBLE_CONFIG
