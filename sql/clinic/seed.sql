-- Helpers __rnd(n, salt) -> r1..r8 in [0,1) and __i(x) = floor(x)::int are created by the seeder.
-- Contract: ~20 % of patients have employer_emp_no = a People emp_no ('E' + 6 digits, 1..50,000).
INSERT INTO public.specialties (specialty_id, specialty_name, is_surgical) VALUES
 (1,'Family Medicine',false),(2,'Internal Medicine',false),(3,'Pediatrics',false),(4,'Cardiology',false),(5,'Orthopedics',true),
 (6,'Emergency Medicine',false),(7,'General Surgery',true),(8,'Obstetrics & Gynecology',true),(9,'Psychiatry',false),(10,'Neurology',false),
 (11,'Oncology',false),(12,'Pulmonology',false),(13,'Gastroenterology',false),(14,'Endocrinology',false),(15,'Dermatology',false),
 (16,'Radiology',false),(17,'Anesthesiology',true),(18,'Hospitalist',false);

INSERT INTO public.payers (payer_id, payer_name, payer_type) VALUES
 (1,'BlueRiver Health Plan','Commercial'),(2,'Northstar Insurance','Commercial'),(3,'Medicare Part A/B','Medicare'),
 (4,'Evergreen Medicare Advantage','Medicare'),(5,'State Medicaid','Medicaid'),(6,'Summit Care Medicaid MCO','Medicaid'),
 (7,'Pinnacle PPO','Commercial'),(8,'Harbor HMO','Commercial'),(9,'Lakeside Mutual','Commercial'),
 (10,'Workers Comp Alliance','Workers Comp');

INSERT INTO public.facilities (facility_id, facility_code, facility_name, facility_type, city, bed_count, opened_on)
SELECT g.n, 'FAC' || lpad(g.n::text, 3, '0'),
       CASE WHEN g.n <= 8 THEN concat(c.city, ' General Hospital')
            WHEN g.n <= 24 THEN concat(c.city, ' ', CASE WHEN g.n <= 16 THEN 'Family Clinic' ELSE 'Specialty Center' END)
            WHEN g.n <= 39 THEN concat(c.city, ' Urgent Care ', CASE WHEN g.n <= 32 THEN 'North' ELSE 'South' END)
            ELSE 'Virtual Care Hub' END,
       CASE WHEN g.n <= 8 THEN 'Hospital' WHEN g.n <= 24 THEN 'Clinic' WHEN g.n <= 39 THEN 'Urgent Care' ELSE 'Virtual' END,
       CASE WHEN g.n = 40 THEN 'Seattle' ELSE c.city END,
       CASE WHEN g.n <= 8 THEN 120 + (g.n * 37) % 300 ELSE 0 END,
       date '2008-01-01' + (g.n * 173) % 4000
FROM generate_series(1, 40) AS g(n)
JOIN (VALUES (0,'Seattle'),(1,'Portland'),(2,'Spokane'),(3,'Tacoma'),(4,'Boise'),(5,'Eugene'),(6,'Bellevue'),(7,'Salem')) c(k, city)
  ON c.k = CASE WHEN g.n <= 8 THEN g.n - 1 WHEN g.n <= 24 THEN (g.n - 9) % 8 ELSE (g.n - 25) % 8 END;

INSERT INTO public.drugs (drug_id, drug_name, drug_class, is_controlled) VALUES
 (1,'Lisinopril','ACE inhibitor',false),(2,'Atorvastatin','Statin',false),(3,'Metformin','Biguanide',false),(4,'Amoxicillin','Antibiotic',false),
 (5,'Amlodipine','Calcium channel blocker',false),(6,'Omeprazole','Proton pump inhibitor',false),(7,'Albuterol','Bronchodilator',false),
 (8,'Sertraline','SSRI',false),(9,'Hydrocodone-Acetaminophen','Opioid analgesic',true),(10,'Levothyroxine','Thyroid hormone',false),
 (11,'Azithromycin','Antibiotic',false),(12,'Gabapentin','Anticonvulsant',false),(13,'Losartan','ARB',false),(14,'Prednisone','Corticosteroid',false),
 (15,'Ibuprofen','NSAID',false),(16,'Oxycodone','Opioid analgesic',true),(17,'Alprazolam','Benzodiazepine',true),(18,'Furosemide','Loop diuretic',false),
 (19,'Insulin Glargine','Insulin',false),(20,'Apixaban','Anticoagulant',false),(21,'Cephalexin','Antibiotic',false),(22,'Tramadol','Opioid analgesic',true),
 (23,'Montelukast','Leukotriene antagonist',false),(24,'Escitalopram','SSRI',false);

