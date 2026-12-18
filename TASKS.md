# What's left

## עליך (Alex)

In order (README › Start a new app, steps 1–5). The code is ready and tested;
without these the app connects to nothing.

1. ✅ Firebase project `print-studio-1786a`, Google sign-in on. (Claude
   registered the Web and Android apps and filled the configs.)
2. ✅ Firestore `(default)` in `me-west1`.
3. ✅ (Claude created them 26.10.2026.) In Firestore:
   - `config/access` = `{emails: ["alex99ka@gmail.com", "alex98ka@gmail.com"], earlyUsers: ["alex99ka@gmail.com"]}`
   - `config/app` = `{minVersion: "0.0.0"}`

   Then (or tell Claude to): `firebase.cmd deploy --only firestore:rules --project print-studio-1786a`
4. **OAuth clients** (Google Cloud › APIs & Services › Credentials, project
   print-studio-1786a):
   - ✅ Web client ID: `256993487907-nfkq6n19l6e2brnqav8vtm8uc2c88s2v.apps.googleusercontent.com`
     (public; GitHub variable `GOOGLE_WEB_CLIENT_ID`). Rules deployed 26.10.2026.
   - ✅ Desktop app client for Windows (secret in GitHub secrets, 26.10).
5. ✅ **Signing key** in `~/.keystores/print-studio.p12` (GitHub secret 26.10).
   Make sure it is backed up to Drive.
