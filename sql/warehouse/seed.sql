INSERT INTO dw.dim_date (date_key, full_date, calendar_year, calendar_quarter, calendar_month, month_name, day_name, is_weekend,
                         fiscal_year, fiscal_quarter, fiscal_month)
SELECT to_char(d.d, 'YYYYMMDD')::int, d.d, extract(year FROM d.d), extract(quarter FROM d.d), extract(month FROM d.d),
       (ARRAY['January','February','March','April','May','June','July','August','September','October','November','December'])[extract(month FROM d.d)::int],
       (ARRAY['Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'])[(d.d - date '1900-01-01') % 7 + 1],
       (d.d - date '1900-01-01') % 7 >= 5,
       extract(year FROM d.d) + CASE WHEN extract(month FROM d.d) >= 7 THEN 1 ELSE 0 END,
       ((extract(month FROM d.d)::int + 5) % 12) / 3 + 1,
       (extract(month FROM d.d)::int + 5) % 12 + 1
FROM generate_series(date '2024-07-01', date '2026-12-31', interval '1 day') AS g(ts)
CROSS JOIN LATERAL (SELECT g.ts::date AS d) d;