INSERT INTO public.icd_codes (icd_code, parent_code, code_level, description) VALUES
 ('CH01',NULL,1,'Certain infectious and parasitic diseases'),('CH02',NULL,1,'Neoplasms'),
 ('CH03',NULL,1,'Endocrine, nutritional and metabolic diseases'),('CH04',NULL,1,'Mental and behavioural disorders'),
 ('CH05',NULL,1,'Diseases of the nervous system'),('CH06',NULL,1,'Diseases of the circulatory system'),
 ('CH07',NULL,1,'Diseases of the respiratory system'),('CH08',NULL,1,'Diseases of the digestive system'),
 ('CH09',NULL,1,'Diseases of the musculoskeletal system'),('CH10',NULL,1,'Injury, poisoning and external causes');
--GO
CREATE TABLE public.__dxcat (idx int NOT NULL PRIMARY KEY, code varchar(8) NOT NULL, chapter varchar(8) NOT NULL, descr varchar(100) NOT NULL);
INSERT INTO public.__dxcat (idx, code, chapter, descr) VALUES
 (0,'A09','CH01','Infectious gastroenteritis and colitis'),(1,'A41','CH01','Other sepsis'),(2,'A49','CH01','Bacterial infection of unspecified site'),
 (3,'B34','CH01','Viral infection of unspecified site'),(4,'B35','CH01','Dermatophytosis'),
 (5,'C18','CH02','Malignant neoplasm of colon'),(6,'C34','CH02','Malignant neoplasm of bronchus and lung'),(7,'C50','CH02','Malignant neoplasm of breast'),
 (8,'C61','CH02','Malignant neoplasm of prostate'),(9,'D63','CH02','Anemia in neoplastic disease'),
 (10,'E03','CH03','Other hypothyroidism'),(11,'E11','CH03','Type 2 diabetes mellitus'),(12,'E66','CH03','Overweight and obesity'),
 (13,'E78','CH03','Disorders of lipoprotein metabolism'),(14,'E86','CH03','Volume depletion'),
 (15,'F10','CH04','Alcohol related disorders'),(16,'F32','CH04','Major depressive disorder, single episode'),(17,'F41','CH04','Other anxiety disorders'),
 (18,'F43','CH04','Reaction to severe stress'),(19,'F90','CH04','Attention-deficit hyperactivity disorders'),
 (20,'G20','CH05','Parkinson disease'),(21,'G40','CH05','Epilepsy'),(22,'G43','CH05','Migraine'),(23,'G47','CH05','Sleep disorders'),
 (24,'G56','CH05','Mononeuropathies of upper limb'),
 (25,'I10','CH06','Essential hypertension'),(26,'I21','CH06','Acute myocardial infarction'),(27,'I25','CH06','Chronic ischemic heart disease'),
 (28,'I48','CH06','Atrial fibrillation and flutter'),(29,'I50','CH06','Heart failure'),
 (30,'J06','CH07','Acute upper respiratory infections'),(31,'J18','CH07','Pneumonia, unspecified organism'),
 (32,'J20','CH07','Acute bronchitis'),(33,'J44','CH07','Chronic obstructive pulmonary disease'),(34,'J45','CH07','Asthma'),
 (35,'K21','CH08','Gastro-esophageal reflux disease'),(36,'K29','CH08','Gastritis and duodenitis'),(37,'K35','CH08','Acute appendicitis'),
 (38,'K57','CH08','Diverticular disease of intestine'),(39,'K80','CH08','Cholelithiasis'),
 (40,'M17','CH09','Osteoarthritis of knee'),(41,'M25','CH09','Other joint disorder'),(42,'M54','CH09','Dorsalgia'),
 (43,'M79','CH09','Other soft tissue disorders'),(44,'M81','CH09','Osteoporosis without current pathological fracture'),
 (45,'S06','CH10','Intracranial injury'),(46,'S52','CH10','Fracture of forearm'),(47,'S72','CH10','Fracture of femur'),
 (48,'S83','CH10','Dislocation and sprain of joints and ligaments of knee'),(49,'T78','CH10','Adverse effects, not elsewhere classified');