6. ✅ **GitHub repo** `alex99ka/print-studio` + secrets and variables (26.10).
7. ✅ **Pi**, live 26.10 (key + Funnel done by Alex; app runs with
   `--dart-define=SERVER_URL=https://pi5-home-server-ts.tail4f470e.ts.net:8443/print-studio`).
   Setup notes (Claude did: `~/docker/print-studio` with code, `.env` without
   secrets, image built; service account `print-studio-server` with Datastore
   User + FCM Admin). Address decided 26.10:
   `https://pi5-home-server-ts.tail4f470e.ts.net:8443/print-studio` (a path on
   virmeshulka's port; the Pi is moving to another server soon). Left for you,
   from Git Bash on the PC:
   - key straight onto the Pi: `gcloud iam service-accounts keys create - --iam-account=print-studio-server@print-studio-1786a.iam.gserviceaccount.com | ssh -i ~/.ssh/pi5 alex99ka@pi5-home-server "umask 077; cat > ~/docker/print-studio/data/service-account.json"`
   - publish: `ssh -i ~/.ssh/pi5 alex99ka@pi5-home-server "docker exec tailscale tailscale funnel --bg --https=8443 --set-path /print-studio http://127.0.0.1:8010"`
   - ✅ (19.11) Telegram lines in its `.env`, copied from `~/todo-notifier/.env` (the shared bot); a test message arrived.
7a. ✅ **H1 backups** (stale until 19.11: the Drive backup has run every night since late October, 24 days kept on 19.11).
   0.6.0 (C-7): `/health` gives `version` and `gf_backup`; `server/tools/restore_check.py` downloads and opens the
   newest backup (first run 19.11: 5 customers, 12 requests, 18 versions, 9 payments; the GF zip of 18.11 opens with
   83 files; no logo photos exist yet). Telegram reminds on the 1st of each month to run it (COMMANDS.md).
8. ✅ (19.11: the Flag Maker's live check passed with its saved key) Once the server is up: CRM › Settings › "חיבור ה-Flag Maker", then paste the
   address and key in Flag Maker › Send to CRM.
9. ✅ 15.11 Released as **0.4.0** (0.3.5 was never tagged): discounts, price-only portal, reports, and the
   "אתר" tab. Rules and the Pi server deployed the same day.
10. **Shop website, what is left** (the CRM side is live since 15.11: Supabase project `vzjqsofiunxhmtjalvtr`
   with the schema, its keys and `LEAD_WEBHOOK_KEY` in the Pi's `.env`; the key is also in
   `~/.keystores/lead_webhook_key.txt`; the site is on Vercel at https://website-blue-alpha-78.vercel.app):
   - The website session: read `site_texts`, make `tools/render_gifts.py` upload to the CRM and import the 8
     gifts, send the lead key as `x-key`, add `?v=` to picture URLs (README › Shop website).
   - Only after the gifts are in Supabase, on Vercel: `SUPABASE_URL` (no `/rest/v1`), `SUPABASE_ANON_KEY`,
     `SUPABASE_SERVICE_ROLE_KEY`, `NEXT_PUBLIC_ASSET_BASE` and `LEAD_WEBHOOK_URL`, then `npx.cmd vercel --prod`.
   - No domain yet (Alex wants a .co.il one later), so no Cloudflare Tunnel: pictures and the lead alert go
     through the Pi's Funnel address, `https://pi5-home-server-ts.tail4f470e.ts.net:8443/print-studio`.
   - Vercel's free plan is for non-commercial sites: decide before advertising the address.

## אצל Claude

1. ✅ Server, portal, rules, file backup, tests (server 42, rules 15 on 4.11).
2. ✅ App: palette A, tabs + ribbon, requests, customers, quotes, comments, PC
   (Bambu, Flag Maker). 29 Flutter tests on 4.11. Quote discounts and the
   monthly/quarterly report in 0.3.5.
3. ✅ Firebase configs filled (`lib/firebase_options.dart`,
   `web/firebase-messaging-sw.js`, `.firebaserc`).
4. ✅ Flag Maker code (`Flag Maker\app\crm_link.py`, Send to CRM button,
   `--crm-version`). Released in 5.6.0 (item 9).
5. ✅ Web live 26.10 at https://print-studio-1786a.web.app (manual
   `flutter build web` + `firebase deploy --only hosting`; CI takes over once
   the GitHub repo exists). Android next, when Alex is home (steps 5–6).
6. ✅ Release 0.1.0 (26.10): APK, Windows installer, web, all green in CI.
   Next: Alex installs the APK; then a 0.1.1 to verify the in-app update.
7. ✅ 26.10 security: the client's link serves only watermarked pictures;
   3D is 36 picture turns (Flag Maker `crm_link.spin`), never a mesh; 3MF via
   the signed-in route. Released 0.1.1 (lock + icon) and 0.1.2 (spin view).
8. ✅ 0.1.3: Alex's printer icon (cut out, `tool/make_icon.py`); the Pi's
   release check is conditional (ETag), so it no longer eats the home
   connection's 60 GitHub calls/hour (that caused the phone's update error).
   Same fix in app-shell `server/app/jobs.py` (uncommitted there).
9. ✅ Flag Maker 5.6.0 released 26.10 (Send to CRM, spin views; packaged, committed, pushed).
   CRM 0.1.4–0.1.6: in-app 3D, handled comments, every pin visible, delete request/customer.
10. ✅ Icon, first release, in-app update checked (0.1.x). Still open: Uptime Kuma
   monitor for `/health`, privacy page.

11. ✅ 29.10 Gift Factory link C1–C6 built and tested (CRM 0.2.0, `server/GIFT_FACTORY.md`). Deployed 29.10:
   rules, server on the Pi, 0.2.0 (then a prerelease; releases go straight to latest since 0.3.1). Left: pair Gift Factory (הגדרות › חיבור Gift Factory) and run its `tests/check_crm_link.py`.

12. 29.10 CRM 0.3.0 built and tested: customer page (requests, paid, left), deadlines with print-time-aware
   reminders, notifications that close (X / swipe) and are seen once, Gift Factory spin 10 × 10. Deployed
   29.10 (rules, server, 0.3.0 pre-release). Next: Gift Factory sets `proof.SPIN_GRID = 10`, `SPIN_TILE = 400`.

13. 30.10 C2b built and tested (CRM 0.3.1): `GET /gf/info`, `views` on Gift Factory versions (plate tabs,
   all-round sheet cols × rows), portal tabs and up/down dragging (`server/GIFT_FACTORY.md` › Views). Deployed
   30.10 (server, 0.3.1 latest; rules unchanged). Next: Gift Factory 0.4.2 can send proofs.

14. ✅ 30.10 The client can cancel an order while it waits (portal "לא מעוניין/ת בהזמנה"; the dialog sends
   notes to a comment first), status `declined` "הלקוח ביטל". Deployed 30.10 (rules, server, 0.3.2 latest).

## For Gift Factory (differences from the handoff's Contract v1, all compatible)

See `server/GIFT_FACTORY.md` › As built. In short: PUT bodies are checked strictly (422 off contract;
`finishDate: null` is fine); `production.updatedAt` is set, not the request's `updatedAt`; timestamps end
`+00:00`, not `Z`; the portal refuses a guest file with a bad amount (Gift Factory skips that row); a request
shows on the portal (and takes a guest list) only after a version is published.

## Next (Alex asked 17.11.2026, not built)

1. ✅ (0.5.1, 18.11: "לצדה, הלקוח בוחר" when publishing; one price for all of them) **Several versions, the client picks one.** Publish more than one version at once; the portal shows them
   side by side and the client approves one specific version (with the price). Today only one version is
   published at a time (`publishedVersionId`) and approval takes that one. Touches the portal, `portal_approve`,
   the rules (a list of published versions) and the request page.
2. ✅ (0.5.0, "תיקון טעות" on a new price hides every earlier price from the client) **A price fixed by mistake stays hidden.** 17.11: Alex published ₪120 by accident, fixed it to ₪150, and the
   client saw the ₪120 (the portal lists earlier quotes as "previousQuotes"). To decide: never show earlier
   prices, or a "תיקון טעות" switch on a new quote that hides the one it replaces (the QuoteDialog line "הלקוח
   יראה ... שהיה מחיר קודם" changes with it).

3. ✅ (0.5.5, 19.11, C-6) **Logo photos on a customer**: camera/gallery/PC, thumbnails on the customer page and in
   the new-customer dialog; `/fm/logos` for the Flag Maker (README › Flag Maker routes).

## After the MVP (not built, to decide)

- ✅ (0.7.8) Image attachment on a portal comment (the client attaches a photo; on the Pi with a
  size limit, shown in the app).
- ✅ (0.5.4) Gift customers sign in with Google on their link (the first account owns it; "שחרור" in the app). Microphone customers keep the link only.
- ✅ (0.7.8) Reopening an approved request, Alex only ("פתח מחדש", or a step before אושר on the step bar: back to
  ממתין לאישור, the approval kept in `approvals`, the client approves again; not once paid). (Search shipped in 0.1.7.)
- Decided 25.11: the Vercel plan and the .co.il domain wait (decide before advertising the site).
- G-2 (18.12): homelab check passed (container `unless-stopped`, no errors since 11.12, Funnel resolves in public DNS,
  app read + write seen in the log, nightly Drive backup 18.12). Not checked: whether `/opt/homelab`'s 02:30 backup
  includes `~/docker/print-studio/data` (that folder needs sudo; ask root or Alex).
