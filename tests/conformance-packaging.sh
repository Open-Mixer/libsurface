#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Pau Aliagas <linuxnow@gmail.com>
#
# The version and the soname have one definition each, and every copy must agree with it:
#   ARM 1  VERSION is the version: device.h's SURFACE_VERSION_STRING, the spec's Version and the
#          top entry of debian/changelog say the same;
#   ARM 2  SURFACE_ABI of device.h is the spec's %global abi and the N of the libsurfaceN
#          package, and debian/libsurface-dev depends on that package by that name;
#   ARM 3  SURFACE_DIGINET_ABI of diginet.h (the DigiNet module) is the spec's %global
#          dabi and the N of the libsurface-diginetN package, and debian/libsurface-diginet-dev
#          depends on that package by that name;
#   ARM 4  the same for SURFACE_MACKIE_ABI of mackie.h (the Mackie module), the spec's
#          %global mabi and the libsurface-mackieN package.
# OPENMIXER_DOTGITHUB=none is what the spec's %check and debian/rules say: a package build has no checkout of the
# shared rules, so ARM 1 is not judged there and says so. Unset, or a directory that is not there, stays an offence.
#
# It reads files, not git, so it also runs from a release tarball. Planted copies, one with the spec at
# another version and one with the module's package at another soname, run first and must be
# refused, so the check cannot pass vacuously.
#
# Exit 0 conforms, 1 an arm found an offence, 2 the planted copy was not refused (NOT A RESULT).
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)

check() {
	t=$1 bad=0
	ver=$(cat "$t/VERSION" 2>/dev/null)
	hdr=$t/include/surface/device.h spec=$t/packaging/libsurface.spec
	abi=$(sed -n 's/^#define SURFACE_ABI  *\([0-9][0-9]*\)$/\1/p' "$hdr")
	if [ -z "$ver" ] || [ -z "$abi" ]; then
		echo "  could not read VERSION or SURFACE_ABI"
		return 1
	fi
	spec_abi=$(sed -n 's/^%global abi  *//p' "$spec")
	deb_abi=$(sed -n 's/^Package: libsurface\([0-9][0-9]*\)$/\1/p' "$t/debian/control")
	dabi=$(sed -n 's/^#define SURFACE_DIGINET_ABI  *\([0-9][0-9]*\)$/\1/p' "$t/include/surface/diginet.h")
	spec_dabi=$(sed -n 's/^%global dabi  *//p' "$spec")
	deb_dabi=$(sed -n 's/^Package: libsurface-diginet\([0-9][0-9]*\)$/\1/p' "$t/debian/control")

	if [ "${OPENMIXER_DOTGITHUB:-}" = none ]; then
		echo "  ARM 1: not judged: a package build has no checkout of Open-Mixer/.github; CI judged the version sites"
	elif [ -d "${OPENMIXER_DOTGITHUB:-}" ]; then   # version-sites.txt: the list devel-bump.py raises, read by the shared action's script
		vs=$(sh "$OPENMIXER_DOTGITHUB/.github/actions/version-sites/check.sh" "$t" 2>&1) || { echo "  ARM 1: $vs"; bad=1; }
	else
		echo "  ARM 1: OPENMIXER_DOTGITHUB (a checkout of Open-Mixer/.github at openmixer-v1) is not set: the version sites cannot be read"; bad=1
	fi
	[ "$spec_abi" = "$abi" ] || { echo "  ARM 2: the spec's abi is $spec_abi, SURFACE_ABI is $abi"; bad=1; }
	[ "$deb_abi" = "$abi" ] || { echo "  ARM 2: debian/control builds libsurface$deb_abi, SURFACE_ABI is $abi"; bad=1; }
	p=libsurface$abi
	[ -f "$t/debian/$p.install" ] || { echo "  ARM 2: debian/$p.install is missing"; bad=1; }
	grep -q "^Depends:.* $p (= \${binary:Version})" "$t/debian/control" ||
		{ echo "  ARM 2: libsurface-dev does not depend on $p"; bad=1; }

	[ -n "$dabi" ] || { echo "  ARM 3: could not read SURFACE_DIGINET_ABI"; return 1; }
	[ "$spec_dabi" = "$dabi" ] || { echo "  ARM 3: the spec's dabi is $spec_dabi, SURFACE_DIGINET_ABI is $dabi"; bad=1; }
	[ "$deb_dabi" = "$dabi" ] || { echo "  ARM 3: debian/control builds libsurface-diginet$deb_dabi, SURFACE_DIGINET_ABI is $dabi"; bad=1; }
	p=libsurface-diginet$dabi
	[ -f "$t/debian/$p.install" ] || { echo "  ARM 3: debian/$p.install is missing"; bad=1; }
	grep -q "^Depends:.* $p (= \${binary:Version})" "$t/debian/control" ||
		{ echo "  ARM 3: libsurface-diginet-dev does not depend on $p"; bad=1; }

	mabi=$(sed -n 's/^#define SURFACE_MACKIE_ABI  *\([0-9][0-9]*\)$/\1/p' "$t/include/surface/mackie.h")
	spec_mabi=$(sed -n 's/^%global mabi  *//p' "$spec")
	deb_mabi=$(sed -n 's/^Package: libsurface-mackie\([0-9][0-9]*\)$/\1/p' "$t/debian/control")
	[ -n "$mabi" ] || { echo "  ARM 4: could not read SURFACE_MACKIE_ABI"; return 1; }
	[ "$spec_mabi" = "$mabi" ] || { echo "  ARM 4: the spec's mabi is $spec_mabi, SURFACE_MACKIE_ABI is $mabi"; bad=1; }
	[ "$deb_mabi" = "$mabi" ] || { echo "  ARM 4: debian/control builds libsurface-mackie$deb_mabi, SURFACE_MACKIE_ABI is $mabi"; bad=1; }
	p=libsurface-mackie$mabi
	[ -f "$t/debian/$p.install" ] || { echo "  ARM 4: debian/$p.install is missing"; bad=1; }
	grep -q "^Depends:.* $p (= \${binary:Version})" "$t/debian/control" ||
		{ echo "  ARM 4: libsurface-mackie-dev does not depend on $p"; bad=1; }
	return $bad
}

