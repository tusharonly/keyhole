<div align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Keyhole icon">
  <h1>Keyhole</h1>
  <h3>See what your apps leave open.</h3>
  <p>An Android app that scans the apps on your phone for backend data that is sitting open to the public.<br>Firebase and Supabase, checked in a tap.</p>

  ![Platform](https://img.shields.io/badge/Android-7%2B-3DDC84?style=flat-square&logo=android&logoColor=white)
  ![Flutter](https://img.shields.io/badge/Flutter-02569B?style=flat-square&logo=flutter&logoColor=white)
  [![License](https://img.shields.io/badge/license-GPLv3-2E5BFF?style=flat-square)](LICENSE)
  [![Downloads](https://img.shields.io/github/downloads/tusharonly/keyhole/total?style=flat-square&label=downloads&color=2E5BFF)](https://github.com/tusharonly/keyhole/releases)

  <p>
    <a href="https://github.com/tusharonly/keyhole/releases/latest">
      <img alt="Get it on GitHub" height="64" src="public/get-it-on-github.png">
    </a>
  </p>

  <p><a href="#what-it-checks">What it checks</a> · <a href="#install"><b>Install</b></a> · <a href="#how-it-works">How it works</a> · <a href="#reading-the-results">Results</a> · <a href="#please-use-it-responsibly">Responsible use</a> · <a href="#contributing">Contributing</a></p>

  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/home-dark.png">
    <img src="docs/images/home-light.png" width="300" alt="The Keyhole home screen listing installed apps with a scan verdict on each; app names and icons are blurred">
  </picture>

  <sub>Real scan. App names, icons and identifiers are blurred, since publicly flagging someone's unfixed app would be the opposite of the point.</sub>
</div>

## The idea

A lot of apps talk to Firebase or Supabase using keys that are baked into the APK. Those keys are meant to be public, because the app needs them to run. The thing that actually keeps the data safe is the security rules on the server. When nobody sets those rules properly, and the quickstart "test mode" rules let everyone in, anyone who pulls the keys out of the app can read the data straight from the backend.

Keyhole does the tedious part of noticing this across every app you have installed, instead of you checking them one by one.

## What it checks

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>Firebase</h3>
      <ul>
        <li><b>Remote Config</b>, values anyone can fetch</li>
        <li><b>Cloud Firestore</b>, collections you can read without signing in</li>
        <li><b>Realtime Database</b>, open reads on the <code>.json</code> endpoint</li>
        <li><b>Cloud Storage</b>, buckets you can list files from</li>
      </ul>
    </td>
    <td width="50%" valign="top">
      <h3>Supabase</h3>
      <ul>
        <li>Tables left readable because Row Level Security is off</li>
        <li>A <code>service_role</code> or <code>sb_secret</code> key shipped inside the app, which is game over on its own, since that kind of key ignores every rule</li>
      </ul>
    </td>
  </tr>
</table>

Every check only reads. It grabs a single record, a short list of names, or the top level keys, which is enough to show the door is open. It never writes anything and never downloads a whole dataset. The point is to spot the problem, not to make it worse.

## How it works

<table>
  <tr>
    <td width="33%" valign="top"><h3>1. Read the keys</h3>It opens each installed APK and scans the bytes for anything that looks like a backend key or URL. This runs on background threads, so a phone full of apps still gets through quickly.</td>
    <td width="33%" valign="top"><h3>2. Ask the backend</h3>For whatever it finds, it sends one read only request to that service, just enough to see whether an unauthenticated stranger gets in.</td>
    <td width="33%" valign="top"><h3>3. Show the verdict</h3>It reads the reply, open, refused, or no clear answer, and sums it up into a single verdict for the app, with the exposed data ready to view.</td>
  </tr>
</table>

## Why Keyhole

<table>
  <tr>
    <td width="55%" valign="top">
      <h3>It reads, and nothing more</h3>
      <p>Every probe is read only and shallow by design. It confirms a service is open without touching, changing, or hoarding the data behind it.</p>
      <h3>It shows you the real thing</h3>
      <p>When something is exposed, you can open it and read the actual values as a list, a table, or raw JSON, and copy anything you need for a report.</p>
      <h3>It points at the fix</h3>
      <p>Every finding links straight to the vendor's docs on how to close that specific hole.</p>
      <h3>It stays out of the way</h3>
      <p>Results are saved between launches, only changed apps get scanned again, and a check that could not reach the network is retried later instead of being called safe.</p>
    </td>
    <td width="45%" align="center" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/detail-dark.png">
        <img src="docs/images/detail-light.png" width="260" alt="A Keyhole app detail page with the per-service breakdown; the app name and icon are blurred">
      </picture>
    </td>
  </tr>
</table>

## Install

Download the latest APK from the [releases page](https://github.com/tusharonly/keyhole/releases/latest) and open it on your phone. Android will warn you about installing from outside the Play Store, which is normal for a sideloaded app.

<details>
<summary><b>Build it from source instead</b></summary>

<br>

You need [Flutter](https://flutter.dev) set up and a device or emulator connected.

```bash
git clone https://github.com/tusharonly/keyhole.git
cd keyhole
flutter pub get
flutter run          # run it on the connected device
flutter build apk    # or produce an installable APK
```

</details>

## Reading the results

| Label | What it means |
|---|---|
| **Exposed** | Anyone with the app's public keys can read this service |
| **Secure** | The service refused the unauthenticated request |
| **Could not check** | The request never got a clear answer, usually offline or rate limited, so it is retried later |
| **Incomplete** | A backend was found, but not everything needed to test it was |
| **No backend** | No Firebase or Supabase credentials were found in the app |

## Please use it responsibly

This is for checking your own apps, doing security research, and giving developers a heads up when something of theirs is wide open.

If you find an exposed app that is not yours, tell the people who built it and point them at the fix. Look at only as much as you need to be sure it is real, and do not hold on to the data. Poking at services you have no permission to touch can be against the law where you live, so do not do that.

## Contributing

Issues and pull requests are welcome. This is a small side project, so replies might take a while. If you add a check for another backend, keep the probes read only and shallow like the rest.

## License

[GPLv3](LICENSE) © 2026 Tushar Ghige.

<p align="center">Built by <a href="https://x.com/tusharghige">Tushar</a></p>