INSERT INTO public.icd_codes (icd_code, parent_code, code_level, description)
SELECT code, chapter, 2, descr FROM public.__dxcat;
-- Billable codes: k = 0..199 -> category k / 4, suffix k % 4.
CREATE TABLE public.__dx (k int NOT NULL PRIMARY KEY, icd_code varchar(8) NOT NULL);
INSERT INTO public.__dx (k, icd_code)
SELECT g.n - 1, concat(c.code, '.', (g.n - 1) % 4)
FROM generate_series(1, 200) AS g(n) JOIN public.__dxcat c ON c.idx = (g.n - 1) / 4;
INSERT INTO public.icd_codes (icd_code, parent_code, code_level, description)
SELECT d.icd_code, c.code, 3,
       concat(c.descr, ', ', (ARRAY['unspecified','with complications','without complications','other specified'])[1 + d.k % 4])
FROM public.__dx d JOIN public.__dxcat c ON c.idx = d.k / 4;
--GO
INSERT INTO public.providers (provider_id, npi, first_name, last_name, credential, specialty_id, home_facility_id, hired_on, is_active)
SELECT g.n, '1' || lpad(((g.n * 7919 + 123456) % 1000000000)::text, 9, '0'),
       (ARRAY['Elena','Marcus','Hannah','Victor','Leila','Samuel','Naomi','Arjun','Julia','Mateo',
              'Irene','Felix','Zara','Tobias','Mei','Rafael'])[1 + __i(r.r1 * 16)],
       (ARRAY['Anderson','Bauer','Castillo','Dawson','Eriksen','Fischer','Gomez','Hayes','Iqbal','Jensen',
              'Kowalski','Larsen','Moreau','Nakamura','Owens','Petrov'])[1 + __i(r.r2 * 16)],
       CASE WHEN r.r3 < 0.70 THEN 'MD' WHEN r.r3 < 0.80 THEN 'DO' WHEN r.r3 < 0.92 THEN 'NP' ELSE 'PA' END,
       1 + __i(power(r.r4, 1.6) * 18),
       1 + __i(r.r5 * 39),
       date '2010-01-01' + __i(r.r6 * 5800),
       r.r7 < 0.94
