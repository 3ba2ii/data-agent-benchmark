CREATE SCHEMA app;

CREATE TABLE app.releases (
    release_id    int         NOT NULL PRIMARY KEY,
    platform      varchar(30) NOT NULL,   -- Rider-iOS, Driver-Android, Eats-iOS, Web, ...
    version       varchar(20) NOT NULL,
    pilot_city_id int         NOT NULL,   -- accounts cities.city_id where the release was piloted
    released_on   date        NOT NULL,
    release_ring  varchar(12) NOT NULL,
    is_pulled     boolean     NOT NULL
);
CREATE TABLE app.rollout_waves (
    wave_id     int  NOT NULL PRIMARY KEY,
    release_id  int  NOT NULL REFERENCES app.releases(release_id),
    wave_number int  NOT NULL,
    start_date  date NOT NULL,
    target_pct  int  NOT NULL
);
CREATE TABLE app.update_attempts (
    attempt_id   bigint       NOT NULL PRIMARY KEY,
    release_id   int          NOT NULL REFERENCES app.releases(release_id),
    user_ref     varchar(12)  NOT NULL,
    attempted_at timestamp(0) NOT NULL,
    outcome      varchar(16)  NOT NULL,   -- Succeeded / Failed / RolledBack / Pending
    error_code   varchar(20)  NULL,
    duration_sec int          NOT NULL
);
