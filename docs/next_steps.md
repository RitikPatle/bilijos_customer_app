# Next Steps: Phone OTP via 2factor.in

Goal: send login OTPs through 2factor.in instead of Firebase SMS, to cut the Authentication bill.
Rule: **no other functionality changes, and old users and data stay exactly as they are.**

## 1. Where things stand

| Part | Status |
| --- | --- |
| Cloud Functions code (`functions/`) | Written. Unit tests pass (10/10). **Not deployed. Not tested against real 2factor.in or real Firebase.** |
| App code (OTP send, resend, verify) | Written and analyzed (no errors). **Switched OFF by default**, so the app behaves exactly as before. |
| Firebase config (`firebase.json`) | `functions` block added. |
| 2factor.in account, DLT, API key | **Not done. Needs the client.** |

The switch is one line in `lib/constant/constant.dart`:

```dart
static const bool useTwoFactorOtp = false;   // flip to true only after steps 2-6 below
```

Why OFF by default: the functions are not deployed yet. If the switch were on, phone login would break for everyone.

### What changed in the app (small on purpose)
- `lib/services/two_factor_otp_service.dart` (new): calls the two functions over HTTPS (uses the `http` package you already have, so **no new Flutter dependency** and `pubspec.lock` is unchanged).
- `lib/controllers/phone_number_controller.dart`: "Send OTP" uses the service when the switch is on and the number is `+91`.
- `lib/controllers/otp_controller.dart`: "Send Again" and the verify step use the service on the 2factor.in path.
- `lib/app/auth_screen/otp_screen.dart`: verify now calls `controller.verifyAndSignIn()`. Everything after sign-in (new user, disabled user, role check, addresses, dashboard) is untouched.
- `lib/constant/constant.dart`: the two settings above.
- Numbers that are **not +91** keep using the old Firebase SMS flow, so no user is cut off.

### App-side protection against wasted SMS (active now, works on both the Firebase and 2factor.in paths)
These need no deploy and apply as soon as the app is released, even with the 2factor.in switch OFF.
- **"Send Again" cooldown:** 30 seconds, shown as `Send Again (24s)` instead of the link. It also starts when the OTP screen opens, because an OTP was just sent.
- **Resend cap:** at most 3 resends per OTP screen. After that the user sees a message and must go back.
- **No overlapping sends:** taps are ignored while a send is running, on both "Send OTP" and "Send Again".
- **Number check before any SMS:** India (+91) must be exactly 10 digits starting 6-9. Other countries: digits only, 4-14 long.
- **Resend failures now show an error** (before, the Firebase resend failed silently, so users kept tapping).
- Tunable in `lib/controllers/otp_controller.dart` (`resendCooldownSeconds`, `maxResends`).
- These only stop honest users from wasting SMS. They cannot stop bots that call Firebase directly. That is what section 9 and App Check are for.

## 2. What goes in the Cloud Functions

All code is already in `functions/`. This is what it does, so you can review it.

| File | Purpose |
| --- | --- |
| `functions/index.js` | The two functions: `sendOtp` and `verifyOtp` (region `asia-south1`, max 10 instances). |
| `functions/twofactor.js` | Talks to 2factor.in (send and verify). Never logs or returns the API key. |
| `functions/limits.js` | Abuse limits stored in Firestore. |
| `functions/test/` | Unit tests. Run with `cd functions && npm test`. |

### `sendOtp({ phone })`
1. Checks App Check (if enforcement is on).
2. Accepts only `+91` Indian mobile numbers (`+91` followed by 10 digits starting 6-9).
3. Checks limits (below). Over a limit means an error shown to the user.
4. Asks 2factor.in to send an OTP (it generates the code and returns a session id).
5. Saves `otp_sessions/{sessionId}` with the phone number, so a code can only be used for the number it was sent to.
6. Returns `{ sessionId }`.

### `verifyOtp({ sessionId, otp })`
1. Loads the session. Rejects if missing, already used, older than 10 minutes, or 5 wrong tries already made.
2. Counts the attempt, then asks 2factor.in to check the code.
3. If it matches, marks the session used (one-time).
4. Finds the **existing Firebase user for that phone number** (same UID as before, so all Firestore data lines up). Creates a user only if the number is new.
5. Refuses disabled accounts. Returns `{ token, isNewUser }`. The app signs in with the token.