FROM generate_series(1, 3000) AS g(n) CROSS JOIN LATERAL __rnd(g.n, 'hlt_prv') r;
--GO
-- Random draws decode one SHA-256 per row (bit-identical to __rnd) instead of re-hashing per referenced column.
WITH hp AS MATERIALIZED (
    SELECT g.n, sha256(convert_to('hlt_pat:' || g.n::text, 'UTF8')) AS h FROM generate_series(1, 400000) AS g(n)
), rp AS MATERIALIZED (
    SELECT n, ((get_byte(h, 0) & 127) * 16777216 + get_byte(h, 1) * 65536 + get_byte(h, 2) * 256 + get_byte(h, 3))::float8 / 2147483648.0 AS r1,
           ((get_byte(h, 4) & 127) * 16777216 + get_byte(h, 5) * 65536 + get_byte(h, 6) * 256 + get_byte(h, 7))::float8 / 2147483648.0 AS r2,
           ((get_byte(h, 8) & 127) * 16777216 + get_byte(h, 9) * 65536 + get_byte(h, 10) * 256 + get_byte(h, 11))::float8 / 2147483648.0 AS r3,
           ((get_byte(h, 12) & 127) * 16777216 + get_byte(h, 13) * 65536 + get_byte(h, 14) * 256 + get_byte(h, 15))::float8 / 2147483648.0 AS r4,
           ((get_byte(h, 16) & 127) * 16777216 + get_byte(h, 17) * 65536 + get_byte(h, 18) * 256 + get_byte(h, 19))::float8 / 2147483648.0 AS r5,
           ((get_byte(h, 20) & 127) * 16777216 + get_byte(h, 21) * 65536 + get_byte(h, 22) * 256 + get_byte(h, 23))::float8 / 2147483648.0 AS r6,
           ((get_byte(h, 24) & 127) * 16777216 + get_byte(h, 25) * 65536 + get_byte(h, 26) * 256 + get_byte(h, 27))::float8 / 2147483648.0 AS r7,
           ((get_byte(h, 28) & 127) * 16777216 + get_byte(h, 29) * 65536 + get_byte(h, 30) * 256 + get_byte(h, 31))::float8 / 2147483648.0 AS r8 FROM hp
), hs AS MATERIALIZED (
    SELECT g.n, sha256(convert_to('hlt_pat2:' || g.n::text, 'UTF8')) AS h FROM generate_series(1, 400000) AS g(n)
), rs AS MATERIALIZED (
    SELECT n, ((get_byte(h, 0) & 127) * 16777216 + get_byte(h, 1) * 65536 + get_byte(h, 2) * 256 + get_byte(h, 3))::float8 / 2147483648.0 AS s1,
           ((get_byte(h, 4) & 127) * 16777216 + get_byte(h, 5) * 65536 + get_byte(h, 6) * 256 + get_byte(h, 7))::float8 / 2147483648.0 AS s2 FROM hs
), src AS MATERIALIZED (
    SELECT r.n, r.r1, r.r2, r.r3, r.r4, r.r5, r.r6, r.r7, s.s1, s.s2,
           CASE WHEN r.n > 1 AND r.r8 < 0.02 THEN 1 ELSE 0 END AS del,
           1 + __i(r.r8 / 0.02 * (r.n - 1)) AS tgt
    FROM rp r JOIN rs s ON s.n = r.n
), x AS (
    SELECT src.*, CASE WHEN src.del = 1 AND NOT (t.r8 < 0.02 AND src.tgt > 1) AND src.tgt < src.n THEN 1 ELSE 0 END AS del2
    FROM src LEFT JOIN rp t ON t.n = src.tgt
)
INSERT INTO public.patients (patient_id, mrn, first_name, last_name, birth_date, sex, home_city, primary_payer_id,
                             employer_emp_no, registered_at, is_deleted, merged_into_patient_id)
SELECT n, 'MRN' || lpad(n::text, 8, '0'),
       (ARRAY['Liam','Emma','Noah','Olivia','Ethan','Ava','Mason','Sophia','Logan','Isabella',
              'Lucas','Mia','Jackson','Amelia','Aiden','Harper','Elijah','Evelyn','Grayson','Abigail'])[1 + __i(s1 * 20)],
       (ARRAY['Miller','Davis','Rodriguez','Martinez','Hernandez','Moore','Taylor','Thomas','Jackson','White',
              'Harris','Clark','Lewis','Robinson','Walker','Young','Allen','King','Wright','Scott'])[1 + __i(s2 * 20)],
       date '1935-01-01' + __i(r1 * 31000),
       CASE WHEN r2 < 0.51 THEN 'F' ELSE 'M' END,
       (ARRAY['Seattle','Portland','Spokane','Tacoma','Boise','Eugene','Bellevue','Salem'])[1 + __i(power(r3, 1.3) * 8)],
       CASE WHEN r4 < 0.06 THEN NULL ELSE 1 + __i(power((r4 - 0.06) / 0.94, 1.3) * 10) END,
       CASE WHEN r5 < 0.20 THEN 'E' || lpad((1 + __i(r6 * 50000))::text, 6, '0') END,
       timestamp '2015-01-01' + __i(r7 * 4200 * 1440) * interval '1 minute',
       del2 = 1, CASE WHEN del2 = 1 THEN tgt END
