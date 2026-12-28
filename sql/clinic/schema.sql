CREATE SCHEMA billing;
CREATE SCHEMA legacy;
CREATE TABLE public.specialties (
    specialty_id   int          NOT NULL CONSTRAINT pk_specialties PRIMARY KEY,
    specialty_name varchar(60) NOT NULL,
    is_surgical    boolean          NOT NULL
);
CREATE TABLE public.facilities (
    facility_id    int           NOT NULL CONSTRAINT pk_facilities PRIMARY KEY,
    facility_code  varchar(8)    NOT NULL,
    facility_name  varchar(100) NOT NULL,
    facility_type  varchar(16)   NOT NULL,   -- Hospital / Clinic / Urgent Care / Virtual
    city           varchar(40)  NOT NULL,
    bed_count      int           NOT NULL,
    opened_on      date          NOT NULL
);
CREATE TABLE public.providers (
    provider_id      int          NOT NULL CONSTRAINT pk_providers PRIMARY KEY,
    npi              char(10)     NOT NULL,
    first_name       varchar(40) NOT NULL,
    last_name        varchar(40) NOT NULL,
    credential       varchar(4)   NOT NULL,  -- MD / DO / NP / PA
    specialty_id     int          NOT NULL CONSTRAINT fk_providers_specialty REFERENCES public.specialties(specialty_id),
    home_facility_id int          NOT NULL CONSTRAINT fk_providers_facility REFERENCES public.facilities(facility_id),
    hired_on         date         NOT NULL,
    is_active        boolean          NOT NULL
);
CREATE TABLE public.payers (
    payer_id    int           NOT NULL CONSTRAINT pk_payers PRIMARY KEY,
    payer_name  varchar(80)  NOT NULL,
    payer_type  varchar(16)   NOT NULL     -- Commercial / Medicare / Medicaid / Workers Comp
);
-- Duplicate registrations are soft-deleted and point at the surviving record (merged_into_patient_id).
CREATE TABLE public.patients (
    patient_id             int          NOT NULL CONSTRAINT pk_patients PRIMARY KEY,
    mrn                    varchar(12)  NOT NULL,   -- medical record number, e.g. MRN00000042
    first_name             varchar(40) NOT NULL,
    last_name              varchar(40) NOT NULL,
    birth_date             date         NOT NULL,
    sex                    char(1)      NOT NULL,
    home_city              varchar(40) NOT NULL,
    primary_payer_id       int          NULL,  -- NULL = self-pay
    employer_emp_no        varchar(8)   NULL,       -- People employee number when the patient is a company employee
    registered_at          timestamp(0) NOT NULL,
    is_deleted             boolean          NOT NULL,
    merged_into_patient_id int          NULL        -- surviving patient_id for soft-deleted duplicates
);
-- ICD-10-like code hierarchy: chapter (level 1) > category (level 2) > billable code (level 3).
CREATE TABLE public.icd_codes (
    icd_code    varchar(8)    NOT NULL CONSTRAINT pk_icd_codes PRIMARY KEY,
    parent_code varchar(8)    NULL CONSTRAINT fk_icd_parent REFERENCES public.icd_codes(icd_code),
    code_level  smallint       NOT NULL,
    description varchar(120) NOT NULL
);
CREATE TABLE public.drugs (
    drug_id       int          NOT NULL CONSTRAINT pk_drugs PRIMARY KEY,
    drug_name     varchar(60) NOT NULL,
    drug_class    varchar(40) NOT NULL,
    is_controlled boolean          NOT NULL
);
-- enc_class (HL7 v3 ActCode): AMB = outpatient visit, IMP = inpatient admission, EMER = emergency department, VR = telehealth.
CREATE TABLE public.encounters (
    encounter_id          int          NOT NULL CONSTRAINT pk_encounters PRIMARY KEY,
    patient_id            int          NOT NULL,
    provider_id           int          NOT NULL,
    facility_id           int          NOT NULL,
    enc_class             varchar(4)   NOT NULL,
    enc_status            varchar(12)  NOT NULL,   -- Completed / Cancelled / In Progress
    admit_at              timestamp(0) NOT NULL,
    discharge_at          timestamp(0) NULL,
    discharge_disposition varchar(12)  NULL
);
CREATE TABLE public.encounter_diagnoses (
    encounter_id int        NOT NULL,
    dx_seq       smallint    NOT NULL,
    icd_code     varchar(8) NOT NULL,
    is_primary   boolean        NOT NULL,
    CONSTRAINT pk_encounter_diagnoses PRIMARY KEY (encounter_id, dx_seq)
);
CREATE TABLE public.prescriptions (
    rx_id         int          NOT NULL CONSTRAINT pk_prescriptions PRIMARY KEY,
    encounter_id  int          NOT NULL,
    drug_id       int          NOT NULL,
    quantity      int          NOT NULL,
    days_supply   int          NOT NULL,
    refills       smallint      NOT NULL,
    prescribed_at timestamp(0) NOT NULL
);
CREATE TABLE billing.claims (
    claim_id       int           NOT NULL CONSTRAINT pk_claims PRIMARY KEY,
    claim_no       varchar(14)   NOT NULL,
    encounter_id   int           NOT NULL,
    payer_id       int           NOT NULL,
    submitted_on   date          NOT NULL,
    billed_amount  numeric(12,2) NOT NULL,
    allowed_amount numeric(12,2) NOT NULL,
    paid_amount    numeric(12,2) NOT NULL,
    claim_status   varchar(10)   NOT NULL,   -- Paid / Denied / Pending / Appealed
    denial_code    varchar(8)    NULL
);
-- Decoy: header extract from the retired billing system; amounts are pre-adjudication estimates.
CREATE TABLE legacy.clm_hdr (
    clm_id   int           NOT NULL CONSTRAINT pk_clm_hdr PRIMARY KEY,
    enc_ref  int           NOT NULL,
    pyr_cd   varchar(6)    NOT NULL,
    svc_dt   date          NOT NULL,
    amt_bill numeric(12,2) NOT NULL,
    amt_allw numeric(12,2) NOT NULL,
    amt_pd   numeric(12,2) NOT NULL,
    sts_cd   char(1)       NOT NULL
);
-- Decoy: monthly KPI cache from the old BI dashboard (stopped refreshing at the end of 2025).
CREATE TABLE public.kpi_cache_monthly (
    kpi_name     varchar(30)   NOT NULL,
    month_start  date          NOT NULL,
    kpi_value    numeric(14,2) NOT NULL,
    refreshed_at timestamp(0)  NOT NULL,
    CONSTRAINT pk_kpi_cache_monthly PRIMARY KEY (kpi_name, month_start)
);