### Limits (all adjustable without code changes)
| Setting | Default | Meaning |
| --- | --- | --- |
| `OTP_COOLDOWN_SEC` | 30 | Seconds between OTPs to the same number |
| `OTP_MAX_PER_HOUR` | 3 | Per number |
| `OTP_MAX_PER_DAY` | 8 | Per number |
| `OTP_IP_MAX_PER_HOUR` | 30 | Per caller IP (set generously, since mobile networks share IPs) |
| `OTP_GLOBAL_MAX_PER_DAY` | 3000 | Total OTPs per day. **Set this to about 2-3x your normal daily logins.** |
| `ENFORCE_APP_CHECK` | false | Turn on after step 6 |
| `TWOFACTOR_TEMPLATE` | empty | The DLT template name from the 2factor.in panel |

Failed sends still count toward the limits, so a 2factor.in outage can lock a user out for the hour.

### Firestore collections the functions create
`otp_limits` and `otp_sessions` (contain phone numbers or hashes). Only the functions may touch them. See step 5.

## 3. The API key

- The API key you shared in chat is **not written into any file**. It must live only in Google Secret Manager, which the functions read at run time.
- Set it with:
  ```
  firebase functions:secrets:set TWOFACTOR_API_KEY
  ```
  Paste the key when asked. Do the same later with the real key, then redeploy.
- Never put the key in the app, in `constant.dart`, or in git.
- 2factor.in offers IP restriction on API keys. **Do not turn it on**: Cloud Functions has no fixed IP, so every call would be blocked. (A fixed IP needs extra paid networking. Skip it unless you really want it.)
- Rotate the key if it is ever pasted in chat, email or a screenshot.

## 4. Before you deploy (client side)

1. **2factor.in account** with a prepaid balance. Start small.
2. **DLT registration** (entity, header, OTP template). See `docs/scopes/`. Without it, Indian operators block the SMS.
3. **Confirm the API format with 2factor.in.** The code uses the classic OTP endpoints:
   - send: `https://2factor.in/API/V1/{key}/SMS/{phone}/AUTOGEN[/{template}]`
   - verify: `https://2factor.in/API/V1/{key}/SMS/VERIFY/{sessionId}/{otp}`

   The 2factor.in docs we have so far describe the transactional SMS API, not these OTP endpoints, so **check these two against the 2factor.in OTP docs or ask their support**. If they differ, only `functions/twofactor.js` needs changing, and its tests show what to update.
4. **Which Firebase project?** `firebase.json` lists the iOS app under project `foodies-3c1d9` and Android under `biljos-new-27b90`. The app calls the functions in whichever project its own config file points to. Confirm both apps use `biljos-new-27b90`, or deploy the functions to each project.

## 5. Deploy the functions (developer)

Needs the Firebase CLI and the Blaze plan (you already have it). Project default is `biljos-new-27b90` (`.firebaserc`).

```
cd functions
npm install
npm test                                   # must pass
firebase functions:secrets:set TWOFACTOR_API_KEY
firebase deploy --only functions           # ONLY functions. See warning below.
```

> **Warning:** do **not** run a plain `firebase deploy`. The `firestore.rules` file in this repo is the open "test mode" rule (it expired on 2026-10-18) and is probably not what is live. Deploying it could overwrite your real rules. Always use `--only functions`.

One-time setup in Google Cloud:

1. **Allow token creation.** `verifyOtp` signs Firebase login tokens. In Google Cloud, then IAM, find the service account the function runs as (usually the default compute service account) and give it the role **Service Account Token Creator**. Without this, `verifyOtp` fails with a permission error.
2. **Lock the two collections.** In your live Firestore rules, make sure `otp_limits` and `otp_sessions` cannot be read or written by clients:
   ```
   match /otp_limits/{id}   { allow read, write: if false; }
   match /otp_sessions/{id} { allow read, write: if false; }
   ```
   The functions use the admin SDK, which ignores rules. Add these lines into your **live** rules, not by deploying the repo file.
