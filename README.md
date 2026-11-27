# Keyhole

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

Keyhole checks the apps on your phone for backend data that is sitting out in the open. A lot of apps talk to Firebase or Supabase using keys that are baked into the APK. Those keys are supposed to be public, so the thing that actually keeps the data safe is the security rules on the server. When nobody sets those rules properly, anyone who pulls the keys out of the app can read the data straight from the backend. Keyhole finds the keys, sends one harmless read request per service, and tells you what came back.

It is an Android app built with Flutter.

<p align="center">
<a href="https://github.com/tusharonly/keyhole/releases/latest" target="_blank">
    <img alt="Get it on GitHub" height="70" src="public/get-it-on-github.png" /></a>
</p>

## The problem it looks for

Take an app that uses Firebase. Its API key and project details ride along inside the APK, because the app needs them to do anything. If the developer locked down their Firestore rules, a stranger with those keys gets nowhere. If they left the rules open, which happens a lot because the quickstart "test mode" rules allow everything, that same stranger can list and read the whole database. The key was never the secret. The rules were.

Keyhole does the tedious part of noticing this across every app you have installed, instead of you checking them one at a time by hand.

## What it checks

Firebase:

- **Remote Config**, config values that anyone can fetch
- **Cloud Firestore**, collections you can read without signing in
- **Realtime Database**, open reads on the `.json` endpoint
- **Cloud Storage**, buckets you can list files from

Supabase:

- Tables left readable because Row Level Security is switched off
- A `service_role` or `sb_secret` key shipped inside the app, which is game over on its own, since that kind of key ignores every rule

Each check only reads. It grabs a single record, a short list of names, or the top level keys, which is enough to show the door is open. It never writes anything and never downloads a whole dataset. The point is to spot the problem, not to make it worse.

## What it does

- Pulls keys straight out of each APK, quickly, on background threads, so a phone packed with apps still gets through in a reasonable time
- Shows every app with a plain verdict: exposed, secure, or could not check
- Lets you open an exposed result and read the real values as a list, a table, or raw JSON, and copy anything you need
- Filters for exposed, secure, Firebase, Supabase, or clean
- Links every finding to the official docs on how to close it
- Remembers results between launches and only re-scans apps that actually changed
- Material 3 styling with light, dark, and system themes

## How it works

1. It lists the apps you installed, skipping the system ones
2. It reads each APK and scans the bytes for anything that looks like a backend key or URL
3. For whatever it finds, it sends one read only request to that service
4. It reads the reply, open, refused, or no clear answer, and rolls that up into a single verdict for the app

## Running it yourself

You will need Flutter set up. Then:

```bash
git clone https://github.com/tusharonly/keyhole
cd keyhole
flutter pub get
flutter run
```

If you just want to install it, grab the APK from the [releases page](https://github.com/tusharonly/keyhole/releases/latest).

## Please use it responsibly

This is for checking your own apps, doing security research, and giving developers a heads up when something of theirs is wide open.

If you find an exposed app that is not yours, tell the people who built it and point them at the fix. Look at only as much as you need to be sure it is real, and do not hold on to the data. Poking at services you have no permission to touch can be against the law where you live, so do not do that.

## Built with

Flutter and Dart, Provider for state, isolates for the heavy APK reading, and a handful of Material 3 Expressive widgets vendored into `packages/`.

## License

GPLv3. See the [LICENSE](LICENSE) file.

<p align="center">Built by <a href="https://x.com/tusharghige">Tushar</a></p>
