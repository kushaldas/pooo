# Summary

[Start here](introduction.md)

# Foundations

- [1. Threat model and security boundaries](01-threat-model.md)
- [2. Prepare and inventory Debian 13](02-host.md)
- [SELinux from the first label to a diagnosed denial](00-selinux-primer.md)
- [3. Rootless users and UID mapping](03-rootless.md)
- [4. Build and run the training application](04-first-container.md)

# Layer the controls

- [5. SELinux types, labels, and bind mounts](05-selinux.md)
- [6. Prove MCS isolation](06-mcs.md)
- [7. Capabilities, seccomp, and immutable filesystems](07-hardening.md)
- [8. Convert the application to Quadlet](08-quadlet.md)
- [9. Networks, ingress, and egress](09-network.md)
- [10. Persistent data and secrets](10-data-secrets.md)
- [11. Resource limits and availability](11-resources.md)
- [12. Diagnose SELinux and refine policy](12-policy.md)

# Operate and validate

- [13. Protect the host and management plane](13-host-defense.md)
- [14. Updates, logs, backups, and recovery](14-operations.md)
- [15. Compromise simulation and acceptance tests](15-validation.md)
- [16. VM handoff and troubleshooting](16-vm-handoff.md)

# Reference

- [Debian port and validation status](02-debian-host.md)
- [17. Sources, compatibility, and glossary](17-reference.md)
- [18. SUNET dockerhost2 to Podman and SELinux](18-sunet.md)

# Additional hardening labs

- [19. Choose which programs a container may start with SELinux](19-executable-allowlist.md)
- [20. Write an SELinux module for Python, Go and a Redis counter](20-write-policy.md)
- [21. Sign in to Flask through Tunnelbana and a SAML IdP](21-tunnelbana.md)

# Operate SUNET podman2 by hand

- [22. From a locked account to a confined Caddy service](22-podman2-by-hand.md)
- [23. Verify, update and roll back a labelled executable](23-podman2-updates.md)
