### Hints: ecommerce
**Use these tables:**
- `orders`: order headers (2025-01-01 .. 2026-06-30) with status, channel, coupon, currency, shipping fee.
- `order_items`: order lines (quantity, unit price, coupon discount) in the order currency; the source for sales.
- `customers`: shoppers, with test/soft-delete flags and optional loyalty link to a marketplace user.
- `products`, `categories`, `brands`: catalog; product details in `products.attrs` (JSON).
- `returns`: return requests per order line, with refund amount once refunded.
- `inventory_snapshots` + `warehouses`: monthly stock counts per warehouse and product.
- `fx_rates`: monthly USD value of one unit of `USD`/`EUR`/`GBP`; `coupons`: coupon codes and discount %.

**Avoid / caveats:**
- `product_sales_cache`: refresh job stopped 2025-09-30; gross, stale.
- `archive.orders_migrated`: partial copy of H1-2025 orders from the old storefront; incomplete, cryptic status codes.
- `archive.returns_2024`, `customers_bak_20250601`: old backups, not maintained.
- `report_cache_daily_sales`, `cart_sessions`, `wishlist_items`, `product_reviews`, `price_change_log`, `newsletter_sends`, `etl_load_log`: side tables, not reconciled.

**Codes and values:**
- `orders.status`: `Processing`, `Shipped`, `Delivered`, `Cancelled`. `orders.channel`: `Web`, `iOS`, `Android`, `Marketplace`.
- `orders.currency_code`: `USD`, `EUR`, `GBP`.
- `customers.loyalty_tier`: `Silver`, `Gold`, `Platinum` (NULL = no linked account).
- `returns.status`: `Requested`, `Approved`, `Rejected`, `Refunded`; `reason_code`: `DAMAGED`, `NOT_AS_DESCRIBED`, `WRONG_ITEM`, `CHANGED_MIND`, `LATE_DELIVERY`.
- `products.attrs`: `$.color` (`Black`, `White`, `Silver`, `Blue`, `Red`, `Green`, `Grey`, `Beige`), `$.weight_g`, `$.warranty_months` (0, 6, 12, 24), `$.eco_certified` (`true`/`false`, often absent); JSON stored as text.
- `warehouses.is_active` = 0: `WH-PA1` (Allentown) is closed.

**Conventions:**
- Line net = `quantity * unit_price - discount_amount` (discount is an absolute amount, order currency). Order total adds `orders.shipping_fee`.
- USD: multiply by `fx_rates.usd_per_unit` where `rate_month` = first day of the order month (USD rows = 1.0).
- `customers.is_test_account` = 1 marks internal QA accounts (their orders exist like any other); `deleted_at` set = soft-deleted (GDPR), orders kept. `Cancelled` orders were not fulfilled.
- `refund_amount` is set only for `Refunded`, in `refund_currency` (= order currency).
- `categories` is two-level: products sit in sub-categories; department = parent via `parent_category_id` (NULL = department).
- Inventory counts are taken on the 1st of each month and hold until the next count; available = `qty_on_hand - qty_reserved`. No row = not stocked there.
- `unit_price` is the price charged, localized to the order currency (not `list_price_usd`).

**Links to other sources:**
- `customers.loyalty_user_ref` -> accounts `users.user_ref` ('U' + 8 digits).
- logistics `shipments.shop_order_id` (where `shipper_type` = 'SHOP') -> `orders.order_id`.
