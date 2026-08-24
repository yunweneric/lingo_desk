# Cloud setup

Accounts and workspace sync are **opt-in and off by default**. Nothing about a
Firebase project lives in this repository, so a fresh clone builds and runs with
the cloud surface simply absent.

You only need this if you want accounts and cloud sync.

## Why REST, not the FlutterFire plugins

LingoDesk talks to Firebase over its **REST APIs** using the `http` package.
There is no `firebase_core`, `firebase_auth`, `cloud_firestore` or
`google_sign_in` dependency.

The native SDKs exist for realtime listeners and offline persistence. This app
uses neither — local storage is the source of truth and sync is a manual
push/pull, with live presence explicitly a later roadmap item. Paying for those
features would have meant:

- **No Linux at all.** `firebase_auth` and `cloud_firestore` have no Linux
  implementation, so a shipped platform would have lost the feature entirely.
- **Two Google sign-in code paths.** `google_sign_in` has no Windows support, so
  desktop needed a hand-written OAuth flow anyway — and on Apple the plugin
  wants the reversed client id as a URL scheme in a tracked `Info.plist`.
- **Firebase's CocoaPods deprecation.** FirebaseCore stops publishing to
  CocoaPods after October 2026, moving to Swift Package Manager.
- **Native build weight** — the Google Services Gradle plugin on Android and the
  Firebase C++ SDK on Windows.

REST needs none of that and behaves identically on every platform. What it gives
up is realtime listeners and an offline cache, neither of which this app used,
plus token refresh becomes ours to own — see `AuthRemoteDataSource`.

Note CocoaPods is still required on Apple for the *other* plugins (file picker,
secure storage, path provider, url launcher). Removing Firebase took the macOS
pod count from 34 back to 6.

## Quick start

Two environments, one file each. Both are gitignored;
`env/env.example.json` is the committed template that seeds them.

| File | Environment | Used by |
|---|---|---|
| `env/dev.env.json` | dev | the **· dev** launch configurations |
| `env/env.json` | prod | the **· prod** launch configurations, and release builds |

```bash
cp env/env.example.json env/dev.env.json    # dev
cp env/env.example.json env/env.json        # prod
# fill each in, then:
fvm flutter run -d macos --dart-define-from-file=env/dev.env.json
```

In VS Code every app launch configuration comes in a **· dev** and a **· prod**
pair and already passes the right file, so F5 picks it up. Create both files
first or the launch fails on a missing one.

The pair differ only in *which project they point at* — both build in debug, so
hot reload still works. Point them at two separate projects and a local
experiment cannot touch real accounts or real translations.

Leaving values blank is fine and is the normal state: `FirebaseConfig.isConfigured`
is false, `CloudAvailability.isEnabled` stays false, and the Account and Cloud
panes report themselves unavailable instead of failing.

## The four keys

That is the whole configuration:

| Key | Where it comes from |
|---|---|
| `FIREBASE_PROJECT_ID` | Project settings → Project ID |
| `FIREBASE_API_KEY` | Project settings → the **Web** API key |
| `GOOGLE_OAUTH_CLIENT_ID` | Google Cloud → Credentials → OAuth client, type **Desktop app** |
| `GOOGLE_OAUTH_CLIENT_SECRET` | Issued with that client |

Two notes that will cost you an hour if missed:

- **It must be the Web API key.** Firebase auto-creates Android and iOS keys with
  platform restrictions that reject plain HTTPS calls. The web key is
  unrestricted by default, and one key serves every platform because every
  platform makes the same REST call.
- **One Desktop OAuth client covers everything.** The loopback flow is identical
  code on macOS, Windows, Linux, Android and iOS, so there is no per-platform
  client to create. The web has no `dart:io` and therefore no loopback server:
  Google sign-in is unavailable there and email/password is used instead.

Leave the two Google keys blank and the Google button is simply not drawn —
`GoogleAuthDelegate.isAvailable` is what the account page asks.

The client secret is not confidential in the usual sense: RFC 8252 §8.5 says an
installed app cannot keep one, and PKCE is what actually protects the exchange.
It stays out of the repo regardless.

## Setting up a project

