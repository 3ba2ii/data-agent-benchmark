CREATE SCHEMA sup;

CREATE TABLE sup.case_categories (
    category_id     int         NOT NULL PRIMARY KEY,
    category_name   varchar(60) NOT NULL,
    parent_category varchar(40) NOT NULL
);
CREATE TABLE sup.agents (
    agent_id   int         NOT NULL PRIMARY KEY,
    agent_name varchar(80) NOT NULL,
    team       varchar(30) NOT NULL,
    site       varchar(30) NOT NULL
);
CREATE TABLE sup.tickets (
    ticket_id   int          NOT NULL PRIMARY KEY,
    user_ref    varchar(12)  NOT NULL,
    opened_at   timestamp(0) NOT NULL,
    closed_at   timestamp(0) NULL,
    channel     varchar(10)  NOT NULL,
    category_id int          NOT NULL REFERENCES sup.case_categories(category_id),
    priority    smallint     NOT NULL,   -- 1 = highest
    state       varchar(12)  NOT NULL,
    csat        smallint     NULL,       -- 1..5 survey score
    agent_id    int          NOT NULL REFERENCES sup.agents(agent_id)
);
CREATE TABLE sup.ticket_activity (
    activity_id   bigint       NOT NULL PRIMARY KEY,
    ticket_id     int          NOT NULL REFERENCES sup.tickets(ticket_id),
    activity_at   timestamp(0) NOT NULL,
    activity_type varchar(16)  NOT NULL,
    minutes_spent int          NOT NULL
);
CREATE TABLE sup.refunds (
    refund_id   int           NOT NULL PRIMARY KEY,
    ticket_id   int           NOT NULL REFERENCES sup.tickets(ticket_id),
    user_ref    varchar(12)   NOT NULL,
    refunded_at timestamp(0)  NOT NULL,
    reason_code varchar(20)   NOT NULL,
    is_goodwill boolean       NOT NULL,
    amount_usd  numeric(10,2) NOT NULL
);
