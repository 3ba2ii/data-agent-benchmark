CREATE SCHEMA kyc;

CREATE TABLE kyc.centers (
    center_id    int         NOT NULL PRIMARY KEY,
    center_name  varchar(60) NOT NULL,
    city         varchar(60) NOT NULL,
    country_code char(2)     NOT NULL
);
CREATE TABLE kyc.review_queues (
    queue_id   int         NOT NULL PRIMARY KEY,
    center_id  int         NOT NULL REFERENCES kyc.centers(center_id),
    queue_code varchar(12) NOT NULL
);
CREATE TABLE kyc.batches (
    batch_id        int  NOT NULL PRIMARY KEY,
    queue_id        int  NOT NULL REFERENCES kyc.review_queues(queue_id),
    city_id         int  NOT NULL,   -- accounts cities.city_id of the applicants in the batch
    batch_start     date NOT NULL,
    planned_reviews int  NOT NULL
);
CREATE TABLE kyc.verifications (
    verification_id int          NOT NULL PRIMARY KEY,
    user_ref        varchar(12)  NOT NULL,
    batch_id        int          NOT NULL REFERENCES kyc.batches(batch_id),
    submitted_at    timestamp(0) NOT NULL,
    result          char(1)      NOT NULL,   -- P = passed, F = failed
    approved_at     timestamp(0) NULL
);
CREATE TABLE kyc.issue_codes (
    issue_code  varchar(6)  NOT NULL PRIMARY KEY,
    description varchar(80) NOT NULL,
    category    varchar(20) NOT NULL
);
CREATE TABLE kyc.document_checks (
    check_id        bigint       NOT NULL PRIMARY KEY,
    verification_id int          NOT NULL REFERENCES kyc.verifications(verification_id),
    checked_at      timestamp(0) NOT NULL,
    check_type      varchar(20)  NOT NULL,
    issue_code      varchar(6)   NULL REFERENCES kyc.issue_codes(issue_code),
    severity        smallint     NULL
);
