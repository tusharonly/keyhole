# Keyhole — find what your apps leave open

<p>
  <a href="https://github.com/tusharonly/keyhole/releases/latest">
    <img alt="release" src="https://img.shields.io/github/v/release/tusharonly/keyhole" />
  </a>
  <a href="https://www.gnu.org/licenses/gpl-3.0">
    <img alt="license" src="https://img.shields.io/badge/License-GPLv3-blue.svg" />
  </a>
  <img alt="downloads" src="https://img.shields.io/github/downloads/tusharonly/keyhole/total" />
  <img alt="stars" src="https://img.shields.io/github/stars/tusharonly/keyhole" />
</p>

Keyhole scans the Android apps on your device for backend data that is **publicly readable because of a server-side misconfiguration** — and shows you exactly what is exposed, so you (or the developers you report it to) can lock it down.

Mobile apps ship credentials that are **public by design** — a Firebase API key, a Supabase anon key. The app itself sends them on every launch, so their secrecy was never the point: security depends entirely on the server-side rules. When those rules are left open, anyone holding the app's own keys can read the data behind them. Keyhole pulls those credentials out of each installed APK and makes **one read-only, shallow request per service** to find out.

Built with [Flutter](https://flutter.dev/).

<p align="center">
<a href="https://github.com/tusharonly/keyhole/releases/latest" target="_blank">
    <img alt="Get it on GitHub" height="70" src="public/get-it-on-github.png" /></a>
</p>

## What it checks

**Firebase**
- **Remote Config** — config values anyone can fetch
- **Cloud Firestore** — world-readable collections
- **Realtime Database** — open `/.json` reads
- **Cloud Storage** — publicly listable buckets

**Supabase**
- **Row-Level Security left off** — the anon key returns real rows
- **A `service_role` / `sb_secret_` key shipped in the client** — bypasses RLS entirely (critical)

Every probe is **read-only and shallow**: one record, one page of names, or a shallow key listing — never the whole dataset, and never a write. Keyhole is built to detect an open door, not to walk through it.

## Features

- **Fast on-device scanning** — a raw byte scanner pulls credentials (Google App IDs & API keys, Realtime Database URLs, Storage buckets, Supabase URLs & keys) straight from the APK, across both ASCII and UTF-16, on background isolates.
- **Per-app findings** — each app lists every detected service with its verdict (Exposed · Secure · Couldn't check · Incomplete), the target that was probed, and the raw credentials that were extracted.
- **Exposed-data viewer** — inspect what's readable in **List**, **Table**, or raw **JSON**, and copy any value.
- **Smart filtering** — All, Exposed, Secure, Firebase, Supabase, or Clean.
- **Fix links** — every finding links to the vendor's guide for locking that service down.
- **Material 3 Expressive UI** — light / dark / system, with accent themes.
- **Local caching & incremental rescans** — results persist; updated apps are re-scanned automatically, and checks that couldn't reach the network are retried on the next launch or pull-to-refresh.

## How it works

1. Reads your installed (non-system) apps.
2. Streams each APK and scans its bytes for backend credentials — one entry in memory at a time, so even large APKs stay cheap.
3. For each credential, makes a single read-only request to the matching backend.
4. Classifies the response — **open** (exposed), **refused** (secure), or **inconclusive** (retried later) — and aggregates a verdict per app.

## How it looks

> **Note:** the screenshots below are from an earlier release and are being refreshed for the multi-platform UI.

<div>
  <kbd><img src="screenshots/home_page.jpg" width="200"></kbd>
  <kbd><img src="screenshots/list_view.jpg" width="200"></kbd>
  <kbd><img src="screenshots/json_view.jpg" width="200"></kbd>
</div>

<br />

<details>
  <summary>See full screenshots</summary>
  <div align="center">
  <kbd><img src="screenshots/home_page.jpg" width="200"></kbd>
  <kbd><img src="screenshots/list_view.jpg" width="200"></kbd>
  <kbd><img src="screenshots/table_view.jpg" width="200"></kbd>
  </div>

  <br/>

  <div align="center">
    <kbd><img src="screenshots/json_view.jpg" width="200"></kbd>
    <kbd><img src="screenshots/settings.jpg" width="200"></kbd>
  </div>
</details>

## Use cases

- Developers checking **their own** apps before (and after) shipping.
- Security researchers and pentesters auditing app backends they are authorized to test.
- Responsible disclosure — finding exposed apps and reporting them to their owners.

## Responsible use

This tool is for **security research, your own apps, and responsible disclosure**. Keyhole's probes are read-only and shallow on purpose — keep it that way.

- Only scan and act on what you are **authorized** to.
- If you find an exposed app, **report it to its developer** and point them to the fix. Don't access more than is needed to confirm the issue, and don't retain the data.
- The developer is not responsible for any misuse of this tool.

## Built with

- **Flutter & Dart**
- **Provider** for state management
- **Isolates** for background APK parsing
- Vendored **Material 3 Expressive** components (shapes, loading & refresh indicators)

## License

Licensed under the **GNU General Public License v3.0** — see [LICENSE](LICENSE).

---

<p align="center">Made with love for security researchers</p>

<p align="center">
  <a href="https://x.com/tusharghige">Follow me on X</a>
</p>
