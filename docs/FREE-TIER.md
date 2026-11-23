# Return Witness runs at $0

Project `return-witness` is on the Spark plan with no billing account linked. The kit `billing_gate --project
return-witness` passed on 23 Nov 2026 (`cloudbilling v1 projects/return-witness/billingInfo`, no billing account).
With no billing account there is nothing to charge. Past a free limit a call is refused (HTTP 429), never billed.
FP below means the Firebase pricing and quota pages as quoted in the build plan `RETURN-WITNESS-FIREBASE-PLAN.md`.

## Cloud model calls, read from this project

`python tools/read_quotas.py return-witness` in the kit, 23 Nov 2026 (Service Usage, generativelanguage free tier):

| Model | Requests a minute | Requests a day |
| --- | --- | --- |
| gemini-3.5-flash-lite | 15 | 500 |
| gemini-3.8-flash | 5 | 20 |
| gemini-4-hydrogen | 5 | 20 |

Per signed in person: 30 AI Logic requests a minute (consumer quota override, all 44 region buckets read back 30).
The project limit of 15 a minute on the first model is lower, so it is the one that binds.
AI Logic needs a signed in person (`trafficFilter.firebaseAuthRequired: true`) and an App Check token (ENFORCED).

## The sums

| Piece | Free allowance | Return Witness use | Result |
| --- | --- | --- | --- |
| On device reads (picture, note, one part compare, short packet) | runs on the phone's own chip | no cloud call | $0 |
| Cloud calls on Chrome or Android (kit compare, packet) | 500 + 20 a day on the light list | 2 per rental | 520 / 2 = 260 rentals a day |
| Cloud calls on iPhone (picture reads after a yes) | same 520 a day | 8 parts x 2 views x 2 phases = 32, plus 2 | 520 / 34 = about 15 rentals a day, then 429 and the typed path stays |
| Firestore writes | 20,000 a day (FP) | about 42 per rental | about 476 rentals a day |
| Firestore reads | 50,000 a day (FP) | about 800 per full sync of 20 rentals | about 62 full syncs a day |
| Firestore storage | 1 GiB (FP) | under 40 KB of text a rental, no pictures | about 26,000 rentals |
| App Check web (reCAPTCHA Enterprise) | 10,000 assessments a month (FP) | one per token, token life 3600 s | about 10,000 browser hours a month |
| App Check Android (Play Integrity) | 10,000 calls a day (FP) | one per token, token life 3600 s | free tier only |
| Auth (guest and Google) | 50,000 monthly active people (FP) | | $0 |
| Remote Config | 100,000 fetches a day (FP) | one per start | $0 |
| Cloud Storage, Cloud Functions | need a paid plan (FP) | not used | pictures stay on the phone |

## The check that runs

The kit `billing_gate --project return-witness` fails if a billing account is ever linked. Run it again before submit.

Not verified: what reCAPTCHA Enterprise does past 10,000 assessments a month on a project with no billing account.