FROM x;
--GO
WITH he AS MATERIALIZED (
    SELECT g.n, sha256(convert_to('hlt_enc:' || g.n::text, 'UTF8')) AS h FROM generate_series(1, 1200000) AS g(n)
), r AS MATERIALIZED (
    SELECT n, ((get_byte(h, 0) & 127) * 16777216 + get_byte(h, 1) * 65536 + get_byte(h, 2) * 256 + get_byte(h, 3))::float8 / 2147483648.0 AS r1,
           ((get_byte(h, 4) & 127) * 16777216 + get_byte(h, 5) * 65536 + get_byte(h, 6) * 256 + get_byte(h, 7))::float8 / 2147483648.0 AS r2,
           ((get_byte(h, 8) & 127) * 16777216 + get_byte(h, 9) * 65536 + get_byte(h, 10) * 256 + get_byte(h, 11))::float8 / 2147483648.0 AS r3,
           ((get_byte(h, 12) & 127) * 16777216 + get_byte(h, 13) * 65536 + get_byte(h, 14) * 256 + get_byte(h, 15))::float8 / 2147483648.0 AS r4,
           ((get_byte(h, 16) & 127) * 16777216 + get_byte(h, 17) * 65536 + get_byte(h, 18) * 256 + get_byte(h, 19))::float8 / 2147483648.0 AS r5,
           ((get_byte(h, 20) & 127) * 16777216 + get_byte(h, 21) * 65536 + get_byte(h, 22) * 256 + get_byte(h, 23))::float8 / 2147483648.0 AS r6,
           ((get_byte(h, 24) & 127) * 16777216 + get_byte(h, 25) * 65536 + get_byte(h, 26) * 256 + get_byte(h, 27))::float8 / 2147483648.0 AS r7,
           ((get_byte(h, 28) & 127) * 16777216 + get_byte(h, 29) * 65536 + get_byte(h, 30) * 256 + get_byte(h, 31))::float8 / 2147483648.0 AS r8 FROM he
), src AS MATERIALIZED (
    SELECT r.n, r.r6, r.r7, r.r8,
           CASE WHEN r.r1 < 0.62 THEN 'AMB' WHEN r.r1 < 0.80 THEN 'VR' WHEN r.r1 < 0.93 THEN 'EMER' ELSE 'IMP' END AS cls,
           1 + __i(power(r.r2, CASE WHEN r.r1 >= 0.93 THEN 2.2 WHEN r.r1 >= 0.80 THEN 1.6 ELSE 1.2 END) * 400000) AS pat,
           1 + __i(power(r.r3, 1.5) * 3000) AS prv,
           CASE WHEN r.r1 < 0.62 THEN 9 + __i(power(r.r4, 1.2) * 31) WHEN r.r1 < 0.80 THEN 40
                WHEN r.r1 < 0.93 THEN 1 + __i(r.r4 * 8) ELSE 1 + __i(power(r.r4, 1.3) * 8) END AS fac,
           timestamp '2025-01-01' + __i(r.r5 * 546 * 1440) * interval '1 minute' AS adm
    FROM r
), x AS (
    SELECT src.*,
           CASE WHEN cls IN ('AMB', 'VR') AND r7 < 0.05 THEN 'Cancelled'
                WHEN cls = 'IMP' AND adm > '2026-06-20' AND r7 < 0.5 THEN 'In Progress' ELSE 'Completed' END AS st
    FROM src
)
INSERT INTO public.encounters (encounter_id, patient_id, provider_id, facility_id, enc_class, enc_status, admit_at, discharge_at, discharge_disposition)
SELECT n, pat, prv, fac, cls, st, adm,
       CASE WHEN st <> 'Completed' THEN NULL
            WHEN cls = 'IMP' THEN adm + ((1 + __i(power(r6, 2) * 13)) * 1440 + __i(r7 * 600)) * interval '1 minute'
            WHEN cls = 'EMER' THEN adm + (90 + __i(r6 * 900)) * interval '1 minute'
            ELSE adm + (15 + __i(r6 * 45)) * interval '1 minute' END,
       CASE WHEN st <> 'Completed' THEN NULL
            WHEN cls = 'IMP' THEN CASE WHEN r8 < 0.85 THEN 'Home' WHEN r8 < 0.93 THEN 'SNF' WHEN r8 < 0.97 THEN 'Transfer' ELSE 'Expired' END
            WHEN cls = 'EMER' THEN CASE WHEN r8 < 0.90 THEN 'Home' ELSE 'Left AMA' END
            ELSE 'Home' END
