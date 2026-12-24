# README

This is iNetHack, the NetHack iOS port, originally released in 2009.

This project has been moved from:

http://code.google.com/p/inethack/

## Authors of this port:

* Dirk Zimmermann http://blog.dirkz.com (initial port 2009)
* Jeff King http://futureshocksoftware.com/ (updated for iOS 8 in 2015)

## Contributors:

* Kevin Hill http://chronosoft.com
* Ciarán Walsh http://ciaranwal.sh

The NetHack core code is included in the directory `nethack`. It was patched for 32/64/bit compatibility in 2015 by Jeff King.

## Building the 5.0 port

Build the SDK-specific Lua libraries before opening or rebuilding the Xcode
project. The script fetches and checksum-verifies Lua 5.4.8 on first use and
generates `nethack/include/nhlua.h`:

```sh
# iPhone/iPad simulator plus physical iPhone/iPad
tools/build-lua-ios.sh both

# Universal Mac Catalyst (Apple Silicon and Intel)
tools/build-lua-ios.sh catalyst
```

`nethack/` is a git subtree of upstream NetHack. See [VENDORING.md](VENDORING.md)
to inspect our changes or upgrade it.

For a Mac build, select **My Mac (Mac Catalyst)** in Xcode. The Catalyst
product is a native macOS app with a macOS 12.0 minimum and both `arm64` and
`x86_64` slices. The separate **My Mac (Designed for iPad)** destination is
also available on Apple Silicon, but does not run on Intel Macs.

## Licenses

* iOS Port: GPL v2 (see COPYING)
* NetHack: NETHACK GENERAL PUBLIC LICENSE (see `nethack/dat/license`)
