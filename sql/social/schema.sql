CREATE SCHEMA dm;
CREATE SCHEMA moderation;

-- Foreign keys are added at the end of seed.sql, after the bulk load (validated in one pass).
-- Social network profiles. ~60 % are linked to a marketplace account (accounts users.user_ref).
CREATE TABLE public.profiles (
    profile_id   int          NOT NULL CONSTRAINT pk_profiles PRIMARY KEY,
    handle       varchar(40)  NOT NULL,
    display_name varchar(80)  NOT NULL,
    user_ref     varchar(12)  NULL,       -- linked marketplace user, e.g. U00000042
    account_type varchar(10)  NOT NULL,   -- Personal / Creator / Brand
    is_verified  boolean      NOT NULL,
    status       varchar(12)  NOT NULL,   -- Active / Suspended / Banned / Deleted
    country_code char(2)      NOT NULL,
    created_at   timestamp(0) NOT NULL,
    deleted_at   timestamp(0) NULL        -- soft delete (status = Deleted)
);
-- Follow graph. An edge stays in the table after an unfollow (unfollowed_at is set).
CREATE TABLE public.follows (
    follower_id   int          NOT NULL,
    followee_id   int          NOT NULL,
    followed_at   timestamp(0) NOT NULL,
    unfollowed_at timestamp(0) NULL,
    CONSTRAINT pk_follows PRIMARY KEY (follower_id, followee_id)
);
-- Posts and replies (parent_post_id), soft-deleted via deleted_at.
CREATE TABLE public.posts (
    post_id        int          NOT NULL CONSTRAINT pk_posts PRIMARY KEY,
    author_id      int          NOT NULL,
    parent_post_id int          NULL,
    created_at     timestamp(0) NOT NULL,
    char_count     smallint     NOT NULL,
    meta           jsonb        NOT NULL,  -- {"lang":"en","client":"ios","hashtags":["travel",...]}
    deleted_at     timestamp(0) NULL
);
CREATE TABLE public.reaction_types (
    reaction_type_id smallint    NOT NULL CONSTRAINT pk_reaction_types PRIMARY KEY,
    reaction_name    varchar(12) NOT NULL
);
CREATE TABLE public.reactions (
    reaction_id      int          NOT NULL CONSTRAINT pk_reactions PRIMARY KEY,
    post_id          int          NOT NULL,
    profile_id       int          NOT NULL,
    reaction_type_id smallint     NOT NULL,
    reacted_at       timestamp(0) NOT NULL
);
-- Sparse key/value profile settings; a missing key means the default (privacy=public, dm_policy=everyone).
CREATE TABLE public.profile_settings (
    profile_id    int          NOT NULL,
    setting_key   varchar(30)  NOT NULL,
    setting_value varchar(40)  NOT NULL,
    updated_at    timestamp(0) NOT NULL,
    CONSTRAINT pk_profile_settings PRIMARY KEY (profile_id, setting_key)
);
-- Denormalised counters for profile pages, refreshed by a batch job.
CREATE TABLE public.profile_stats_cache (
    profile_id      int          NOT NULL CONSTRAINT pk_profile_stats_cache PRIMARY KEY,
    follower_count  int          NOT NULL,
    following_count int          NOT NULL,
    post_count      int          NOT NULL,
    refreshed_at    timestamp(0) NOT NULL
);
-- Daily hashtag mention counts for the trending widget.
CREATE TABLE public.hashtag_trends (
    trend_date date        NOT NULL,
    hashtag    varchar(40) NOT NULL,
    mentions   int         NOT NULL,
    CONSTRAINT pk_hashtag_trends PRIMARY KEY (trend_date, hashtag)
);
CREATE TABLE dm.conversations (
    conversation_id int          NOT NULL CONSTRAINT pk_conversations PRIMARY KEY,
    profile_a_id    int          NOT NULL,
    profile_b_id    int          NOT NULL,
    started_at      timestamp(0) NOT NULL
);
CREATE TABLE dm.messages (
    message_id      int          NOT NULL CONSTRAINT pk_messages PRIMARY KEY,
    conversation_id int          NOT NULL,
    sender_id       int          NOT NULL,
    sent_at         timestamp(0) NOT NULL,
    read_at         timestamp(0) NULL,     -- when the recipient opened it
    char_count      smallint     NOT NULL,
    is_deleted      boolean      NOT NULL
);
CREATE TABLE moderation.moderators (
    moderator_id  int         NOT NULL CONSTRAINT pk_moderators PRIMARY KEY,
    full_name     varchar(80) NOT NULL,
    team          varchar(40) NOT NULL,
    hired_on      date        NOT NULL,
    is_contractor boolean     NOT NULL
);
CREATE TABLE moderation.report_reasons (
    reason_code varchar(10) NOT NULL CONSTRAINT pk_report_reasons PRIMARY KEY,
    reason_name varchar(60) NOT NULL,
    severity    smallint    NOT NULL
);
CREATE TABLE moderation.reports (
    report_id   int          NOT NULL CONSTRAINT pk_reports PRIMARY KEY,
    reporter_id int          NOT NULL,
    target_type varchar(10)  NOT NULL,   -- post / profile / message
    target_id   int          NOT NULL,
    reason_code varchar(10)  NOT NULL,
    reported_at timestamp(0) NOT NULL,
    priority    smallint     NOT NULL,
    status      varchar(24)  NOT NULL    -- synced from the legacy case tool
);
-- Moderation workflow history: one row per action taken on a report.
CREATE TABLE moderation.report_actions (
    report_id    int          NOT NULL,
    action_seq   smallint     NOT NULL,
    action       varchar(20)  NOT NULL,   -- Received / Triaged / Removed / Dismissed / Escalated / Account Suspended / Appealed / Reinstated / Appeal Denied
    acted_at     timestamp(0) NOT NULL,
    moderator_id int          NULL,
    CONSTRAINT pk_report_actions PRIMARY KEY (report_id, action_seq)
);
