CREATE SCHEMA mem;

CREATE TABLE mem.plans (
    plan_code   varchar(12) NOT NULL PRIMARY KEY,
    plan_name   varchar(80) NOT NULL,
    term_months int         NOT NULL,
    perks_json  jsonb       NOT NULL   -- {"tier":..,"perks":{"cancellationProtection":..,"freeDelivery":..},"limits":{"maxClaims":..,"deductibleUsd":..},"priorityPickup":..}
);
CREATE TABLE mem.memberships (
    membership_id int         NOT NULL PRIMARY KEY,
    user_ref      varchar(12) NOT NULL,
    plan_code     varchar(12) NOT NULL REFERENCES mem.plans(plan_code),
    start_date    date        NOT NULL,   -- inclusive
    end_date      date        NOT NULL,   -- inclusive
    sales_channel varchar(12) NOT NULL,
    account_ref   varchar(12) NULL        -- 'A' + billing crm.accounts.account_id (business-paid memberships)
);
-- Entity-attribute-value bag for optional membership properties (auto_renew, promo_code, partner_name, ...).
CREATE TABLE mem.membership_attrs (
    membership_id int          NOT NULL REFERENCES mem.memberships(membership_id),
    attr_name     varchar(40)  NOT NULL,
    attr_value    varchar(100) NOT NULL,
    CONSTRAINT pk_membership_attrs PRIMARY KEY (membership_id, attr_name)
);
CREATE TABLE mem.claims (
    claim_id      int           NOT NULL PRIMARY KEY,
    membership_id int           NOT NULL REFERENCES mem.memberships(membership_id),
    opened_on     date          NOT NULL,
    claim_type    varchar(20)   NOT NULL,
    status        varchar(10)   NOT NULL,   -- Pending / Approved / Denied / Paid
    payout_usd    numeric(10,2) NULL
);
CREATE TABLE mem.claim_reviews (
    review_id    int          NOT NULL PRIMARY KEY,
    claim_id     int          NOT NULL REFERENCES mem.claims(claim_id),
    review_hub   varchar(20)  NOT NULL,
    received_at  timestamp(0) NOT NULL,
    completed_at timestamp(0) NULL,
    items_json   jsonb        NOT NULL   -- [{"item":"LATE-03","qty":1,"amountUsd":10.75}, ...]
);
