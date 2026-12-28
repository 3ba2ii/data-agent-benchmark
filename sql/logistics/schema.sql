CREATE SCHEMA legacy;
-- Network: gateway hubs (parent_hub_id NULL) and the delivery hubs that report to them.
CREATE TABLE public.hubs (
    hub_id        int          NOT NULL PRIMARY KEY,
    hub_code      char(3)      NOT NULL,
    hub_name      varchar(60) NOT NULL,
    city          varchar(40) NOT NULL,
    state_code    char(2)      NOT NULL,
    hub_type      varchar(10)  NOT NULL,   -- Gateway / Delivery
    parent_hub_id int          NULL REFERENCES public.hubs(hub_id),
    opened_on     date         NOT NULL
);
CREATE TABLE public.carriers (
    carrier_id    int          NOT NULL PRIMARY KEY,
    carrier_name  varchar(60) NOT NULL,
    scac_code     char(4)      NOT NULL,
    is_active     boolean          NOT NULL,
    contract_tier varchar(10)  NOT NULL
);
-- Lane rate card (origin gateway -> delivery hub), effective-dated: effective_to NULL = current rate.
CREATE TABLE public.routes (
    route_id       int          NOT NULL PRIMARY KEY,
    origin_hub_id  int          NOT NULL REFERENCES public.hubs(hub_id),
    dest_hub_id    int          NOT NULL REFERENCES public.hubs(hub_id),
    carrier_id     int          NOT NULL REFERENCES public.carriers(carrier_id),
    transit_days   int          NOT NULL,
    cost_per_kg    numeric(8,2) NOT NULL,   -- USD
    effective_from date         NOT NULL,
    effective_to   date         NULL
);
-- Service levels (legacy codes): promise = lane transit_days + prom_adj_d (min 1 day).
CREATE TABLE public.svc_lvl (
    svc_cd     char(3)      NOT NULL PRIMARY KEY,
    svc_desc   varchar(40) NOT NULL,
    prom_adj_d int          NOT NULL,
    actv_flg   char(1)      NOT NULL
);
CREATE TABLE public.evt_code_lkp (
    evt_cd      varchar(4)   NOT NULL PRIMARY KEY,
    evt_desc    varchar(60) NOT NULL,
    is_terminal boolean          NOT NULL,
    is_exc      boolean          NOT NULL
);
CREATE TABLE public.shipments (
    shipment_id   int           NOT NULL PRIMARY KEY,
    tracking_no   varchar(16)   NOT NULL,
    shipper_type  varchar(4)    NOT NULL,   -- SHOP (online-store order) / B2B
    shop_order_id int           NULL,       -- order id in the online store (Shop) for SHOP shipments
    carrier_id    int           NOT NULL REFERENCES public.carriers(carrier_id),
    origin_hub_id int           NOT NULL REFERENCES public.hubs(hub_id),
    dest_hub_id   int           NOT NULL REFERENCES public.hubs(hub_id),
    svc_cd        char(3)       NOT NULL REFERENCES public.svc_lvl(svc_cd),
    weight_kg     numeric(8,2)  NOT NULL,
    created_at    timestamp(0)  NOT NULL,
    promised_by   date          NOT NULL,   -- delivery promised on or before this calendar date
    delivered_at  timestamp(0)  NULL,
    status        varchar(12)   NOT NULL    -- In Transit / Delivered / Exception
);
CREATE TABLE public.tracking_events (
    event_id    int          NOT NULL PRIMARY KEY,
    shipment_id int          NOT NULL REFERENCES public.shipments(shipment_id),
    evt_cd      varchar(4)   NOT NULL REFERENCES public.evt_code_lkp(evt_cd),
    event_ts    timestamp(0) NOT NULL,
    hub_id      int          NOT NULL REFERENCES public.hubs(hub_id)
);
-- Decoy: SLA report cache from the old BI job (last run 2025-12-01, compares against midnight of promised_by).
CREATE TABLE public.sla_breach_cache (
    shipment_id  int          NOT NULL PRIMARY KEY,
    carrier_id   int          NOT NULL,
    promised_by  date         NOT NULL,
    delivered_at timestamp(0) NOT NULL,
    breach_hours int          NOT NULL,
    computed_at  timestamp(0) NOT NULL
);
-- Decoy: 2024 rate card imported from the previous TMS.
CREATE TABLE legacy.rate_card_2024 (
    lane_cd varchar(8)   NOT NULL PRIMARY KEY,   -- e.g. ATL-BOS
    carr_cd char(4)      NOT NULL,
    rate_kg numeric(8,2) NOT NULL,
    eff_dt  date         NOT NULL
);