FROM x;
--GO
-- 1-3 coded diagnoses per completed/in-progress encounter; the principal one is flagged is_primary (usually, not always, dx_seq 1).
WITH hd AS MATERIALIZED (
    SELECT e.encounter_id, e.enc_class, sha256(convert_to('hlt_dx:' || e.encounter_id::text, 'UTF8')) AS h
    FROM public.encounters e WHERE e.enc_status <> 'Cancelled'
), r AS MATERIALIZED (
    SELECT encounter_id, enc_class, ((get_byte(h, 0) & 127) * 16777216 + get_byte(h, 1) * 65536 + get_byte(h, 2) * 256 + get_byte(h, 3))::float8 / 2147483648.0 AS r1,
           ((get_byte(h, 4) & 127) * 16777216 + get_byte(h, 5) * 65536 + get_byte(h, 6) * 256 + get_byte(h, 7))::float8 / 2147483648.0 AS r2,
           ((get_byte(h, 8) & 127) * 16777216 + get_byte(h, 9) * 65536 + get_byte(h, 10) * 256 + get_byte(h, 11))::float8 / 2147483648.0 AS r3,
           ((get_byte(h, 12) & 127) * 16777216 + get_byte(h, 13) * 65536 + get_byte(h, 14) * 256 + get_byte(h, 15))::float8 / 2147483648.0 AS r4,
           ((get_byte(h, 16) & 127) * 16777216 + get_byte(h, 17) * 65536 + get_byte(h, 18) * 256 + get_byte(h, 19))::float8 / 2147483648.0 AS r5,
           ((get_byte(h, 20) & 127) * 16777216 + get_byte(h, 21) * 65536 + get_byte(h, 22) * 256 + get_byte(h, 23))::float8 / 2147483648.0 AS r6 FROM hd
), e AS MATERIALIZED (
    SELECT r.*, 1 + CASE WHEN r.r1 < 0.50 THEN 1 ELSE 0 END + CASE WHEN r.r1 < 0.20 THEN 1 ELSE 0 END AS cnt
    FROM r
), d AS (
    SELECT e.encounter_id, s.n AS seq,
           CASE WHEN e.enc_class = 'EMER' AND s.n = 1 AND e.r2 < 0.4 THEN 180 + __i(e.r4 * 20)
                ELSE (__i(power((ARRAY[e.r4, e.r5, e.r6])[s.n], 1.7) * 200) * 37) % 200 END AS k,
           s.n = CASE WHEN e.cnt > 1 AND e.r3 < 0.12 THEN 2 ELSE 1 END AS prim
    FROM e JOIN (VALUES (1), (2), (3)) s(n) ON s.n <= e.cnt
)
INSERT INTO public.encounter_diagnoses (encounter_id, dx_seq, icd_code, is_primary)
SELECT d.encounter_id, d.seq, x.icd_code, d.prim
FROM d JOIN public.__dx x ON x.k = d.k;
--GO
WITH hx AS MATERIALIZED (
    SELECT e.encounter_id, e.admit_at, e.discharge_at, sha256(convert_to('hlt_rx:' || e.encounter_id::text, 'UTF8')) AS h
    FROM public.encounters e WHERE e.enc_status = 'Completed'
), r AS MATERIALIZED (
    SELECT encounter_id, admit_at, discharge_at, ((get_byte(h, 0) & 127) * 16777216 + get_byte(h, 1) * 65536 + get_byte(h, 2) * 256 + get_byte(h, 3))::float8 / 2147483648.0 AS r1,
           ((get_byte(h, 4) & 127) * 16777216 + get_byte(h, 5) * 65536 + get_byte(h, 6) * 256 + get_byte(h, 7))::float8 / 2147483648.0 AS r2,
           ((get_byte(h, 8) & 127) * 16777216 + get_byte(h, 9) * 65536 + get_byte(h, 10) * 256 + get_byte(h, 11))::float8 / 2147483648.0 AS r3,
           ((get_byte(h, 12) & 127) * 16777216 + get_byte(h, 13) * 65536 + get_byte(h, 14) * 256 + get_byte(h, 15))::float8 / 2147483648.0 AS r4,
           ((get_byte(h, 16) & 127) * 16777216 + get_byte(h, 17) * 65536 + get_byte(h, 18) * 256 + get_byte(h, 19))::float8 / 2147483648.0 AS r5 FROM hx
)
INSERT INTO public.prescriptions (rx_id, encounter_id, drug_id, quantity, days_supply, refills, prescribed_at)
SELECT ROW_NUMBER() OVER (ORDER BY r.encounter_id), r.encounter_id,
       1 + __i(power(r.r2, 1.4) * 24),
       (ARRAY[7, 14, 30, 90])[1 + __i(r.r3 * 4)] * (1 + __i(r.r4 * 2)),
       (ARRAY[7, 14, 30, 90])[1 + __i(r.r3 * 4)],
       __i(power(r.r5, 2) * 6),
       COALESCE(r.discharge_at, r.admit_at)
