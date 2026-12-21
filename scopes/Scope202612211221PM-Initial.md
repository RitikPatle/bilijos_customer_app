# Auth Changes: Move Phone OTP from Firebase SMS to 2factor.in

Status: **Proposal / project scope. No code has been changed yet.**

## 1. Why we are doing this

The Firebase bill is high (about ₹17,000 so far this month). Most of it (about ₹14,600, around 85%) is the **Authentication** line.

Email, Google and Apple login are free on Firebase. A cost this large normally comes from **phone login by SMS**, because Firebase charges for every OTP SMS it sends. The cost rises sharply from about Dec 10, which looks like bots or misuse of the phone login, not normal customers.

Goal: **cut the SMS cost, keep all existing users and data, and change nothing else the customer sees.**

> Note: The exact cause must be confirmed first (see Step 1 in section 6). The Firebase billing report by SKU will show whether it is SMS.

## 2. What we want

- OTP SMS is sent through **2factor.in** (Indian SMS provider, prepaid balance) instead of Firebase.
- Customers still log in with their phone number and a 6-digit OTP. The screens look the same.
- Old customers keep their **same accounts, orders, addresses and all data**.
- Email, Google and Apple login are not touched.

## 3. How it works today

1. Customer enters phone number.
2. The app asks Firebase to send an OTP SMS (`verifyPhoneNumber`).
3. Customer types the OTP. The app checks it with Firebase (`signInWithCredential`).
4. Firebase gives a user ID (UID). The app uses the UID to load the customer's data from Firestore.

Files involved:
- `lib/controllers/phone_number_controller.dart`
- `lib/controllers/otp_controller.dart` (resend OTP)
- `lib/app/auth_screen/otp_screen.dart` (verify button)

## 4. How it will work after the change

The app cannot talk to 2factor.in directly. The API key would be exposed in the app, and only a server can sign a user in to Firebase on someone else's verification. So we add a small backend using **Cloud Functions for Firebase**, which is part of the project the client already has.

1. Customer enters phone number.
2. The app calls our function `sendOtp(phone)`.
3. The function checks limits (see section 7), then asks 2factor.in to send the OTP. It returns a session ID to the app.
4. Customer types the OTP. The app calls `verifyOtp(sessionId, code)`.
5. The function asks 2factor.in if the code is correct.
6. If it is correct, the function finds the customer's **existing** Firebase account by phone number and creates a login token for that same UID. (If the number is new, it creates a new account, like today.)
7. The app signs in with that token (`signInWithCustomToken`).
8. From here the app continues exactly as before.

## 5. Will old data be affected?

**No, if the function signs the user in with their existing UID.**

The app stores everything under the Firebase UID (user document, orders, addresses). Because the same UID is reused, nothing in Firestore is moved, copied or rewritten. There is no data migration.

The one risk is a customer whose phone number is not saved on their Firebase Auth record. They could end up with a second, empty account. We will test this against real data before release (see section 8).

## 6. Work plan

**Step 1. Confirm the cause and apply free fixes (no code)**
- In Google Cloud Billing, report by SKU, confirm the cost is SMS / phone verification.
- In Firebase Auth, check which countries SMS were sent to. Many sends to countries we do not serve means abuse.
- Set the **SMS region policy** to allowed countries only (India).
- Turn on **App Check enforcement** for Authentication.
- Set a billing budget alert.
- This may already remove most of the cost. Decide after this step whether Steps 2 to 6 are still needed.

**Step 2. 2factor.in setup (client side, takes days)**
- Create an account and recharge a prepaid balance.
- Complete **DLT registration** (an Indian telecom rule): business details, a sender ID (for example 6 letters) and an OTP message template.
- Get the API key.

**Step 3. Build the backend**
- Create a `functions/` folder in this repo (there is none today).
- Write `sendOtp` and `verifyOtp` (Node.js / TypeScript), region `asia-south1`.
- Store the 2factor.in key in **Secret Manager**, never in the app or repo.
- Turn on App Check for the functions.

**Step 4. Change the app**
- Update the three files listed in section 3 to call the functions.
- Fix the "new user" check in `otp_screen.dart`. It currently depends on `additionalUserInfo!.isNewUser`, which may behave differently with a custom token. We will check Firestore for the user instead.
- Keep the old Firebase flow behind a switch, so we can roll back.

**Step 5. Test**
- Use a copy or test project first.
- Test: existing customer, brand-new customer, wrong OTP, expired OTP, resend, disabled user, non-customer role.
- Check that an existing customer lands on the same account with the same data.

**Step 6. Release**
- Release the app update first. Older app versions still use the Firebase flow.
- Turn on the new flow with the switch. Watch the billing and the function logs.
- Remove the old flow only after most users have updated.

## 7. Protecting against abuse (very important)

If we do not do this, the abuse only moves from Firebase to 2factor.in.

