### Hints: onboarding
**Use these tables:**
- `kyc.verifications` - one KYC verification per applicant (`user_ref` is unique): batch, submission time, result, approval time.
- `kyc.document_checks` - individual automated checks run on a verification, with the issue found (if any) and its severity.
- `kyc.batches` - review batches: queue, applicant city, start date, planned review capacity.
- `kyc.review_queues` -> `kyc.centers` - queue (e.g. 'HYD-Q1') belongs to one verification center.
- `kyc.issue_codes` - issue code catalog with description and category.

**Avoid / caveats:**
- `kyc.approval_daily_cache` - stale precomputed cache; does not reconcile with `kyc.verifications`.
- `kyc.appeals`, `kyc.vendors`, `kyc.vendor_calls`, `kyc.rule_sets`, `kyc.reviewer_shifts`, `kyc.reviewers`, `kyc.model_calibration`, `kyc.watchlists`, `etl_load_log` - auxiliary/ops tables, not the verification record.

**Codes and values:**
- `verifications.result`: 'P' = passed, 'F' = failed (char(1)).
- `document_checks.check_type`: ID-OCR, Selfie-Match, Address, Sanctions, Phone-OTP, Payment-Card.
- `issue_code` 'K' + 3 digits (K001..K080); NULL = check found no issue. `severity` 1-3, NULL when no issue.
- `issue_codes.category`: Document, Biometric, Address, Compliance, Phone, Payment, Duplicate, Expiry.
- Centers: Hyderabad Trust Center (IN), Manila Review Hub (PH), Krakow Verification Center (PL), Cairo Review Hub (EG), Mexico City Trust Center (MX), Sao Paulo Review Hub (BR). `queue_code` = center prefix (HYD, MNL, KRK, CAI, MEX, SAO) + '-Q1'..'-Q8'.

**Conventions:**
- Approved = `approved_at IS NOT NULL`. `result = 'P'` alone is not approval: recent applications can be passed but not yet approved.
- Verification happens before the marketplace account exists (`submitted_at` precedes accounts `signed_up_at`); applicants never approved have no accounts user.
- A verification can have several checks of the same type; count distinct `verification_id` when measuring verifications with issues.
- Applicant city is `batches.city_id`; the center's city is where review happens, not where the applicant lives.
- Path: `document_checks` -> `verifications` -> `batches` -> `review_queues` -> `centers`.

**Links to other sources:**
- `verifications.user_ref` -> accounts `users.user_ref` ('U' + 8 digits); only approved applicants have a match.
- `batches.city_id` -> accounts `cities.city_id` (1..24).