FROM r
WHERE r.r1 < 0.50;
--GO
WITH hc AS MATERIALIZED (
    SELECT e.encounter_id, sha256(convert_to('hlt_clm:' || e.encounter_id::text, 'UTF8')) AS h
    FROM public.encounters e WHERE e.enc_status = 'Completed'
), r AS MATERIALIZED (
    SELECT encounter_id, ((get_byte(h, 0) & 127) * 16777216 + get_byte(h, 1) * 65536 + get_byte(h, 2) * 256 + get_byte(h, 3))::float8 / 2147483648.0 AS r1,
           ((get_byte(h, 4) & 127) * 16777216 + get_byte(h, 5) * 65536 + get_byte(h, 6) * 256 + get_byte(h, 7))::float8 / 2147483648.0 AS r2,
           ((get_byte(h, 8) & 127) * 16777216 + get_byte(h, 9) * 65536 + get_byte(h, 10) * 256 + get_byte(h, 11))::float8 / 2147483648.0 AS r3,
           ((get_byte(h, 12) & 127) * 16777216 + get_byte(h, 13) * 65536 + get_byte(h, 14) * 256 + get_byte(h, 15))::float8 / 2147483648.0 AS r4,
           ((get_byte(h, 16) & 127) * 16777216 + get_byte(h, 17) * 65536 + get_byte(h, 18) * 256 + get_byte(h, 19))::float8 / 2147483648.0 AS r5,
           ((get_byte(h, 20) & 127) * 16777216 + get_byte(h, 21) * 65536 + get_byte(h, 22) * 256 + get_byte(h, 23))::float8 / 2147483648.0 AS r6 FROM hc
), src AS MATERIALIZED (
    SELECT e.encounter_id, e.enc_class, e.discharge_at, e.admit_at, p.primary_payer_id AS payer_id, y.payer_type,
           r.r1, r.r3, r.r5, r.r6,
           __i(100 * CASE e.enc_class
                    WHEN 'AMB' THEN 120 + r.r2 * 480
                    WHEN 'VR' THEN 60 + r.r2 * 190
                    WHEN 'EMER' THEN 700 + r.r2 * 3800
                    ELSE 4000 + (e.discharge_at::date - e.admit_at::date) * (2500 + r.r2 * 3500) END)::bigint AS billed,
           r.r4 * CASE p.primary_payer_id WHEN 6 THEN 0.45 WHEN 9 THEN 0.65 WHEN 2 THEN 0.8 ELSE 1.0 END AS dn
    FROM public.encounters e
    JOIN public.patients p ON p.patient_id = e.patient_id
    JOIN public.payers y ON y.payer_id = p.primary_payer_id
    JOIN r ON r.encounter_id = e.encounter_id
    WHERE e.enc_status = 'Completed'
), x AS (
    SELECT src.*,
           billed * (CASE payer_type WHEN 'Commercial' THEN 55 WHEN 'Medicare' THEN 35 WHEN 'Medicaid' THEN 25 ELSE 60 END
                     + __i(r3 * 20)) / 100 AS allowed,
           CASE WHEN dn < 0.09 THEN 'Denied' WHEN dn < 0.11 THEN 'Appealed'
                WHEN discharge_at >= '2026-06-01' AND r6 < 0.6 THEN 'Pending' ELSE 'Paid' END AS st
    FROM src
)
INSERT INTO billing.claims (claim_id, claim_no, encounter_id, payer_id, submitted_on, billed_amount, allowed_amount,
                            paid_amount, claim_status, denial_code)
SELECT ROW_NUMBER() OVER (ORDER BY encounter_id), 'CLM' || lpad(encounter_id::text, 9, '0'), encounter_id, payer_id,
       discharge_at::date + 1 + __i(r1 * 20),
       billed * 0.01, allowed * 0.01,
       CASE WHEN st = 'Paid' THEN (allowed * (80 + __i(r5 * 21)) / 100) * 0.01 ELSE 0 END,
       st,
       CASE WHEN st IN ('Denied', 'Appealed') THEN (ARRAY['CO-16','CO-97','CO-50','CO-197','PR-204','CO-29'])[1 + __i(power(r6, 1.5) * 6)] END