- Maximum OTPs per phone number per hour and per day.
- A resend cooldown (for example 30 to 60 seconds).
- Maximum wrong attempts, then lock for a while.
- Limits per device or IP where possible.
- App Check required, so only the real app can call the functions.
- Prepaid balance on 2factor.in also puts a hard cap on loss.
- Alerts when OTP volume jumps.

## 8. Risks and open questions

| Item | Detail |
| --- | --- |
| Non-Indian numbers | 2factor.in mainly serves India. The app has a country-code picker. If there are users outside India, they need a fallback (keep Firebase SMS for those countries). **Decision needed from client.** |
| Two Firebase projects | `firebase.json` lists Android on `biljos-new-27b90` and iOS on `foodies-3c1d9`. We must confirm which project each shipped app uses, because functions must be deployed to the project the app talks to. |
| Duplicate accounts | See section 5. Test with real data. |
| DLT approval time | Out of our control. This is usually the longest wait. |
| Pricing | Per-SMS rate, DLT fees and minimum recharge are not confirmed here. Check on 2factor.in before committing. |
| Cold starts | First function call after idle can take 1 to 2 seconds. Acceptable for OTP. |
| Ownership | Someone must own the 2factor.in balance and watch it. If it reaches zero, nobody can log in by phone. |

## 9. Out of scope

- Email, Google and Apple login.
- Firestore read/write reduction (this is a separate task, to be looked at after the Auth cost is fixed).
- Any change to orders, payments, screens or design.
- Moving existing user data.

## 10. What we need from the client

- Access to the Firebase and Google Cloud billing reports.
- A 2factor.in account, a recharge, and business documents for DLT.
- A decision on users outside India.
- Confirmation of which Firebase project the iOS app uses.

## 11. Cost estimate of the new setup

> These are approximate figures from Google's public pricing as we know it. Prices and free limits change. **Check the current Firebase / Google Cloud pricing pages before quoting them to the client.** The 2factor.in rate is not included because it was not confirmed. Use the formula below with their real rate.

### What we pay for

| Part | How it is charged | Free allowance (approx.) | Expected cost for this use |
| --- | --- | --- | --- |
| Cloud Functions (`sendOtp`, `verifyOtp`) | Per call, plus a small amount for run time and memory | About 2 million calls per month free, plus free run time | Close to ₹0. Each OTP login needs only 2 calls |
| Firestore (OTP session and limit records) | Per read and write, same as the rest of the app | 50k reads and 20k writes per day free | Very small. About 2 to 4 writes per OTP. Can be cleaned up automatically (TTL) |
| Secret Manager (2factor.in key) | Per secret per month, plus per 10k accesses | A few secrets free | A few rupees per month at most |
| Build and storage for deploys | Small storage for the function code | Small free amount | Negligible |
| **2factor.in SMS** | **Per SMS from the prepaid balance** | None | **This is the main cost** |

### Simple example (10,000 OTP logins per month)

- Function calls: about 20,000 (send + verify). This is far below the free limit, so about ₹0.
- Firestore writes: about 30,000 per month, about 1,000 per day, so inside the free daily limit.
- Secret Manager: a few rupees.
- SMS: **10,000 × the 2factor.in rate per SMS.** This is the number that matters. Resends add to it.

### Formula

```
Monthly SMS cost = (logins per month + resends per month) × 2factor.in rate per SMS
Monthly Firebase cost of the new setup = near zero at this size
```

### Compare with today

- Today the Authentication line is about ₹14,600 for the month, with a sharp jump from Dec 10.
- If that jump is abuse, the real fix is Step 1 (region policy and App Check), not a new provider.
- After the change, the same abuse would hit the 2factor.in balance. The prepaid balance caps the loss, and the limits in section 7 reduce it further.

### One-time costs (client side)

- DLT registration (Indian telecom rule). Fees and time depend on the operator. Check with 2factor.in.
- Initial 2factor.in recharge (minimum recharge applies).
- Developer time for Steps 3 to 6.

### Keep an eye on

- Set a **billing budget alert** in Google Cloud so cost spikes are seen in a day, not at month end.
- Watch the 2factor.in balance. If it reaches zero, phone login stops.



Revised
A few small app changes would stop the app from sending wasted SMS without changing how login works.

Where the app wastes SMS today

"Send Again" has no limit. At otp_screen.dart:216-218, every tap on that link calls sendOTP(). There's no cooldown, no loader and no maximum. A user tapping five times sends five paid SMS.
"Send OTP" has almost no checks. At phone_number_screen.dart:180-191, the only check is that the field isn't empty. A number like 1 or 00000 still triggers a paid SMS attempt. Double-taps before the loader appears can also send twice.
Failures aren't handled on resend. verificationFailed in otp_controller.dart:37 is empty, so users can't tell that it failed and tap again.
Changes that keep the same behavior

A 30–60 second cooldown on "Send Again", showing a countdown instead of the link.
A maximum number of resends per session, for example 3.
Ignore taps while a send is already in progress.
Basic number validation: digits only and the right length for the country.
Show an error when a resend fails.
Screens, flow and data all stay the same. Users would only see the countdown on "Send Again".

SMS region policy set to India only.