[![CI](https://github.com/alex99ka/print-studio/actions/workflows/ci.yml/badge.svg)](https://github.com/alex99ka/print-studio/actions/workflows/ci.yml)

# סטודיו הדפסה

CRM for a one-person 3D-printing studio (microphone flags from the
[Flag Maker](../Flag%20Maker)). Built on the `app-shell` starter: one Flutter codebase
for **Android, Web (installable, the iPad) and Windows**, with Google sign-in,
fingerprint, silent updates, pushes, error codes, diagnostics, walkthrough,
export, Drive backups, light/dark, RTL.

## What it does

- **Customers**, each with one permanent **portal link** (a secret token; no
  account) that shows all their orders: waiting for approval / approved.
- **Requests → versions.** A version is a Flag Maker export: preview PNG, the
  Bambu 3MF, the design recipe, and two GLBs (the print plate, and the flag
  assembled on the microphone). It lands as a **draft**; "פרסם ללקוח" shows it
  on the portal. When one is already waiting, Alex either replaces it or offers the new one beside it
  (`offeredVersionIds`): the client then picks one of them and approves it.
- **Portal** (`server/app/static/portal.html`, Hebrew/English): 2D / 3D /
  on-the-mic views, comments **pinned** on the picture or the 3D model, a
  quote before VAT + 18% VAT + total, and **one-step approval** of the current
  version (or one of those offered side by side) and price. Approval locks the request (version, price, quantity).
- **Statuses**: טיוטה → ממתין לאישור → אושר → בהדפסה → מוכן → נמסר → שולם.
  While waiting, the client may cancel instead: הלקוח ביטל (`declined`).
  Customer comments and approvals push to the app (type `client`).
- **Flag Maker link** (PC): "Send to CRM" in the Flag Maker uploads the next
  version with a paired key (CRM › הגדרות › חיבור ה-Flag Maker); the CRM opens a
  version back in the Flag Maker (`--crm-version`) and the approved 3MF in
  Bambu Studio.
- **Customer page**: every request of the customer, what they paid and what is left (in total and per
  order), record a payment, add a request for them. Beside the list on a wide screen.
- **Deadlines**: a day per request (calendar), shown in the lists (amber from the first reminder, red once
  passed). The Pi pushes at 09:00 (switch `deadlines`) when printing must start, the day before, on
  the day and the day after if missed (`jobs.deadline_reminders`).
- **One printer** (C-2): every order with a deadline is laid on the X2D back to back, as late as it can, ending
  2 days before its deadline and before the next one starts (`print_schedule` in `jobs.py` = `printSchedule`
  in `studio.dart`). Print time still ahead: Gift Factory's `printHours` less the plates done, else the Flag
  Maker's `printMinutes` per unit × quantity (B8), else one day. "לוח מדפסת" (ribbon) lists it; the "start
  printing" push comes on an order's start day, and one push a morning names every order whose start has
  already passed (the printer can no longer make it).
- **Gift Factory link** (below): event-gift runs report their quote, progress and real cost here; the client
  sends a guest list through the portal.
- **Shop website** (below): the "אתר" tab manages the public shop site: its call-back requests, products,
  pictures and every sentence.

## Gift Factory link

[Gift Factory](../3d%20manager) plans and prints runs of 20–500 event gifts (names per guest, plates,
slicing, cost, failures). It talks to the Pi with its own key (CRM › הגדרות › חיבור Gift Factory; pasted in
Gift Factory's "CRM request…"), next to the Flag Maker's, on `/gf/...` routes
(`server/app/giftfactory.py`). The contract, **v1**, is [`server/GIFT_FACTORY.md`](server/GIFT_FACTORY.md):
change it only as a `contract: 2` beside v1, since Gift Factory's `tests/check_crm_link.py` holds it.

- **C1 quote**: the request's "ייצור" card shows Gift Factory's quote (units, plates, hours, finish day, unit
  cost, suggested price, breakdown); "שימוש כהצעת מחיר" fills the quote form. Alex still saves and sends it.
- **C2 spin**: a Gift Factory version's 3D view is 10 × 10 = 100 turns (`spinGrid` stored per version;
  the Flag Maker's stay 6 × 6).
- **C2 name check**: a version from Gift Factory can carry `names.jpg`, shown in the portal as a third
  picture ("בדיקת שמות"), watermarked, asking the client to check every spelling before approving.
- **C3 guest list**: the portal offers a template (.xlsx) and takes the client's list back (.xlsx/.csv,
  checked on the Pi); the app shows the summary and downloads the file; Gift Factory imports it.
- **C4 progress**: plates, units OK/target, failures and finish day on the request; one push per finished
  plate or new failures (switch: "production"); the client sees one line (units and day).
- **C5**: "פתח ב-Gift Factory" on the PC starts `pythonw.exe <Gift Factory>\app\main.py --crm-request <id>`
  (asked for once; the defaults are the desktop shortcut's target).
- **C6 real profit**: approved price before VAT − Gift Factory's actual cost, per order and summed in the
  money tab.

The server alone writes `requests/{id}.production` and `.guests`; the rules refuse them to the app, and every
app write to a request is a field update, so none drops them.

Records are in Firestore (the rules check every app write). Files live on the
Pi (`DATA_DIR/files/<version id>/`; Firebase Storage needs Blaze) and are
zipped to Drive once each by the daily backup. The customer only ever talks to
the Pi, which writes their comments and approvals with the Admin SDK.

## Flag Maker routes

All with the Flag Maker's `X-Studio-Key` (401 without it); `crm_link.py` and `app/tests/check_crm_link.py` hold
the older ones. Added in 0.5.0, all optional for the Flag Maker:

- **B8 estimate**: `POST /fm/requests/{rid}/versions` also takes form fields `printMinutes` (whole minutes),
  `grams` (number), `costAgorot`, `suggestedAgorot` (agorot, whole numbers ≥ 0), all **per unit** and each
  optional (422 when negative or not a number). Kept on the version as `estimate`; the request shows the newest
  one and "שימוש כהצעת מחיר" fills the quote form with the suggested price.
- **B5 printed**: `POST /fm/requests/{rid}/printed` moves אושר / בהדפסה → מוכן with one push; 409 from any other
  status, 404 unknown request. Answer `{"ok": true, "status": "ready"}`.
- **B12 problems**: `POST /fm/problem` `{"version", "code", "message"}`, from 0.6.0 also optional `title` (≤ 200,
  what failed) and `todo` (≤ 500, what to do) → Alex's Telegram as `🐞 <code> Flag Maker <version>: <title>. <message>.
  To do: <todo>.` (root `ERRORS.md`), at most 10 an hour (429), same as Gift Factory's (`server/GIFT_FACTORY.md` › C-0 additions).

Added 16.12.2026 (server only, for the phone Flag Maker `flag-maker-mobile`):

- **latestVersionId**: each item of `GET /fm/requests` also has `latestVersionId`, the id of the request's newest
  version when it has a recipe (made by Flag Maker on the PC or the phone), else `null`; open it with
  `GET /fm/versions/{id}/recipe`. Stored on the request by every upload; requests from before are filled at server start.
- **Versions of a request** (18.12): `GET /fm/requests/{rid}/versions` (Flag Maker key) lists every version, newest
  first: `id`, `n`, `state` (`draft`/`published`/`approved`/...), `note`, `source`, `createdAt` (ISO UTC), `hasRecipe`
  (only those open with `GET /fm/versions/{id}/recipe`). 404 for an unknown request.

Added in 0.5.5 (C-6, for the flag-creation skill F-7):

- **Logo photos**: `GET /fm/logos` → every customer with logo photos, also those with no request yet, newest
  upload first: `[{"customerId", "name", "kind" ("mic"/"gift"/null), "count", "updated", "photos": [{"id",
  "type" (image/jpeg, image/png or image/webp), "size" (bytes), "uploaded"}]}]`; times ISO UTC.
  `GET /fm/customers/{cid}/logos/{id}` → that photo, the original exactly as uploaded (404 unknown).
  Photos are added in the app (customer page, or the new-customer dialog): JPEG/PNG/WebP, 25 MB each, 30 per
  customer, stored on the Pi in `DATA_DIR/logos/<customerId>/`, in the Drive backup, deleted with the customer.
  A request's product photos use the same routes under `/studio/requests/{rid}/photos` (signed-in only, never on the
  portal), stored in `DATA_DIR/photos/<requestId>/`, in the Drive backup, deleted with the request.

## Cross-repo checks

Both need the repo secret **`CROSS_REPO_TOKEN`**: a fine-grained GitHub token (Settings › Developer settings ›
Fine-grained tokens), resource owner `alex99ka`, **only** the repos `interview-flag-maker`, `gift-factory`
(the Bambu Gift Factory, `gift-factory-orca` before its rename) and `gift-factory-website`, permissions **Contents: Read-only** and **Issues: Read
and write** (Metadata: Read-only comes with it), longest expiry. Without it both stay off (a warning, a skipped test).

- **Contract alarm** (C-3, `.github/workflows/contract-alarm.yml`): a push to main that changes the Flag Maker's
  `/fm/` code in `studio.py`, `giftfactory.py` / `GIFT_FACTORY.md` or `website.py` opens an issue in that app's repo.
- **The Flag Maker's client in CI** (C-4, `server/test_flagmaker_client.py`): CI checks out the Flag Maker's
  `app/crm_link.py` and sends a version through it to the server it just built. Locally:
  `FLAG_MAKER_APP="../../Flag Maker/app"` with the emulator (COMMANDS.md). Gift Factory's half waits for a CRM
  client it can run headless (OPERATION.md log).

## Shop website

The public shop ([`..\website`](../website), Next.js on Vercel) is managed from the **אתר** tab; the code is
`server/app/website.py`, `lib/studio/website.dart` and `lib/ui/website_view.dart`. The contract is the
website's `supabase/schema.sql`, `src/data/site.ts` and `src/data/gifts.ts`; this repo never edits that project.

- **Supabase** is the site's database (`gifts`, `site_texts`, `leads`). Only the Pi holds its service role
  key (`SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY` in the Pi's `.env`) and talks plain PostgREST; the app
  goes through the Pi's `/website/...` routes, all behind sign-in. The site re-reads Supabase every 5 minutes.
- **Products**: add (hidden until it has a picture), edit, delete. `size_mm` and `spin` are the renderer's
  and `photo` follows `photo.jpg`: none is editable by hand.
- **Pictures** live on the Pi in `data/gifts/<slug>/` and are public at `/gifts/<slug>/<file>` (the site's
  `NEXT_PUBLIC_ASSET_BASE`, through the Pi's Funnel until there is a domain): a year's cache with `?v=<time>`, an hour without.
  Only `photo.jpg`, `still.jpg`, `top.jpg`, `spin-0.jpg` … `spin-6.jpg` are ever stored or served: no models.
  `photo.jpg` is uploaded in the app (JPG/PNG/WebP up to 15 MB, saved as a JPEG of at most 2000 px).
  The drawn ones come from Gift Factory 1.1.0 › Library › Shop pictures (the website's `tools/render_gifts.py` before it):
  `POST /website/gifts/<slug>/renders`, header `X-Studio-Key` (הגדרות › חיבור תמונות האתר),
  multipart fields `still`, `top`, `spin-0` … `spin-6` (JPEG, any subset) and `meta` =
  `{"size_mm": [x, y, z], "spin": {"cols", "rows", "start": [row, col], "tile"}, "gift": {…}, "unit_minutes": 7.5}`.
  `unit_minutes` (optional, > 0, B13) is one unit's measured print time; it stays on the Pi (not a Supabase
  column) and the product page suggests `lead_days` from it (`ceil(min_qty × minutes / 1440) + 2`) for Alex to
  take or leave. `nameOn` (optional, 0.6.0, C-10) = `{"still": {"x", "y", "w", "angle"}, "spin": {…}}`: where `{name}`
  lands on `still.jpg` and on the spin's start view, centre `x`, `y` and width `w` as fractions 0–1 of the picture,
  `angle` in degrees (default 0); either may be left out. It is stored as the `gifts.name_on` jsonb column (the
  website multiplies by 100 for its `NameSpot`); a render without it leaves the stored one as it was. `gift`
  (`name`, `text`, `kind`, `min_qty`, `lead_days`, `published`, `feature`, `sort`) is optional and creates the
  product only when the site does not have it yet: what was edited in the CRM is never overwritten.
- **Wording**: `server/app/static/site_texts.json` is the code's wording per key (`hero.h1`,
  `how.steps.0.t`), made by `node tool/site_texts.mjs` from the website's `site.ts`; rerun it and deploy the
  server when `site.ts` changes. An override is a `site_texts` row holding only the languages that differ;
  "איפוס" deletes the row. Dropping a placeholder (`{name}`, `{n}`) warns before saving.
- **Call-back requests** (`leads`, personal data: signed-in users only): newest first, a status
  (`new` / `called` / `opened` / `dropped`), delete by holding the card (right-click on the PC; asks first;
  `DELETE /website/leads/<id>`, 0.6.1), and "צור לקוח + בקשה", which finds or adds the customer by phone and
  opens a request with the amount (else the guests), the product, the wedding day and the gifts they liked,
  then marks the lead `opened`. Since 0.5.0 (B3) a lead may carry `gift` (the product slug the form was sent
  from, `text`, nullable) and `qty` (`int`, nullable): the website adds both columns to `leads` and sends them;
  without them nothing changes. The request keeps the slug as `gift` (B4; Alex can also pick it on the request).
  Since 0.7.7 (C-12) a lead may also carry `design` (`jsonb`, nullable, ≤ 4 KB): `{"template", "texts": {key: text},
  "fonts": {key: name}, "colours": {key: "#RRGGBB"}}` from the website's editor. The request keeps it as `design` and
  Gift Factory reads it (`server/GIFT_FACTORY.md`); a lead without it, or with another shape, opens the request without one.
- **New lead alert**: the site calls `POST /website/lead` (its `LEAD_WEBHOOK_URL`) with `{name, guests,
  wedding_date, gift, qty}` (all optional) and the shared key in `x-key` (`LEAD_WEBHOOK_KEY` on both sides, compared in constant time); the studio gets a `client` push
  that opens the list. The phone number is not in the push.
- Errors are `W1`–`W6` (`lib/core/errors.dart`), carrying the server's plain words.

## Start a new app from this

```sh
git clone https://github.com/alex99ka/print-studio <slug> && cd <slug>
rm -rf .git && git init
python tool/new_app.py --name "שם האפליקציה" --slug <slug> --id com.alex99ka.<id>
flutter pub get
```

Then the one-time setup below, in order. Everything is on free tiers.

1. **Firebase project** (Spark): `firebase.cmd projects:create <id>`. In the console:
   Authentication → Google on; Firestore (me-west1) with delete protection.
   Register a web app and an Android app; put both configs in
   `lib/firebase_options.dart` and the web one in `web/firebase-messaging-sw.js`.
2. **Allowlist**: create `config/access` = `{emails: [...], earlyUsers: [<you>]}`
   and `config/app` = `{minVersion: "0.0.0"}` in the console. Deploy the rules:
   `firebase.cmd deploy --only firestore:rules --project <id>`.
3. **Google sign-in clients** (Google Cloud console → APIs & Services →
   Credentials, same project): the *Web client* Firebase created (its id is
   `GOOGLE_WEB_CLIENT_ID`), and a new *Desktop app* client for Windows
   (`GOOGLE_DESKTOP_CLIENT_ID` / `_SECRET`). Add the release key's SHA-1 and
   SHA-256 to the Android app in Firebase.
4. **Release key**: `keytool -genkeypair -keystore ~/.keystores/<slug>.p12
   -storetype PKCS12 -alias <slug> -keyalg RSA -keysize 4096 -validity 10000`.
   **Back it up to Drive now.** `android/key.properties` (gitignored) points
   at it for local builds.
5. **GitHub** (public repo, so updates need no token): secrets
   `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`,
   `GOOGLE_DESKTOP_CLIENT_SECRET`, `FIREBASE_SERVICE_ACCOUNT` (a key with only
   *Firebase Hosting Admin*); variables `ANDROID_KEY_ALIAS`,
   `GOOGLE_WEB_CLIENT_ID`, `GOOGLE_DESKTOP_CLIENT_ID`, `FIREBASE_PROJECT`,
   `SERVER_URL` (empty without a server).
6. **The home server** (optional, `server/`): see below.
7. **First release**: CHANGELOG section, tag, push. Install the APK on your
   phone by hand once; from then on it updates itself.

## How it fits together

```
Android / Windows / Web ── Firebase Auth (Google) · Firestore (rules = backend) · FCM
        │  updates                                   ▲
        ▼                                            │ Admin SDK
GitHub Releases ◄── release.yml (tag)        Pi: server/ (Docker, Tailscale Funnel)
  latest release + live web                    /health · /report → Telegram
                                               pushes · daily Drive backup
```

- **Updates.** Android and Windows read GitHub's releases list, pick the newest
  build for their platform (prereleases only for `earlyUsers`), check its
  SHA-256 and download it in the background (Android: Wi-Fi only, with a
  progress notification). Android 12+ installs it 10 minutes after the app
  leaves the screen; Windows when the window closes. Play Protect still asks
  "Scan app" once per build: that's normal for sideloaded apps. The web
  checks `version.json` and offers a reload.
- **Kill switch.** Raise `config/app.minVersion` and every older build shows
  only "צריך לעדכן" and stops writing. Do it whenever a release changes the
  shape of synced data.
- **No prerelease step.** Alex is the only user, so a tag publishes the release
  as the latest and deploys the web build live (`release.yml`).
- **Errors** (`lib/core/errors.dart`): what failed, why, what to do, and a
  letter code. **Diagnostics** and **problem report** are in Settings.

## Cost

| Service | Free limit | What uses it |
|---|---|---|
| Firestore | 50k reads, 20k writes a day; 1 GiB | The apps; the server polls every minute (≥ 1,440 reads a day per poller), and every rules check reads `config/access` once per request. |
| Hosting | 10 GB stored, 360 MB a day | The web app. |
| Auth, FCM | Free | |
| GitHub Actions, Releases | Free for a public repo | CI, builds, downloads. |
| GitHub API | 60 unauthenticated calls an hour per IP | The update check: at start and at most every 6 hours. |
| Drive | The account's own space | One JSON a day, 30 kept. |
| Pi | Electricity | `server/`. |

## Security

- **Firestore rules** are the boundary; `firestore-tests/` checks every allow
  and deny in the emulator. The allowlist is `config/access.emails`, read by
  the rules, the app and the server alike.
- **Secrets are never in the repo**: keystores in `~/.keystores`, the server's
  key and `.env` on the Pi (mode 600). `.gitignore` blocks them as a backstop.
  The Firebase config files are public by design.
- **Service accounts** get one job each: the server's (*Cloud Datastore User* +
  *Firebase Cloud Messaging API Admin*), Hosting deploys (*Firebase Hosting
  Admin*). The Drive backup token has only `drive.file`.
- **`GET /health`** (no sign-in, no secrets): `ok`, `last_backup` (ISO time of the last good Drive backup), `backup`,
  `telegram` (configured or not), and from 0.6.0 `version` (the server's release) and `gf_backup` (ISO UTC time of
  Gift Factory's newest daily zip on the Pi, `null` when none). The root `check.py` reads it every morning. The
  restore check (COMMANDS.md) proves the backup opens; Telegram reminds on the 1st of each month.
- **Signing**: the keystore is decoded only on a runner that runs no project
  code, then deleted. A lost key means every user must uninstall to update.
- **Updates** install only if the SHA-256 matches the release and, on
  Android, the signature matches the installed app.

- **The shop website's Supabase service role key** is only in the Pi's `.env`: never in the app, a web
  bundle or git. The Pi's `/gifts/...` pictures are the one public, unauthenticated read.

Known limits, accepted for a household app: the website's product pictures are on the Pi only (not in the
Drive backup: keep the original photos; the drawn ones are redrawn by the script); anyone who can publish releases
on the GitHub repo can ship an update (keep 2FA on); an item's "added by" is
not enforced by the rules (undo restores others' items); the Windows installer
is unsigned, so SmartScreen warns on first install.

## Versioning

SemVer in `pubspec.yaml`; the tag must equal it. Bump in the commit that
ships. The Android versionCode is `MAJOR*1000000 + MINOR*1000 + PATCH`.
Settings and the sign-in screen show the version.

## Releasing

Move `[Unreleased]` in CHANGELOG.md under the new version (in Hebrew, for the
users: it becomes the release notes and the in-app what's-new), add walkthrough
steps tagged with the version for anything user-facing (`lib/core/tour.dart`),
bump `pubspec.yaml`, commit, then:

```sh
git tag X.Y.Z && git push --atomic origin main X.Y.Z
```

Rules changes are deployed **before** the tag.

## The home server (`server/`)

FastAPI in Docker on the Pi, published by Tailscale Funnel. On the Pi:

```sh
mkdir -p ~/docker/<slug>/data && cd ~/docker/<slug>
# from the PC: git archive HEAD:server | ssh pi5 "tar -x -C ~/docker/<slug>"
nano .env   # GOOGLE_CLOUD_PROJECT, GITHUB_REPO, APP_NAME, PORT, TELEGRAM_*, DRIVE_*, SUPABASE_*, LEAD_WEBHOOK_KEY
chmod 600 .env data/service-account.json
docker compose up -d --build
```

- Telegram: **every app uses the same shared bot**; don't make a new one.
  Copy `TELEGRAM_BOT_TOKEN` and `TELEGRAM_CHAT_ID` from another app's `.env` on
  the Pi. Each message starts with `APP_NAME`, which is how you tell apps
  apart. Servers only call `sendMessage`, never `getUpdates` or a webhook,
  because another service may be reading the bot's updates. Only the first
  time ever: create the bot with @BotFather, message it once, and read your chat
  id from `https://api.telegram.org/bot<token>/getUpdates`.
- Drive: `python server/tools/drive_token.py <desktop client id> <secret>` on
  the PC prints the three `DRIVE_*` lines.
- Add an Uptime Kuma HTTP monitor for `<SERVER_URL>/health`.

## Develop

```sh
flutter run -d windows        # or chrome, or a phone
flutter analyze && flutter test
cd firestore-tests && npm ci && npm test
cd server && python -m venv .venv && .venv/Scripts/pip install -r requirements-dev.txt && .venv/Scripts/pytest -q
```

Flutter is at `C:\src\flutter\bin` on this PC (not on PATH).
