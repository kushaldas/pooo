default:
    @just --list

# Open an interactive shell on the VM as the almalinux administrator.
ssh:
    bash scripts/deploy-lab.sh ssh

# Provision the AlmaLinux guest, build both images and start the user services.
deploy:
    bash scripts/deploy-lab.sh

# Clear the lab workloads before following chapter 3 by hand.
reset-lab:
    bash scripts/deploy-lab.sh reset-lab

# Check both apps, their content, health, and the cleanup job freshness.
verify:
    bash scripts/deploy-lab.sh verify

# Compare the deployed Debian base digest with the current registry tag.
freshness:
    bash scripts/deploy-lab.sh freshness

book:
    python3 scripts/check_book.py
    mdbook build

# Test DNS and HTTP over IPv4 and IPv6 on an internal lab network.
network:
    bash scripts/deploy-lab.sh network

# SUNET-style uptime, health, content and job freshness (Nagios exit codes).
monitor:
    bash scripts/deploy-lab.sh monitor

# Restart only managed units whose health failing streak exceeds five.
remediate:
    bash scripts/deploy-lab.sh remediate

# Preview expired, unprotected training references.
cleanup-plan:
    bash scripts/deploy-lab.sh plan

facts:
    bash scripts/deploy-lab.sh facts

# Restore the previously recorded image pair under the installed Quadlets.
rollback:
    bash scripts/deploy-lab.sh rollback

# Update the lab runtime RPMs from the configured AlmaLinux repositories.
update-runtime:
    bash scripts/deploy-lab.sh update-runtime

# Deploy the chapter 21 login chain after the baseline deployment.
identity:
    bash scripts/identity-lab.sh install

# Check the loaded execution policy, then test browser login over SSH.
identity-test:
    bash scripts/identity-lab.sh test

# Open the RP in an isolated Chrome profile with the lab CA.
identity-browser:
    bash scripts/identity-lab.sh browse
