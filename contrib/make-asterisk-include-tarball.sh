#!/bin/sh
# Create asterisk-MAJOR-include.tar.bz2 files, as used by the CI
# (.github/workflows/ci.yml), which fetches them from
# http://junk.devs.nu/a/asterisk/.
#
# Usage: contrib/make-asterisk-include-tarball.sh 18.26.4 [20.22.0 ...]
#
# For each version it downloads the upstream release (checking the
# sha256), runs ./configure and generates buildopts.h through menuselect,
# and then packs the (now complete) include/ directory as
# asterisk-MAJOR/include/ into asterisk-MAJOR-include.tar.bz2 in the
# current directory.
#
# Build dependencies (Debian/Ubuntu):
#   apt-get install build-essential libedit-dev libxml2-dev uuid-dev \
#     libjansson-dev libsqlite3-dev libncurses-dev libssl-dev
#
# The tarballs for 13, 14 and 16 predate this script, but have the same
# layout and were (evidently) made the same way, from a configured tree.
set -eu

BASEURL=https://downloads.asterisk.org/pub/telephony/asterisk

if test $# -eq 0; then
    sed -n '2,/^set -eu/{/^set/d;s/^# \{0,1\}//;p}' "$0" >&2
    exit 1
fi

outdir=$(pwd)
workdir=$(mktemp -d)
trap 'cd /; rm -rf "$workdir"' EXIT

for version in "$@"; do
    major=${version%%.*}
    name=asterisk-$version
    echo ">>> $name" >&2
    cd "$workdir"

    # Current releases live in the root, older ones in old-releases/.
    for url in $BASEURL $BASEURL/old-releases; do
        if curl -sfO "$url/$name.tar.gz"; then
            curl -sf "$url/$name.sha256" | sha256sum -c - >&2
            break
        fi
    done
    test -f "$name.tar.gz" || { echo "$name.tar.gz not found" >&2; exit 1; }
    tar xzf "$name.tar.gz"

    cd "$name"
    # Only the generated headers matter; skip the things that would
    # download or build extra stuff.
    ./configure --without-pjproject-bundled --disable-xmldoc \
        >"$workdir/$name-configure.log" 2>&1 || {
        tail -20 "$workdir/$name-configure.log" >&2; exit 1; }
    make menuselect.makeopts include/asterisk/buildopts.h \
        >"$workdir/$name-make.log" 2>&1 || {
        tail -20 "$workdir/$name-make.log" >&2; exit 1; }
    test -f include/asterisk/autoconfig.h
    test -f include/asterisk/buildopts.h

    mkdir "$workdir/asterisk-$major"
    cp -a include "$workdir/asterisk-$major/include"
    tar -C "$workdir" -cjf "$outdir/asterisk-$major-include.tar.bz2" \
        --owner=0 --group=0 --sort=name "asterisk-$major"
    rm -rf "$workdir/asterisk-$major" "$workdir/$name"
    echo "<<< $outdir/asterisk-$major-include.tar.bz2" >&2
done
