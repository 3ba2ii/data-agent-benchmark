### Hints: healthcare
**Use these tables:**
- `patients` - patient registry (incl. soft-deleted duplicates); `payers` - insurers.
- `encounters` - every visit/admission (class, status, facility, provider, admit/discharge times).
- `encounter_diagnoses` - 1-3 coded diagnoses per encounter; `icd_codes` - 3-level diagnosis hierarchy.
- `prescriptions` (+ `drugs`); `providers` (+ `specialties`); `facilities`.
- `billing.claims` - one adjudicated claim per billed encounter (billed / allowed / paid amounts).

**Avoid / caveats:**
- `legacy.clm_hdr` - partial header extract from the retired billing system; amounts are pre-adjudication estimates.
- `kpi_cache_monthly` - old dashboard cache, stopped after 2025-12 and built on a sample; `CLAIMS_PAID_USD` actually sums billed amounts.
- `report_cache_readmissions`, `vitals_import_staging`, `legacy.pt_xref`, `billing.remittance_files`, `etl_load_log` and other side tables (`lab_orders`, `bed_assignments`, ...) are noise, not authoritative.

**Codes and values:**
- `enc_class` (HL7 ActCode): `AMB` outpatient/ambulatory (clinics and urgent care), `EMER` emergency department, `IMP` inpatient admission, `VR` virtual/telehealth.
- `enc_status`: `Completed`, `Cancelled`, `In Progress`. `discharge_disposition`: `Home`, `SNF`, `Transfer`, `Expired`, `Left AMA` (NULL unless completed).
- `facility_type`: `Hospital`, `Clinic`, `Urgent Care`, `Virtual`. Urgent care visits are `AMB`, not `EMER`.
- `payer_type`: `Commercial`, `Medicare`, `Medicaid`, `Workers Comp`. `credential`: `MD`, `DO`, `NP`, `PA`.
- `claim_status`: `Paid`, `Denied`, `Pending`, `Appealed`; `denial_code` (CARC, only for Denied/Appealed): `CO-16`, `CO-97`, `CO-50`, `CO-197`, `CO-29`, `PR-204`.
- `icd_codes.code_level`: 1 chapter (`CH01`-`CH10`), 2 category (e.g. `I10`), 3 billable code (e.g. `I10.0`); encounters use level-3 codes.
- `sex`: `F`/`M`. Amounts in USD.

**Conventions:**
- Patients: `is_deleted` = 1 marks a merged duplicate; `merged_into_patient_id` is the survivor. Encounters may still point at the duplicate - use `COALESCE(merged_into_patient_id, patient_id)` to count distinct people.
- `Cancelled` encounters were scheduled but did not take place; `In Progress` inpatients have no `discharge_at` yet.
- Principal diagnosis = `is_primary` = 1 (not always `dx_seq` 1). Roll codes up via `parent_code` (code -> category -> chapter).
- Length of stay = `discharge_at` - `admit_at` (inpatient); readmissions need patient-level ordering of `IMP` encounters.
- Claims exist only for `Completed` encounters of insured patients; `primary_payer_id` NULL = self-pay (no claim). `paid_amount` is 0 unless `Paid`. Allowed <= billed; paid <= allowed.

**Links to other sources:**
- `patients.employer_emp_no` -> hr `employees.emp_no` ('E' + 6 digits; NULL when not an employee patient).
- `mrn` = 'MRN' + 8-digit zero-padded `patient_id`; `claim_no` = 'CLM' + 9-digit `encounter_id`.
