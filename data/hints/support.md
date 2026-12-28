### Hints: support
**Use these tables:**
- `sup.tickets`: one row per support ticket (opened 2025-01-01 .. 2026-06-30); the system of record for tickets, state, CSAT and owning agent.
- `sup.ticket_activity`: event log per ticket (notes, messages, calls, status changes, escalations) with agent effort in `minutes_spent`.
- `sup.refunds`: refunds issued from a ticket; one row per refund (a ticket can have several).
- `sup.agents`: support agents with `team` and `site`.
- `sup.case_categories`: ticket category lookup with a `parent_category` roll-up.

**Avoid / caveats:**
- `sup.tickets_archive_2024`: old archive extract with free-text states and out-of-range scores; not reconciled with `sup.tickets`.
- `sup.csat_monthly_cache`: precomputed cache, not on the 1..5 scale and not maintained - compute CSAT from `sup.tickets.csat`.
- `sup.ticket_tags`, `sup.survey_invites`, `sup.sla_policies`, `sup.queues`, `sup.macros`, `sup.kb_articles`, `sup.agent_shifts`, `sup.escalation_contacts`: auxiliary tooling tables, not linked to the ticket facts above.
- `etl_load_log`: load audit log, not business data.

**Codes and values:**
- `tickets.state`: `Open`, `Escalated`, `Resolved`, `Closed`.
- `tickets.channel`: `In-app`, `Chat`, `Email`, `Phone`.
- `tickets.priority`: 1..4, 1 = highest.
- `tickets.csat`: 1..5 survey score; NULL when no survey answer (always NULL for Open/Escalated).
- `ticket_activity.activity_type`: `Note`, `MessageOut`, `MessageIn`, `Call`, `StatusChange`, `Escalation`.
- `refunds.reason_code`: `FARE_DISPUTE`, `MISSING_ITEM`, `LATE_DELIVERY`, `CANCELLATION_FEE`, `ROUTE_DETOUR`, `DUPLICATE_CHARGE`, `OTHER`.
- `refunds.is_goodwill`: 1 = goodwill/courtesy credit, 0 = refund for a confirmed issue. `amount_usd` is positive, in USD.
- `case_categories.parent_category`: `Payments`, `Rides`, `Eats`, `Safety`, `Account`, `App`.
- `agents.team`: `Tier1-Riders`, `Tier1-Eats`, `Tier2-Payments`, `Tier2-Safety`, `Escalations`; `agents.site`: `Manila`, `Bangalore`, `Krakow`, `Bogota`.

**Conventions:**
- "Closed out" tickets are `Resolved` or `Closed`; only those have `closed_at`. Resolution time = `closed_at - opened_at`.
- Open/Escalated tickets have NULL `closed_at` and NULL `csat` - exclude NULLs when averaging CSAT.
- Agent effort per ticket = SUM(`ticket_activity.minutes_spent`); the owning agent is `tickets.agent_id`.
- `refunds.user_ref` always equals the ticket's `user_ref`; timestamps are `datetime2` without time zone.

**Links to other sources:**
- `tickets.user_ref`, `refunds.user_ref` -> accounts `users.user_ref` ('U' + 8 digits, e.g. `U00000042`).
