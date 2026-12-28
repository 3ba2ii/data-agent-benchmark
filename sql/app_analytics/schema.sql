CREATE SCHEMA evt;

CREATE TABLE evt.daily_app_usage (
    user_ref              varchar(12)  NOT NULL,
    usage_date            date         NOT NULL,
    foreground_minutes    int          NOT NULL,
    background_minutes    int          NOT NULL,
    avg_cpu_pct           numeric(5,2) NOT NULL,
    client_reported_trips int          NOT NULL,   -- self-reported by the app SDK, sampled; not authoritative
    app_version           varchar(20)  NOT NULL,
    CONSTRAINT pk_daily_app_usage PRIMARY KEY (user_ref, usage_date)
);
CREATE TABLE evt.api_samples (
    sample_id  bigint       NOT NULL PRIMARY KEY,
    user_ref   varchar(12)  NOT NULL,
    sampled_at timestamp(0) NOT NULL,
    endpoint   varchar(40)  NOT NULL,
    payload_kb int          NOT NULL,
    latency_ms int          NOT NULL,
    cpu_pct    numeric(4,1) NOT NULL
);