3. **Auto-clean.** In Firestore, then TTL, add a policy on field `expireAt` for collections `otp_limits` and `otp_sessions`.
4. To change any setting from the table in section 2, answer the prompt when `firebase deploy` asks for it, or put it in a file `functions/.env.biljos-new-27b90` (for example `OTP_GLOBAL_MAX_PER_DAY=1500`). Do not put the API key there; keep it in the secret.

## 6. App Check (important, do it right)

App Check stops bots that call your functions directly. It is the main protection against the spike you saw.

1. Firebase console, then App Check: confirm the Android app (Play Integrity) and iOS app (App Attest) are registered. The app already activates App Check in `lib/main.dart`.
2. Deploy with `ENFORCE_APP_CHECK` = false first. Watch the App Check metrics for a few days and confirm most requests show as verified.
3. Then set `ENFORCE_APP_CHECK` = true and redeploy. If real users start failing, set it back to false.
4. Also enforce App Check for **Authentication** in the console.

## 7. Test before turning it on

Use a **debug build** with the switch on (`useTwoFactorOtp = true`) and a small test balance:

- [ ] Existing customer logs in by OTP and lands on **their own account** (same name, addresses, orders).
- [ ] Brand-new number goes to the signup screen and creates an account as before.
- [ ] Wrong OTP shows "Invalid Code". After 5 wrong tries it asks for a new OTP.
- [ ] "Send Again" within 30 seconds shows the wait message. After that it sends.
- [ ] A 4th OTP request in an hour to the same number is refused.
- [ ] A disabled user sees the "disable" message.
- [ ] A non-customer role is signed out with the existing message.
- [ ] A non-+91 number still uses the old Firebase flow.
- [ ] "Send Again" shows a 30-second countdown, then becomes tappable. A 4th resend is refused.
- [ ] Typing `12345` or `00000` in +91 shows "Please enter a valid mobile number" and sends nothing.
- [ ] Double-tapping "Send OTP" sends only one SMS.
- [ ] A valid number from a non-India country code still works (the check is looser there).
- [ ] Email, Google and Apple login still work.
- [ ] Time the SMS on Jio, Airtel and Vi (use priority OTP route).
- [ ] Check the function logs. They show only the last 4 digits of numbers, never the key.

The one thing to check closely is **duplicate accounts**. Pick 3-5 real existing phone users and confirm each lands on the same UID as before (Firebase console, then Authentication).

## 8. Release plan

1. Deploy the functions (step 5). Leave the app switch OFF in production.
2. Test with a debug build (step 7).
3. Set `useTwoFactorOtp = true`, build the release, and ship it to a small group if possible.
4. Watch for 2-3 days: SMS delivery in the 2factor.in dashboard, function errors in the logs, and login failures.
5. Roll out to everyone. **Older app versions keep using Firebase SMS**, so the old cost continues until most people update. The region policy below covers that gap.

**Rollback:** set `useTwoFactorOtp = false` and release a new app version. There is no remote off-switch in this version. If you want one, a later change can read the flag from Firestore or Remote Config.

## 9. Do these now, they need no code and help even before this ships

- Firebase console, then Authentication, then Settings, then **SMS region policy**: allow only the countries you serve (India).
- Turn on **App Check enforcement** for Authentication.
- Turn on **SMS abuse protection (reCAPTCHA)**.
- Add a **billing budget alert** in Google Cloud, and watch the 2factor.in balance.
- In Google Cloud Billing reports, group by SKU and confirm the cost really is SMS.

## 10. Open items and risks

- 2factor.in endpoint format is unconfirmed (step 4.3).
- DLT is required and takes days (step 4.2).
- The functions have never run against real services. Expect some fixing in step 7.
- `isNewUser` now comes from the server on this path. The old path still uses Firebase's value.
- India only. Other countries stay on Firebase SMS, which means the Firebase SMS cost does not disappear completely unless the region policy blocks them.
- If the 2factor.in balance reaches 0, phone login for +91 numbers stops. Set a low-balance alert.
