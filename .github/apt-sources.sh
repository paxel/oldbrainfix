#!/usr/bin/env sh
# Some ubuntu-latest runners (26.04) come with Microsoft's package source
# alone, without Ubuntu's own archive, and then apt finds none of the
# system libraries the jobs install. This adds the archive when no source
# names it; on a runner that has it, it does nothing.
set -eu
if grep -rqsE 'archive\.ubuntu\.com|ports\.ubuntu\.com|security\.ubuntu\.com' \
  /etc/apt/sources.list /etc/apt/sources.list.d/; then
  exit 0
fi
echo "No Ubuntu archive in the apt sources:"
ls -l /etc/apt/sources.list.d/ || true
codename=$(. /etc/os-release && echo "$VERSION_CODENAME")
case "$(dpkg --print-architecture)" in
  amd64 | i386)
    main=http://archive.ubuntu.com/ubuntu/
    security=http://security.ubuntu.com/ubuntu/
    ;;
  *)
    main=http://ports.ubuntu.com/ubuntu-ports/
    security=$main
    ;;
esac
sudo tee /etc/apt/sources.list.d/ubuntu-archive.sources >/dev/null <<EOF
Types: deb
URIs: $main
Suites: $codename $codename-updates $codename-backports
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg

Types: deb
URIs: $security
Suites: $codename-security
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
EOF
echo "Added the Ubuntu archive for $codename."
