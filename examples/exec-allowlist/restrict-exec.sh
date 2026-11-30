#!/bin/sh
# Runs only while building the final layer of a disposable lab image.
set -eu
if [ "$0" != /root/restrict-exec.sh ] || [ "$(id -u)" != 0 ]; then
    echo 'Use podman build with the chapter 19 Dockerfile.' >&2
    exit 1
fi
case "$1" in
    python) set -- /usr/bin/python3 ;;
    go) set -- /usr/local/bin/training-go ;;
    python-less)
        apt-get update
        apt-get install -y --no-install-recommends less
        rm -rf /var/lib/apt/lists/*
        set -- /usr/bin/python3 /usr/bin/less ;;
    *) echo 'Choose python, go or python-less' >&2; exit 2 ;;
esac

# Debian Python and less use an ELF interpreter. The course Go build is static.
if [ "$1" = /usr/bin/python3 ]; then
    case "$(dpkg --print-architecture)" in
        arm64) set -- "$@" /lib/ld-linux-aarch64.so.1 ;;
        amd64) set -- "$@" /lib64/ld-linux-x86-64.so.2 ;;
        *) echo 'This lab supports Debian arm64 and amd64' >&2; exit 1 ;;
    esac
fi
for program do
    test -f "$program" && test -x "$program" || exit 1
done

# Keep build tools executable by root until the layer is complete. Preserve
# read bits on libraries. Directory search permissions must also stay intact.
find / -xdev -type f -perm /111 \
    -exec chown 0:0 {} + -exec chmod u+x,go-x,ug-s {} +
for program do
    chmod 0755 "$(readlink -f "$program")"
done