1. Create a Firebase project.
2. **Authentication → Sign-in method**: enable **Email/Password** and **Google**.
   Until you do, every sign-in fails with `CONFIGURATION_NOT_FOUND`, which the
   app surfaces as "that sign-in method is not enabled".
3. **Firestore Database**: create one. Pick the location carefully — it is
   permanent.
4. Register a **Web app**, which is where the API key comes from. You do *not*
   need to register Android or Apple apps: REST does not use them, and no
   `google-services.json` or `GoogleService-Info.plist` is involved.
5. Deploy the rules (below).
6. Create the Desktop OAuth client for Google sign-in.

The `firebase` CLI can do most of 1–5:

```bash
firebase projects:create my-project-dev --display-name "My Project Dev"
firebase apps:create WEB "LingoDesk Web" --project my-project-dev
firebase firestore:databases:create "(default)" --location eur3 --project my-project-dev
firebase apps:sdkconfig WEB <appId> --project my-project-dev   # read the key out
```

Step 2 and step 6 are console-only. There is no CLI command for auth providers,
and Google has no API for creating OAuth clients at all.

## Why nothing is committed

LingoDesk is open source. A committed API key on a public repo gets scraped:
`firestore.rules` stops anyone reading your data, but nothing stops a stranger
spending your request quota or filling your auth tenant with sign-ups.

`.gitignore` covers `env/*` (except the template), plus `firebase.json`,
`.firebaserc` and the native config files — the last of these are not used at
all, but are ignored so a stray `flutterfire configure` cannot commit one.

## Security rules

```bash
firebase deploy --only firestore:rules --project my-project-dev
```

`firestore.rules` **is** committed — it holds no project-specific values, and
rules are worth reviewing in public. Each user gets their own subtree and
everything else is denied:

```
users/{uid}/{document=**}   allow read, write: if request.auth.uid == uid
```

Rules apply to REST exactly as they do to the SDKs — the same enforcement path —
so the id token on each request is what authorises it. An unauthenticated read
returns 403.

## Release builds

CI builds without any env file and therefore ships cloud-disabled binaries,
which is the right default for a public repo — a fork's release should not carry
your project's keys. Release builds should use the **prod** file, `env/env.json`.

To ship cloud-enabled builds, store the file contents as a repository secret and
write it out before the build step:

```yaml
- name: Write env/env.json
  if: ${{ secrets.LINGODESK_ENV_JSON != '' }}
  run: mkdir -p env && echo '${{ secrets.LINGODESK_ENV_JSON }}' > env/env.json

- name: Build
  run: |
    fvm flutter build macos --release \
      $([ -f env/env.json ] && echo --dart-define-from-file=env/env.json)
```

Guarding on the secret keeps the workflow green for forks that do not have it.

## Data layout

```
users/{uid}/apps/{appId}             name, locales, icon, timestamps, keyCount
users/{uid}/apps/{appId}/chunks/{i}  { entries: { "nav.home": {"en": "Home"} } }
```

- Entries are split into chunks of ~500 sorted keys. A Firestore document is
  capped at 1 MiB; chunking keeps a large app well inside that. Stale chunks are
  deleted on re-push, so an app that shrank does not read back keys that no
  longer exist.
- **`projectPath` and `languageFiles` are never pushed.** They describe where
  files sit on one particular machine. A pulled app is relinked to a local
  folder by importing it, not by inheriting another machine's paths.
- Firestore's REST format tags every value with its type
  (`{"stringValue": "x"}`); `FirestoreValue` in `core/firebase` does that
  conversion in one place.

## Sessions

Identity Toolkit issues an id token that lives one hour, plus a long-lived
refresh token. `AuthRemoteDataSource` refreshes two minutes before expiry, and
the cloud layer asks for a token per operation rather than holding one, so a long
editing session cannot carry an expired token into a push.

Only the refresh token is persisted, via `AuthSessionStore` — keychain where one
is reachable, with the same plaintext-preferences fallback as the AI keys. An
ad-hoc-signed macOS build gets `errSecMissingEntitlement` for every keychain
call, and refusing to remember the session at all would be worse than a fallback
that is no less safe than the AI keys already sitting beside it.
