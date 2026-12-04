# Debian port and validation status

Debian 13 is the primary host for this course. Start with
[chapter 2](02-host.md), then create the locked account in
[chapter 3](03-rootless.md). All workstation recipes use `DEBIANHOST` and
connect as `debian`. Package builds use Debian Docker containers; runtime
validation uses one Debian KVM guest.

Install packages from the public SUNET APT repository in chapter 2.
Historical package candidates and observed containment results are recorded
in [DEBIAN-RESULTS.md](../validation/DEBIAN-RESULTS.md). A passing document build
or CIL compilation is not a passing application test.

The course uses the `debian-13` CIL variants, which target Debian's container
engine and monitor policy attributes. Use those variants with the accompanying
Debian installation helpers. Review effective allow rules, constraints and
actual AVCs before claiming containment; a policy for another distribution
cannot establish Debian behavior.
