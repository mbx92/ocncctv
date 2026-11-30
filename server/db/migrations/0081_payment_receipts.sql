-- Register kwitansi (DP & pelunasan). Angka keuangan tetap dari project_down_payments / sales.
CREATE TABLE IF NOT EXISTS "payment_receipts" (
  "id" serial PRIMARY KEY NOT NULL,
  "number" text NOT NULL,
  "kind" text NOT NULL,
  "product_id" integer NOT NULL REFERENCES "products"("id") ON DELETE CASCADE,
  "down_payment_id" integer REFERENCES "project_down_payments"("id") ON DELETE SET NULL,
  "sale_id" integer REFERENCES "sales"("id") ON DELETE SET NULL,
  "issued_at" date NOT NULL,
  "voided_at" timestamp,
  "created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "payment_receipts_number_uidx" ON "payment_receipts" ("number");
--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "payment_receipts_dp_active_uidx" ON "payment_receipts" ("down_payment_id") WHERE "voided_at" IS NULL AND "down_payment_id" IS NOT NULL;
--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "payment_receipts_sale_active_uidx" ON "payment_receipts" ("sale_id") WHERE "voided_at" IS NULL AND "sale_id" IS NOT NULL;
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "payment_receipts_product_id_idx" ON "payment_receipts" ("product_id");
--> statement-breakpoint
CREATE TABLE IF NOT EXISTS "receipt_share_links" (
  "id" serial PRIMARY KEY NOT NULL,
  "receipt_id" integer NOT NULL REFERENCES "payment_receipts"("id") ON DELETE CASCADE,
  "token" text NOT NULL,
  "expires_at" timestamp NOT NULL,
  "created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "receipt_share_links_token_uidx" ON "receipt_share_links" ("token");
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "receipt_share_links_receipt_id_idx" ON "receipt_share_links" ("receipt_id");
--> statement-breakpoint
ALTER TABLE "app_settings" ADD COLUMN IF NOT EXISTS "receipt_city" text;