FROM x;
--GO
INSERT INTO legacy.clm_hdr (clm_id, enc_ref, pyr_cd, svc_dt, amt_bill, amt_allw, amt_pd, sts_cd)
SELECT c.claim_id + 900000000, c.encounter_id, 'P' || lpad(c.payer_id::text, 2, '0'), e.admit_at::date,
       c.billed_amount, c.billed_amount * 0.7, c.billed_amount * 0.6,
       CASE c.claim_status WHEN 'Paid' THEN 'P' WHEN 'Denied' THEN 'D' ELSE 'R' END
FROM billing.claims c JOIN public.encounters e ON e.encounter_id = c.encounter_id
WHERE c.claim_id % 7 = 0 AND e.admit_at < '2025-10-01';

INSERT INTO public.kpi_cache_monthly (kpi_name, month_start, kpi_value, refreshed_at)
SELECT kpi_name, month_start, kpi_value, (month_start + interval '1 month' + interval '3 days')::timestamp(0)
FROM (
    SELECT CASE e.enc_class WHEN 'EMER' THEN 'ED_VISITS' ELSE 'INPATIENT_ADMITS' END AS kpi_name,
           date_trunc('month', e.admit_at)::date AS month_start, COUNT(*) AS kpi_value
    FROM public.encounters e
    WHERE e.enc_class IN ('EMER', 'IMP') AND e.encounter_id % 10 <> 0 AND e.admit_at < '2026-01-01'
    GROUP BY 1, 2
    UNION ALL
    SELECT 'CLAIMS_PAID_USD', date_trunc('month', c.submitted_on)::date, SUM(c.billed_amount)
    FROM billing.claims c
    WHERE c.submitted_on < '2026-01-01'
    GROUP BY 2
) k;
--GO
DROP TABLE public.__dx;
DROP TABLE public.__dxcat;
CREATE UNIQUE INDEX ux_patients_mrn ON public.patients(mrn);
CREATE INDEX ix_patients_employer ON public.patients(employer_emp_no);
CREATE INDEX ix_encounters_patient ON public.encounters(patient_id, admit_at);
CREATE INDEX ix_encounters_admit ON public.encounters(admit_at);
CREATE INDEX ix_dx_code ON public.encounter_diagnoses(icd_code);
CREATE INDEX ix_rx_encounter ON public.prescriptions(encounter_id);
CREATE UNIQUE INDEX ux_claims_encounter ON billing.claims(encounter_id);
CREATE INDEX ix_claims_payer ON billing.claims(payer_id, submitted_on);
-- Foreign keys of the large tables are added after the bulk load (one set-based validation instead of per-row triggers).
ALTER TABLE public.patients ADD CONSTRAINT fk_patients_payer FOREIGN KEY (primary_payer_id) REFERENCES public.payers(payer_id);
ALTER TABLE public.encounters ADD CONSTRAINT fk_enc_patient FOREIGN KEY (patient_id) REFERENCES public.patients(patient_id);
ALTER TABLE public.encounters ADD CONSTRAINT fk_enc_provider FOREIGN KEY (provider_id) REFERENCES public.providers(provider_id);
ALTER TABLE public.encounters ADD CONSTRAINT fk_enc_facility FOREIGN KEY (facility_id) REFERENCES public.facilities(facility_id);
ALTER TABLE public.encounter_diagnoses ADD CONSTRAINT fk_dx_encounter FOREIGN KEY (encounter_id) REFERENCES public.encounters(encounter_id);
ALTER TABLE public.encounter_diagnoses ADD CONSTRAINT fk_dx_code FOREIGN KEY (icd_code) REFERENCES public.icd_codes(icd_code);
ALTER TABLE public.prescriptions ADD CONSTRAINT fk_rx_encounter FOREIGN KEY (encounter_id) REFERENCES public.encounters(encounter_id);
ALTER TABLE public.prescriptions ADD CONSTRAINT fk_rx_drug FOREIGN KEY (drug_id) REFERENCES public.drugs(drug_id);
ALTER TABLE billing.claims ADD CONSTRAINT fk_claims_encounter FOREIGN KEY (encounter_id) REFERENCES public.encounters(encounter_id);
ALTER TABLE billing.claims ADD CONSTRAINT fk_claims_payer FOREIGN KEY (payer_id) REFERENCES public.payers(payer_id);