plant() { # dir [sed-expression file]
	mkdir -p "$1/include/surface" "$1/packaging" "$1/debian"
	cp "$ROOT/VERSION" "$ROOT/version-sites.txt" "$1/"
	cp "$ROOT/include/surface/device.h" "$ROOT/include/surface/diginet.h" \
	   "$ROOT/include/surface/mackie.h" "$1/include/surface/"
	cp "$ROOT/packaging/libsurface.spec" "$1/packaging/"
	cp "$ROOT/debian/changelog" "$ROOT/debian/control" "$ROOT"/debian/*.install "$1/debian/"
	[ $# -lt 3 ] || sed -i "$2" "$1/$3"
}

tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT
plant "$tmp/bad" 's/^Version: .*/Version: 9.9.9/' packaging/libsurface.spec
if [ "${OPENMIXER_DOTGITHUB:-}" != none ] && check "$tmp/bad" >/dev/null; then
	echo "NOT A RESULT: a tree with the spec at 9.9.9 was not refused"
	exit 2
fi
plant "$tmp/bad3" 's/^Package: libsurface-diginet[0-9]*$/Package: libsurface-diginet9/' debian/control
if check "$tmp/bad3" >/dev/null; then
	echo "NOT A RESULT: a tree with the module packaged as libsurface-diginet9 was not refused"
	exit 2
fi
plant "$tmp/bad4" 's/^Package: libsurface-mackie[0-9]*$/Package: libsurface-mackie9/' debian/control
if check "$tmp/bad4" >/dev/null; then
	echo "NOT A RESULT: a tree with the module packaged as libsurface-mackie9 was not refused"
	exit 2
fi
check "$ROOT" || exit 1
echo "conformance-packaging: VERSION $(cat "$ROOT/VERSION"), sonames $(sed -n 's/^#define SURFACE_ABI  *//p' "$ROOT/include/surface/device.h") (core) and $(sed -n 's/^#define SURFACE_DIGINET_ABI  *//p' "$ROOT/include/surface/diginet.h") (diginet) and $(sed -n 's/^#define SURFACE_MACKIE_ABI  *//p' "$ROOT/include/surface/mackie.h") (mackie) agree everywhere"
