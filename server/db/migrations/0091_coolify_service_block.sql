CREATE TABLE "subscription_apps" (
	"id" serial PRIMARY KEY NOT NULL,
	"subscription_id" integer NOT NULL,
	"uuid" text NOT NULL,
	"name" text NOT NULL,
	"domain" text,
	"suspended_mode" text,
	"created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "subscription_service_logs" (
	"id" serial PRIMARY KEY NOT NULL,
	"subscription_id" integer NOT NULL,
	"action" text NOT NULL,
	"detail" text NOT NULL,
	"actor" text DEFAULT 'Sistem' NOT NULL,
	"created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "app_settings" ADD COLUMN "coolify_base_url" text;--> statement-breakpoint
ALTER TABLE "app_settings" ADD COLUMN "coolify_token_enc" text;--> statement-breakpoint
ALTER TABLE "app_settings" ADD COLUMN "coolify_token_hint" text;--> statement-breakpoint
ALTER TABLE "app_settings" ADD COLUMN "coolify_warn_days" integer DEFAULT 3 NOT NULL;--> statement-breakpoint
ALTER TABLE "app_settings" ADD COLUMN "coolify_suspend_days" integer DEFAULT 7 NOT NULL;--> statement-breakpoint
ALTER TABLE "app_settings" ADD COLUMN "coolify_mode" text DEFAULT 'env' NOT NULL;--> statement-breakpoint
ALTER TABLE "app_settings" ADD COLUMN "coolify_auto_resume" boolean DEFAULT true NOT NULL;--> statement-breakpoint
ALTER TABLE "app_settings" ADD COLUMN "coolify_dry_run" boolean DEFAULT true NOT NULL;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN "block_enabled" boolean DEFAULT true NOT NULL;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN "block_warn_days" integer;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN "block_suspend_days" integer;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN "block_mode" text;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN "block_exempt_until" date;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN "warned_invoice_id" integer;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN "warned_on" date;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN "suspended_at" timestamp;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN "suspended_by" text;--> statement-breakpoint
ALTER TABLE "subscription_apps" ADD CONSTRAINT "subscription_apps_subscription_id_subscriptions_id_fk" FOREIGN KEY ("subscription_id") REFERENCES "public"."subscriptions"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "subscription_service_logs" ADD CONSTRAINT "subscription_service_logs_subscription_id_subscriptions_id_fk" FOREIGN KEY ("subscription_id") REFERENCES "public"."subscriptions"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE UNIQUE INDEX "subscription_apps_uuid_uidx" ON "subscription_apps" USING btree ("uuid");--> statement-breakpoint
CREATE INDEX "subscription_apps_subscription_id_idx" ON "subscription_apps" USING btree ("subscription_id");--> statement-breakpoint
CREATE INDEX "subscription_service_logs_sub_idx" ON "subscription_service_logs" USING btree ("subscription_id","created_at");