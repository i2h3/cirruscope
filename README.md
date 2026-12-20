<!--
SPDX-FileCopyrightText: 2026 Iva Horn
SPDX-License-Identifier: MIT
-->

# Cirruscope

[![SwiftFormat](https://github.com/i2h3/cirruscope/actions/workflows/swiftformat.yml/badge.svg)](https://github.com/i2h3/cirruscope/actions/workflows/swiftformat.yml)
[![Biome](https://github.com/i2h3/cirruscope/actions/workflows/biome.yml/badge.svg)](https://github.com/i2h3/cirruscope/actions/workflows/biome.yml)
[![REUSE](https://github.com/i2h3/cirruscope/actions/workflows/reuse.yml/badge.svg)](https://github.com/i2h3/cirruscope/actions/workflows/reuse.yml)
[![DCO](https://github.com/i2h3/cirruscope/actions/workflows/dco.yml/badge.svg)](https://github.com/i2h3/cirruscope/actions/workflows/dco.yml)
[![Website](https://github.com/i2h3/cirruscope/actions/workflows/website.yml/badge.svg)](https://github.com/i2h3/cirruscope/actions/workflows/website.yml)

**This page is for developers.
For a more general introduction, see [the official website](https://cirruscope.app) or head directly to [the App Store page](https://apps.apple.com/us/app/cirruscope/id6790750584).**

<div align="center">
    <a href="https://apps.apple.com/us/app/cirruscope/id6790750584">
        <img src=".github/banner.webp" alt="Banner" height="400" />
    </a>
</div>

## Quick Start

1. Clone the repository.
2. Sign in to Xcode with an Apple ID (**Xcode ▸ Settings ▸ Accounts**); a free Apple Developer account is enough.
3. Copy [Local.xcconfig.example](./Local.xcconfig.example) to `Local.xcconfig` at the repository root and fill in both values, your team ID and a base bundle identifier of your own.
   The maintainer needs no `Local.xcconfig`; see [CONTRIBUTING.md → Code Signing](./CONTRIBUTING.md#code-signing) for why everyone else does.
4. Open `Cirruscope.xcodeproj` in Xcode 27 or newer.
5. Run (**⌘R**).

## Contributing

Contributions are welcome.
See [CONTRIBUTING.md](./CONTRIBUTING.md) for the workflow.

## License

See [LICENSE](./LICENSE).

## Disclaimer

Cirruscope is an independent project from the Nextcloud community. It is not affiliated with Nextcloud GmbH.
